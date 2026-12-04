--!strict
--[[
	@class CaseClass.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local Jest = require("Jest")
local Option = require("Option")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local RESERVED_WORDS = {
	"and",
	"break",
	"do",
	"else",
	"elseif",
	"end",
	"false",
	"for",
	"function",
	"if",
	"in",
	"local",
	"nil",
	"not",
	"or",
	"repeat",
	"return",
	"then",
	"true",
	"until",
	"while",
}

local PRODUCT_METHOD_NAMES = {
	"ProductArity",
	"ProductElement",
	"ProductElementName",
	"ProductElementNames",
	"ProductPrefix",
	"ToTuple",
	"ToTable",
}

local INSTANCE_METHOD_NAMES = { "Copy", "GetCompanion" }

local DEFINABLE_METAMETHODS = {
	"__add",
	"__sub",
	"__mul",
	"__div",
	"__idiv",
	"__mod",
	"__pow",
	"__unm",
	"__concat",
	"__lt",
	"__le",
	"__len",
	"__call",
	"__iter",
	"__tostring",
}

local OWNED_METAMETHODS = { "__eq", "__index", "__newindex", "__metatable", "__mode", "__gc", "__unknown" }

local function noop() end

local function countKeys(value: any): number
	local count = 0
	for _ in next, value do
		count += 1
	end

	return count
end

local Point = CaseClass.define("Point", { "x", "y" })
local Unit = CaseClass.define("Unit", {})
local Box = CaseClass.define("Box", { "content" })
local Idle = CaseClass.object("Idle")

type Vector = CaseClass.Instance<Vector> & {
	x: number,
	y: number,
	Length: (self: Vector) -> number,
	Plus: (self: Vector, other: Vector) -> Vector,
}

local Vector: CaseClass.Companion<Vector, (number, number)>
Vector = CaseClass.define("Vector", { "x", "y" }, {
	Length = function(self: Vector): number
		return math.sqrt(self.x ^ 2 + self.y ^ 2)
	end,
	Plus = function(self: Vector, other: Vector): Vector
		return Vector.new(self.x + other.x, self.y + other.y)
	end,
}) :: CaseClass.Companion<Vector, (number, number)>

type Size = CaseClass.Instance<Size> & { width: number, height: number }

type Loose = CaseClass.Instance & { width: number, height: number }

local Size = CaseClass.define("Size", { "width", "height" }) :: CaseClass.Companion<Size>

type Origin = CaseClass.Product & {
	Describe: (self: Origin) -> string,
}

local Origin = CaseClass.object("Origin", {
	Describe = function(self: Origin): string
		return string.format("the %s", self:ProductPrefix())
	end,
}) :: Origin

describe("CaseClass.define(name, fieldNames, methods)", function()
	it("should return the companion of a new class", function()
		local Item = CaseClass.define("Item", { "name", "count" })

		expect(CaseClass.isCompanion(Item)).toBe(true)
		expect(Item.Name).toBe("Item")
		expect(Item.Arity).toBe(2)
		expect(Item.FieldNames).toEqual({ "name", "count" })
		expect(tostring(Item.new("Sword", 2))).toBe("Item(Sword, 2)")
	end)

	it("should define a class with no fields", function()
		local Empty = CaseClass.define("Empty", {})

		expect(Empty.Arity).toBe(0)
		expect(Empty.FieldNames).toEqual({})
		expect(tostring(Empty.new())).toBe("Empty()")
	end)

	it("should accept any identifier that does not start with an underscore as a field name", function()
		local Names = CaseClass.define("Names", { "a", "maxHealth", "x1", "snake_case", "Z", "continue", "type" })
		local names = Names.new(1, 2, 3, 4, 5, 6, 7)

		expect(names.a).toBe(1)
		expect(names.maxHealth).toBe(2)
		expect(names.x1).toBe(3)
		expect(names.snake_case).toBe(4)
		expect(names.Z).toBe(5)
		expect(names.continue).toBe(6)
		expect(names.type).toBe(7)
	end)

	it("should accept the names of the companion's members as field names", function()
		local fieldNames = { "new", "fromTable", "unapply", "isInstance", "Name", "FieldNames", "Arity", "ClassName" }
		local Odd = CaseClass.define("Odd", fieldNames)
		local odd = Odd.new(1, 2, 3, 4, 5, 6, 7, 8)
		local unset = Odd.new(nil, nil, nil, nil, nil, nil, nil, nil)

		for index, fieldName in fieldNames do
			expect(odd[fieldName]).toBe(index)
			expect(unset[fieldName]).toBeNil()
		end
		expect(Odd.Name).toBe("Odd")
		expect(Odd.Arity).toBe(8)
	end)

	it("should give the instances the methods", function()
		local received: { any } = {}
		local Counter = CaseClass.define("Counter", { "count" }, {
			Add = function(self: any, amount: number, label: string)
				table.insert(received, self)
				table.insert(received, amount)
				table.insert(received, label)

				return self.count + amount, label
			end,
		})
		local counter = Counter.new(1)
		local sum, label = counter:Add(2, "two")

		expect(sum).toBe(3)
		expect(label).toBe("two")
		expect(rawequal(received[1], counter)).toBe(true)
		expect(received[2]).toBe(2)
		expect(received[3]).toBe("two")
	end)

	it("should let methods call each other, private ones included", function()
		local Circle = CaseClass.define("Circle", { "radius" }, {
			Area = function(self: any): number
				return math.pi * self:_squared()
			end,
			_squared = function(self: any): number
				return self.radius ^ 2
			end,
			Describe = function(self: any): string
				return string.format("%s of area %.2f", self:ProductPrefix(), self:Area())
			end,
		})

		expect(Circle.new(2):Area()).toBeCloseTo(4 * math.pi, 10)
		expect(Circle.new(1):Describe()).toBe("Circle of area 3.14")
	end)

	it("should define a different class each time", function()
		local First = CaseClass.define("Same", { "value" })
		local Second = CaseClass.define("Same", { "value" })

		expect(rawequal(First, Second)).toBe(false)
		expect(First.new(1) == Second.new(1)).toBe(false)
		expect(First.isInstance(Second.new(1))).toBe(false)
		expect(First.new(1) == First.new(1)).toBe(true)
	end)

	it("should not be affected by later changes to its arguments", function()
		local fieldNames = { "x", "y" }
		local methods: { [string]: any } = {
			Sum = function(self: any): number
				return self.x + self.y
			end,
		}
		local Pair = CaseClass.define("Pair", fieldNames, methods)

		fieldNames[1] = "changed"
		table.insert(fieldNames, "z")
		methods.Sum = function(_self: any): number
			return 0
		end
		methods.Extra = noop

		local pair = Pair.new(1, 2)

		expect(Pair.FieldNames).toEqual({ "x", "y" })
		expect(Pair.Arity).toBe(2)
		expect(pair.x).toBe(1)
		expect(pair:Sum()).toBe(3)
		expect(pair.Extra).toBeNil()
	end)

	it("should accept arguments that are frozen", function()
		local Frozen = CaseClass.define(
			"Frozen",
			table.freeze({ "x", "y" }),
			table.freeze({
				Sum = function(self: any): number
					return self.x + self.y
				end,
			})
		)

		expect(Frozen.new(1, 2):Sum()).toBe(3)
		expect(Frozen.FieldNames).toEqual({ "x", "y" })
	end)

	it("should freeze everything it makes", function()
		local Pair = CaseClass.define("Pair", { "x", "y" }, { Method = noop })
		local class = getmetatable(Pair.new(1, 2))

		expect(table.isfrozen(Pair :: any)).toBe(true)
		expect(table.isfrozen(Pair.FieldNames)).toBe(true)
		expect(table.isfrozen(class)).toBe(true)
		expect(table.isfrozen(class.__index)).toBe(true)
		expect(function()
			(Pair :: any).new = noop
		end).toThrow()
		expect(function()
			class.__index.Method = nil
		end).toThrow()
	end)

	it("should freeze every table that the instances share", function()
		local Pair = CaseClass.define("Pair", { "x", "y" }, { Method = noop })
		local shared = 0

		for _, value in getmetatable(Pair.new(1, 2)) do
			if type(value) == "table" then
				shared += 1
				expect(table.isfrozen(value)).toBe(true)
			end
		end
		expect(shared).toBeGreaterThanOrEqual(3)
	end)

	it("should only give the instances the methods that the table itself holds", function()
		local inherited = {
			Inherited = function(_self: any): string
				return "inherited"
			end,
		}
		local methods = setmetatable({
			Own = function(_self: any): string
				return "own"
			end,
		}, {
			__index = inherited,
			__iter = function()
				return next, inherited
			end,
		})
		local Mixed = CaseClass.define("Mixed", { "x" }, methods :: any)
		local mixed = Mixed.new(1)

		expect(mixed:Own()).toBe("own")
		expect(mixed.Inherited).toBeNil()
	end)

	it("should keep what it knows about the class apart from the methods", function()
		local Shadow = CaseClass.define("Shadow", { "x", "y" }, {
			_name = function(_self: any): string
				return "name"
			end,
			_arity = function(_self: any): number
				return 99
			end,
			_fieldNames = noop,
			_fieldIndexes = noop,
			_companion = noop,
		})
		local shadow = Shadow.new(1, 2)

		expect(shadow:_name()).toBe("name")
		expect(shadow:_arity()).toBe(99)
		expect(tostring(shadow)).toBe("Shadow(1, 2)")
		expect(shadow:ProductPrefix()).toBe("Shadow")
		expect(shadow:ProductArity()).toBe(2)
		expect(shadow:ProductElementNames()).toEqual({ "x", "y" })
		expect(rawequal(shadow:GetCompanion(), Shadow)).toBe(true)
		expect(shadow:Copy({ y = 3 }) == Shadow.new(1, 3)).toBe(true)
		expect(select("#", Shadow.unapply(shadow))).toBe(2)
	end)

	it("should reject a name that is not a string", function()
		expect(function()
			CaseClass.define(nil :: any, { "x" })
		end).toThrow("Bad name")
		expect(function()
			CaseClass.define(5 :: any, { "x" })
		end).toThrow("Bad name")
	end)

	it("should reject field names that are not a plain array", function()
		expect(function()
			CaseClass.define("Bad", nil :: any)
		end).toThrow("Bad fieldNames")
		expect(function()
			CaseClass.define("Bad", "x" :: any)
		end).toThrow("Bad fieldNames")
		expect(function()
			CaseClass.define("Bad", { x = "number", y = "number" } :: any)
		end).toThrow("Bad fieldNames")
		expect(function()
			CaseClass.define("Bad", { "x", y = "z" } :: any)
		end).toThrow("Bad fieldNames")
		expect(function()
			local withHole: { any } = { "x", nil, "z" }
			CaseClass.define("Bad", withHole)
		end).toThrow("Bad fieldNames")
		expect(function()
			CaseClass.define("Bad", setmetatable({ "x" }, {}) :: any)
		end).toThrow("Bad fieldNames")
		expect(function()
			CaseClass.define("Bad", Tuple.new("x", "y") :: any)
		end).toThrow("Bad fieldNames")
	end)

	it("should reject methods that are not a table", function()
		expect(function()
			CaseClass.define("Bad", { "x" }, noop :: any)
		end).toThrow("Bad methods")
		expect(function()
			CaseClass.define("Bad", { "x" }, "Length" :: any)
		end).toThrow("Bad methods")
	end)

	it("should reject a field name that is not a string", function()
		expect(function()
			local mixed: { any } = { "x", 5 }
			CaseClass.define("Bad", mixed)
		end).toThrow("[CaseClass.define] - field name of Bad is not a string: 5")
		expect(function()
			CaseClass.define("Bad", { true } :: any)
		end).toThrow("[CaseClass.define] - field name of Bad is not a string: true")
	end)

	it("should show a field name that is a tuple in parentheses in the error", function()
		expect(function()
			CaseClass.define("Bad", { Tuple.new(1, "a") } :: any)
		end).toThrow("[CaseClass.define] - field name of Bad is not a string: (1, a)")
	end)

	it("should reject a field name that is not an identifier", function()
		for _, fieldName in { "", "1x", "x y", "x-y", "x.y", "x\n", " x", "caf\u{E9}" } do
			expect(function()
				CaseClass.define("Bad", { fieldName })
			end).toThrow("[CaseClass.define] - field name of Bad is not an identifier: " .. fieldName)
		end
	end)

	it("should reject a field name that starts with an underscore", function()
		expect(function()
			CaseClass.define("Bad", { "x", "_y" })
		end).toThrow("[CaseClass.define] - field name of Bad starts with an underscore: _y")
		expect(function()
			CaseClass.define("Bad", { "_" })
		end).toThrow("[CaseClass.define] - field name of Bad starts with an underscore: _")
		expect(function()
			CaseClass.define("Bad", { "__index" })
		end).toThrow("[CaseClass.define] - field name of Bad starts with an underscore: __index")
	end)

	it("should reject a field name that is a reserved word", function()
		for _, word in RESERVED_WORDS do
			expect(function()
				CaseClass.define("Bad", { word })
			end).toThrow("[CaseClass.define] - field name of Bad is a reserved word: " .. word)
		end
	end)

	it("should reject a field name that is used twice", function()
		expect(function()
			CaseClass.define("Bad", { "x", "y", "x" })
		end).toThrow("[CaseClass.define] - field name of Bad is not unique: x")
	end)

	it("should reject a field name that is the name of a method", function()
		for _, methodName in PRODUCT_METHOD_NAMES do
			expect(function()
				CaseClass.define("Bad", { methodName })
			end).toThrow("[CaseClass.define] - field name of Bad is also a method name: " .. methodName)
		end
		for _, methodName in INSTANCE_METHOD_NAMES do
			expect(function()
				CaseClass.define("Bad", { methodName })
			end).toThrow("[CaseClass.define] - field name of Bad is also a method name: " .. methodName)
		end
		expect(function()
			CaseClass.define("Bad", { "x", "Length" }, { Length = noop })
		end).toThrow("[CaseClass.define] - field name of Bad is also a method name: Length")
	end)

	it("should report the first bad field name", function()
		expect(function()
			CaseClass.define("Bad", { "ok", "1x", "_y", "ok" })
		end).toThrow("[CaseClass.define] - field name of Bad is not an identifier: 1x")
	end)

	it("should reject a method name that is not a string", function()
		expect(function()
			CaseClass.define("Bad", { "x" }, { noop } :: any)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: 1")
	end)

	it("should show a method name that is a tuple in parentheses in the error", function()
		expect(function()
			CaseClass.define("Bad", { "x" }, { [Tuple.new(1, "a")] = noop } :: any)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: (1, a)")
	end)

	it("should report the first method name that is not a string in alphabetical order", function()
		local numbersAndBoolean: { [any]: any } = { [10] = noop, [9] = noop, [true] = noop }
		local booleanAndName: { [any]: any } = { [true] = noop, Alpha = 5 }

		expect(function()
			CaseClass.define("Bad", { "x" }, { [1.5] = noop, [0.5] = noop } :: any)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: 0.5")
		expect(function()
			CaseClass.define("Bad", { "x" }, { [0.5] = noop, [1.5] = noop } :: any)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: 0.5")
		expect(function()
			CaseClass.define("Bad", { "x" }, numbersAndBoolean)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: 10")
		expect(function()
			CaseClass.define("Bad", { "x" }, booleanAndName)
		end).toThrow("[CaseClass.define] - method name of Bad is not a string: true")
	end)

	it("should reject a method that is not a function", function()
		expect(function()
			CaseClass.define("Bad", { "x" }, { Length = 5 })
		end).toThrow("[CaseClass.define] - method of Bad is not a function: Length")
		expect(function()
			CaseClass.define("Bad", { "x" }, { Callable = setmetatable({}, { __call = noop }) })
		end).toThrow("[CaseClass.define] - method of Bad is not a function: Callable")
	end)

	it("should reject a method that would replace one of its own", function()
		for _, methodName in PRODUCT_METHOD_NAMES do
			expect(function()
				CaseClass.define("Bad", { "x" }, { [methodName] = noop })
			end).toThrow("[CaseClass.define] - method name of Bad is reserved: " .. methodName)
		end
		for _, methodName in INSTANCE_METHOD_NAMES do
			expect(function()
				CaseClass.define("Bad", { "x" }, { [methodName] = noop })
			end).toThrow("[CaseClass.define] - method name of Bad is reserved: " .. methodName)
		end
	end)

	it("should report the first bad method in alphabetical order", function()
		expect(function()
			CaseClass.define("Bad", { "x" }, { Zeta = 1, Alpha = 2, Middle = 3, Copy = noop, Fine = noop })
		end).toThrow("[CaseClass.define] - method of Bad is not a function: Alpha")
	end)

	it("should check the methods before the field names", function()
		expect(function()
			CaseClass.define("Bad", { "1x" }, { ToTable = noop })
		end).toThrow("[CaseClass.define] - method name of Bad is reserved: ToTable")
	end)

	it("should install the metamethods a class may define", function()
		local Money
		Money = CaseClass.define("Money", { "amount" }, {
			__add = function(self: any, other: any)
				return Money.new(self.amount + other.amount)
			end,
			__sub = function(self: any, other: any)
				return Money.new(self.amount - other.amount)
			end,
			__mul = function(self: any, factor: number)
				return Money.new(self.amount * factor)
			end,
			__div = function(self: any, divisor: number)
				return Money.new(self.amount / divisor)
			end,
			__idiv = function(self: any, divisor: number)
				return Money.new(self.amount // divisor)
			end,
			__mod = function(self: any, divisor: number)
				return Money.new(self.amount % divisor)
			end,
			__pow = function(self: any, exponent: number)
				return Money.new(self.amount ^ exponent)
			end,
			__unm = function(self: any)
				return Money.new(-self.amount)
			end,
			__concat = function(self: any, suffix: string)
				return string.format("%d%s", self.amount, suffix)
			end,
			__lt = function(self: any, other: any)
				return self.amount < other.amount
			end,
			__le = function(self: any, other: any)
				return self.amount <= other.amount
			end,
			__len = function(self: any)
				return self.amount
			end,
			__call = function(self: any, bonus: number)
				return self.amount + bonus
			end,
			__iter = function(self: any)
				return next, { self.amount, self.amount * 2 }
			end,
		})
		local seven = Money.new(7)
		local two = Money.new(2)

		expect(seven + two == Money.new(9)).toBe(true)
		expect(seven - two == Money.new(5)).toBe(true)
		expect(seven * 2 == Money.new(14)).toBe(true)
		expect(seven / 2 == Money.new(3.5)).toBe(true)
		expect(seven // 2 == Money.new(3)).toBe(true)
		expect(seven % 2 == Money.new(1)).toBe(true)
		expect(seven ^ 2 == Money.new(49)).toBe(true)
		expect(-seven == Money.new(-7)).toBe(true)
		expect(seven .. " coins").toBe("7 coins")
		expect(two < seven).toBe(true)
		expect(seven < two).toBe(false)
		expect(seven <= Money.new(7)).toBe(true)
		expect(#seven).toBe(7)
		expect(seven(3)).toBe(10)

		local seen = {}
		for _, value in seven do
			table.insert(seen, value)
		end
		expect(seen).toEqual({ 7, 14 })
		expect(tostring(seven)).toBe("Money(7)")
	end)

	it("should let a class print itself with __tostring", function()
		local Coins = CaseClass.define("Coins", { "amount" }, {
			__tostring = function(self: any): string
				return string.format("%d coins", self.amount)
			end,
		})

		expect(tostring(Coins.new(3))).toBe("3 coins")
		expect(Coins.new(3):ProductPrefix()).toBe("Coins")
		expect(Coins.new(3) == Coins.new(3)).toBe(true)
	end)

	it("should accept every metamethod it lists", function()
		for _, metamethod in DEFINABLE_METAMETHODS do
			local Defined = CaseClass.define("Defined", { "x" }, { [metamethod] = noop })

			expect(rawget(getmetatable(Defined.new(1)), metamethod)).toBe(noop)
		end
	end)

	it("should not make a metamethod callable by its name", function()
		local Money = CaseClass.define("Money", { "amount" }, { __add = noop })

		expect(Money.new(1).__add).toBeNil()
	end)

	it("should reject the metamethods that belong to the case class", function()
		for _, metamethod in OWNED_METAMETHODS do
			expect(function()
				CaseClass.define("Bad", { "x" }, { [metamethod] = noop })
			end).toThrow("[CaseClass.define] - metamethod of Bad cannot be defined: " .. metamethod)
		end
	end)
end)

describe("CaseClass.object(name, methods)", function()
	it("should be a frozen value that prints as its name", function()
		expect(tostring(Idle)).toBe("Idle")
		expect(table.isfrozen(Idle)).toBe(true)
		expect(table.isfrozen(Origin :: any)).toBe(true)
		expect(table.isfrozen(getmetatable(Idle))).toBe(true)
		expect(table.isfrozen(getmetatable(Idle).__index)).toBe(true)
		expect(function()
			Idle.state = "busy"
		end).toThrow()
	end)

	it("should be equal only to itself", function()
		local other = CaseClass.object("Idle")
		local plain = {}

		expect(Idle == Idle).toBe(true)
		expect(Idle == other).toBe(false)
		expect(Idle == "Idle").toBe(false)
		expect(Idle == Unit.new()).toBe(false)
		expect(Idle == plain).toBe(false)
	end)

	it("should be compared by identity, without an equality metamethod", function()
		expect(rawget(getmetatable(Idle), "__eq")).toBeNil()
	end)

	it("should have no fields", function()
		expect(Idle:ProductArity()).toBe(0)
		expect(Idle:ProductPrefix()).toBe("Idle")
		expect(Idle:ProductElementNames()).toEqual({})
		expect(Idle:ToTable()).toEqual({})
		expect(Idle:ToTuple().n).toBe(0)
		expect(function()
			Idle:ProductElement(1)
		end).toThrow("[Idle.ProductElement] - index out of bounds: 1")
		expect(function()
			Idle:ProductElementName(1)
		end).toThrow("[Idle.ProductElementName] - index out of bounds: 1")
	end)

	it("should have its methods", function()
		local received
		local Clock = CaseClass.object("Clock", {
			Add = function(self: any, amount: number): number
				received = self
				return amount + 1
			end,
		})

		expect(Clock:Add(1)).toBe(2)
		expect(rawequal(received, Clock)).toBe(true)
		expect(Origin:Describe()).toBe("the Origin")
	end)

	it("should have no Copy and no companion", function()
		expect(Idle.Copy).toBeNil()
		expect(Idle.GetCompanion).toBeNil()
		expect(CaseClass.isCompanion(Idle)).toBe(false)
	end)

	it("should accept the metamethods a class may define", function()
		local Loud = CaseClass.object("Loud", {
			__tostring = function(_self: any): string
				return "LOUD"
			end,
			__len = function(_self: any): number
				return 4
			end,
		})

		expect(tostring(Loud)).toBe("LOUD")
		expect(#Loud).toBe(4)
		expect(Loud:ProductPrefix()).toBe("Loud")
	end)

	it("should reject a name that is not a string", function()
		expect(function()
			CaseClass.object(nil :: any)
		end).toThrow("Bad name")
		expect(function()
			CaseClass.object({} :: any)
		end).toThrow("Bad name")
	end)

	it("should reject methods that are not a table", function()
		expect(function()
			CaseClass.object("Bad", noop :: any)
		end).toThrow("Bad methods")
	end)

	it("should check its methods the way define does", function()
		expect(function()
			CaseClass.object("Bad", { noop } :: any)
		end).toThrow("[CaseClass.object] - method name of Bad is not a string: 1")
		expect(function()
			CaseClass.object("Bad", { Describe = "text" })
		end).toThrow("[CaseClass.object] - method of Bad is not a function: Describe")
		for _, methodName in PRODUCT_METHOD_NAMES do
			expect(function()
				CaseClass.object("Bad", { [methodName] = noop })
			end).toThrow("[CaseClass.object] - method name of Bad is reserved: " .. methodName)
		end
		for _, methodName in INSTANCE_METHOD_NAMES do
			expect(function()
				CaseClass.object("Bad", { [methodName] = noop })
			end).toThrow("[CaseClass.object] - method name of Bad is reserved: " .. methodName)
		end
		for _, metamethod in OWNED_METAMETHODS do
			expect(function()
				CaseClass.object("Bad", { [metamethod] = noop })
			end).toThrow("[CaseClass.object] - metamethod of Bad cannot be defined: " .. metamethod)
		end
	end)
end)

describe("CaseClass.isCaseClass(value)", function()
	it("should accept instances of any case class", function()
		expect(CaseClass.isCaseClass(Point.new(1, 2))).toBe(true)
		expect(CaseClass.isCaseClass(Unit.new())).toBe(true)
		expect(CaseClass.isCaseClass(Vector.new(1, 2))).toBe(true)
		expect(CaseClass.isCaseClass(Point.new(nil, nil))).toBe(true)
	end)

	it("should accept case objects", function()
		expect(CaseClass.isCaseClass(Idle)).toBe(true)
		expect(CaseClass.isCaseClass(Origin)).toBe(true)
	end)

	it("should reject other values", function()
		expect(CaseClass.isCaseClass(nil)).toBe(false)
		expect(CaseClass.isCaseClass(1)).toBe(false)
		expect(CaseClass.isCaseClass("Point")).toBe(false)
		expect(CaseClass.isCaseClass(noop)).toBe(false)
		expect(CaseClass.isCaseClass({})).toBe(false)
		expect(CaseClass.isCaseClass({ x = 1, y = 2 })).toBe(false)
		expect(CaseClass.isCaseClass(Point)).toBe(false)
		expect(CaseClass.isCaseClass(Tuple.new(1, 2))).toBe(false)
		expect(CaseClass.isCaseClass(Option.some(1))).toBe(false)
	end)

	it("should not read the keys of a value that guards them", function()
		local guarded = setmetatable({}, {
			__index = function(_self: any, key: any)
				error(string.format("%s is not a member", tostring(key)))
			end,
		})

		expect(CaseClass.isCaseClass(guarded)).toBe(false)
	end)
end)

describe("CaseClass.isCompanion(value)", function()
	it("should accept companions", function()
		expect(CaseClass.isCompanion(Point)).toBe(true)
		expect(CaseClass.isCompanion(Unit)).toBe(true)
		expect(CaseClass.isCompanion(Vector)).toBe(true)
		expect(CaseClass.isCompanion(Point.new(1, 2):GetCompanion())).toBe(true)
	end)

	it("should reject other values", function()
		expect(CaseClass.isCompanion(nil)).toBe(false)
		expect(CaseClass.isCompanion(1)).toBe(false)
		expect(CaseClass.isCompanion("Point")).toBe(false)
		expect(CaseClass.isCompanion(noop)).toBe(false)
		expect(CaseClass.isCompanion({})).toBe(false)
		expect(CaseClass.isCompanion({ new = noop })).toBe(false)
		expect(CaseClass.isCompanion(Point.new(1, 2))).toBe(false)
		expect(CaseClass.isCompanion(Idle)).toBe(false)
		expect(CaseClass.isCompanion(CaseClass)).toBe(false)
		expect(CaseClass.isCompanion(Option)).toBe(false)
		expect(CaseClass.isCompanion(Tuple)).toBe(false)
	end)

	it("should not read the keys of a value that guards them", function()
		local guarded = setmetatable({}, {
			__index = function(_self: any, key: any)
				error(string.format("%s is not a member", tostring(key)))
			end,
		})

		expect(CaseClass.isCompanion(guarded)).toBe(false)
	end)
end)

describe("CaseClass:Copy(changes)", function()
	it("should replace the fields that are named", function()
		local point = Point.new(1, 2)

		expect(point:Copy({ y = 5 }) == Point.new(1, 5)).toBe(true)
		expect(point:Copy({ x = 7 }) == Point.new(7, 2)).toBe(true)
		expect(point:Copy({ x = 7, y = 5 }) == Point.new(7, 5)).toBe(true)
	end)

	it("should leave the instance unchanged", function()
		local point = Point.new(1, 2)
		local copy = point:Copy({ y = 5 })

		expect(rawequal(copy, point)).toBe(false)
		expect(point.x).toBe(1)
		expect(point.y).toBe(2)
		expect(point == Point.new(1, 2)).toBe(true)
	end)

	it("should return a frozen instance of the same class", function()
		local copy = Vector.new(3, 4):Copy({ x = 0 })

		expect(Vector.isInstance(copy)).toBe(true)
		expect(table.isfrozen(copy :: any)).toBe(true)
		expect(copy:Length()).toBe(4)
		expect(rawequal(copy:GetCompanion(), Vector)).toBe(true)
	end)

	it("should set a field to false", function()
		local copy = Point.new(1, 2):Copy({ y = false })

		expect(copy.y).toBe(false)
		expect(copy == Point.new(1, false)).toBe(true)
	end)

	it("should set a field to NaN", function()
		local copy = Point.new(1, 2):Copy({ y = 0 / 0 })

		expect(copy.x).toBe(1)
		expect(copy.y).toBeNan()
	end)

	it("should give a field that holds nil a value", function()
		expect(Point.new(1, nil):Copy({ y = 2 }) == Point.new(1, 2)).toBe(true)
	end)

	it("should not be able to set a field to nil", function()
		local point = Point.new(1, 2)

		expect(point:Copy({ y = nil }) == Point.new(1, 2)).toBe(true)
		expect(point:Copy({ x = 9, y = nil }) == Point.new(9, 2)).toBe(true)
	end)

	it("should return the instance itself when there is nothing to change", function()
		local point = Point.new(1, 2)

		expect(rawequal(point:Copy(), point)).toBe(true)
		expect(rawequal(point:Copy(nil), point)).toBe(true)
		expect(rawequal(point:Copy({}), point)).toBe(true)
	end)

	it("should keep a value that is equal to the one it replaces", function()
		local point = Point.new(1, 2)

		expect(point:Copy({ x = 1 }) == point).toBe(true)
	end)

	it("should take the new value even when it equals the old one", function()
		local first = Option.some(1)
		local second = Option.some(1)
		local copy = Box.new(first):Copy({ content = second })

		expect(rawequal(copy.content, second)).toBe(true)
	end)

	it("should reject names that are not fields", function()
		local point = Point.new(1, 2)

		expect(function()
			point:Copy({ z = 3 })
		end).toThrow("[Point.Copy] - not a field of Point: z")
		expect(function()
			point:Copy({ x = 5, z = 3, w = 4 })
		end).toThrow("[Point.Copy] - not a field of Point: w, z")
		expect(function()
			point:Copy({ 5 } :: any)
		end).toThrow("[Point.Copy] - not a field of Point: 1")
		expect(function()
			point:Copy({ Copy = noop })
		end).toThrow("[Point.Copy] - not a field of Point: Copy")
		expect(point == Point.new(1, 2)).toBe(true)
	end)

	it("should show a name that is a tuple in parentheses in the error", function()
		expect(function()
			Point.new(1, 2):Copy({ [Tuple.new(1, "a")] = 3 } :: any)
		end).toThrow("[Point.Copy] - not a field of Point: (1, a)")
	end)

	it("should reject changes that are not a table", function()
		expect(function()
			Point.new(1, 2):Copy(5 :: any)
		end).toThrow("Bad changes")
		expect(function()
			Point.new(1, 2):Copy("y" :: any)
		end).toThrow("Bad changes")
	end)

	it("should read the changes without their metatable", function()
		local point = Point.new(1, 2)
		local inherited = { __index = { y = 5 } }

		expect(rawequal(point:Copy(setmetatable({}, inherited) :: any), point)).toBe(true)
		expect(point:Copy(setmetatable({ x = 3 }, inherited) :: any) == Point.new(3, 2)).toBe(true)
	end)

	it("should list the names that are not fields in alphabetical order", function()
		local point = Point.new(1, 2)

		expect(function()
			point:Copy({ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j" } :: any)
		end).toThrow("[Point.Copy] - not a field of Point: 1, 10, 2, 3, 4, 5, 6, 7, 8, 9")
	end)

	it("should not keep or change the table of changes", function()
		local changes = { y = 5 }
		local copy = Point.new(1, 2):Copy(changes)

		changes.y = 100

		expect(copy.y).toBe(5)
		expect(table.isfrozen(changes)).toBe(false)
		expect(changes).toEqual({ y = 100 })
	end)

	it("should copy an instance of a class with no fields", function()
		local unit = Unit.new()

		expect(rawequal(unit:Copy(), unit)).toBe(true)
		expect(rawequal(unit:Copy({}), unit)).toBe(true)
		expect(function()
			unit:Copy({ x = 1 })
		end).toThrow("[Unit.Copy] - not a field of Unit: x")
	end)

	it("should keep the methods and the metamethods of the class", function()
		local Money = CaseClass.define("Money", { "amount", "currency" }, {
			Double = function(self: any): number
				return self.amount * 2
			end,
			__tostring = function(self: any): string
				return string.format("%d %s", self.amount, self.currency)
			end,
		})
		local copy = Money.new(5, "gold"):Copy({ amount = 7 })

		expect(copy:Double()).toBe(14)
		expect(tostring(copy)).toBe("7 gold")
	end)
end)

describe("CaseClass:ProductArity()", function()
	it("should count the fields", function()
		expect(Point.new(1, 2):ProductArity()).toBe(2)
		expect(Box.new("a"):ProductArity()).toBe(1)
		expect(Unit.new():ProductArity()).toBe(0)
	end)

	it("should count fields that hold nil", function()
		expect(Point.new(nil, nil):ProductArity()).toBe(2)
	end)
end)

describe("CaseClass:ProductElement(index)", function()
	it("should return the field at a position, counting from 1", function()
		local point = Point.new("first", "second")

		expect(point:ProductElement(1)).toBe("first")
		expect(point:ProductElement(2)).toBe("second")
	end)

	it("should return nil for a field that holds nil", function()
		expect(Point.new(1, nil):ProductElement(2)).toBeNil()
	end)

	it("should error for a position that has no field", function()
		local point = Point.new(1, 2)

		expect(function()
			point:ProductElement(0)
		end).toThrow("[Point.ProductElement] - index out of bounds: 0")
		expect(function()
			point:ProductElement(3)
		end).toThrow("[Point.ProductElement] - index out of bounds: 3")
		expect(function()
			point:ProductElement(-1)
		end).toThrow("[Point.ProductElement] - index out of bounds: -1")
		expect(function()
			point:ProductElement(1.5)
		end).toThrow("[Point.ProductElement] - index out of bounds: 1.5")
		expect(function()
			point:ProductElement(0 / 0)
		end).toThrow("[Point.ProductElement] - index out of bounds")
		expect(function()
			point:ProductElement(math.huge)
		end).toThrow("[Point.ProductElement] - index out of bounds: inf")
		expect(function()
			Unit.new():ProductElement(1)
		end).toThrow("[Unit.ProductElement] - index out of bounds: 1")
	end)

	it("should return the value itself", function()
		local content = {}

		expect(rawequal(Box.new(content):ProductElement(1), content)).toBe(true)
		expect(Box.new(false):ProductElement(1)).toBe(false)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			Point.new(1, 2):ProductElement("x" :: any)
		end).toThrow("Bad index")
		expect(function()
			Point.new(1, 2):ProductElement(nil :: any)
		end).toThrow("Bad index")
	end)
end)

describe("CaseClass:ProductElementName(index)", function()
	it("should return the name of the field at a position, counting from 1", function()
		local point = Point.new(1, 2)

		expect(point:ProductElementName(1)).toBe("x")
		expect(point:ProductElementName(2)).toBe("y")
	end)

	it("should name a field that holds nil", function()
		expect(Point.new(nil, nil):ProductElementName(2)).toBe("y")
	end)

	it("should error for a position that has no field", function()
		local point = Point.new(1, 2)

		expect(function()
			point:ProductElementName(0)
		end).toThrow("[Point.ProductElementName] - index out of bounds: 0")
		expect(function()
			point:ProductElementName(3)
		end).toThrow("[Point.ProductElementName] - index out of bounds: 3")
		expect(function()
			point:ProductElementName(1.5)
		end).toThrow("[Point.ProductElementName] - index out of bounds: 1.5")
		expect(function()
			point:ProductElementName(-1)
		end).toThrow("[Point.ProductElementName] - index out of bounds: -1")
		expect(function()
			point:ProductElementName(0 / 0)
		end).toThrow("[Point.ProductElementName] - index out of bounds")
		expect(function()
			point:ProductElementName(math.huge)
		end).toThrow("[Point.ProductElementName] - index out of bounds: inf")
		expect(function()
			Unit.new():ProductElementName(1)
		end).toThrow("[Unit.ProductElementName] - index out of bounds: 1")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			Point.new(1, 2):ProductElementName("x" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("CaseClass:ProductElementNames()", function()
	it("should return the field names in order", function()
		expect(Point.new(1, 2):ProductElementNames()).toEqual({ "x", "y" })
		expect(Point.new(nil, nil):ProductElementNames()).toEqual({ "x", "y" })
		expect(Unit.new():ProductElementNames()).toEqual({})
	end)

	it("should return a new array each time", function()
		local point = Point.new(1, 2)
		local names = point:ProductElementNames()

		expect(rawequal(names, point:ProductElementNames())).toBe(false)
		expect(rawequal(names, Point.FieldNames)).toBe(false)
		expect(table.isfrozen(names)).toBe(false)

		table.insert(names, "z")

		expect(point:ProductElementNames()).toEqual({ "x", "y" })
		expect(Point.FieldNames).toEqual({ "x", "y" })
	end)
end)

describe("CaseClass:ProductPrefix()", function()
	it("should return the name of the class", function()
		expect(Point.new(1, 2):ProductPrefix()).toBe("Point")
		expect(Unit.new():ProductPrefix()).toBe("Unit")
		expect(CaseClass.define("", { "x" }).new(1):ProductPrefix()).toBe("")
	end)
end)

describe("CaseClass:ToTuple()", function()
	it("should hold the fields in order", function()
		local tuple = Point.new(1, "a"):ToTuple()

		expect(Tuple.isTuple(tuple)).toBe(true)
		expect(tuple.n).toBe(2)
		expect((tuple :: any) == Tuple.new(1, "a")).toBe(true)
	end)

	it("should keep the place of a field that holds nil", function()
		local tuple: any = Point.new(nil, 2):ToTuple()

		expect(tuple.n).toBe(2)
		expect(tuple[1]).toBeNil()
		expect(tuple[2]).toBe(2)
		expect(Point.new(nil, nil):ToTuple().n).toBe(2)
	end)

	it("should be empty for a class with no fields", function()
		expect(Unit.new():ToTuple().n).toBe(0)
	end)

	it("should return a new tuple each time", function()
		local point = Point.new(1, 2)

		expect(rawequal(point:ToTuple(), point:ToTuple())).toBe(false)
	end)

	it("should not share the tuple with the instance", function()
		local point = Point.new(1, 2)
		local tuple: any = point:ToTuple()

		tuple[1] = 100
		tuple.n = 5

		expect(point.x).toBe(1)
		expect(point:ProductArity()).toBe(2)
		expect((point:ToTuple() :: any) == Tuple.new(1, 2)).toBe(true)
	end)

	it("should hold the values themselves", function()
		local content = {}
		local tuple: any = Point.new(content, Box.new(1)):ToTuple()

		expect(rawequal(tuple[1], content)).toBe(true)
		expect(tuple[2] == Box.new(1)).toBe(true)
	end)

	it("should give back the fields through unpack", function()
		expect(Point.new(Point.new(3, nil):ToTuple():Unpack()) == Point.new(3, nil)).toBe(true)
	end)
end)

describe("CaseClass:ToTable()", function()
	it("should map the field names to their values", function()
		expect(Point.new(1, 2):ToTable()).toEqual({ x = 1, y = 2 })
		expect(Unit.new():ToTable()).toEqual({})
	end)

	it("should leave out a field that holds nil", function()
		local fields = Point.new(nil, 2):ToTable()

		expect(fields).toEqual({ y = 2 })
		expect(countKeys(fields)).toBe(1)
	end)

	it("should keep a field that holds false", function()
		expect(Point.new(false, 2):ToTable()).toEqual({ x = false, y = 2 })
	end)

	it("should return a new plain table each time", function()
		local point = Point.new(1, 2)
		local fields = point:ToTable()

		expect(getmetatable(fields)).toBeNil()
		expect(table.isfrozen(fields)).toBe(false)
		expect(rawequal(fields, point:ToTable())).toBe(false)

		fields.x = 100
		fields.z = 3

		expect(point.x).toBe(1)
		expect(point:ToTable()).toEqual({ x = 1, y = 2 })
	end)

	it("should not include the methods", function()
		expect(Vector.new(3, 4):ToTable()).toEqual({ x = 3, y = 4 })
	end)

	it("should round trip through fromTable", function()
		local point = Point.new(1, nil)

		expect(Point.fromTable(point:ToTable()) == point).toBe(true)
	end)
end)

describe("CaseClass:GetCompanion()", function()
	it("should return the companion the class was defined with", function()
		expect(rawequal(Point.new(1, 2):GetCompanion(), Point)).toBe(true)
		expect(rawequal(Unit.new():GetCompanion(), Unit)).toBe(true)
		expect(rawequal(Vector.new(1, 2):GetCompanion(), Vector)).toBe(true)
	end)

	it("should construct more instances of the class", function()
		local point = Point.new(1, 2)

		expect(point:GetCompanion().new(3, 4) == Point.new(3, 4)).toBe(true)
	end)
end)

describe("CaseClass equality", function()
	it("should compare by value", function()
		expect(Point.new(1, 2) == Point.new(1, 2)).toBe(true)
		expect(Point.new(1, 2) == Point.new(1, 3)).toBe(false)
		expect(Point.new(1, 2) == Point.new(2, 2)).toBe(false)
		expect(Point.new(1, 2) ~= Point.new(1, 3)).toBe(true)
		expect(Unit.new() == Unit.new()).toBe(true)
	end)

	it("should not equal an instance of another class with the same fields", function()
		expect(Point.new(1, 2) == Vector.new(1, 2)).toBe(false)
		expect(Unit.new() == CaseClass.define("Unit", {}).new()).toBe(false)
	end)

	it("should compare fields that hold nil", function()
		expect(Point.new(1, nil) == Point.new(1, nil)).toBe(true)
		expect(Point.new(nil, nil) == Point.new(nil, nil)).toBe(true)
		expect(Point.new(1, nil) == Point.new(1, 2)).toBe(false)
		expect(Point.new(nil, 2) == Point.new(1, 2)).toBe(false)
		expect(Point.new(1, false) == Point.new(1, nil)).toBe(false)
	end)

	it("should compare nested values", function()
		expect(Box.new(Point.new(1, 2)) == Box.new(Point.new(1, 2))).toBe(true)
		expect(Box.new(Point.new(1, 2)) == Box.new(Point.new(1, 3))).toBe(false)
		expect(Box.new(Option.some(1)) == Box.new(Option.some(1))).toBe(true)
		expect(Box.new(Tuple.new(1, 2)) == Box.new(Tuple.new(1, 2))).toBe(true)
		expect(Box.new(Box.new(Box.new(1))) == Box.new(Box.new(Box.new(1)))).toBe(true)
	end)

	it("should compare the instances inside the tuples and options it holds", function()
		local function nested(last: number): any
			return Box.new(Tuple.new(Box.new(Option.some(Point.new(1, last))), "a"))
		end

		expect(nested(2) == nested(2)).toBe(true)
		expect(nested(2) == nested(3)).toBe(false)
	end)

	it("should treat 0 and -0 as equal, as == does", function()
		expect(Box.new(0) == Box.new(-0)).toBe(true)
	end)

	it("should compare every branch of nested instances", function()
		local Node = CaseClass.define("Node", { "left", "value", "right" })
		local function tree(last: number): any
			return Node.new(
				Node.new(Idle, 1, Node.new(Idle, 2, Idle)),
				3,
				Node.new(Node.new(Idle, 4, Idle), 5, Node.new(Idle, last, Idle))
			)
		end

		expect(tree(6) == tree(6)).toBe(true)
		expect(tree(6) == tree(7)).toBe(false)
		expect(Node.new(Node.new(Idle, 1, Idle), 2, Idle) == Node.new(Node.new(Idle, 9, Idle), 2, Idle)).toBe(false)
		expect(Node.new(Idle, 2, Node.new(Idle, 1, Idle)) == Node.new(Idle, 2, Idle)).toBe(false)
		expect(Node.new(Idle, 2, Box.new(1)) == Node.new(Idle, 2, Node.new(Idle, 1, Idle))).toBe(false)
		expect(Node.new(Box.new(1), 2, Box.new(1)) == Node.new(Box.new(1), 2, Box.new(1))).toBe(true)
	end)

	it("should compare instances that are nested very deep", function()
		local Cons = CaseClass.define("Cons", { "head", "tail" })
		local function chain(length: number, last: any): any
			local list = Cons.new(last, Idle)
			for index = length - 1, 1, -1 do
				list = Cons.new(index, list)
			end

			return list
		end
		local list = chain(30000, "end")

		expect(list == chain(30000, "end")).toBe(true)
		expect(list == chain(30000, "other")).toBe(false)
		expect(chain(3, "end") == chain(2, "end")).toBe(false)
	end)

	it("should compare plain tables in a field by identity", function()
		local shared = {}

		expect(Box.new(shared) == Box.new(shared)).toBe(true)
		expect(Box.new({}) == Box.new({})).toBe(false)
	end)

	it("should not equal the values it holds", function()
		local point = Point.new(1, 2)

		expect(point == point:ToTuple()).toBe(false)
		expect(point == point:ToTable()).toBe(false)
		expect(Box.new(1) == 1).toBe(false)
		expect(point == Point).toBe(false)
		expect(Unit.new() == Idle).toBe(false)
	end)

	it("should not equal another instance when a field of both holds NaN", function()
		expect(Box.new(0 / 0) == Box.new(0 / 0)).toBe(false)
		expect(Point.new(1, 0 / 0) == Point.new(1, 0 / 0)).toBe(false)
		expect(Box.new(Box.new(0 / 0)) == Box.new(Box.new(0 / 0))).toBe(false)
	end)

	it("should equal itself, even when a field holds NaN", function()
		local inner = Box.new(0 / 0)
		local outer = Box.new(Point.new(inner, 0 / 0))

		expect(inner == inner).toBe(true)
		expect(inner ~= inner).toBe(false)
		expect(outer == outer).toBe(true)
		expect(table.find({ inner }, inner)).toBe(1)
	end)

	it("should equal an instance that holds the same instance", function()
		local inner = Box.new(0 / 0)

		expect(Box.new(inner) == Box.new(inner)).toBe(true)
		expect(Point.new(inner, Box.new(inner)) == Point.new(inner, Box.new(inner))).toBe(true)
		expect(Box.new(inner) == Box.new(Box.new(0 / 0))).toBe(false)
	end)

	it("should compare a field with ==, even when two instances hold the same object", function()
		local asked = 0
		local never = setmetatable({}, {
			__eq = function(): boolean
				asked += 1
				return false
			end,
		})
		local box = Box.new(never)

		expect(Box.new(never) == Box.new(never)).toBe(false)
		expect(asked).toBe(1)
		expect(box == box).toBe(true)
		expect(asked).toBe(1)
	end)

	it("should compare every nested instance, whichever field holds the difference", function()
		local Node = CaseClass.define("Node", { "left", "value", "right" })
		local function leaf(value: number): any
			return Node.new(Idle, value, Idle)
		end
		local function tree(first: number, last: number): any
			return Node.new(Node.new(leaf(first), 2, leaf(3)), 4, Node.new(leaf(5), 6, leaf(last)))
		end

		expect(Node.new(leaf(1), 2, leaf(3)) == Node.new(leaf(1), 2, leaf(3))).toBe(true)
		expect(Node.new(leaf(1), 2, leaf(3)) == Node.new(leaf(9), 2, leaf(3))).toBe(false)
		expect(Node.new(leaf(1), 2, leaf(3)) == Node.new(leaf(1), 2, leaf(9))).toBe(false)
		expect(Node.new(leaf(1), 2, leaf(3)) == Node.new(leaf(1), 9, leaf(3))).toBe(false)
		expect(tree(1, 7) == tree(1, 7)).toBe(true)
		expect(tree(1, 7) == tree(9, 7)).toBe(false)
		expect(tree(1, 7) == tree(1, 9)).toBe(false)
	end)

	it("should let an error from the equality of a field through", function()
		local metatable = {
			__eq = function(): boolean
				error("cannot compare")
			end,
		}
		local first = Box.new(setmetatable({}, metatable))
		local second = Box.new(setmetatable({}, metatable))

		expect(function()
			return first == second
		end).toThrow("cannot compare")
		expect(first == first).toBe(true)
		expect(Box.new(1) == Box.new(1)).toBe(true)
	end)

	it("should be an equivalence", function()
		local first = Point.new(1, Box.new("a"))
		local second = Point.new(1, Box.new("a"))
		local third = Point.new(1, Box.new("a"))

		expect(first == first).toBe(true)
		expect(first == second).toBe(true)
		expect(second == first).toBe(true)
		expect(second == third).toBe(true)
		expect(first == third).toBe(true)
	end)

	it("should compare through the equality metamethod", function()
		expect(type(rawget(getmetatable(Point.new(1, 2)), "__eq"))).toBe("function")
	end)
end)

describe("tostring(caseClass)", function()
	it("should read like Scala", function()
		expect(tostring(Point.new(1, 2))).toBe("Point(1, 2)")
		expect(tostring(Box.new("a"))).toBe("Box(a)")
		expect(tostring(Unit.new())).toBe("Unit()")
	end)

	it("should show a field that holds nil", function()
		expect(tostring(Point.new(nil, 2))).toBe("Point(nil, 2)")
		expect(tostring(Point.new(1, nil))).toBe("Point(1, nil)")
		expect(tostring(Point.new(false, true))).toBe("Point(false, true)")
	end)

	it("should show nested values", function()
		expect(tostring(Box.new(Point.new(1, 2)))).toBe("Box(Point(1, 2))")
		expect(tostring(Box.new(Option.some(1)))).toBe("Box(Some(1))")
		expect(tostring(Box.new(Idle))).toBe("Box(Idle)")
	end)

	it("should show every branch of nested instances", function()
		local Node = CaseClass.define("Node", { "left", "value", "right" })
		local tree = Node.new(Node.new(Idle, 1, Idle), 2, Node.new(Node.new(Idle, 3, Idle), nil, Unit.new()))

		expect(tostring(tree)).toBe("Node(Node(Idle, 1, Idle), 2, Node(Node(Idle, 3, Idle), nil, Unit()))")
	end)

	it("should show a nested instance the way its own __tostring does", function()
		local Money = CaseClass.define("Money", { "amount" }, {
			__tostring = function(self: any): string
				return "$" .. self.amount
			end,
		})

		expect(tostring(Box.new(Money.new(5)))).toBe("Box($5)")
		expect(tostring(Point.new(Money.new(1), Box.new(Money.new(2))))).toBe("Point($1, Box($2))")
	end)

	it("should show instances that are nested very deep", function()
		local Cons = CaseClass.define("Cons", { "head", "tail" })
		local list: any = Idle
		for _ = 1, 30000 do
			list = Cons.new(1, list)
		end

		local text = tostring(list)

		expect(#text).toBe(30000 * #"Cons(1, )" + #"Idle")
		expect(string.sub(text, 1, 24)).toBe("Cons(1, Cons(1, Cons(1, ")
		expect(string.sub(text, 30000 * #"Cons(1, " - 7, 30000 * #"Cons(1, " + 16)).toBe("Cons(1, Idle))))))))))))")
		expect(string.sub(text, -24)).toBe(string.rep(")", 24))
	end)

	it("should put a tuple in parentheses", function()
		expect(tostring(Point.new(Tuple.new(1, "a"), 2))).toBe("Point((1, a), 2)")
		expect(tostring(Box.new(Tuple.new()))).toBe("Box(())")
	end)

	it("should keep the parentheses of a tuple inside a tuple", function()
		local nested = Tuple.new(Tuple.new(1, 2), Tuple.new())

		expect(tostring(Box.new(Tuple.new(1, Tuple.new(2, 3))))).toBe("Box((1, (2, 3)))")
		expect(tostring(Point.new(nested, Tuple.new(Box.new(Tuple.new(3, 4)))))).toBe(
			"Point(((1, 2), ()), (Box((3, 4))))"
		)
	end)

	it("should not format the name or the values", function()
		local Percent = CaseClass.define("100%d", { "value" })

		expect(tostring(Percent.new("%s"))).toBe("100%d(%s)")
	end)

	it("should show strings and numbers as tostring does", function()
		expect(tostring(Point.new("", "a b"))).toBe("Point(, a b)")
		expect(tostring(Point.new(1.5, -2))).toBe("Point(1.5, -2)")
		expect(tostring(Box.new(math.huge))).toBe("Box(inf)")
	end)

	it("should show the instances that a class with its own __tostring prints", function()
		local Wrapper = CaseClass.define("Wrapper", { "inner" }, {
			__tostring = function(self: any): string
				return "<" .. tostring(self.inner) .. ">"
			end,
		})
		local nested = Box.new(Wrapper.new(Box.new(Wrapper.new(Point.new(1, 2)))))

		expect(tostring(nested)).toBe("Box(<Box(<Point(1, 2)>)>)")
	end)

	it("should let an error from showing a field through", function()
		local broken = true
		local value = setmetatable({}, {
			__tostring = function(): string
				if broken then
					error("cannot show")
				end

				return "shown"
			end,
		})
		local box = Box.new(Box.new(value))

		expect(function()
			return tostring(box)
		end).toThrow("cannot show")

		broken = false

		expect(tostring(box)).toBe("Box(Box(shown))")
	end)
end)

describe("CaseClassCompanion.Name", function()
	it("should be the name the class was defined with", function()
		expect(Point.Name).toBe("Point")
		expect(Unit.Name).toBe("Unit")
	end)
end)

describe("CaseClassCompanion.FieldNames", function()
	it("should list the fields in order", function()
		expect(Point.FieldNames).toEqual({ "x", "y" })
		expect(Unit.FieldNames).toEqual({})
	end)

	it("should be frozen", function()
		expect(table.isfrozen(Point.FieldNames)).toBe(true)
		expect(function()
			table.insert(Point.FieldNames, "z")
		end).toThrow()
	end)
end)

describe("CaseClassCompanion.Arity", function()
	it("should be the number of fields", function()
		expect(Point.Arity).toBe(2)
		expect(Box.Arity).toBe(1)
		expect(Unit.Arity).toBe(0)
	end)
end)

describe("CaseClassCompanion.new(...)", function()
	it("should set the fields in order", function()
		local point = Point.new(1, 2)

		expect(point.x).toBe(1)
		expect(point.y).toBe(2)
		expect(Point.isInstance(point)).toBe(true)
	end)

	it("should hold any value", function()
		local content = {}

		expect(rawequal(Box.new(content).content, content)).toBe(true)
		expect(Box.new(noop).content).toBe(noop)
		expect(Box.new(false).content).toBe(false)
		expect(Box.new("").content).toBe("")
	end)

	it("should hold nil when it is passed", function()
		local point = Point.new(nil, 2)
		local empty = Point.new(nil, nil)

		expect(point.x).toBeNil()
		expect(point.y).toBe(2)
		expect(empty.x).toBeNil()
		expect(empty.y).toBeNil()
		expect(Box.new(nil).content).toBeNil()
	end)

	it("should construct a class with no fields", function()
		expect(Unit.isInstance(Unit.new())).toBe(true)
	end)

	it("should construct a new instance each time", function()
		expect(rawequal(Point.new(1, 2), Point.new(1, 2))).toBe(false)
		expect(rawequal(Unit.new(), Unit.new())).toBe(false)
	end)

	it("should construct a frozen instance", function()
		local point = Point.new(1, 2)

		expect(table.isfrozen(point)).toBe(true)
		expect(function()
			point.x = 5
		end).toThrow()
		expect(function()
			point.z = 5
		end).toThrow()
		expect(function()
			Point.new(nil, nil).x = 5
		end).toThrow()
		expect(point.x).toBe(1)
	end)

	it("should give nil for a name that is not a field", function()
		local point = Point.new(1, 2)

		expect(point.z).toBeNil()
		expect(point.new).toBeNil()
		expect(point.Name).toBeNil()
		expect(point.ClassName).toBeNil()
		expect(point._name).toBeNil()
	end)

	it("should reject too few arguments", function()
		expect(function()
			Point.new(1)
		end).toThrow("[Point.new] - expected 2 arguments, got 1")
		expect(function()
			Point.new()
		end).toThrow("[Point.new] - expected 2 arguments, got 0")
		expect(function()
			Box.new()
		end).toThrow("[Box.new] - expected 1 argument, got 0")
	end)

	it("should reject too many arguments", function()
		expect(function()
			Point.new(1, 2, 3)
		end).toThrow("[Point.new] - expected 2 arguments, got 3")
		expect(function()
			Box.new(1, 2)
		end).toThrow("[Box.new] - expected 1 argument, got 2")
		expect(function()
			Unit.new(1)
		end).toThrow("[Unit.new] - expected 0 arguments, got 1")
	end)

	it("should count a nil that is passed", function()
		expect(function()
			Point.new(1, 2, nil)
		end).toThrow("[Point.new] - expected 2 arguments, got 3")
		expect(function()
			Unit.new(nil)
		end).toThrow("[Unit.new] - expected 0 arguments, got 1")
		expect(function()
			Point.new(nil)
		end).toThrow("[Point.new] - expected 2 arguments, got 1")
	end)

	it("should count the companion as an argument when it is called with a colon", function()
		expect(function()
			(Point :: any):new(1, 2)
		end).toThrow("[Point.new] - expected 2 arguments, got 3")
	end)
end)

describe("CaseClassCompanion.fromTable(fields)", function()
	it("should set the fields by name", function()
		expect(Point.fromTable({ x = 1, y = 2 }) == Point.new(1, 2)).toBe(true)
		expect(Point.fromTable({ y = 2, x = 1 }) == Point.new(1, 2)).toBe(true)
		expect(Unit.fromTable({}) == Unit.new()).toBe(true)
	end)

	it("should leave a field that is not named nil", function()
		expect(Point.fromTable({ y = 2 }) == Point.new(nil, 2)).toBe(true)
		expect(Point.fromTable({}) == Point.new(nil, nil)).toBe(true)
	end)

	it("should keep false", function()
		expect(Point.fromTable({ x = false, y = 2 }).x).toBe(false)
	end)

	it("should construct a frozen instance of the class", function()
		local point = Point.fromTable({ x = 1, y = 2 })

		expect(Point.isInstance(point)).toBe(true)
		expect(table.isfrozen(point)).toBe(true)
	end)

	it("should not keep the table", function()
		local fields = { x = 1, y = 2 }
		local point = Point.fromTable(fields)

		fields.x = 100

		expect(point.x).toBe(1)
		expect(rawequal(point, fields)).toBe(false)
		expect(table.isfrozen(fields)).toBe(false)
	end)

	it("should reject names that are not fields", function()
		expect(function()
			Point.fromTable({ z = 3 })
		end).toThrow("[Point.fromTable] - not a field of Point: z")
		expect(function()
			Point.fromTable({ x = 1, y = 2, z = 3, w = 4 })
		end).toThrow("[Point.fromTable] - not a field of Point: w, z")
		expect(function()
			Point.fromTable({ 1, 2 } :: any)
		end).toThrow("[Point.fromTable] - not a field of Point: 1, 2")
		expect(function()
			Unit.fromTable({ x = 1 })
		end).toThrow("[Unit.fromTable] - not a field of Unit: x")
	end)

	it("should show a name that is a tuple in parentheses in the error", function()
		expect(function()
			Point.fromTable({ [Tuple.new(1, "a")] = 3 } :: any)
		end).toThrow("[Point.fromTable] - not a field of Point: (1, a)")
	end)

	it("should reject fields that are not a table", function()
		expect(function()
			Point.fromTable(nil :: any)
		end).toThrow("Bad fields")
		expect(function()
			Point.fromTable(5 :: any)
		end).toThrow("Bad fields")
	end)

	it("should read the fields of another instance", function()
		expect(Point.fromTable(Point.new(1, 2)) == Point.new(1, 2)).toBe(true)
		expect(Point.fromTable(Vector.new(1, 2) :: any) == Point.new(1, 2)).toBe(true)
	end)

	it("should read the table without its metatable", function()
		local fields = setmetatable({ x = 1 }, { __index = { y = 2 } })
		local hidden = setmetatable({ x = 1, z = 3 }, {
			__iter = function()
				return next, {}
			end,
		})

		expect(Point.fromTable(fields :: any) == Point.new(1, nil)).toBe(true)
		expect(function()
			Point.fromTable(Tuple.new(1, 2) :: any)
		end).toThrow("[Point.fromTable] - not a field of Point: 1, 2, n")
		expect(function()
			Point.fromTable(hidden :: any)
		end).toThrow("[Point.fromTable] - not a field of Point: z")
	end)

	it("should list the names that are not fields in alphabetical order", function()
		expect(function()
			Point.fromTable({ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j" } :: any)
		end).toThrow("[Point.fromTable] - not a field of Point: 1, 10, 2, 3, 4, 5, 6, 7, 8, 9")
	end)

	it("should accept a frozen table", function()
		expect(Point.fromTable(table.freeze({ x = 1, y = 2 })) == Point.new(1, 2)).toBe(true)
	end)
end)

describe("CaseClassCompanion.unapply(value)", function()
	it("should return the fields in order", function()
		local x, y = Point.unapply(Point.new(1, 2))

		expect(x).toBe(1)
		expect(y).toBe(2)
		expect(select("#", Point.unapply(Point.new(1, 2)))).toBe(2)
	end)

	it("should return a field that holds nil", function()
		local x, y = Point.unapply(Point.new(nil, 2))

		expect(x).toBeNil()
		expect(y).toBe(2)
		expect(select("#", Point.unapply(Point.new(1, nil)))).toBe(2)
		expect(select("#", Point.unapply(Point.new(nil, nil)))).toBe(2)
	end)

	it("should return nothing for a class with no fields", function()
		expect(select("#", Unit.unapply(Unit.new()))).toBe(0)
	end)

	it("should take apart what new and fromTable construct", function()
		expect(Point.new(Point.unapply(Point.new(1, 2))) == Point.new(1, 2)).toBe(true)
		expect(Point.new(Point.unapply(Point.fromTable({ y = 2 }))) == Point.new(nil, 2)).toBe(true)
	end)

	it("should error for a value that is not an instance of the class", function()
		expect(function()
			Point.unapply(5)
		end).toThrow("[Point.unapply] - not an instance of Point: 5")
		expect(function()
			Point.unapply(nil)
		end).toThrow("[Point.unapply] - not an instance of Point: nil")
		expect(function()
			Point.unapply(Vector.new(1, 2))
		end).toThrow("[Point.unapply] - not an instance of Point: Vector(1, 2)")
		expect(function()
			Point.unapply({ x = 1, y = 2 })
		end).toThrow("[Point.unapply] - not an instance of Point: table")
		expect(function()
			Point.unapply(Point)
		end).toThrow("[Point.unapply] - not an instance of Point: Point")
		expect(function()
			Point.unapply(Idle)
		end).toThrow("[Point.unapply] - not an instance of Point: Idle")
	end)

	it("should show a tuple in parentheses in the error", function()
		expect(function()
			Point.unapply(Tuple.new(1, 2))
		end).toThrow("[Point.unapply] - not an instance of Point: (1, 2)")
		expect(function()
			Point.unapply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[Point.unapply] - not an instance of Point: (1, (2, 3))")
	end)
end)

describe("CaseClassCompanion.isInstance(value)", function()
	it("should accept the instances of its class", function()
		expect(Point.isInstance(Point.new(1, 2))).toBe(true)
		expect(Point.isInstance(Point.new(nil, nil))).toBe(true)
		expect(Point.isInstance(Point.fromTable({ x = 1 }))).toBe(true)
		expect(Point.isInstance(Point.new(1, 2):Copy({ x = 3 }))).toBe(true)
		expect(Unit.isInstance(Unit.new())).toBe(true)
	end)

	it("should reject instances of other classes", function()
		expect(Point.isInstance(Vector.new(1, 2))).toBe(false)
		expect(Point.isInstance(Unit.new())).toBe(false)
		expect(Unit.isInstance(Idle)).toBe(false)
		expect(Point.isInstance(CaseClass.define("Point", { "x", "y" }).new(1, 2))).toBe(false)
	end)

	it("should reject other values", function()
		expect(Point.isInstance(nil)).toBe(false)
		expect(Point.isInstance(1)).toBe(false)
		expect(Point.isInstance("Point(1, 2)")).toBe(false)
		expect(Point.isInstance({})).toBe(false)
		expect(Point.isInstance({ x = 1, y = 2 })).toBe(false)
		expect(Point.isInstance(Point)).toBe(false)
		expect(Point.isInstance(Tuple.new(1, 2))).toBe(false)
		expect(Point.isInstance(noop)).toBe(false)
		expect(Point.isInstance(true)).toBe(false)
	end)

	it("should reject a value whose metatable is hidden", function()
		local locked = setmetatable({ x = 1, y = 2 }, { __metatable = "locked" })

		expect(Point.isInstance(locked)).toBe(false)
		expect(function()
			Point.unapply(locked)
		end).toThrow("[Point.unapply] - not an instance of Point")
	end)
end)

describe("tostring(companion)", function()
	it("should be the name of the class", function()
		expect(tostring(Point)).toBe("Point")
		expect(tostring(Unit)).toBe("Unit")
	end)
end)

describe("CaseClass types", function()
	it("should type check a class that is annotated", function()
		local vector = Vector.new(3, 4)
		local length: number = vector:Length()
		local x: number, y: number = Vector.unapply(vector)
		local sum: Vector = vector:Plus(vector:Copy({ x = 0 }))
		local arity: number = sum:ProductArity()
		local again: Vector = vector:GetCompanion().new(5, 12)
		local named: Vector = Vector.fromTable({ x = 6, y = 8 })

		expect(length).toBe(5)
		expect(x + y).toBe(7)
		expect(sum.x + sum.y).toBe(11)
		expect(arity).toBe(2)
		expect(again:Length()).toBe(13)
		expect(named:Length()).toBe(10)
		expect(vector == Vector.new(3, 4)).toBe(true)
	end)

	it("should type check a class that is annotated without the types of its fields", function()
		local size: Size = Size.new(2, 3)
		local area: number = size.width * size.height
		local wider: Size = size:Copy({ width = 4 })
		local width: number, height: number = Size.unapply(wider)
		local companion: CaseClass.Companion<Size> = wider:GetCompanion()

		expect(area).toBe(6)
		expect(width * height).toBe(12)
		expect(Size.isInstance(wider)).toBe(true)
		expect(rawequal(companion, Size)).toBe(true)
	end)

	it("should type check method calls in a generic for over an array of instances", function()
		local vectors: { Vector } = { Vector.new(3, 4), Vector.new(0, 2) }
		local total = 0
		for _, vector in vectors do
			total += vector:Length()
			total += vector:Copy({ x = 0 }):Length()
			total += vector:GetCompanion().new(5, 12):Length()
			total += vector:ProductArity()
		end

		expect(total).toBe(5 + 4 + 13 + 2 + 2 + 2 + 13 + 2)
	end)

	it("should type check a class that is annotated with an instance type without a type argument", function()
		local Rectangle = CaseClass.define("Rectangle", { "width", "height" }) :: CaseClass.Companion<Loose>
		local rectangles: { Loose } = { Rectangle.new(2, 3), Rectangle.new(4, 5) }
		local total = 0
		for _, rectangle in rectangles do
			local wider = rectangle:Copy({ width = 10 })
			total += wider.width * rectangle.height + rectangle:ProductArity()
		end

		expect(total).toBe(30 + 2 + 50 + 2)
	end)

	it("should type check a case object that is annotated", function()
		local description: string = Origin:Describe()
		local arity: number = Origin:ProductArity()

		expect(description).toBe("the Origin")
		expect(arity).toBe(0)
	end)

	it("should accept an instance where a product is expected", function()
		local function prefixOf(product: CaseClass.Product): string
			return product:ProductPrefix()
		end

		expect(prefixOf(Vector.new(1, 2))).toBe("Vector")
		expect(prefixOf(Origin)).toBe("Origin")
		expect(prefixOf(Idle)).toBe("Idle")
	end)
end)
