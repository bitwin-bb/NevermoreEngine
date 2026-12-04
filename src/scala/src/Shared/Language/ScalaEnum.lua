--!strict
--[=[
	A type with a fixed set of named cases, as a Scala 3 `enum`. A case is either a single value,
	such as a colour, or a small [CaseClass] that holds data, such as a shape with its size. Use it
	in place of a string or a number that stands for one of a few things, and tell the cases apart
	with [ScalaEnum.Match], which makes sure that none is forgotten.

	https://docs.scala-lang.org/scala3/reference/enums/enums.html

	```lua
	local Color = ScalaEnum.define("Color", { "Red", "Green", "Blue" })

	print(Color.Red, Color.Red:Ordinal()) --> Red 1
	print(Color.valueOf("Green") == Color.Green) --> true
	print(#Color.values()) --> 3
	```

	[ScalaEnum.define] returns the enum, a frozen table that holds the cases under their names.
	What else it offers is listed under [ScalaEnumCompanion]. The methods on this page are the
	ones the values of every case have.

	A case that is written as a name is a singleton case: one frozen value, which is a case object
	(see [CaseClass.object]). A case that is written as an array of a name and field names is a
	class case: the enum holds the companion of a case class under that name, and every instance
	it constructs is a value of the enum.

	```lua
	local Shape = ScalaEnum.define("Shape", {
		{ "Circle", "radius" },
		{ "Rectangle", "width", "height" },
		"Empty",
	})

	local circle = Shape.Circle.new(2)
	print(circle, circle:Ordinal()) --> Circle(2) 1
	print(circle == Shape.Circle.new(2), Shape.isInstance(circle)) --> true true

	local area = circle:Match({
		Circle = function(radius: number)
			return math.pi * radius ^ 2
		end,
		Rectangle = function(width: number, height: number)
			return width * height
		end,
		Empty = function()
			return 0
		end,
	})
	print(area) --> 12.566370614359172
	```

	A class case can hold values of its own enum, which is how a tree or a linked list is made.

	```lua
	local Tree = ScalaEnum.define("Tree", { { "Node", "left", "value", "right" }, "Leaf" })

	local function sum(tree): number
		return tree:Match({
			Node = function(left, value: number, right)
				return sum(left) + value + sum(right)
			end,
			Leaf = function()
				return 0
			end,
		})
	end

	local tree = Tree.Node.new(Tree.Node.new(Tree.Leaf, 1, Tree.Leaf), 2, Tree.Leaf)
	print(tree) --> Node(Node(Leaf, 1, Leaf), 2, Leaf)
	print(sum(tree)) --> 3
	```

	## Methods and types

	An enum can be given methods, which the values of every case share.

	Luau cannot see the cases of an enum that is defined while the game runs, so
	[ScalaEnum.define] returns `any`. To have an enum type checked, describe its values with
	`ScalaEnum.Case` and the enum with `ScalaEnum.Enum`, and cast what `define` returns. A class
	case is typed the way a case class is: its instances with `CaseClass.Instance`, and its
	companion with `CaseClass.Companion`.

	```lua
	type Zone = ScalaEnum.Case & {
		Area: (self: Zone) -> number,
	}
	type Circle = Zone & CaseClass.Instance & { radius: number }
	type Rectangle = Zone & CaseClass.Instance & { width: number, height: number }
	type ZoneEnum = ScalaEnum.Enum<Zone> & {
		Circle: CaseClass.Companion<Circle, (number)>,
		Rectangle: CaseClass.Companion<Rectangle, (number, number)>,
		Empty: Zone,
	}

	local Zone = ScalaEnum.define("Zone", {
		{ "Circle", "radius" },
		{ "Rectangle", "width", "height" },
		"Empty",
	}, {
		Area = function(self: Zone): number
			return self:Match({
				Circle = function(radius: number)
					return math.pi * radius ^ 2
				end,
				Rectangle = function(width: number, height: number)
					return width * height
				end,
				Empty = function()
					return 0
				end,
			})
		end,
	}) :: ZoneEnum

	print(Zone.Rectangle.new(2, 3):Area()) --> 6
	print(Zone.Empty:Area()) --> 0
	```

	Luau does not follow what the handlers of [ScalaEnum.Match] return, so its result is not
	typed. Annotate what receives it, as the return type of `Area` does above. A handler that is
	called only for what it does needs no `return`, and the match then gives `nil`.

	:::info
	Ordinals start at 1: the first case has the ordinal 1, where Scala gives it 0.
	:::

	:::info
	Scala checks that a `match` covers every case when the code is compiled. [ScalaEnum.Match]
	checks it every time it is called, so a missing case is found the first time the code runs,
	whichever case the value has. For patterns that look inside the fields, use [Match] with
	[Pattern.caseClass].
	:::

	:::info
	A case cannot extend the enum with arguments, as `case Mars extends Planet(3.7)` does in Scala.
	Give the enum a method that matches on the case instead.
	:::

	:::info
	The module is named `ScalaEnum` because `Enum` belongs to Roblox. In [Scala], the entry point
	of the package, it is `Scala.Enum`.
	:::

	@class ScalaEnum
]=]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local DuckTypeUtils = require("DuckTypeUtils")
local ScalaRunTime = require("ScalaRunTime")

