--!strict
--[[
	@class ScalaEnum.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local Jest = require("Jest")
local ScalaEnum = require("ScalaEnum")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local STATIC_FUNCTION_NAMES = { "values", "valueOf", "fromOrdinal", "cases", "isInstance" }

local CASE_METHOD_NAMES = { "Ordinal", "CaseName", "GetEnum", "Match" }

local function noop() end

local function countKeys(value: any): number
	local count = 0
	for _ in next, value do
		count += 1
	end

	return count
end

local function errorEnd(expected: string, callback: () -> ...any): string
	local ok, message = pcall(callback)
	if ok then
		return "no error"
	end

	return string.sub(tostring(message), -#expected)
end

local Color = ScalaEnum.define("Color", { "Red", "Green", "Blue" })

local Shape = ScalaEnum.define("Shape", {
	{ "Circle", "radius" },
	{ "Rectangle", "width", "height" },
	"Empty",
})

local Event = ScalaEnum.define("Event", {
	{ "Tick" },
	{ "Message", "sender", "text" },
})

local Wide = ScalaEnum.define("Wide", { "Hotel", "Alpha", "Golf", "Bravo", "Foxtrot", "Charlie", "Echo", "Delta" })

type Planet = ScalaEnum.Case & {
	Describe: (self: Planet) -> string,
}

type PlanetEnum = ScalaEnum.Enum<Planet> & {
	Mercury: Planet,
	Venus: Planet,
	Earth: Planet,
}

local Planet = ScalaEnum.define("Planet", { "Mercury", "Venus", "Earth" }, {
	Describe = function(self: Planet): string
		return string.format("%s is planet %d", self:CaseName(), self:Ordinal())
	end,
}) :: PlanetEnum

type Token = ScalaEnum.Case & {
	Width: (self: Token) -> number,
}

type Word = Token & CaseClass.Instance & { text: string }

type Space = Token & CaseClass.Instance & { count: number }

type Indent = Token & CaseClass.Instance & { depth: number, size: number }

type TokenEnum = ScalaEnum.Enum<Token> & {
	Word: CaseClass.Companion<Word, (string)>,
	Space: CaseClass.Companion<Space, (number)>,
	Indent: CaseClass.Companion<Indent, (number, number)>,
	End: Token,
}

local Token = ScalaEnum.define("Token", {
	{ "Word", "text" },
	{ "Space", "count" },
	{ "Indent", "depth", "size" },
	"End",
}, {
	Width = function(self: Token): number
		return self:Match({
			Word = function(text: string)
				return #text
			end,
			Space = function(count: number)
				return count
			end,
			Indent = function(depth: number, size: number)
				return depth * size
			end,
			End = function()
				return 0
			end,
		})
	end,
}) :: TokenEnum

describe("ScalaEnum.define(name, cases, methods)", function()
	it("should return an enum that holds every singleton case under its name", function()
		local Direction = ScalaEnum.define("Direction", { "North", "East", "South", "West" })

		expect(ScalaEnum.isEnum(Direction)).toBe(true)
		expect(Direction.Name).toBe("Direction")
		expect(tostring(Direction.North)).toBe("North")
		expect(tostring(Direction.West)).toBe("West")
		expect(Direction.North == Direction.East).toBe(false)
		expect(Direction.isInstance(Direction.South)).toBe(true)
	end)

	it("should hold the companion of a case class under the name of a class case", function()
		expect(CaseClass.isCompanion(Shape.Circle)).toBe(true)
		expect(Shape.Circle.Name).toBe("Circle")
		expect(Shape.Circle.Arity).toBe(1)
		expect(Shape.Circle.FieldNames).toEqual({ "radius" })
		expect(Shape.Rectangle.Arity).toBe(2)
		expect(Shape.Rectangle.FieldNames).toEqual({ "width", "height" })
		expect(CaseClass.isCompanion(Shape.Empty)).toBe(false)
		expect(tostring(Shape.Circle.new(2))).toBe("Circle(2)")
	end)

	it("should define a class case with no fields", function()
		expect(CaseClass.isCompanion(Event.Tick)).toBe(true)
		expect(Event.Tick.Arity).toBe(0)
		expect(tostring(Event.Tick.new())).toBe("Tick()")
		expect(Event.Tick.new() == Event.Tick.new()).toBe(true)
		expect(Event.isInstance(Event.Tick.new())).toBe(true)
		expect(Event.Tick.new():Ordinal()).toBe(1)
	end)

	it("should define an enum with one case", function()
		local Only = ScalaEnum.define("Only", { "One" })

		expect(Only.values()).toHaveLength(1)
		expect(Only.cases()).toEqual({ "One" })
		expect(Only.One:Ordinal()).toBe(1)
	end)

	it("should accept an empty table of methods", function()
		local Pair = ScalaEnum.define("Pair", { "One", { "Two", "value" } }, {})

		expect(Pair.One:Ordinal()).toBe(1)
		expect(Pair.Two.new(5):CaseName()).toBe("Two")
		expect(Pair.Two.new(5).value).toBe(5)
	end)

	it("should accept any identifier that starts with an upper case letter as a case name", function()
		local caseNames = { "A", "Red2", "Dark_Red", "ALL_CAPS", "Z_", "CamelCase" }
		local Names = ScalaEnum.define("Names", caseNames)

		expect(Names.cases()).toEqual(caseNames)
		for index, caseName in caseNames do
			expect(Names[caseName]:Ordinal()).toBe(index)
			expect(Names[caseName]:CaseName()).toBe(caseName)
		end
	end)

	it("should accept the names of the methods of a case as case names", function()
		local caseNames = { "Ordinal", "CaseName", "GetEnum", "Match", "Copy", "ProductArity", "ClassName", "Values" }
		local Odd = ScalaEnum.define("Odd", caseNames)

		for index, caseName in caseNames do
			expect(Odd[caseName]:Ordinal()).toBe(index)
			expect(Odd[caseName]:CaseName()).toBe(caseName)
			expect(rawequal(Odd.valueOf(caseName), Odd[caseName])).toBe(true)
		end
	end)

	it("should accept the names of the members of a companion as the fields of a class case", function()
		local Odd = ScalaEnum.define("Odd", { { "Pair", "new", "Name" }, { "Other", "values", "isInstance" } })
		local pair = Odd.Pair.new(1, 2)
		local other = Odd.Other.new(3, 4)

		expect(pair.new).toBe(1)
		expect(pair.Name).toBe(2)
		expect(other.values).toBe(3)
		expect(other.isInstance).toBe(4)
		expect(Odd.Pair.Name).toBe("Pair")
	end)

	it("should give the values of every case the methods", function()
		local received: { any } = {}
		local Level = ScalaEnum.define("Level", { "Low", { "Custom", "amount" } }, {
			Scale = function(self: any, factor: number, label: string)
				table.insert(received, self)

				return self:Ordinal() * factor, label
			end,
		})
		local custom = Level.Custom.new(7)
		local lowScaled, lowLabel = Level.Low:Scale(10, "low")
		local customScaled, customLabel = custom:Scale(10, "custom")

		expect(lowScaled).toBe(10)
		expect(lowLabel).toBe("low")
		expect(customScaled).toBe(20)
		expect(customLabel).toBe("custom")
		expect(rawequal(received[1], Level.Low)).toBe(true)
		expect(rawequal(received[2], custom)).toBe(true)
	end)

	it("should let a method use the methods that every case has", function()
		local Message = ScalaEnum.define("Message", {
			{ "Chat", "sender", "text" },
			{ "Kick", "reason" },
			"Ping",
		}, {
			IsUrgent = function(self): boolean
				return self:CaseName() == "Kick"
			end,
			Describe = function(self: any): string
				return string.format("%d of %s: %s", self:Ordinal(), tostring(self:GetEnum()), self:ProductPrefix())
			end,
		})

		expect(Message.Kick.new("spam"):IsUrgent()).toBe(true)
		expect(Message.Chat.new("Ada", "hi"):IsUrgent()).toBe(false)
		expect(Message.Ping:IsUrgent()).toBe(false)
		expect(Message.Chat.new("Ada", "hi"):Describe()).toBe("1 of Message: Chat")
		expect(Message.Ping:Describe()).toBe("3 of Message: Ping")
	end)

	it("should let a method read the fields and match on the case", function()
		local Area = ScalaEnum.define("Area", { { "Disc", "radius" }, { "Square", "side" }, "Nothing" }, {
			Size = function(self: any): number
				return self:Match({
					Disc = function(radius: number)
						return 3 * radius ^ 2
					end,
					Square = function(side: number)
						return side ^ 2
					end,
					Nothing = function()
						return 0
					end,
				})
			end,
			Double = function(self: any): number
				return 2 * self:Size()
			end,
		})

		expect(Area.Disc.new(2):Size()).toBe(12)
		expect(Area.Square.new(3):Double()).toBe(18)
		expect(Area.Nothing:Double()).toBe(0)
	end)

	it("should install a method that is named as a metamethod as one", function()
		local Level = ScalaEnum.define("Level", { "Low", { "Custom", "amount" }, "High" }, {
			__lt = function(a: ScalaEnum.Case, b: ScalaEnum.Case): boolean
				return a:Ordinal() < b:Ordinal()
			end,
			__tostring = function(self: ScalaEnum.Case): string
				return "Level." .. self:CaseName()
			end,
		})

		expect(Level.Low < Level.High).toBe(true)
		expect(Level.High < Level.Low).toBe(false)
		expect(Level.Low < Level.Custom.new(5)).toBe(true)
		expect(Level.Custom.new(5) < Level.High).toBe(true)
		expect(Level.High > Level.Custom.new(5)).toBe(true)
		expect(tostring(Level.High)).toBe("Level.High")
		expect(tostring(Level.Custom.new(5))).toBe("Level.Custom")
		expect(Level.High:CaseName()).toBe("High")
	end)

	it("should not be affected by later changes to its arguments", function()
		local disc = { "Disc", "radius" }
		local cases: { any } = { disc, "Nothing" }
		local methods: { [string]: any } = {
			Describe = function(self: any): string
				return "a " .. self:CaseName()
			end,
		}
		local Figure = ScalaEnum.define("Figure", cases, methods)

		disc[1] = "Changed"
		table.insert(disc, "extra")
		cases[2] = "Other"
		table.insert(cases, "More")
		methods.Describe = function(_self: any): string
			return "changed"
		end
		methods.Extra = noop

		expect(Figure.cases()).toEqual({ "Disc", "Nothing" })
		expect(Figure.Disc.FieldNames).toEqual({ "radius" })
		expect(Figure.Disc.new(1):Describe()).toBe("a Disc")
		expect(Figure.Nothing:Describe()).toBe("a Nothing")
		expect(Figure.Nothing.Extra).toBeNil()
		expect(Figure.Disc.new(1).Extra).toBeNil()
		expect(Figure.Other).toBeNil()
		expect(Figure.More).toBeNil()
	end)

	it("should not change its arguments", function()
		local disc = { "Disc", "radius" }
		local cases: { any } = { disc, "Nothing" }
		local methods: { [string]: any } = { Describe = noop }

		ScalaEnum.define("Figure", cases, methods)

		expect(disc).toEqual({ "Disc", "radius" })
		expect(cases).toHaveLength(2)
		expect(rawequal(cases[1], disc)).toBe(true)
		expect(cases[2]).toBe("Nothing")
		expect(countKeys(methods)).toBe(1)
		expect(methods.Describe).toBe(noop)
		expect(table.isfrozen(disc)).toBe(false)
		expect(table.isfrozen(cases)).toBe(false)
		expect(table.isfrozen(methods)).toBe(false)
	end)

	it("should accept frozen arguments", function()
		local cases: { any } = { table.freeze({ "Disc", "radius" }), "Nothing" }
		local methods: { [string]: any } = {
			Describe = function(self: any): string
				return "a " .. self:CaseName()
			end,
		}
		local Figure = ScalaEnum.define("Figure", table.freeze(cases), table.freeze(methods))

		expect(Figure.Disc.new(1):Describe()).toBe("a Disc")
		expect(Figure.Nothing:Describe()).toBe("a Nothing")
	end)

	it("should read the methods without their metatable", function()
		local inherited = {
			Match = noop,
			Describe = function(): string
				return "inherited"
			end,
		}
		local methods = setmetatable({
			Describe = function(self: any): string
				return "a " .. self:CaseName()
			end,
		}, {
			__index = inherited,
			__iter = function()
				return next, inherited
			end,
		})
		local Figure = ScalaEnum.define("Figure", { "Nothing", { "Disc", "radius" } }, methods :: any)
		local matched = Figure.Nothing:Match({
			_ = function()
				return "matched"
			end,
		})

		expect(Figure.Nothing:Describe()).toBe("a Nothing")
		expect(Figure.Disc.new(1):Describe()).toBe("a Disc")
		expect(matched).toBe("matched")
	end)

	it("should define a different enum each time", function()
		local First = ScalaEnum.define("Same", { "One", { "Two", "value" } })
		local Second = ScalaEnum.define("Same", { "One", { "Two", "value" } })

		expect(rawequal(First, Second)).toBe(false)
		expect(First.One == Second.One).toBe(false)
		expect(First.Two.new(1) == Second.Two.new(1)).toBe(false)
		expect(First.isInstance(Second.One)).toBe(false)
		expect(First.isInstance(Second.Two.new(1))).toBe(false)
		expect(First.Two.new(1) == First.Two.new(1)).toBe(true)
	end)

	it("should freeze the enum", function()
		expect(table.isfrozen(Color)).toBe(true)
		expect(table.isfrozen(Shape)).toBe(true)
		expect(function()
			Color.Purple = Color.Red
		end).toThrow()
		expect(function()
			Shape.Circle = nil
		end).toThrow()
		expect(function()
			Color.Name = "Colour"
		end).toThrow()
		expect(Color.Purple).toBeNil()
		expect(Color.Name).toBe("Color")
		expect(CaseClass.isCompanion(Shape.Circle)).toBe(true)
	end)

	it("should error when the name is not a string", function()
		expect(function()
			ScalaEnum.define(5 :: any, { "Red" })
		end).toThrow("Bad name")
		expect(function()
			ScalaEnum.define(nil :: any, { "Red" })
		end).toThrow("Bad name")
	end)

	it("should error when the cases are not an array", function()
		expect(function()
			ScalaEnum.define("Color", nil :: any)
		end).toThrow("Bad cases")
		expect(function()
			ScalaEnum.define("Color", "Red" :: any)
		end).toThrow("Bad cases")
		expect(function()
			ScalaEnum.define("Color", { Red = true } :: any)
		end).toThrow("Bad cases")
		expect(function()
			ScalaEnum.define("Color", { "Red", extra = "Green" } :: any)
		end).toThrow("Bad cases")
		expect(function()
			ScalaEnum.define("Color", setmetatable({ "Red" }, {}) :: any)
		end).toThrow("Bad cases")
	end)

	it("should error when the cases have a hole", function()
		local withHole: { any } = { "Red", nil, "Blue" }
		local withHoleAndKey: { [any]: any } = { nil, "Green", "Blue", extra = true }

		expect(function()
			ScalaEnum.define("Color", withHole)
		end).toThrow("Bad cases")
		expect(function()
			ScalaEnum.define("Color", withHoleAndKey :: any)
		end).toThrow("Bad cases")
	end)

	it("should error when the methods are not a table", function()
		expect(function()
			ScalaEnum.define("Color", { "Red" }, 5 :: any)
		end).toThrow("Bad methods")
		expect(function()
			ScalaEnum.define("Color", { "Red" }, noop :: any)
		end).toThrow("Bad methods")
	end)

	it("should error when there are no cases", function()
		expect(function()
			ScalaEnum.define("Color", {})
		end).toThrow("[ScalaEnum.define] - enum Color has no cases")
		expect(function()
			ScalaEnum.define("Color", {}, { Describe = noop })
		end).toThrow("[ScalaEnum.define] - enum Color has no cases")
	end)

	it("should error when a case is not a name or an array that starts with a name", function()
		local numbered: { any } = { 5, "x" }
		local invalid: { any } = {
			5,
			true,
			noop,
			{},
			numbered,
			{ name = "Circle" },
			{ "Circle", fields = "radius" },
			setmetatable({ "Circle" }, {}),
			Color.Red,
		}

		for _, case in invalid do
			local cases: { any } = { "Red", case }

			expect(function()
				ScalaEnum.define("Shape", cases)
			end).toThrow("[ScalaEnum.define] - case 2 of Shape is not a name or an array that starts with a name")
		end
	end)

	it("should error when the fields of a class case have a hole", function()
		local withHole: { any } = { "Circle", nil, "radius" }
		local withHoleAndKey: { [any]: any } = { "Circle", nil, "radius", extra = true }
		local cases: { any } = { withHole }
		local casesWithKey: { any } = { "Empty", withHoleAndKey }

		expect(function()
			ScalaEnum.define("Shape", cases)
		end).toThrow("[ScalaEnum.define] - case 1 of Shape is not a name or an array that starts with a name")
		expect(function()
			ScalaEnum.define("Shape", casesWithKey)
		end).toThrow("[ScalaEnum.define] - case 2 of Shape is not a name or an array that starts with a name")
	end)

	it("should error when a case name is not an identifier that starts with an upper case letter", function()
		local invalid = { "red", "", "1st", "_Red", "Dark Red", "Red-ish", "Red.Dark", " Red", "Red\n", "\u{C9}toile" }
		local problem =
			"[ScalaEnum.define] - case name of Color is not an identifier that starts with an upper case letter: "

		for _, caseName in invalid do
			local message = problem .. caseName

			expect(function()
				ScalaEnum.define("Color", { "Blue", caseName })
			end).toThrow(message)
			expect(function()
				ScalaEnum.define("Color", { { caseName, "value" } })
			end).toThrow(message)
		end
	end)

	it("should error when a case is named as a function of the enum", function()
		for _, staticName in STATIC_FUNCTION_NAMES do
			expect(function()
				ScalaEnum.define("Color", { "Red", staticName })
			end).toThrow(
				"[ScalaEnum.define] - case name of Color is not an identifier that starts with an upper case letter: "
					.. staticName
			)
		end
	end)

	it("should error when a case is named Name", function()
		expect(function()
			ScalaEnum.define("Color", { "Red", "Name" })
		end).toThrow("[ScalaEnum.define] - case name of Color is reserved: Name")
		expect(function()
			ScalaEnum.define("Color", { { "Name", "value" } })
		end).toThrow("[ScalaEnum.define] - case name of Color is reserved: Name")
	end)

	it("should error when a case name is used twice", function()
		local mixed: { any } = { "Red", { "Red", "value" } }

		expect(function()
			ScalaEnum.define("Color", { "Red", "Green", "Red" })
		end).toThrow("[ScalaEnum.define] - case name of Color is not unique: Red")
		expect(function()
			ScalaEnum.define("Color", mixed)
		end).toThrow("[ScalaEnum.define] - case name of Color is not unique: Red")
		expect(function()
			ScalaEnum.define("Color", { { "Red", "a" }, { "Red", "b" } })
		end).toThrow("[ScalaEnum.define] - case name of Color is not unique: Red")
	end)

	it("should report the first case that is wrong", function()
		local cases: { any } = { "Red", "green", 5, "Red" }

		expect(function()
			ScalaEnum.define("Color", cases)
		end).toThrow("case name of Color is not an identifier that starts with an upper case letter: green")
	end)

	it("should error when a method is named as a method that every case has", function()
		for _, methodName in CASE_METHOD_NAMES do
			expect(function()
				ScalaEnum.define("Color", { "Red" }, { [methodName] = noop })
			end).toThrow("[ScalaEnum.define] - method name of Color is reserved: " .. methodName)
		end
	end)

	it("should report the first reserved method name in alphabetical order", function()
		expect(function()
			ScalaEnum.define("Color", { "Red" }, { Ordinal = noop, Match = noop, GetEnum = noop })
		end).toThrow("[ScalaEnum.define] - method name of Color is reserved: GetEnum")
	end)

	it("should error when a method breaks a rule of a case class", function()
		local numbered: { [any]: any } = { noop }

		expect(function()
			ScalaEnum.define("Color", { "Red", "Green" }, { ProductArity = noop })
		end).toThrow("[CaseClass.object] - method name of Red is reserved: ProductArity")
		expect(function()
			ScalaEnum.define("Color", { "Red", "Green" }, { Copy = noop })
		end).toThrow("[CaseClass.object] - method name of Red is reserved: Copy")
		expect(function()
			ScalaEnum.define("Color", { "Red", "Green" }, { Describe = 5 })
		end).toThrow("[CaseClass.object] - method of Red is not a function: Describe")
		expect(function()
			ScalaEnum.define("Color", { "Red", "Green" }, { __eq = noop })
		end).toThrow("[CaseClass.object] - metamethod of Red cannot be defined: __eq")
		expect(function()
			ScalaEnum.define("Color", { "Red", "Green" }, numbered)
		end).toThrow("[CaseClass.object] - method name of Red is not a string: 1")
		expect(function()
			ScalaEnum.define("Shape", { { "Circle", "radius" } }, { Describe = 5 })
		end).toThrow("[CaseClass.define] - method of Circle is not a function: Describe")
	end)

	it("should error when a field of a class case breaks a rule of a case class", function()
		local numbered: { any } = { "Circle", 5 }
		local cases: { any } = { numbered }

		expect(function()
			ScalaEnum.define("Shape", { { "Circle", "radius", "radius" } })
		end).toThrow("[CaseClass.define] - field name of Circle is not unique: radius")
		expect(function()
			ScalaEnum.define("Shape", { "Empty", { "Circle", "_radius" } })
		end).toThrow("[CaseClass.define] - field name of Circle starts with an underscore: _radius")
		expect(function()
			ScalaEnum.define("Shape", cases)
		end).toThrow("[CaseClass.define] - field name of Circle is not a string: 5")
	end)

	it("should error when a field of a class case is named as a method", function()
		for _, methodName in CASE_METHOD_NAMES do
			expect(function()
				ScalaEnum.define("Shape", { { "Circle", methodName } })
			end).toThrow("[CaseClass.define] - field name of Circle is also a method name: " .. methodName)
		end
		expect(function()
			ScalaEnum.define("Shape", { { "Circle", "Area" } }, { Area = noop })
		end).toThrow("[CaseClass.define] - field name of Circle is also a method name: Area")
		expect(function()
			ScalaEnum.define("Shape", { { "Circle", "Copy" } })
		end).toThrow("[CaseClass.define] - field name of Circle is also a method name: Copy")
	end)
end)

describe("ScalaEnum.isEnum(value)", function()
	it("should return true for an enum", function()
		expect(ScalaEnum.isEnum(Color)).toBe(true)
		expect(ScalaEnum.isEnum(Shape)).toBe(true)
		expect(ScalaEnum.isEnum(Event)).toBe(true)
		expect(ScalaEnum.isEnum(Planet)).toBe(true)
	end)

	it("should return false for what an enum holds", function()
		expect(ScalaEnum.isEnum(Color.Red)).toBe(false)
		expect(ScalaEnum.isEnum(Shape.Empty)).toBe(false)
		expect(ScalaEnum.isEnum(Shape.Circle)).toBe(false)
		expect(ScalaEnum.isEnum(Shape.Circle.new(2))).toBe(false)
		expect(ScalaEnum.isEnum(Color.Name)).toBe(false)
		expect(ScalaEnum.isEnum(Color.values)).toBe(false)
	end)

	it("should return false for anything else", function()
		expect(ScalaEnum.isEnum(nil)).toBe(false)
		expect(ScalaEnum.isEnum(5)).toBe(false)
		expect(ScalaEnum.isEnum("Color")).toBe(false)
		expect(ScalaEnum.isEnum(noop)).toBe(false)
		expect(ScalaEnum.isEnum({})).toBe(false)
		expect(ScalaEnum.isEnum({ Name = "Color", values = noop, valueOf = noop })).toBe(false)
		expect(ScalaEnum.isEnum(CaseClass)).toBe(false)
		expect(ScalaEnum.isEnum(CaseClass.define("Point", { "x", "y" }))).toBe(false)
		expect(ScalaEnum.isEnum(CaseClass.object("Idle"))).toBe(false)
	end)

	it("should return false for a table that lacks one of the functions of an enum", function()
		for _, missing in STATIC_FUNCTION_NAMES do
			local lookalike: { [string]: any } = { Name = "Color", Red = Color.Red }
			for _, functionName in STATIC_FUNCTION_NAMES do
				if functionName ~= missing then
					lookalike[functionName] = Color[functionName]
				end
			end

			expect(ScalaEnum.isEnum(lookalike)).toBe(false)
		end
	end)
end)

describe("ScalaEnum:Ordinal()", function()
	it("should return the position of a singleton case, starting at 1", function()
		expect(Color.Red:Ordinal()).toBe(1)
		expect(Color.Green:Ordinal()).toBe(2)
		expect(Color.Blue:Ordinal()).toBe(3)
	end)

	it("should return the position of the case of an instance of a class case", function()
		expect(Shape.Circle.new(2):Ordinal()).toBe(1)
		expect(Shape.Circle.new(99):Ordinal()).toBe(1)
		expect(Shape.Rectangle.new(2, 3):Ordinal()).toBe(2)
		expect(Event.Message.new("Ada", "hi"):Ordinal()).toBe(2)
	end)

	it("should count the class cases and the singleton cases together", function()
		local Mixed = ScalaEnum.define("Mixed", { "First", { "Second", "value" }, "Third", { "Fourth" } })

		expect(Mixed.First:Ordinal()).toBe(1)
		expect(Mixed.Second.new(0):Ordinal()).toBe(2)
		expect(Mixed.Third:Ordinal()).toBe(3)
		expect(Mixed.Fourth.new():Ordinal()).toBe(4)
		expect(Shape.Empty:Ordinal()).toBe(3)
	end)

	it("should be kept by a copy", function()
		expect(Shape.Rectangle.new(2, 3):Copy({ width = 5 }):Ordinal()).toBe(2)
	end)

	it("should agree with the cases and the fromOrdinal of the enum", function()
		for index, color in Color.values() do
			expect(color:Ordinal()).toBe(index)
			expect(Color.cases()[color:Ordinal()]).toBe(color:CaseName())
			expect(rawequal(Color.fromOrdinal(color:Ordinal()), color)).toBe(true)
		end
		expect(Shape.cases()[Shape.Rectangle.new(2, 3):Ordinal()]).toBe("Rectangle")
	end)

	it("should be that of the value it is called with, whichever value it was taken from", function()
		expect(Color.Red.Ordinal(Color.Blue)).toBe(3)
		expect(Shape.Empty.Ordinal(Shape.Circle.new(2))).toBe(1)
		expect(Shape.Circle.new(2).Ordinal(Shape.Empty)).toBe(3)
		expect(Shape.Circle.new(2).Ordinal(Shape.Rectangle.new(2, 3))).toBe(2)
		expect(Shape.Circle.new(2).Ordinal(Shape.Circle.new(5))).toBe(1)
	end)

	it("should error when it is called with something that is not a value of the enum", function()
		expect(function()
			Color.Red.Ordinal(5)
		end).toThrow("[Color.Ordinal] - not a value of Color: 5")
		expect(function()
			Color.Red.Ordinal(Shape.Empty)
		end).toThrow("[Color.Ordinal] - not a value of Color: Empty")
		expect(function()
			Shape.Circle.new(2).Ordinal(Shape.Circle)
		end).toThrow("[Shape.Ordinal] - not a value of Shape: Circle")
		expect(function()
			Shape.Circle.new(2).Ordinal()
		end).toThrow("[Shape.Ordinal] - not a value of Shape: nil")
	end)

	it("should show a tuple in the error as a value inside another value is shown", function()
		expect(function()
			Color.Red.Ordinal(Tuple.new(1, "a"))
		end).toThrow("[Color.Ordinal] - not a value of Color: (1, a)")
	end)
end)

describe("ScalaEnum:CaseName()", function()
	it("should return the name of a singleton case", function()
		expect(Color.Red:CaseName()).toBe("Red")
		expect(Color.Blue:CaseName()).toBe("Blue")
		expect(Shape.Empty:CaseName()).toBe("Empty")
	end)

	it("should return the name of the case of an instance of a class case", function()
		expect(Shape.Circle.new(2):CaseName()).toBe("Circle")
		expect(Shape.Rectangle.new(2, 3):CaseName()).toBe("Rectangle")
		expect(Event.Tick.new():CaseName()).toBe("Tick")
	end)

	it("should be the name that valueOf finds a singleton case by", function()
		for _, color in Color.values() do
			expect(rawequal(Color.valueOf(color:CaseName()), color)).toBe(true)
		end
		expect(rawequal(Shape.valueOf(Shape.Empty:CaseName()), Shape.Empty)).toBe(true)
	end)

	it("should be that of the value it is called with, whichever value it was taken from", function()
		expect(Color.Red.CaseName(Color.Blue)).toBe("Blue")
		expect(Shape.Empty.CaseName(Shape.Circle.new(2))).toBe("Circle")
		expect(Shape.Circle.new(2).CaseName(Shape.Empty)).toBe("Empty")
		expect(Shape.Circle.new(2).CaseName(Shape.Rectangle.new(2, 3))).toBe("Rectangle")
	end)

	it("should error when it is called with something that is not a value of the enum", function()
		expect(function()
			Color.Red.CaseName("Red")
		end).toThrow("[Color.CaseName] - not a value of Color: Red")
		expect(function()
			Shape.Empty.CaseName(Color.Red)
		end).toThrow("[Shape.CaseName] - not a value of Shape: Red")
		expect(function()
			Shape.Empty.CaseName()
		end).toThrow("[Shape.CaseName] - not a value of Shape: nil")
	end)
end)

describe("ScalaEnum:GetEnum()", function()
	it("should return the enum of a singleton case", function()
		expect(rawequal(Color.Red:GetEnum(), Color)).toBe(true)
		expect(rawequal(Shape.Empty:GetEnum(), Shape)).toBe(true)
	end)

	it("should return the enum of an instance of a class case", function()
		expect(rawequal(Shape.Circle.new(2):GetEnum(), Shape)).toBe(true)
		expect(rawequal(Shape.Circle.new(2):Copy({ radius = 3 }):GetEnum(), Shape)).toBe(true)
		expect(rawequal(Event.Tick.new():GetEnum(), Event)).toBe(true)
	end)

	it("should tell two enums with the same name and cases apart", function()
		local First = ScalaEnum.define("Same", { "One" })
		local Second = ScalaEnum.define("Same", { "One" })

		expect(rawequal(First.One:GetEnum(), First)).toBe(true)
		expect(rawequal(Second.One:GetEnum(), Second)).toBe(true)
	end)

	it("should accept any value of the enum, whichever value it was taken from", function()
		expect(rawequal(Shape.Empty.GetEnum(Shape.Circle.new(2)), Shape)).toBe(true)
		expect(rawequal(Shape.Circle.new(2).GetEnum(Shape.Empty), Shape)).toBe(true)
	end)

	it("should error when it is called with something that is not a value of the enum", function()
		expect(function()
			Color.Red.GetEnum(Shape.Empty)
		end).toThrow("[Color.GetEnum] - not a value of Color: Empty")
		expect(function()
			Shape.Circle.new(2).GetEnum(Color)
		end).toThrow("[Shape.GetEnum] - not a value of Shape: Color")
		expect(function()
			Color.Red.GetEnum()
		end).toThrow("[Color.GetEnum] - not a value of Color: nil")
	end)
end)

describe("ScalaEnum:Match(handlers)", function()
	it("should call the handler that is named after a singleton case", function()
		local function signal(color: any): string
			return color:Match({
				Red = function()
					return "stop"
				end,
				Green = function()
					return "go"
				end,
				Blue = function()
					return "wait"
				end,
			})
		end

		expect(signal(Color.Red)).toBe("stop")
		expect(signal(Color.Green)).toBe("go")
		expect(signal(Color.Blue)).toBe("wait")
	end)

	it("should call the handler of a singleton case with no arguments", function()
		local count = -1

		Shape.Empty:Match({
			Empty = function(...: any)
				count = select("#", ...)
			end,
			_ = noop,
		})

		expect(count).toBe(0)
	end)

	it("should call the handler of a class case with the fields in order", function()
		local received: any = nil
		local area = Shape.Rectangle.new(2, 3):Match({
			Rectangle = function(...: any)
				received = table.pack(...)

				local width: number, height: number = ...
				return width * height
			end,
			_ = noop,
		})

		expect(area).toBe(6)
		expect(received.n).toBe(2)
		expect(received[1]).toBe(2)
		expect(received[2]).toBe(3)
	end)

	it("should pass a field that is nil", function()
		local first: any = nil
		local last: any = nil

		Shape.Rectangle.new(nil, 3):Match({
			Rectangle = function(...: any)
				first = table.pack(...)
			end,
			_ = noop,
		})
		Shape.Rectangle.new(2, nil):Match({
			Rectangle = function(...: any)
				last = table.pack(...)
			end,
			_ = noop,
		})

		expect(first.n).toBe(2)
		expect(first[1]).toBeNil()
		expect(first[2]).toBe(3)
		expect(last.n).toBe(2)
		expect(last[1]).toBe(2)
		expect(last[2]).toBeNil()
	end)

	it("should pass a field that is false and return a result that is false", function()
		local received: any = nil
		local result = Shape.Rectangle.new(false, 3):Match({
			Rectangle = function(...: any)
				received = table.pack(...)

				return false
			end,
			_ = noop,
		})
		local defaulted = Shape.Empty:Match({
			_ = function()
				return false
			end,
		})

		expect(received.n).toBe(2)
		expect(received[1]).toBe(false)
		expect(received[2]).toBe(3)
		expect(result).toBe(false)
		expect(defaulted).toBe(false)
	end)

	it("should call the handler of a class case with no fields with no arguments", function()
		local count = -1

		Event.Tick.new():Match({
			Tick = function(...: any)
				count = select("#", ...)
			end,
			Message = noop,
		})

		expect(count).toBe(0)
	end)

	it("should return exactly one value, the first result of the handler", function()
		local function several(): ...any
			return 1, nil, "three", nil
		end

		expect(select("#", Color.Red:Match({ Red = several, _ = noop }))).toBe(1)
		expect(select("#", Shape.Circle.new(1):Match({ Circle = several, _ = noop }))).toBe(1)
		expect(select("#", Shape.Circle.new(1):Match({ _ = several }))).toBe(1)
		expect(Color.Red:Match({ Red = several, _ = noop })).toBe(1)
		expect(Shape.Circle.new(1):Match({ Circle = several, _ = noop })).toBe(1)
		expect(Shape.Circle.new(1):Match({ _ = several })).toBe(1)
	end)

	it("should return exactly one value, nil, when the handler returns nothing", function()
		expect(select("#", Color.Red:Match({ Red = noop, _ = noop }))).toBe(1)
		expect(select("#", Shape.Circle.new(1):Match({ Circle = noop, _ = noop }))).toBe(1)
		expect(select("#", Shape.Circle.new(1):Match({ _ = noop }))).toBe(1)
		expect(Color.Red:Match({ Red = noop, _ = noop })).toBeNil()
		expect(Shape.Circle.new(1):Match({ Circle = noop, _ = noop })).toBeNil()
		expect(Shape.Circle.new(1):Match({ _ = noop })).toBeNil()
	end)

	it("should call only the handler of the case, once", function()
		local calls: { string } = {}
		local function record(handlerName: string): () -> ()
			return function()
				table.insert(calls, handlerName)
			end
		end

		Shape.Rectangle.new(2, 3):Match({
			Circle = record("Circle"),
			Rectangle = record("Rectangle"),
			Empty = record("Empty"),
			_ = record("_"),
		})

		expect(calls).toEqual({ "Rectangle" })
	end)

	it("should call the default handler with the value when its case has no handler", function()
		local circle = Shape.Circle.new(2)
		local received: any = nil
		local result = circle:Match({
			Empty = function()
				return "empty"
			end,
			_ = function(...: any)
				received = table.pack(...)

				return "other"
			end,
		})

		expect(result).toBe("other")
		expect(received.n).toBe(1)
		expect(rawequal(received[1], circle)).toBe(true)
	end)

	it("should call the default handler with a singleton case", function()
		local received: any = nil

		Shape.Empty:Match({
			Circle = noop,
			_ = function(...: any)
				received = table.pack(...)
			end,
		})

		expect(received.n).toBe(1)
		expect(rawequal(received[1], Shape.Empty)).toBe(true)
	end)

	it("should accept a default handler alone", function()
		local function describeColor(color: any): string
			return color:Match({
				_ = function(other: any)
					return "the color " .. other:CaseName()
				end,
			})
		end

		expect(describeColor(Color.Red)).toBe("the color Red")
		expect(describeColor(Color.Blue)).toBe("the color Blue")
	end)

	it("should not call the default handler when the case has a handler", function()
		local defaultCalls = 0
		local result = Color.Green:Match({
			Red = noop,
			Green = function()
				return "green"
			end,
			Blue = noop,
			_ = function()
				defaultCalls += 1
			end,
		})

		expect(result).toBe("green")
		expect(defaultCalls).toBe(0)
	end)

	it("should error when a case has no handler and there is no default handler", function()
		expect(function()
			Shape.Circle.new(2):Match({ Circle = noop, Rectangle = noop })
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")
		expect(function()
			Color.Blue:Match({ Red = noop, Blue = noop })
		end).toThrow("[Color.Match] - match is not exhaustive, missing: Green")
	end)

	it("should list every case that has no handler in the order of the enum", function()
		local middle = "[Shape.Match] - match is not exhaustive, missing: Rectangle"
		local firstTwo = "[Shape.Match] - match is not exhaustive, missing: Circle, Rectangle"
		local lastTwo = "[Shape.Match] - match is not exhaustive, missing: Rectangle, Empty"
		local all = "[Shape.Match] - match is not exhaustive, missing: Circle, Rectangle, Empty"
		local wide = "[Wide.Match] - match is not exhaustive, missing: Hotel, Golf, Bravo, Foxtrot, Charlie, Delta"

		expect(errorEnd(middle, function()
			Shape.Empty:Match({ Empty = noop, Circle = noop })
		end)).toBe(middle)
		expect(errorEnd(wide, function()
			Wide.Echo:Match({ Alpha = noop, Echo = noop })
		end)).toBe(wide)
		expect(errorEnd(firstTwo, function()
			Shape.Empty:Match({ Empty = noop })
		end)).toBe(firstTwo)
		expect(errorEnd(lastTwo, function()
			Shape.Empty:Match({ Circle = noop })
		end)).toBe(lastTwo)
		expect(errorEnd(all, function()
			Shape.Empty:Match({})
		end)).toBe(all)
	end)

	it("should check the handlers whichever case the value has", function()
		local calls = 0
		local handlers = {
			Circle = function()
				calls += 1
			end,
			Rectangle = function()
				calls += 1
			end,
		}

		expect(function()
			Shape.Circle.new(2):Match(handlers)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")
		expect(function()
			Shape.Rectangle.new(2, 3):Match(handlers)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")
		expect(function()
			Shape.Empty:Match(handlers)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")
		expect(calls).toBe(0)
	end)

	it("should check the handlers on every call", function()
		local circle = Shape.Circle.new(2)
		local calls = 0
		local handlers: { [string]: any } = {
			Circle = function()
				calls += 1
			end,
			Rectangle = noop,
			Empty = noop,
		}

		circle:Match(handlers)
		handlers.Empty = nil

		expect(function()
			circle:Match(handlers)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")

		handlers.Empty = noop
		circle:Match(handlers)

		expect(calls).toBe(2)
	end)

	it("should error when a handler is named after something that is not a case", function()
		expect(function()
			Shape.Empty:Match({ Circle = noop, Rectangle = noop, Empty = noop, Square = noop })
		end).toThrow("[Shape.Match] - enum Shape has no case with name: Square")
		expect(function()
			Color.Red:Match({ Purple = noop, _ = noop })
		end).toThrow("[Color.Match] - enum Color has no case with name: Purple")
		expect(function()
			Color.Red:Match({ red = noop, _ = noop })
		end).toThrow("[Color.Match] - enum Color has no case with name: red")
	end)

	it("should not take a member of the enum for a case", function()
		expect(function()
			Color.Red:Match({ Name = noop, _ = noop })
		end).toThrow("[Color.Match] - enum Color has no case with name: Name")
		expect(function()
			Color.Red:Match({ values = noop, _ = noop })
		end).toThrow("[Color.Match] - enum Color has no case with name: values")
	end)

	it("should error when the key of a handler is not a string", function()
		local handlers: { [any]: any } = { [1] = noop, _ = noop }
		local tupleHandlers: { [any]: any } = { [Tuple.new(1, "a")] = noop, _ = noop }

		expect(function()
			Color.Red:Match(handlers)
		end).toThrow("[Color.Match] - enum Color has no case with name: 1")
		expect(function()
			Color.Red:Match(tupleHandlers)
		end).toThrow("[Color.Match] - enum Color has no case with name: (1, a)")
	end)

	it("should list the names that are not cases in alphabetical order", function()
		local expected = "[Shape.Match] - enum Shape has no case with name: Square, Triangle, circle"
		local many =
			"[Shape.Match] - enum Shape has no case with name: Alpha, Bravo, Charlie, Delta, Echo, Foxtrot, Golf, Hotel"
		local manyHandlers: { [string]: any } = { Empty = noop, _ = noop }
		for _, caseName in Wide.cases() do
			manyHandlers[caseName] = noop
		end

		expect(errorEnd(expected, function()
			Shape.Empty:Match({ Triangle = noop, circle = noop, Empty = noop, Square = noop, _ = noop })
		end)).toBe(expected)
		expect(errorEnd(many, function()
			Shape.Empty:Match(manyHandlers)
		end)).toBe(many)
	end)

	it("should report a name that is not a case before a case that has no handler", function()
		expect(function()
			Shape.Empty:Match({ Square = noop })
		end).toThrow("[Shape.Match] - enum Shape has no case with name: Square")
	end)

	it("should report a name that is not a case before a handler that is not a function", function()
		local handlers: { [string]: any } = { Circle = 5, Square = noop, _ = noop }
		local notFunction: { [string]: any } = { Square = 5, _ = noop }

		expect(function()
			Shape.Empty:Match(handlers)
		end).toThrow("[Shape.Match] - enum Shape has no case with name: Square")
		expect(function()
			Shape.Empty:Match(notFunction)
		end).toThrow("[Shape.Match] - enum Shape has no case with name: Square")
	end)

	it("should error when a handler is not a function", function()
		local handlers: { [string]: any } = { Circle = "round", Rectangle = noop, Empty = noop }
		local falseHandlers: { [string]: any } = { Empty = false, _ = noop }
		local badDefault: { [string]: any } = { Circle = noop, _ = 0 }

		expect(function()
			Shape.Empty:Match(handlers)
		end).toThrow("[Shape.Match] - handler is not a function: Circle")
		expect(function()
			Shape.Empty:Match(falseHandlers)
		end).toThrow("[Shape.Match] - handler is not a function: Empty")
		expect(function()
			Shape.Empty:Match(badDefault)
		end).toThrow("[Shape.Match] - handler is not a function: _")
	end)

	it("should report a handler that is not a function before a case that has no handler", function()
		local handlers: { [string]: any } = { Circle = 5 }

		expect(function()
			Shape.Empty:Match(handlers)
		end).toThrow("[Shape.Match] - handler is not a function: Circle")
	end)

	it("should list the handlers that are not functions in alphabetical order", function()
		local expected = "[Shape.Match] - handler is not a function: Circle, Empty, _"
		local many =
			"[Wide.Match] - handler is not a function: Alpha, Bravo, Charlie, Delta, Echo, Foxtrot, Golf, Hotel, _"
		local handlers: { [string]: any } = { _ = 1, Empty = true, Circle = "round", Rectangle = noop }
		local manyHandlers: { [string]: any } = { _ = 0 }
		for _, caseName in Wide.cases() do
			manyHandlers[caseName] = caseName
		end

		expect(errorEnd(expected, function()
			Shape.Empty:Match(handlers)
		end)).toBe(expected)
		expect(errorEnd(many, function()
			Wide.Echo:Match(manyHandlers)
		end)).toBe(many)
	end)

	it("should not call a handler when another one is wrong", function()
		local calls = 0
		local function count()
			calls += 1
		end
		local unknown: { [string]: any } = { Empty = count, Square = count, _ = count }
		local invalid: { [string]: any } = { Empty = count, Circle = 5, _ = count }

		expect(function()
			Shape.Empty:Match(unknown)
		end).toThrow("[Shape.Match] - enum Shape has no case with name: Square")
		expect(function()
			Shape.Empty:Match(invalid)
		end).toThrow("[Shape.Match] - handler is not a function: Circle")
		expect(calls).toBe(0)
	end)

	it("should error when the handlers are not a table", function()
		expect(function()
			Color.Red:Match(nil)
		end).toThrow("Bad handlers")
		expect(function()
			Color.Red:Match(noop)
		end).toThrow("Bad handlers")
		expect(function()
			Shape.Circle.new(2):Match("Circle")
		end).toThrow("Bad handlers")
	end)

	it("should let the error of a handler through", function()
		expect(function()
			Color.Red:Match({
				Red = function()
					error("the handler failed")
				end,
				_ = noop,
			})
		end).toThrow("the handler failed")
	end)

	it("should read the handlers without their metatable", function()
		local handlers = setmetatable({ Circle = noop, Rectangle = noop }, { __index = { Empty = noop } })
		local inheritedDefault = setmetatable({ Circle = noop }, { __index = { _ = noop } })
		local calls: { string } = {}
		local inheritedCase = setmetatable({
			_ = function()
				table.insert(calls, "default")
			end,
		}, {
			__index = {
				Empty = function()
					table.insert(calls, "inherited")
				end,
			},
		})

		expect(function()
			Shape.Empty:Match(handlers)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Empty")
		expect(function()
			Shape.Empty:Match(inheritedDefault)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Rectangle, Empty")

		Shape.Empty:Match(inheritedCase)

		expect(calls).toEqual({ "default" })
	end)

	it("should read the handlers without their __iter", function()
		local complete = setmetatable({ Circle = noop }, {
			__iter = function()
				return next, { Circle = noop, Rectangle = noop, Empty = noop }
			end,
		})
		local unknown = setmetatable({ Circle = noop }, {
			__iter = function()
				return next, { Square = noop }
			end,
		})

		expect(function()
			Shape.Empty:Match(complete)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Rectangle, Empty")
		expect(function()
			Shape.Empty:Match(unknown)
		end).toThrow("[Shape.Match] - match is not exhaustive, missing: Rectangle, Empty")
	end)

	it("should not change the handlers", function()
		local handlers: { [string]: any } = { Red = noop, _ = noop }

		Color.Red:Match(handlers)

		expect(countKeys(handlers)).toBe(2)
		expect(handlers.Red).toBe(noop)
		expect(handlers._).toBe(noop)
		expect(table.isfrozen(handlers)).toBe(false)
	end)

	it("should accept frozen handlers", function()
		local handlers = table.freeze({
			Red = function()
				return "red"
			end,
			_ = noop,
		})

		expect(Color.Red:Match(handlers)).toBe("red")
		expect(Color.Blue:Match(handlers)).toBeNil()
		expect(select("#", Color.Blue:Match(handlers))).toBe(1)
	end)

	it("should let a handler yield", function()
		local thread = coroutine.create(function()
			return Shape.Circle.new(2):Match({
				Circle = function(radius: number)
					return radius + coroutine.yield("waiting")
				end,
				_ = noop,
			})
		end)
		local _, yielded = coroutine.resume(thread)
		local _, result = coroutine.resume(thread, 40)

		expect(yielded).toBe("waiting")
		expect(result).toBe(42)
		expect(coroutine.status(thread)).toBe("dead")
	end)

	it("should match inside a handler", function()
		local result = Shape.Circle.new(2):Match({
			Circle = function(radius: number)
				return Color.Green:Match({
					Green = function()
						return radius * 10
					end,
					_ = noop,
				})
			end,
			_ = noop,
		})

		expect(result).toBe(20)
	end)

	it("should take a recursive enum apart one level at a time", function()
		local Chain = ScalaEnum.define("Chain", { { "Link", "head", "tail" }, "End" })
		local list = Chain.End
		for index = 1, 1000 do
			list = Chain.Link.new(index, list)
		end

		local sum = 0
		local rest = list
		while rest ~= Chain.End do
			rest = rest:Match({
				Link = function(head: number, tail: any)
					sum += head

					return tail
				end,
				End = function()
					return Chain.End
				end,
			})
		end

		expect(sum).toBe(500500)
	end)

	it("should let a handler match the rest of a recursive enum, a thousand levels deep", function()
		local Chain = ScalaEnum.define("Chain", { { "Link", "head", "tail" }, "End" })
		local list = Chain.End
		for index = 1, 1000 do
			list = Chain.Link.new(index, list)
		end

		local function sum(chain: any): number
			return chain:Match({
				Link = function(head: number, tail: any)
					return head + sum(tail)
				end,
				End = function()
					return 0
				end,
			})
		end

		expect(sum(list)).toBe(500500)
	end)

	it("should match the value it is called with, whichever value it was taken from", function()
		local handlers = {
			Circle = function(radius: number)
				return "a circle of " .. radius
			end,
			Rectangle = function(width: number, height: number)
				return "a rectangle of " .. width .. " by " .. height
			end,
			Empty = function()
				return "nothing"
			end,
		}

		expect(Shape.Empty.Match(Shape.Circle.new(2), handlers)).toBe("a circle of 2")
		expect(Shape.Circle.new(2).Match(Shape.Empty, handlers)).toBe("nothing")
		expect(Shape.Circle.new(2).Match(Shape.Rectangle.new(2, 3), handlers)).toBe("a rectangle of 2 by 3")
		expect(Shape.Circle.new(2).Match(Shape.Circle.new(5), handlers)).toBe("a circle of 5")
	end)

	it("should error when it is called with something that is not a value of the enum", function()
		local calls = 0
		local handlers = {
			_ = function()
				calls += 1
			end,
		}

		expect(function()
			Shape.Empty.Match(Color.Red, handlers)
		end).toThrow("[Shape.Match] - not a value of Shape: Red")
		expect(function()
			Shape.Circle.new(2).Match(handlers)
		end).toThrow("[Shape.Match] - not a value of Shape: table")
		expect(function()
			Color.Red.Match(nil, handlers)
		end).toThrow("[Color.Match] - not a value of Color: nil")
		expect(calls).toBe(0)
	end)
end)

describe("ScalaEnumCompanion.Name", function()
	it("should be the name the enum was defined with", function()
		expect(Color.Name).toBe("Color")
		expect(Shape.Name).toBe("Shape")
	end)

	it("should be any string", function()
		expect(ScalaEnum.define("", { "A" }).Name).toBe("")
		expect(ScalaEnum.define("two words", { "A" }).Name).toBe("two words")
		expect(ScalaEnum.define("lower", { "A" }).Name).toBe("lower")
	end)
end)

describe("ScalaEnumCompanion.values()", function()
	it("should return the values in the order their cases were defined", function()
		local values = Color.values()

		expect(values).toHaveLength(3)
		expect(rawequal(values[1], Color.Red)).toBe(true)
		expect(rawequal(values[2], Color.Green)).toBe(true)
		expect(rawequal(values[3], Color.Blue)).toBe(true)
	end)

	it("should return a new array each time", function()
		local first = Color.values()
		local second = Color.values()

		expect(rawequal(first, second)).toBe(false)
		expect(table.isfrozen(first)).toBe(false)

		table.clear(first)
		table.insert(second, "Purple")

		expect(Color.values()).toHaveLength(3)
		expect(rawequal(Color.values()[1], Color.Red)).toBe(true)
	end)

	it("should return the one value of an enum with one case", function()
		local Only = ScalaEnum.define("Only", { "One" })
		local values = Only.values()

		expect(values).toHaveLength(1)
		expect(rawequal(values[1], Only.One)).toBe(true)
	end)

	it("should return values of the enum only", function()
		for _, color in Color.values() do
			expect(Color.isInstance(color)).toBe(true)
		end
	end)

	it("should error for an enum that has a class case", function()
		local Level = ScalaEnum.define("Level", { "Low", { "Custom", "amount" }, "High" })

		expect(function()
			Shape.values()
		end).toThrow("[Shape.values] - enum Shape has class cases, so it has no list of values")
		expect(function()
			Event.values()
		end).toThrow("[Event.values] - enum Event has class cases, so it has no list of values")
		expect(function()
			Level.values()
		end).toThrow("[Level.values] - enum Level has class cases, so it has no list of values")
	end)
end)

describe("ScalaEnumCompanion.valueOf(name)", function()
	it("should return the singleton case with the name", function()
		expect(rawequal(Color.valueOf("Red"), Color.Red)).toBe(true)
		expect(rawequal(Color.valueOf("Green"), Color.Green)).toBe(true)
		expect(rawequal(Color.valueOf("Blue"), Color.Blue)).toBe(true)
	end)

	it("should find a singleton case of an enum that has class cases", function()
		expect(rawequal(Shape.valueOf("Empty"), Shape.Empty)).toBe(true)
	end)

	it("should error when the enum has no case with the name", function()
		expect(function()
			Color.valueOf("Purple")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: Purple")
		expect(function()
			Color.valueOf("")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: ")
	end)

	it("should compare the name exactly", function()
		expect(function()
			Color.valueOf("red")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: red")
		expect(function()
			Color.valueOf(" Red")
		end).toThrow("[Color.valueOf] - enum Color has no case with name:  Red")
		expect(function()
			Color.valueOf("Red ")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: Red ")
	end)

	it("should not take a member of the enum for a case", function()
		expect(function()
			Color.valueOf("Name")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: Name")
		expect(function()
			Color.valueOf("values")
		end).toThrow("[Color.valueOf] - enum Color has no case with name: values")
	end)

	it("should error for the name of a class case", function()
		expect(function()
			Shape.valueOf("Circle")
		end).toThrow("[Shape.valueOf] - enum Shape has no singleton case with name: Circle")
		expect(function()
			Event.valueOf("Tick")
		end).toThrow("[Event.valueOf] - enum Event has no singleton case with name: Tick")
	end)

	it("should error when the name is not a string", function()
		expect(function()
			Color.valueOf(nil)
		end).toThrow("Bad name")
		expect(function()
			Color.valueOf(1)
		end).toThrow("Bad name")
		expect(function()
			Color.valueOf(Color.Red)
		end).toThrow("Bad name")
	end)
end)

describe("ScalaEnumCompanion.fromOrdinal(ordinal)", function()
	it("should return the singleton case with the ordinal", function()
		expect(rawequal(Color.fromOrdinal(1), Color.Red)).toBe(true)
		expect(rawequal(Color.fromOrdinal(2), Color.Green)).toBe(true)
		expect(rawequal(Color.fromOrdinal(3), Color.Blue)).toBe(true)
	end)

	it("should find a singleton case of an enum that has class cases", function()
		expect(rawequal(Shape.fromOrdinal(3), Shape.Empty)).toBe(true)
	end)

	it("should error when the enum has no case with the ordinal", function()
		expect(function()
			Color.fromOrdinal(0)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: 0")
		expect(function()
			Color.fromOrdinal(4)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: 4")
		expect(function()
			Color.fromOrdinal(-1)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: -1")
		expect(function()
			Color.fromOrdinal(-0)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: -0")
		expect(function()
			Color.fromOrdinal(1.5)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: 1.5")
		expect(function()
			Color.fromOrdinal(math.huge)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: inf")
		expect(function()
			Color.fromOrdinal(0 / 0)
		end).toThrow("[Color.fromOrdinal] - enum Color has no case with ordinal: ")
	end)

	it("should error for the ordinal of a class case", function()
		expect(function()
			Shape.fromOrdinal(1)
		end).toThrow("[Shape.fromOrdinal] - enum Shape has no singleton case with ordinal: 1")
		expect(function()
			Shape.fromOrdinal(2)
		end).toThrow("[Shape.fromOrdinal] - enum Shape has no singleton case with ordinal: 2")
	end)

	it("should error when the ordinal is not a number", function()
		expect(function()
			Color.fromOrdinal(nil)
		end).toThrow("Bad ordinal")
		expect(function()
			Color.fromOrdinal("1")
		end).toThrow("Bad ordinal")
		expect(function()
			Color.fromOrdinal(Color.Red)
		end).toThrow("Bad ordinal")
	end)
end)

describe("ScalaEnumCompanion.cases()", function()
	it("should return the names of the cases in the order they were defined", function()
		expect(Color.cases()).toEqual({ "Red", "Green", "Blue" })
	end)

	it("should include the class cases", function()
		expect(Shape.cases()).toEqual({ "Circle", "Rectangle", "Empty" })
		expect(Event.cases()).toEqual({ "Tick", "Message" })
	end)

	it("should return a new array each time", function()
		local first = Color.cases()
		local second = Color.cases()

		expect(rawequal(first, second)).toBe(false)
		expect(table.isfrozen(first)).toBe(false)

		table.clear(first)
		table.insert(second, "Purple")

		expect(Color.cases()).toEqual({ "Red", "Green", "Blue" })
	end)

	it("should name a case that the enum holds", function()
		for _, caseName in Shape.cases() do
			expect(Shape[caseName]).toBeDefined()
		end
	end)
end)

describe("ScalaEnumCompanion.isInstance(value)", function()
	it("should return true for a singleton case of the enum", function()
		expect(Color.isInstance(Color.Red)).toBe(true)
		expect(Color.isInstance(Color.Blue)).toBe(true)
		expect(Shape.isInstance(Shape.Empty)).toBe(true)
	end)

	it("should return true for an instance of a class case of the enum", function()
		expect(Shape.isInstance(Shape.Circle.new(2))).toBe(true)
		expect(Shape.isInstance(Shape.Rectangle.fromTable({ width = 1 }))).toBe(true)
		expect(Shape.isInstance(Shape.Circle.new(2):Copy({ radius = 3 }))).toBe(true)
		expect(Event.isInstance(Event.Tick.new())).toBe(true)
	end)

	it("should return false for a value of another enum", function()
		local Other = ScalaEnum.define("Shape", { { "Circle", "radius" }, "Empty" })

		expect(Shape.isInstance(Other.Empty)).toBe(false)
		expect(Shape.isInstance(Other.Circle.new(2))).toBe(false)
		expect(Shape.isInstance(Color.Red)).toBe(false)
		expect(Color.isInstance(Shape.Empty)).toBe(false)
		expect(Color.isInstance(Shape.Circle.new(2))).toBe(false)
	end)

	it("should return false for the companion of a class case and for the enum", function()
		expect(Shape.isInstance(Shape.Circle)).toBe(false)
		expect(Shape.isInstance(Shape)).toBe(false)
		expect(Color.isInstance(Color)).toBe(false)
	end)

	it("should return false for a case class and a case object that are not cases", function()
		expect(Shape.isInstance(CaseClass.define("Circle", { "radius" }).new(2))).toBe(false)
		expect(Shape.isInstance(CaseClass.object("Empty"))).toBe(false)
	end)

	it("should return false for anything else", function()
		expect(Shape.isInstance(nil)).toBe(false)
		expect(Shape.isInstance("Empty")).toBe(false)
		expect(Shape.isInstance(3)).toBe(false)
		expect(Shape.isInstance(0 / 0)).toBe(false)
		expect(Shape.isInstance(true)).toBe(false)
		expect(Shape.isInstance(noop)).toBe(false)
		expect(Shape.isInstance({})).toBe(false)
		expect(Shape.isInstance({ radius = 2 })).toBe(false)
		expect(Shape.isInstance(setmetatable({}, { __metatable = "locked" }))).toBe(false)
		expect(Shape.isInstance(setmetatable({}, { __metatable = false }))).toBe(false)
	end)
end)

describe("ScalaEnum equality", function()
	it("should make a singleton case equal only to itself", function()
		local plain = {}

		expect(Color.Red == Color.Red).toBe(true)
		expect(Color.Red == Color.valueOf("Red")).toBe(true)
		expect(Color.Red == Color.Green).toBe(false)
		expect(Color.Red == plain).toBe(false)
		expect(Color.Red == "Red").toBe(false)
		expect(Color.Red == 1).toBe(false)
		expect(Color.Red == ScalaEnum.define("Color", { "Red" }).Red).toBe(false)
		expect(Color.Red == CaseClass.object("Red")).toBe(false)
	end)

	it("should compare the instances of a class case by their fields", function()
		expect(Shape.Circle.new(2) == Shape.Circle.new(2)).toBe(true)
		expect(Shape.Circle.new(2) == Shape.Circle.new(3)).toBe(false)
		expect(Shape.Rectangle.new(2, 3) == Shape.Rectangle.new(2, 3)).toBe(true)
		expect(Shape.Rectangle.new(2, 3) == Shape.Rectangle.new(3, 2)).toBe(false)
		expect(rawequal(Shape.Circle.new(2), Shape.Circle.new(2))).toBe(false)
	end)

	it("should tell the cases apart", function()
		local Side = ScalaEnum.define("Side", { { "Left", "value" }, { "Right", "value" }, { "Neither" }, "Unknown" })

		expect(Side.Left.new(1) == Side.Right.new(1)).toBe(false)
		expect(Side.Neither.new() == Side.Unknown).toBe(false)
		expect(Side.Neither.new() == Side.Neither.new()).toBe(true)
	end)

	it("should compare the cases that a class case holds", function()
		local first = Event.Message.new(Color.Red, Shape.Circle.new(1))

		expect(first == Event.Message.new(Color.Red, Shape.Circle.new(1))).toBe(true)
		expect(first == Event.Message.new(Color.Blue, Shape.Circle.new(1))).toBe(false)
		expect(first == Event.Message.new(Color.Red, Shape.Circle.new(2))).toBe(false)
	end)

	it("should compare a recursive enum that is nested very deep", function()
		local Chain = ScalaEnum.define("Chain", { { "Link", "head", "tail" }, "End" })
		local function chain(length: number, last: any): any
			local list = Chain.Link.new(last, Chain.End)
			for _ = 2, length do
				list = Chain.Link.new(1, list)
			end

			return list
		end
		local list = chain(30000, "end")

		expect(list == chain(30000, "end")).toBe(true)
		expect(list == list.tail).toBe(false)
		expect(chain(2, "end") == Chain.Link.new(1, Chain.Link.new("end", Chain.End))).toBe(true)
		expect(chain(2, "end") == chain(2, "other")).toBe(false)
		expect(chain(2, "end") == Chain.Link.new(1, Chain.End)).toBe(false)
	end)
end)

describe("tostring(case)", function()
	it("should be the name of a singleton case", function()
		expect(tostring(Color.Red)).toBe("Red")
		expect(tostring(Shape.Empty)).toBe("Empty")
	end)

	it("should be the name and the fields of an instance of a class case", function()
		expect(tostring(Shape.Circle.new(2))).toBe("Circle(2)")
		expect(tostring(Shape.Rectangle.new(2, 3))).toBe("Rectangle(2, 3)")
		expect(tostring(Event.Tick.new())).toBe("Tick()")
		expect(tostring(Event.Message.new("Ada", nil))).toBe("Message(Ada, nil)")
	end)

	it("should print the cases that a class case holds", function()
		expect(tostring(Event.Message.new(Color.Red, Shape.Circle.new(1)))).toBe("Message(Red, Circle(1))")
	end)

	it("should print a recursive enum", function()
		local Chain = ScalaEnum.define("Chain", { { "Link", "head", "tail" }, "End" })
		local list = Chain.End
		for _ = 1, 30000 do
			list = Chain.Link.new(1, list)
		end

		expect(tostring(Chain.Link.new(1, Chain.Link.new(2, Chain.End)))).toBe("Link(1, Link(2, End))")
		expect(tostring(list) == string.rep("Link(1, ", 30000) .. "End" .. string.rep(")", 30000)).toBe(true)
	end)

	it("should be the name of the case for the companion of a class case", function()
		expect(tostring(Shape.Circle)).toBe("Circle")
	end)
end)

describe("tostring(enum)", function()
	it("should be the name of the enum", function()
		expect(tostring(Color)).toBe("Color")
		expect(tostring(Shape)).toBe("Shape")
		expect(tostring(ScalaEnum.define("two words", { "A" }))).toBe("two words")
	end)
end)

describe("ScalaEnum singleton cases", function()
	it("should be frozen", function()
		expect(table.isfrozen(Color.Red)).toBe(true)
		expect(table.isfrozen(Shape.Empty)).toBe(true)
		expect(function()
			Color.Red.value = 1
		end).toThrow()
	end)

	it("should be case objects", function()
		expect(CaseClass.isCaseClass(Color.Red)).toBe(true)
		expect(Color.Red:ProductArity()).toBe(0)
		expect(Color.Red:ProductPrefix()).toBe("Red")
		expect(Color.Red:ProductElementNames()).toEqual({})
		expect(Color.Red:ToTuple().n).toBe(0)
		expect(Color.Red:ToTable()).toEqual({})
		expect(Color.Red.Copy).toBeNil()
		expect(Color.Red.GetCompanion).toBeNil()
	end)

	it("should be the same value however they are reached", function()
		expect(rawequal(Color.Red, Color.valueOf("Red"))).toBe(true)
		expect(rawequal(Color.Red, Color.fromOrdinal(1))).toBe(true)
		expect(rawequal(Color.Red, Color.values()[1])).toBe(true)
	end)

	it("should work as the keys of a table", function()
		local names = { [Color.Red] = "red", [Color.Green] = "green" }

		expect(names[Color.valueOf("Red")]).toBe("red")
		expect(names[Color.fromOrdinal(2)]).toBe("green")
		expect(names[Color.Blue]).toBeNil()
	end)
end)

describe("ScalaEnum class cases", function()
	it("should construct frozen instances that hold the fields by name", function()
		local rectangle = Shape.Rectangle.new(2, 3)

		expect(rectangle.width).toBe(2)
		expect(rectangle.height).toBe(3)
		expect(table.isfrozen(rectangle)).toBe(true)
		expect(CaseClass.isCaseClass(rectangle)).toBe(true)
		expect(function()
			rectangle.width = 5
		end).toThrow()
	end)

	it("should give the instances what the instances of a case class have", function()
		local rectangle = Shape.Rectangle.new(2, 3)

		expect(rectangle:ProductArity()).toBe(2)
		expect(rectangle:ProductElement(2)).toBe(3)
		expect(rectangle:ProductElementName(1)).toBe("width")
		expect(rectangle:ProductElementNames()).toEqual({ "width", "height" })
		expect(rectangle:ProductPrefix()).toBe("Rectangle")
		expect(rectangle:ToTuple().n).toBe(2)
		expect(rectangle:ToTable()).toEqual({ width = 2, height = 3 })
		expect(rawequal(rectangle:GetCompanion(), Shape.Rectangle)).toBe(true)
		expect(rectangle:Copy({ height = 5 }) == Shape.Rectangle.new(2, 5)).toBe(true)
	end)

	it("should keep a copy a value of the enum", function()
		local copy = Shape.Rectangle.new(2, 3):Copy({ width = 4 })
		local area = copy:Match({
			Rectangle = function(width: number, height: number)
				return width * height
			end,
			_ = noop,
		})

		expect(Shape.isInstance(copy)).toBe(true)
		expect(copy:CaseName()).toBe("Rectangle")
		expect(area).toBe(12)
	end)

	it("should construct, take apart and recognise the instances through the companion", function()
		local circle = Shape.Circle.fromTable({ radius = 2 })

		expect(circle == Shape.Circle.new(2)).toBe(true)
		expect(Shape.Circle.unapply(circle)).toBe(2)
		expect(Shape.Circle.isInstance(circle)).toBe(true)
		expect(Shape.Circle.isInstance(Shape.Rectangle.new(2, 3))).toBe(false)
		expect(Shape.Circle.isInstance(Shape.Empty)).toBe(false)
	end)

	it("should check the number of fields", function()
		expect(function()
			Shape.Rectangle.new(2)
		end).toThrow("[Rectangle.new] - expected 2 arguments, got 1")
		expect(function()
			Event.Tick.new(1)
		end).toThrow("[Tick.new] - expected 0 arguments, got 1")
	end)
end)

describe("ScalaEnum types", function()
	it("should type an enum of singleton cases with the documented pattern", function()
		local earth: Planet = Planet.Earth
		local all: { Planet } = Planet.values()
		local found: Planet = Planet.valueOf("Venus")
		local first: Planet = Planet.fromOrdinal(1)
		local ordinal: number = earth:Ordinal()
		local caseName: string = earth:CaseName()
		local description: string = earth:Describe()
		local caseNames: { string } = Planet.cases()
		local isPlanet: boolean = Planet.isInstance(earth)
		local size: number = earth:Match({
			Mercury = function()
				return 1
			end,
			Venus = function()
				return 2
			end,
			Earth = function()
				return 3
			end,
		})

		expect(all).toHaveLength(3)
		expect(found == Planet.Venus).toBe(true)
		expect(first == Planet.Mercury).toBe(true)
		expect(ordinal).toBe(3)
		expect(caseName).toBe("Earth")
		expect(description).toBe("Earth is planet 3")
		expect(caseNames).toEqual({ "Mercury", "Venus", "Earth" })
		expect(isPlanet).toBe(true)
		expect(size).toBe(3)
		expect(Planet.Name).toBe("Planet")
		expect(all[2]:Describe()).toBe("Venus is planet 2")
	end)

	it("should type the class cases with the documented pattern", function()
		local word: Word = Token.Word.new("hello")
		local space: Space = Token.Space.new(3)
		local indent: Indent = Token.Indent.new(2, 4)
		local text: string = word.text
		local count: number = space.count
		local longer: Word = word:Copy({ text = "hello there" })
		local unapplied: string = Token.Word.unapply(word)
		local depth: number, size: number = Token.Indent.unapply(indent)
		local tokens: { Token } = { word, space, indent, Token.End }

		local width = 0
		for _, token in tokens do
			width += token:Width()
		end

		expect(text).toBe("hello")
		expect(count).toBe(3)
		expect(longer.text).toBe("hello there")
		expect(longer:Width()).toBe(11)
		expect(unapplied).toBe("hello")
		expect(depth).toBe(2)
		expect(size).toBe(4)
		expect(indent.depth * indent.size).toBe(8)
		expect(width).toBe(16)
		expect(rawequal(word:GetCompanion(), Token.Word)).toBe(true)
		expect(Token.isInstance(longer)).toBe(true)
		expect(Token.End:Ordinal()).toBe(4)
		expect(Token.End:Width()).toBe(0)
	end)

	it("should type a function that takes any value of the enum", function()
		local function describeToken(token: Token): string
			return string.format("%s of width %d", token:CaseName(), token:Width())
		end

		expect(describeToken(Token.Word.new("hi"))).toBe("Word of width 2")
		expect(describeToken(Token.Indent.new(2, 4))).toBe("Indent of width 8")
		expect(describeToken(Token.End)).toBe("End of width 0")
	end)

	it("should type handlers that are called for what they do and return nothing", function()
		local visited: { string } = {}
		local function visit(token: Token)
			token:Match({
				Word = function(text: string)
					table.insert(visited, text)
				end,
				_ = function(other: Token)
					table.insert(visited, other:CaseName())
				end,
			})
		end

		visit(Token.Word.new("hi"))
		visit(Token.Space.new(2))
		visit(Token.End)

		expect(visited).toEqual({ "hi", "Space", "End" })
	end)
end)
