--!strict
--[=[
	An immutable record with named fields that is compared by its contents. Defining a case class
	takes one line, and gives every instance equality by value, a readable `tostring`, a way to
	make a changed copy and a way to take the fields out again. Use it for the plain data of a
	game: a message, a setting, a cell of a grid, the key of a [HashMap].

	https://docs.scala-lang.org/tour/case-classes.html

	```lua
	local Point = CaseClass.define("Point", { "x", "y" })

	local point = Point.new(1, 2)
	print(point.x, point) --> 1 Point(1, 2)
	print(point == Point.new(1, 2)) --> true
	print(point:Copy({ y = 5 })) --> Point(1, 5)

	local x, y = Point.unapply(point)
	print(x, y) --> 1 2
	```

	[CaseClass.define] returns the companion of the class, the table that constructs its instances.
	What a companion offers is listed under [CaseClassCompanion]. The methods on this page are the
	ones the instances have.

	An instance is frozen. A field is read by its name, and reading a name that is not a field
	gives `nil`. Two instances are equal when they belong to the same class and all their fields
	are equal, so a case class nested in another one, in an [Option] or in a [Tuple] is compared
	all the way down. Instances that hold instances, as the cells of a linked list or the nodes of
	a tree do, can be nested to any depth: comparing and printing them does not overflow the stack.

	## Methods and types

	A class can be given methods of its own, which receive the instance as their first argument.

	Luau cannot see the fields and methods of a class that is defined while the game runs, so
	`Point.new` returns `any`. To have a class type checked, describe its instances with a type
	built from `CaseClass.Instance` of that very type (`CaseClass.Instance<Vector>` below), so that
	`Copy` and `GetCompanion` return it, and cast the companion to a `CaseClass.Companion` of it.
	The types of the fields may follow the instance type, in order. They are what `new` then
	expects and what `unapply` returns. `CaseClass.Instance` without a type works too, and its
	`Copy` then returns `any`.

	```lua
	type Vector = CaseClass.Instance<Vector> & {
		x: number,
		y: number,
		Length: (self: Vector) -> number,
	}

	local Vector = CaseClass.define("Vector", { "x", "y" }, {
		Length = function(self: Vector): number
			return math.sqrt(self.x ^ 2 + self.y ^ 2)
		end,
	}) :: CaseClass.Companion<Vector, (number, number)>

	local vector = Vector.new(3, 4)
	print(vector:Length()) --> 5
	print(vector:Copy({ x = 0 }):Length()) --> 4

	local vectors: { Vector } = { vector, Vector.new(0, 2) }
	for _, each in vectors do
		print(each:Length())
	end
	--> 5
	--> 2
	```

	## Case objects

	[CaseClass.object] defines a value that needs no fields, such as the one message of a protocol
	that carries no data. It is a single frozen value that prints as its name and is equal only to
	itself. `CaseClass.Product` is the type of what a case object and an instance of a case class
	have in common.

	```lua
	local Connected = CaseClass.define("Connected", { "player" })
	local Disconnected = CaseClass.object("Disconnected")

	print(Disconnected) --> Disconnected
	print(Disconnected:ProductArity()) --> 0
	print(CaseClass.isCaseClass(Disconnected), Connected.isInstance(Disconnected)) --> true false
	```

	:::info
	Positions start at 1: `ProductElement(1)` is the first field.
	:::

	:::info
	In Scala `Point(1, 2)` calls the `apply` of the companion. Here the constructor is
	`Point.new(1, 2)`, and `copy(y = 5)` is `Copy({ y = 5 })`. To take an instance apart inside a
	pattern use [Pattern.caseClass], and for a closed set of case classes use [ScalaEnum].
	:::

	:::info
	A field may hold `nil`, but it has to be given: `Point.new(1)` is an error and
	`Point.new(1, nil)` is not.
	:::

	:::info
	NaN is not equal to itself, so two instances that hold NaN in the same field are not equal. An
	instance is still equal to itself, as it is in Scala.
	:::

	:::warning
	Instances compare by value, so a [HashMap] or a [HashSet] finds one that is a key or an element
	by comparing it with the other such keys one by one. A case object is compared by identity and
	is found directly.
	:::

	:::warning
	Nesting to any depth holds for instances that fields hold directly. When each cell holds the
	next one inside another value, such as an [Option], comparing or printing the chain takes
	nested calls, and Luau stops with a `C stack overflow` error at about 100 cells.
	:::

	@class CaseClass
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local CaseClass = {}
CaseClass.ClassName = "CaseClass"

export type Companion<T, Fields... = ...any> = {
	Name: string,
	FieldNames: { string },
	Arity: number,
	new: (Fields...) -> T,
	fromTable: (fields: { [string]: any }) -> T,
	unapply: (value: any) -> Fields...,
	isInstance: (value: any) -> boolean,
}

export type Product = {
	ProductArity: (self: Product) -> number,
	ProductElement: (self: Product, index: number) -> any,
	ProductElementName: (self: Product, index: number) -> string,
	ProductElementNames: (self: Product) -> { string },
	ProductPrefix: (self: Product) -> string,
	ToTuple: (self: Product) -> Tuple.Tuple<...any>,
	ToTable: (self: Product) -> { [string]: any },
}

export type Instance<T = any> = Product & {
	Copy: (self: T, changes: { [string]: any }?) -> T,
	GetCompanion: (self: T) -> Companion<T>,
}

-- What the metatable of the instances of a class holds besides its metamethods. Instances find
-- their methods in a second table, its __index, so that none of this can collide with a method.
type ClassData = {
	_name: string,
	_fieldNames: { string },
	_fieldIndexes: { [string]: number },
	_arity: number,
	_companion: any, -- Companion<any>?, which a case object does not have
}

-- The methods of every case class instance and every case object, by name. Scala calls such a
-- value a Product. Filled in at the end of the module, once the methods are defined.
local PRODUCT_METHODS: { [string]: any } = {}

-- The methods that only an instance of a case class has. Filled in at the end of the module.
local INSTANCE_METHODS: { [string]: any } = {}

local NO_FIELD_NAMES: { string } = table.freeze({})

local RESERVED_WORDS = table.freeze({
	["and"] = true,
	["break"] = true,
	["do"] = true,
	["else"] = true,
	["elseif"] = true,
	["end"] = true,
	["false"] = true,
	["for"] = true,
	["function"] = true,
	["if"] = true,
	["in"] = true,
	["local"] = true,
	["nil"] = true,
	["not"] = true,
	["or"] = true,
	["repeat"] = true,
	["return"] = true,
	["then"] = true,
	["true"] = true,
	["until"] = true,
	["while"] = true,
})

-- The metamethods a class may be given. The others belong to the case class: __eq is what makes
-- two instances equal, and __index, __newindex, __metatable and __mode would let an instance stop
-- being an immutable record.
local DEFINABLE_METAMETHODS = table.freeze({
	__add = true,
	__sub = true,
	__mul = true,
	__div = true,
	__idiv = true,
	__mod = true,
	__pow = true,
	__unm = true,
	__concat = true,
	__lt = true,
	__le = true,
	__len = true,
	__call = true,
	__iter = true,
	__tostring = true,
})

local COMPANION_METATABLE = table.freeze({
	__tostring = function(self: any): string
		return self.Name
	end,
})

local function classOf(value: any): ClassData
	return getmetatable(value)
end

--[[
	Whether a value is a table without a metatable that has as many keys as its length. Unless it
	has a hole, which whoever reads the elements finds, its keys are then 1 to its length.
]]
local function isPlainArray(value: any): boolean
	if type(value) ~= "table" or getmetatable(value) ~= nil then
		return false
	end

	local count = 0
	for _ in value do
		count += 1
	end

	return count == #value
end

local function fieldValues(class: ClassData, instance: any): { any }
	local values = table.create(class._arity)
	for index, fieldName in class._fieldNames do
		values[index] = rawget(instance, fieldName)
	end

	return values
end

--[[
	Errors when a table that names fields, by its keys, names something else. Tables of fields are
	read without their metatable, so that a collection handed in by mistake is an error instead
	of an instance full of nil.
]]
local function checkFieldNames(class: ClassData, caller: string, fields: { [any]: any })
	local fieldIndexes = class._fieldIndexes
	local unknown: { string }? = nil
	for key in next, fields do
		if fieldIndexes[key] == nil then
			local names = unknown or {}
			table.insert(names, ScalaRunTime.stringOf(key))
			unknown = names
		end
	end

	if unknown then
		-- Sorted, so that the message does not depend on the order Luau iterates in
		table.sort(unknown)
		error(
			string.format(
				"[%s.%s] - not a field of %s: %s",
				class._name,
				caller,
				class._name,
				table.concat(unknown, ", ")
			)
		)
	end
end

-- Whether a value is a table whose metatable holds this very function for a metamethod
local function hasMetamethod(value: any, event: string, metamethod: any): boolean
	if type(value) ~= "table" then
		return false
	end

	local metatable = getmetatable(value)

	return type(metatable) == "table" and rawget(metatable, event) == metamethod
end

--[[
	The __eq of every instance: the same class and every field ==.

	Luau calls __eq for a value and itself too. An instance is equal to itself whatever its fields
	hold, NaN included, as it is in Scala.

	Two fields that hold instances are not compared with ==, which would call this function again
	from inside Luau, where the nesting of such calls ends some 200 levels down. The two instances
	join a list of pairs that are still to be compared instead, so that a structure made of
	instances, such as a linked list, can be compared however deep it is.
]]
local function instanceEquals(self: any, other: any): boolean
	if rawequal(self, other) then
		return true
	end

	local left, right = self, other
	local pending: { any }? = nil

	while true do
		local class = classOf(left)
		if classOf(right) ~= class then
			return false
		end

		for _, fieldName in class._fieldNames do
			local leftValue = rawget(left, fieldName)
			local rightValue = rawget(right, fieldName)

			if
				hasMetamethod(leftValue, "__eq", instanceEquals) and hasMetamethod(rightValue, "__eq", instanceEquals)
			then
				if not rawequal(leftValue, rightValue) then
					local pairsToCompare = pending or {}
					table.insert(pairsToCompare, leftValue)
					table.insert(pairsToCompare, rightValue)
					pending = pairsToCompare
				end
			elseif leftValue ~= rightValue then
				return false
			end
		end

		if pending == nil or #pending == 0 then
			return true
		end

		right = table.remove(pending)
		left = table.remove(pending)
	end
end

--[[
	The __tostring of the instances of a class that does not define its own: Name(a, b). An
	instance that a field holds is rendered by this loop instead of with tostring, for the reason
	instanceEquals has: a structure made of instances can be printed however deep it is.
]]
local function instanceToString(self: any): string
	local parts: { string } = { classOf(self)._name, "(" }

	-- The instances that are being rendered, the outermost one first, and the field each has reached
	local instances: { any } = { self }
	local positions: { number } = { 0 }
	local depth = 1

	while depth > 0 do
		local instance = instances[depth]
		local class = classOf(instance)
		local index = positions[depth] + 1

		if index > class._arity then
			table.insert(parts, ")")
			instances[depth] = nil
			positions[depth] = nil
			depth -= 1
			continue
		end

		positions[depth] = index
		if index > 1 then
			table.insert(parts, ", ")
		end

		local value = rawget(instance, class._fieldNames[index])
		if hasMetamethod(value, "__tostring", instanceToString) then
			table.insert(parts, classOf(value)._name)
			table.insert(parts, "(")
			depth += 1
			instances[depth] = value
			positions[depth] = 0
		else
			table.insert(parts, ScalaRunTime.stringOf(value))
		end
	end

	return table.concat(parts)
end

local function objectToString(self: any): string
	return classOf(self)._name
end

local function construct(class: ClassData, ...: any): any
	local arity = class._arity
	local count = select("#", ...)
	if count ~= arity then
		error(
			string.format(
				"[%s.new] - expected %d %s, got %d",
				class._name,
				arity,
				if arity == 1 then "argument" else "arguments",
				count
			)
		)
	end

	local fieldNames = class._fieldNames
	local instance = {}
	for index = 1, arity do
		instance[fieldNames[index]] = (select(index, ...))
	end

	return table.freeze(setmetatable(instance, class :: any))
end

local function constructFromTable(class: ClassData, fields: { [string]: any }): any
	assert(type(fields) == "table", "Bad fields")
	checkFieldNames(class, "fromTable", fields)

	local instance = {}
	for _, fieldName in class._fieldNames do
		instance[fieldName] = rawget(fields, fieldName)
	end

	return table.freeze(setmetatable(instance, class :: any))
end

local function isInstanceOf(class: ClassData, value: any): boolean
	return getmetatable(value) == class
end

local function unapply(class: ClassData, value: any): ...any
	if not isInstanceOf(class, value) then
		error(
			string.format(
				"[%s.unapply] - not an instance of %s: %s",
				class._name,
				class._name,
				ScalaRunTime.stringOf(value)
			)
		)
	end

	return table.unpack(fieldValues(class, value), 1, class._arity)
end

-- What makes a table a companion: it has these four functions
local COMPANION_INTERFACE = table.freeze({
	new = construct,
	fromTable = constructFromTable,
	unapply = unapply,
	isInstance = isInstanceOf,
})

--[[
	Splits the methods a class is defined with into the ones its instances find by name and the
	metamethods. Names are checked in alphabetical order, so that the error raised for a table
	with several mistakes does not depend on the order Luau iterates in.
]]
local function readMethods(
	caller: string,
	className: string,
	methods: { [any]: any }?
): ({ [string]: any }, { [string]: any })
	local named: { [string]: any } = {}
	local metamethods: { [string]: any } = {}
	if methods == nil then
		return named, metamethods
	end

	local methodNames: { string } = {}
	local notStrings: { string }? = nil
	for methodName in next, methods do
		if type(methodName) == "string" then
			table.insert(methodNames, methodName)
		else
			local shown = notStrings or {}
			table.insert(shown, ScalaRunTime.stringOf(methodName))
			notStrings = shown
		end
	end

	if notStrings then
		table.sort(notStrings)
		error(string.format("[CaseClass.%s] - method name of %s is not a string: %s", caller, className, notStrings[1]))
	end
	table.sort(methodNames)

	for _, methodName in methodNames do
		local method = rawget(methods, methodName)
		local isMetamethod = string.sub(methodName, 1, 2) == "__"

		if isMetamethod and not DEFINABLE_METAMETHODS[methodName] then
			error(
				string.format("[CaseClass.%s] - metamethod of %s cannot be defined: %s", caller, className, methodName)
			)
		elseif PRODUCT_METHODS[methodName] ~= nil or INSTANCE_METHODS[methodName] ~= nil then
			error(string.format("[CaseClass.%s] - method name of %s is reserved: %s", caller, className, methodName))
		elseif type(method) ~= "function" then
			error(string.format("[CaseClass.%s] - method of %s is not a function: %s", caller, className, methodName))
		end

		if isMetamethod then
			metamethods[methodName] = method
		else
			named[methodName] = method
		end
	end

	return named, metamethods
end

--[[
	Checks the field names of a class and returns the position of each one. The letters of an
	identifier are spelled out, as what %a and %w match depends on the locale of the machine.
]]
local function indexFieldNames(className: string, fieldNames: { any }, methods: { [string]: any }): { [string]: number }
	local fieldIndexes: { [string]: number } = {}
	for index = 1, #fieldNames do
		local fieldName = fieldNames[index]
		local problem: string? = nil

		if type(fieldName) ~= "string" then
			problem = "is not a string"
		elseif string.match(fieldName, "^[A-Za-z_][A-Za-z0-9_]*$") == nil then
			problem = "is not an identifier"
		elseif string.sub(fieldName, 1, 1) == "_" then
			problem = "starts with an underscore"
		elseif RESERVED_WORDS[fieldName] then
			problem = "is a reserved word"
		elseif fieldIndexes[fieldName] ~= nil then
			problem = "is not unique"
		elseif PRODUCT_METHODS[fieldName] ~= nil or INSTANCE_METHODS[fieldName] ~= nil or methods[fieldName] ~= nil then
			problem = "is also a method name"
		end

		if problem then
			error(
				string.format(
					"[CaseClass.define] - field name of %s %s: %s",
					className,
					problem,
					ScalaRunTime.stringOf(fieldName)
				)
			)
		end

		fieldIndexes[fieldName] = index
	end

	return fieldIndexes
end

--[[
	Builds the metatable that the instances of a class share, or that a case object has. It is
	returned unfrozen so that the caller can add the companion.
]]
local function newClass(
	caller: string,
	className: string,
	fieldNames: { string },
	methods: { [string]: any }?,
	isObject: boolean
): any
	local named, metamethods = readMethods(caller, className, methods)
	local fieldIndexes = indexFieldNames(className, fieldNames, named)

	for methodName, method in PRODUCT_METHODS do
		named[methodName] = method
	end

	if not isObject then
		for methodName, method in INSTANCE_METHODS do
			named[methodName] = method
		end
	end

	local class = metamethods
	class.__index = table.freeze(named)

	-- A case object is equal only to itself, which is what a table without __eq is
	if not isObject then
		class.__eq = instanceEquals
	end

	if class.__tostring == nil then
		class.__tostring = if isObject then objectToString else instanceToString
	end

	class._name = className
	class._fieldNames = fieldNames
	class._fieldIndexes = table.freeze(fieldIndexes)
	class._arity = #fieldNames

	return class
end

--[=[
	Defines a case class and returns its companion, which constructs the instances.

	```lua
	local Item = CaseClass.define("Item", { "name", "count" }, {
		Describe = function(self): string
			return string.format("%d x %s", self.count, self.name)
		end,
	})

	local swords = Item.new("Sword", 2)
	print(swords) --> Item(Sword, 2)
	print(swords:Describe()) --> 2 x Sword
	```

	A field name is an identifier that does not start with an underscore, such as `count` or
	`maxHealth`. It cannot be a word that Luau reserves, be used twice, or be the name of a method.

	Every function in `methods` becomes a method of the instances and receives the instance as its
	first argument. The methods listed on this page cannot be replaced. A method whose name is that
	of a metamethod is installed as one, which is how a class gets operators, an order, or its own
	text: `__add`, `__sub`, `__mul`, `__div`, `__idiv`, `__mod`, `__pow`, `__unm`, `__concat`,
	`__lt`, `__le`, `__len`, `__call`, `__iter` and `__tostring` can be defined. The other
	metamethods, `__eq` among them, belong to the case class, and no other name that starts with
	two underscores can be used.

	Two classes are different classes even when they are defined with the same name and fields.

	@param name string -- What instances print as, and what errors name
	@param fieldNames { string } -- The names of the fields, in the order `new` takes them
	@param methods { [string]: (self: T, ...any) -> ...any }? -- Extra methods for the instances
	@return CaseClassCompanion<T>
]=]
function CaseClass.define(name: string, fieldNames: { string }, methods: { [string]: any }?): Companion<any>
	assert(type(name) == "string", "Bad name")
	assert(isPlainArray(fieldNames), "Bad fieldNames")
	assert(methods == nil or type(methods) == "table", "Bad methods")

	local ownFieldNames = table.freeze(table.clone(fieldNames))
	local class = newClass("define", name, ownFieldNames, methods, false)

	local companion = table.freeze(setmetatable({
		Name = name,
		FieldNames = ownFieldNames,
		Arity = #ownFieldNames,
		new = function(...: any): any
			return construct(class, ...)
		end,
		fromTable = function(fields: { [string]: any }): any
			return constructFromTable(class, fields)
		end,
		unapply = function(value: any): ...any
			return unapply(class, value)
		end,
		isInstance = function(value: any): boolean
			return isInstanceOf(class, value)
		end,
	}, COMPANION_METATABLE))

	class._companion = companion
	table.freeze(class)

	return companion :: any
end

--[=[
	Defines a case object: a single frozen value that has a name and no fields. It prints as its
	name and is equal only to itself, so it is found by identity as the key of a table or of a
	[HashMap].

	```lua
	local Idle = CaseClass.object("Idle", {
		IsBusy = function(_self): boolean
			return false
		end,
	})

	print(Idle, Idle:IsBusy()) --> Idle false
	print(Idle == CaseClass.object("Idle")) --> false
	```

	A case object has the methods of this page that start with `Product`, [CaseClass.ToTuple] and
	[CaseClass.ToTable], which all report that it has no fields. It has no companion and no `Copy`,
	as there is nothing to construct or to change. `methods` follows the rules of
	[CaseClass.define].

	The result is typed `any`, because Luau cannot see its methods. Cast it to
	`CaseClass.Product`, or to a type built from it that lists the methods, to have it type
	checked.

	@param name string -- What the object prints as
	@param methods { [string]: (self: T, ...any) -> ...any }? -- Extra methods for the object
	@return Product
]=]
function CaseClass.object(name: string, methods: { [string]: any }?): any
	assert(type(name) == "string", "Bad name")
	assert(methods == nil or type(methods) == "table", "Bad methods")

	local class = newClass("object", name, NO_FIELD_NAMES, methods, true)

	return table.freeze(setmetatable({}, table.freeze(class)))
end

--[=[
	Returns whether a value is an instance of any case class, or a case object. To ask whether it
	is an instance of one class, use the `isInstance` of that class's companion.

	```lua
	print(CaseClass.isCaseClass(Point.new(1, 2))) --> true
	print(CaseClass.isCaseClass(Point)) --> false
	print(CaseClass.isCaseClass({ x = 1, y = 2 })) --> false
	```

	@param value any
	@return boolean
]=]
function CaseClass.isCaseClass(value: any): boolean
	return DuckTypeUtils.isImplementation(PRODUCT_METHODS, value)
end

--[=[
	Returns whether a value is the companion of a case class, which is what [CaseClass.define]
	returns.

	```lua
	print(CaseClass.isCompanion(Point)) --> true
	print(CaseClass.isCompanion(Point.new(1, 2))) --> false
	```

	@param value any
	@return boolean
]=]
function CaseClass.isCompanion(value: any): boolean
	return DuckTypeUtils.isImplementation(COMPANION_INTERFACE, value)
end

--[=[
	Returns a copy of the instance in which the fields named in `changes` hold the values given.
	The instance itself is not changed. Naming something that is not a field is an error.

	```lua
	local original = Point.new(1, 2)

	print(original:Copy({ y = 5 })) --> Point(1, 5)
	print(original) --> Point(1, 2)
	```

	Without changes the instance itself is returned, as it can never change.

	:::warning
	A field cannot be set to `nil` this way, because a table does not hold a key whose value is
	`nil`: `point:Copy({ y = nil })` changes nothing. Construct the instance again with
	[CaseClassCompanion.new] or [CaseClassCompanion.fromTable] instead.
	:::

	@param changes { [string]: any }? -- The new values, by field name
	@return T
]=]
function CaseClass.Copy<T>(self: T, changes: { [string]: any }?): T
	assert(changes == nil or type(changes) == "table", "Bad changes")

	if changes == nil or next(changes) == nil then
		return self
	end

	local class = classOf(self)
	checkFieldNames(class, "Copy", changes)

	local copy = {}
	for _, fieldName in class._fieldNames do
		local value = rawget(changes, fieldName)
		if value == nil then
			value = rawget(self :: any, fieldName)
		end

		copy[fieldName] = value
	end

	return table.freeze(setmetatable(copy, class :: any)) :: any
end

--[=[
	Returns the number of fields, which is 0 for a case object.

	```lua
	print(Point.new(1, 2):ProductArity()) --> 2
	```

	@return number
]=]
function CaseClass.ProductArity(self: Product): number
	return classOf(self)._arity
end

--[=[
	Returns the value of the field at a position, where 1 is the first field. Errors when there is
	no field at that position.

	```lua
	print(Point.new(1, 2):ProductElement(2)) --> 2
	Point.new(1, 2):ProductElement(3) --> error
	```

	@param index number
	@return any
]=]
function CaseClass.ProductElement(self: Product, index: number): any
	assert(type(index) == "number", "Bad index")

	local class = classOf(self)
	local fieldName = class._fieldNames[index]
	if fieldName == nil then
		error(string.format("[%s.ProductElement] - index out of bounds: %s", class._name, tostring(index)))
	end

	return rawget(self :: any, fieldName)
end

--[=[
	Returns the name of the field at a position, where 1 is the first field. Errors when there is
	no field at that position.

	```lua
	print(Point.new(1, 2):ProductElementName(2)) --> y
	```

	@param index number
	@return string
]=]
function CaseClass.ProductElementName(self: Product, index: number): string
	assert(type(index) == "number", "Bad index")

	local class = classOf(self)
	local fieldName = class._fieldNames[index]
	if fieldName == nil then
		error(string.format("[%s.ProductElementName] - index out of bounds: %s", class._name, tostring(index)))
	end

	return fieldName
end

--[=[
	Returns the names of the fields in order, as a new array.

	```lua
	print(table.concat(Point.new(1, 2):ProductElementNames(), ", ")) --> x, y
	```

	@return { string }
]=]
function CaseClass.ProductElementNames(self: Product): { string }
	return table.clone(classOf(self)._fieldNames)
end

--[=[
	Returns the name the class or the case object was defined with.

	```lua
	print(Point.new(1, 2):ProductPrefix()) --> Point
	```

	@return string
]=]
function CaseClass.ProductPrefix(self: Product): string
	return classOf(self)._name
end

--[=[
	Returns the values of the fields in order, as a new [Tuple]. A field that holds `nil` keeps
	its place.

	```lua
	local tuple = Point.new(1, 2):ToTuple()

	print(tuple, tuple.n) --> 1, 2 2
	```

	@return Tuple
]=]
function CaseClass.ToTuple(self: Product): Tuple.Tuple<...any>
	local class = classOf(self)

	return Tuple.new(table.unpack(fieldValues(class, self), 1, class._arity))
end

--[=[
	Returns the fields as a new table from field name to value, which is not frozen and has no
	methods. A field that holds `nil` is absent from it. [CaseClassCompanion.fromTable] turns
	such a table back into an instance.

	```lua
	local fields = Point.new(1, 2):ToTable()

	print(fields.x, fields.y) --> 1 2
	```

	@return { [string]: any }
]=]
function CaseClass.ToTable(self: Product): { [string]: any }
	local fields = {}
	for _, fieldName in classOf(self)._fieldNames do
		fields[fieldName] = rawget(self :: any, fieldName)
	end

	return fields
end

--[=[
	Returns the companion of the class the instance belongs to. A case object does not have this
	method.

	```lua
	local companion = Point.new(1, 2):GetCompanion()

	print(companion == Point) --> true
	print(companion.new(3, 4)) --> Point(3, 4)
	```

	@return CaseClassCompanion<T>
]=]
function CaseClass.GetCompanion<T>(self: T): Companion<T>
	return classOf(self)._companion
end

--[=[
	The companion of a case class: the table that [CaseClass.define] returns, such as the `Point`
	of the [CaseClass] examples. It constructs the instances of the class, recognises them and
	takes them apart. Its functions are called with a dot.

	```lua
	print(Point.isInstance(Point.new(1, 2))) --> true
	print(Point.unapply(Point.new(1, 2))) --> 1 2
	print(Point.Name, Point.Arity) --> Point 2
	```

	A companion is frozen, and prints as the name of its class.

	:::info
	In Scala `Point(1, 2)` calls `Point.apply`, which is `Point.new` here. Scala's `unapply` is
	what a pattern calls to take an instance apart. Here it returns the field values themselves
	and errors for a value of another class, and [Pattern.caseClass] is what a pattern uses.
	:::

	@class CaseClassCompanion
]=]

--[=[
	The name the class was defined with.

	@prop Name string
	@readonly
	@within CaseClassCompanion
]=]

--[=[
	The names of the fields, in order. The array is frozen.

	@prop FieldNames { string }
	@readonly
	@within CaseClassCompanion
]=]

--[=[
	The number of fields.

	@prop Arity number
	@readonly
	@within CaseClassCompanion
]=]

--[=[
	Constructs an instance from one value for each field, in the order the fields were defined.
	The instance is frozen.

	Exactly as many values as there are fields have to be given. A field may hold `nil`, but the
	`nil` has to be passed.

	```lua
	print(Point.new(1, 2)) --> Point(1, 2)
	print(Point.new(1, nil)) --> Point(1, nil)
	Point.new(1) --> error: [Point.new] - expected 2 arguments, got 1
	```

	@function new
	@within CaseClassCompanion
	@param ... any -- One value for each field
	@return T
]=]

--[=[
	Constructs an instance from a table of field name to value. A field that the table does not
	name holds `nil`. Naming something that is not a field is an error.

	```lua
	print(Point.fromTable({ x = 1, y = 2 })) --> Point(1, 2)
	print(Point.fromTable({ y = 2 })) --> Point(nil, 2)
	Point.fromTable({ z = 3 }) --> error: [Point.fromTable] - not a field of Point: z
	```

	@function fromTable
	@within CaseClassCompanion
	@param fields { [string]: any }
	@return T
]=]

--[=[
	Returns the values of the fields of an instance, in order. Errors when the value is not an
	instance of this class.

	```lua
	local column, row = Point.unapply(Point.new(1, 2))

	print(column, row) --> 1 2
	```

	@function unapply
	@within CaseClassCompanion
	@param value T
	@return ...any -- One value for each field
]=]

--[=[
	Returns whether a value is an instance of this class.

	```lua
	print(Point.isInstance(Point.new(1, 2))) --> true
	print(Point.isInstance({ x = 1, y = 2 })) --> false
	```

	@function isInstance
	@within CaseClassCompanion
	@param value any
	@return boolean
]=]

PRODUCT_METHODS.ProductArity = CaseClass.ProductArity
PRODUCT_METHODS.ProductElement = CaseClass.ProductElement
PRODUCT_METHODS.ProductElementName = CaseClass.ProductElementName
PRODUCT_METHODS.ProductElementNames = CaseClass.ProductElementNames
PRODUCT_METHODS.ProductPrefix = CaseClass.ProductPrefix
PRODUCT_METHODS.ToTuple = CaseClass.ToTuple
PRODUCT_METHODS.ToTable = CaseClass.ToTable
table.freeze(PRODUCT_METHODS)

INSTANCE_METHODS.Copy = CaseClass.Copy
INSTANCE_METHODS.GetCompanion = CaseClass.GetCompanion
table.freeze(INSTANCE_METHODS)

return CaseClass