local ScalaEnum = {}
ScalaEnum.ClassName = "ScalaEnum"

-- Match is not generic in what the handlers return. With a generic function among the members
-- of Case, the type checker rejects a call of a method that a type built from Case adds to it
-- when the value is read from an array of that type in a loop.
export type Case = CaseClass.Product & {
	Ordinal: (self: Case) -> number,
	CaseName: (self: Case) -> string,
	GetEnum: (self: Case) -> any,
	Match: (self: Case, handlers: { [string]: (...any) -> ...any }) -> any,
}

export type Enum<T> = {
	Name: string,
	values: () -> { T },
	valueOf: (name: string) -> T,
	fromOrdinal: (ordinal: number) -> T,
	cases: () -> { string },
	isInstance: (value: any) -> boolean,
}

type CaseData = {
	name: string,
	ordinal: number,
	value: any, -- The one value of a singleton case, which a class case does not have
	companion: any, -- CaseClass.Companion<any>?, which a singleton case does not have
}

type EnumData = {
	name: string,
	cases: { CaseData },
	caseByName: { [string]: CaseData },
	singletons: { [any]: CaseData }, -- The singleton cases, by their value
	classCases: { CaseData },
}

type CaseSpec = {
	name: string,
	fieldNames: { string }?,
}

-- What an enum holds besides its cases, which a case can therefore not be named. Only Name can
-- be met, as long as the name of a case has to start with an upper case letter.
local STATIC_NAMES = table.freeze({
	Name = true,
	values = true,
	valueOf = true,
	fromOrdinal = true,
	cases = true,
	isInstance = true,
})

-- The methods this module gives every case, in alphabetical order
local CASE_METHOD_NAMES = table.freeze({ "CaseName", "GetEnum", "Match", "Ordinal" })

local ENUM_METATABLE = table.freeze({
	__tostring = function(self: any): string
		return self.Name
	end,
})

--[[
	Whether a value is a table without a metatable whose keys are 1 to the number of keys it has,
	which is an array without a hole. Its length is not asked for: # of a table that has a hole
	may be any of its borders, so it can equal the number of keys of a table that is no array.
]]
local function isPlainArray(value: any): boolean
	if type(value) ~= "table" or getmetatable(value) ~= nil then
		return false
	end

	local count = 0
	for _ in value do
		count += 1
	end

	for index = 1, count do
		if value[index] == nil then
			return false
		end
	end

	return true
end

local function values(enumData: EnumData): { any }
	if #enumData.classCases > 0 then
		error(
			string.format(
				"[%s.values] - enum %s has class cases, so it has no list of values",
				enumData.name,
				enumData.name
			)
		)
	end

	local result = table.create(#enumData.cases)
	for index, case in enumData.cases do
		result[index] = case.value
	end

	return result
end

local function valueOf(enumData: EnumData, name: string): any
	assert(type(name) == "string", "Bad name")

	local case = enumData.caseByName[name]
	if case == nil then
		error(string.format("[%s.valueOf] - enum %s has no case with name: %s", enumData.name, enumData.name, name))
	elseif case.companion ~= nil then
		error(
			string.format(
				"[%s.valueOf] - enum %s has no singleton case with name: %s",
				enumData.name,
				enumData.name,
				name
			)
		)
	end

	return case.value
end

local function fromOrdinal(enumData: EnumData, ordinal: number): any
	assert(type(ordinal) == "number", "Bad ordinal")

	local case = enumData.cases[ordinal]
	if case == nil then
		error(
			string.format(
				"[%s.fromOrdinal] - enum %s has no case with ordinal: %s",
				enumData.name,
				enumData.name,
				tostring(ordinal)
			)
		)
	elseif case.companion ~= nil then
		error(
			string.format(
				"[%s.fromOrdinal] - enum %s has no singleton case with ordinal: %s",
				enumData.name,
				enumData.name,
				tostring(ordinal)
			)
		)
	end

	return case.value
end

local function caseNames(enumData: EnumData): { string }
	local result = table.create(#enumData.cases)
	for index, case in enumData.cases do
		result[index] = case.name
	end

	return result
end

-- Returns the case that a value of the enum belongs to, and nil for anything else
local function findCase(enumData: EnumData, value: any): CaseData?
	local singleton = enumData.singletons[value]
	if singleton ~= nil then
		return singleton
	end

	for _, case in enumData.classCases do
		if case.companion.isInstance(value) then
			return case
		end
	end

	return nil
end

local function isInstanceOf(enumData: EnumData, value: any): boolean
	return findCase(enumData, value) ~= nil
end

--[[
	Returns the case of the value that a method was called on. Every case has its own copy of the
	methods, which looks first at the case it was made for. That is the case of the value, unless
	the method was taken from a value of one case and called with a value of another.
]]
local function caseOf(enumData: EnumData, expected: CaseData, value: any, caller: string): CaseData
	if expected.companion ~= nil then
		if expected.companion.isInstance(value) then
			return expected
		end
	elseif rawequal(expected.value, value) then
		return expected
	end

	local case = findCase(enumData, value)
	if case == nil then
		error(
			string.format(
				"[%s.%s] - not a value of %s: %s",
				enumData.name,
				caller,
				enumData.name,
				ScalaRunTime.stringOf(value)
			)
		)
	end

	return case
end

-- What makes a table an enum: it has these five functions
local ENUM_INTERFACE = table.freeze({
	values = values,
	valueOf = valueOf,
	fromOrdinal = fromOrdinal,
	cases = caseNames,
	isInstance = isInstanceOf,
})

--[[
	Returns what is wrong with the handlers of a Match: the names that are not cases, else the
	handlers that are not functions, else the cases that have no handler. The first two are listed
	in alphabetical order and the last in the order of the enum, so that the message does not
	depend on the case of the value or on the order Luau iterates in.
]]
local function describeHandlerProblem(enumData: EnumData, handlers: { [any]: any }): string
	local unknown: { string } = {}
	local invalid: { string } = {}
	for handlerName, handler in next, handlers do
		if handlerName ~= "_" and enumData.caseByName[handlerName] == nil then
			table.insert(unknown, ScalaRunTime.stringOf(handlerName))
		elseif type(handler) ~= "function" then
			table.insert(invalid, handlerName)
		end
	end

	if #unknown > 0 then
		table.sort(unknown)

		return string.format(
			"[%s.Match] - enum %s has no case with name: %s",
			enumData.name,
			enumData.name,
			table.concat(unknown, ", ")
		)
	elseif #invalid > 0 then
		table.sort(invalid)

		return string.format("[%s.Match] - handler is not a function: %s", enumData.name, table.concat(invalid, ", "))
	end

	local missing: { string } = {}
	for _, case in enumData.cases do
		if rawget(handlers, case.name) == nil then
			table.insert(missing, case.name)
		end
	end

	return string.format(
		"[%s.Match] - match is not exhaustive, missing: %s",
		enumData.name,
		table.concat(missing, ", ")
	)
end

--[[
	The Match of every case. The handlers are checked in full before one is called. Handlers that
	are right are checked without building a table, as a match is called as often as an if is. The
	parentheses around each call keep only the first result of the handler.
]]
local function match(enumData: EnumData, case: CaseData, value: any, handlers: { [any]: any }): any
	assert(type(handlers) == "table", "Bad handlers")

	local caseByName = enumData.caseByName
	local handled = 0
	local valid = true
	for handlerName, handler in next, handlers do
		if type(handler) ~= "function" then
			valid = false
			break
		elseif handlerName ~= "_" then
			if caseByName[handlerName] == nil then
				valid = false
				break
			end

			handled += 1
		end
	end

	-- A name is the key of one handler only, so as many handlers as cases is a handler for every case
	local default: any = rawget(handlers, "_")
	if not valid or (default == nil and handled < #enumData.cases) then
		error(describeHandlerProblem(enumData, handlers))
	end

	local handler: any = rawget(handlers, case.name)
	if handler == nil then
		return (default(value))
	elseif case.companion ~= nil then
		return (handler(case.companion.unapply(value)))
	end

	return (handler())
end

-- Reads the cases an enum is defined with, and checks their names
local function readCases(enumName: string, cases: { any }): { CaseSpec }
	if #cases == 0 then
		error(string.format("[ScalaEnum.define] - enum %s has no cases", enumName))
	end

	local specs: { CaseSpec } = table.create(#cases)
	local seen: { [string]: boolean } = {}
	for index = 1, #cases do
		local case = cases[index]
		local caseName: string
		local fieldNames: { string }? = nil

		if type(case) == "string" then
			caseName = case
		elseif isPlainArray(case) and type(case[1]) == "string" then
			caseName = case[1]
			fieldNames = table.move(case, 2, #case, 1, {})
		else
			error(
				string.format(
					"[ScalaEnum.define] - case %d of %s is not a name or an array that starts with a name",
					index,
					enumName
				)
			)
		end

		-- Spelled out, as what %u and %w match depends on the locale of the machine
		local problem: string? = nil
		if string.match(caseName, "^[A-Z][A-Za-z0-9_]*$") == nil then
			problem = "is not an identifier that starts with an upper case letter"
		elseif STATIC_NAMES[caseName] then
			problem = "is reserved"
		elseif seen[caseName] then
			problem = "is not unique"
		end

		if problem then
			error(string.format("[ScalaEnum.define] - case name of %s %s: %s", enumName, problem, caseName))
		end

		seen[caseName] = true
		specs[index] = { name = caseName, fieldNames = fieldNames }
	end

	return specs
end

--[=[
	Defines an enum and returns it: a frozen table that holds the cases under their names.

	A case that is written as a name is a singleton case, and the enum holds its one value. A
	case that is written as an array of a name and field names is a class case, and the enum
	holds the companion of a case class. `{ "Unit" }` is a class case with no fields, whose
	instances are constructed with `Unit.new()`.

	```lua
	local Message = ScalaEnum.define("Message", {
		{ "Chat", "sender", "text" },
		{ "Kick", "reason" },
		"Ping",
	}, {
		IsUrgent = function(self): boolean
			return self:CaseName() == "Kick"
		end,
	})

	print(Message.Chat.new("Ada", "hi")) --> Chat(Ada, hi)
	print(Message.Ping, Message.Ping:Ordinal()) --> Ping 3
	print(Message.Kick.new("spam"):IsUrgent()) --> true
	```

	The name of a case is an identifier that starts with an upper case letter. It cannot be
	`Name`, which the enum itself has, or be used twice. An enum needs at least one case.

	Every function in `methods` becomes a method of the values of every case, and receives the
	value as its first argument. As for a case class, a method that is named as a metamethod is
	installed as one, which is how the values of an enum get an order. A method cannot be named
	after one of the methods listed on this page, which `define` checks itself.

	```lua
	local Level = ScalaEnum.define("Level", { "Low", "Mid", "High" }, {
		__lt = function(a: ScalaEnum.Case, b: ScalaEnum.Case): boolean
			return a:Ordinal() < b:Ordinal()
		end,
	})

	print(Level.Low < Level.High) --> true
	```

	A class case is made by [CaseClass.define] and a singleton case by [CaseClass.object], so the
	fields of a class case and `methods` follow the rules of those two functions. An error about
	them is raised by the function that made the case, and its message names that function and the
	case, not the enum.

	```lua
	ScalaEnum.define("Color", { "Red", "Green" }, {
		Describe = 5,
	}) --> error: [CaseClass.object] - method of Red is not a function: Describe
	```

	@param name string -- What the enum prints as, and what its own errors name
	@param cases { string | { string } } -- The cases in order: a name, or a name followed by field names
	@param methods { [string]: (self: T, ...any) -> ...any }? -- Extra methods for the values of every case
	@return ScalaEnumCompanion<T>
]=]
function ScalaEnum.define(name: string, cases: { string | { string } }, methods: { [string]: any }?): any
	assert(type(name) == "string", "Bad name")
	assert(isPlainArray(cases), "Bad cases")
	assert(methods == nil or type(methods) == "table", "Bad methods")

	local specs = readCases(name, cases)

	if methods then
		for _, methodName in CASE_METHOD_NAMES do
			if rawget(methods, methodName) ~= nil then
				error(string.format("[ScalaEnum.define] - method name of %s is reserved: %s", name, methodName))
			end
		end
	end

	local enum: { [string]: any } = {}
	local enumData: EnumData = {
		name = name,
		cases = table.create(#specs),
		caseByName = {},
		singletons = {},
		classCases = {},
	}

	for ordinal, spec in specs do
		local case: CaseData = {
			name = spec.name,
			ordinal = ordinal,
			value = nil,
			companion = nil,
		}

		local caseMethods: { [any]: any } = {}
		if methods then
			for methodName, method in next, methods do
				caseMethods[methodName] = method
			end
		end

		caseMethods.Ordinal = function(self: any): number
			return caseOf(enumData, case, self, "Ordinal").ordinal
		end
		caseMethods.CaseName = function(self: any): string
			return caseOf(enumData, case, self, "CaseName").name
		end
		caseMethods.GetEnum = function(self: any): any
			caseOf(enumData, case, self, "GetEnum")

			return enum
		end
		caseMethods.Match = function(self: any, handlers: { [string]: (...any) -> ...any }): any
			return match(enumData, caseOf(enumData, case, self, "Match"), self, handlers)
		end

		if spec.fieldNames then
			case.companion = CaseClass.define(spec.name, spec.fieldNames, caseMethods)
			table.insert(enumData.classCases, case)
			enum[spec.name] = case.companion
		else
			case.value = CaseClass.object(spec.name, caseMethods)
			enumData.singletons[case.value] = case
			enum[spec.name] = case.value
		end

		enumData.cases[ordinal] = table.freeze(case)
		enumData.caseByName[spec.name] = case
	end

	table.freeze(enumData.cases)
	table.freeze(enumData.caseByName)
	table.freeze(enumData.singletons)
	table.freeze(enumData.classCases)
	table.freeze(enumData)

	enum.Name = name
	enum.values = function(): { any }
		return values(enumData)
	end
	enum.valueOf = function(caseName: string): any
		return valueOf(enumData, caseName)
	end
	enum.fromOrdinal = function(ordinal: number): any
		return fromOrdinal(enumData, ordinal)
	end
	enum.cases = function(): { string }
		return caseNames(enumData)
	end
	enum.isInstance = function(value: any): boolean
		return isInstanceOf(enumData, value)
	end

	return table.freeze(setmetatable(enum, ENUM_METATABLE))
end

--[=[
	Returns whether a value is an enum, which is what [ScalaEnum.define] returns. To ask whether a
	value is one of the cases of an enum, use the `isInstance` of that enum.

	```lua
	print(ScalaEnum.isEnum(Color)) --> true
	print(ScalaEnum.isEnum(Color.Red)) --> false
	```

	@param value any
	@return boolean
]=]
function ScalaEnum.isEnum(value: any): boolean
	return DuckTypeUtils.isImplementation(ENUM_INTERFACE, value)
end

--[=[
	Returns the position of the case of the value among the cases of its enum, where the first
	case has the ordinal 1. Every instance of a class case has the ordinal of that case.

	```lua
	print(Color.Red:Ordinal(), Color.Blue:Ordinal()) --> 1 3
	print(Shape.Rectangle.new(2, 3):Ordinal()) --> 2
	```

	@method Ordinal
	@within ScalaEnum
	@return number
]=]

--[=[
	Returns the name of the case of the value. For a singleton case this is what
	[ScalaEnumCompanion.valueOf] finds it by.

	```lua
	print(Color.Red:CaseName()) --> Red
	print(Shape.Circle.new(2):CaseName()) --> Circle
	```

	@method CaseName
	@within ScalaEnum
	@return string
]=]

--[=[
	Returns the enum the value is a case of.

	```lua
	print(Color.Red:GetEnum() == Color) --> true
	```

	@method GetEnum
	@within ScalaEnum
	@return ScalaEnumCompanion<T>
]=]

--[=[
	Calls the handler that is named after the case of the value, and returns its result. The
	handler of a class case receives the fields of the value, in order. The handler of a
	singleton case receives nothing.

	```lua
	local function describe(shape)
		return shape:Match({
			Circle = function(radius: number)
				return string.format("a circle of radius %d", radius)
			end,
			Rectangle = function(width: number, height: number)
				return string.format("a rectangle of %d by %d", width, height)
			end,
			Empty = function()
				return "nothing"
			end,
		})
	end

	print(describe(Shape.Rectangle.new(2, 3))) --> a rectangle of 2 by 3
	print(describe(Shape.Empty)) --> nothing
	```

	Every case of the enum needs a handler, unless there is a handler named `_`. That one is the
	default: it is called for a case that has no handler of its own, and receives the value
	itself.

	```lua
	local isRound = Shape.Rectangle.new(2, 3):Match({
		Circle = function()
			return true
		end,
		_ = function(shape)
			return shape:ProductArity() == 0
		end,
	})
	print(isRound) --> false
	```

	A match returns exactly one value, as a `match` does in Scala. Of several values that a
	handler returns only the first is kept, and a handler that returns nothing gives `nil`.

	```lua
	print(Color.Red:Match({
		_ = function()
			return "first", "second"
		end,
	})) --> first
	```

	A handler that is called only for what it does needs no `return`, also in strict mode.

	```lua
	Zone.Rectangle.new(2, 3):Match({
		Rectangle = function(width: number, height: number)
			print(width * height)
		end,
		_ = function() end,
	}) --> 6
	print(Zone.Empty:Match({
		_ = function() end,
	})) --> nil
	```

	The handlers are checked on every call, before any of them is called. It is an error when a
	case has no handler and there is no default, when a handler is named after something that is
	not a case of the enum, and when a handler is not a function.

	```lua
	Shape.Empty:Match({
		Circle = print,
		Rectangle = print,
	}) --> error: [Shape.Match] - match is not exhaustive, missing: Empty
	```

	@method Match
	@within ScalaEnum
	@param handlers { [string]: (...any) -> ...any } -- A function for each case, by the name of the case
	@return any -- The first value that the handler returns, or nil
]=]

--[=[
	An enum: the table that [ScalaEnum.define] returns, such as the `Color` and the `Shape` of the
	[ScalaEnum] examples. It holds every case under its name, the one value of a singleton case and
	the companion of a class case (see [CaseClassCompanion]), next to the members listed here. Its
	functions are called with a dot.

	```lua
	print(Color.Green) --> Green
	print(Color.fromOrdinal(3)) --> Blue
	print(table.concat(Color.cases(), ", ")) --> Red, Green, Blue
	```

	An enum is frozen, and prints as its name.

	:::info
	In Scala these are the members of the companion object of the enum. Scala gives `values` and
	`valueOf` only to an enum whose cases are all singleton cases. Here [ScalaEnumCompanion.valueOf]
	and [ScalaEnumCompanion.fromOrdinal] find the singleton cases of any enum, and
	[ScalaEnumCompanion.values] is an error for an enum that has class cases.
	:::

	@class ScalaEnumCompanion
]=]

--[=[
	The name the enum was defined with.

	@prop Name string
	@readonly
	@within ScalaEnumCompanion
]=]

--[=[
	Returns the values of the enum in the order its cases were defined, as a new array. Errors for
	an enum that has class cases, as such a case has no single value.

	```lua
	for _, color in Color.values() do
		print(color:Ordinal(), color)
	end
	--> 1 Red
	--> 2 Green
	--> 3 Blue
	```

	@function values
	@within ScalaEnumCompanion
	@return { T }
]=]

--[=[
	Returns the value of the singleton case with a name. Errors when the enum has no case with
	that name, and when the name is that of a class case.

	```lua
	print(Color.valueOf("Green")) --> Green
	Color.valueOf("Purple") --> error: [Color.valueOf] - enum Color has no case with name: Purple
	```

	@function valueOf
	@within ScalaEnumCompanion
	@param name string
	@return T
]=]

--[=[
	Returns the value of the singleton case with an ordinal. Ordinals start at 1. Errors when the
	enum has no case with that ordinal, and when the ordinal is that of a class case.

	```lua
	print(Color.fromOrdinal(1)) --> Red
	```

	@function fromOrdinal
	@within ScalaEnumCompanion
	@param ordinal number
	@return T
]=]

--[=[
	Returns the names of all the cases in the order they were defined, as a new array. Unlike
	[ScalaEnumCompanion.values] this includes the class cases.

	```lua
	print(table.concat(Shape.cases(), ", ")) --> Circle, Rectangle, Empty
	```

	@function cases
	@within ScalaEnumCompanion
	@return { string }
]=]

--[=[
	Returns whether a value is a value of this enum: one of its singleton cases, or an instance
	of one of its class cases.

	```lua
	print(Shape.isInstance(Shape.Empty), Shape.isInstance(Shape.Circle.new(2))) --> true true
	print(Shape.isInstance(Color.Red), Shape.isInstance(Shape.Circle)) --> false false
	```

	@function isInstance
	@within ScalaEnumCompanion
	@param value any
	@return boolean
]=]

return ScalaEnum
