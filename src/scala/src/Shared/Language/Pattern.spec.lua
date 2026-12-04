--!strict
--[[
	@class Pattern.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local Either = require("Either")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local LazyList = require("LazyList")
local List = require("List")
local Match = require("Match")
local Option = require("Option")
local Pattern = require("Pattern")
local Range = require("Range")
local ScalaEnum = require("ScalaEnum")
local Try = require("Try")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local Point = CaseClass.define("Point", { "x", "y" })
local Vector = CaseClass.define("Vector", { "x", "y" })

local Shape = ScalaEnum.define("Shape", {
	{ "Circle", "radius" },
	{ "Rectangle", "width", "height" },
	{ "Reset" },
	"Empty",
})

local StrictClass = {}
StrictClass.__index = StrictClass
setmetatable(StrictClass, {
	__index = function(_self: any, key: any)
		error(string.format("Attempt to get StrictClass::%s (not a valid member)", tostring(key)), 2)
	end,
})

local function newStrictObject(): any
	return setmetatable({}, StrictClass)
end

local function fromAnotherCopy(value: any): any
	local copyOfClass = table.clone(getmetatable(value))
	copyOfClass.__index = copyOfClass

	return setmetatable(table.clone(value), copyOfClass)
end

local function countingNaturals(): (any, () -> number)
	local computed = 0
	local naturals = LazyList.from(1):Map(function(value: number)
		computed += 1
		return value
	end)

	return naturals, function()
		return computed
	end
end

local function countingExtractor(): (any, () -> number)
	local calls = 0
	local pattern = Pattern.extractor(function(_value: any)
		calls += 1
		return true
	end)

	return pattern, function()
		return calls
	end
end

describe("Pattern.any()", function()
	it("should match every value and capture nothing", function()
		local values: { any } = { 1, "a", false, {}, Option.none(), Tuple.new() }
		for _, value in ipairs(values) do
			expect(select("#", Pattern.any():Match(value))).toBe(1)
			expect((Pattern.any():Match(value))).toBe(true)
		end

		expect(Pattern.any():Test(nil)).toBe(true)
		expect(Pattern.any():Test(0 / 0)).toBe(true)
		expect(Pattern.any():GetCaptureCount()).toBe(0)
	end)

	it("should always return the same object", function()
		expect(rawequal(Pattern.any(), Pattern.any())).toBe(true)
	end)

	it("should be immutable", function()
		local pattern: any = Pattern.any()

		expect(table.isfrozen(pattern)).toBe(true)
		expect(function()
			pattern._captureCount = 1
		end).toThrow()
	end)
end)

describe("Pattern.var()", function()
	it("should match every value and capture it", function()
		local table1 = {}
		local matched, captured = Pattern.var():Match(table1)

		expect(matched).toBe(true)
		expect(rawequal(captured, table1)).toBe(true)
		expect((select(2, Pattern.var():Match(5)))).toBe(5)
		expect((select(2, Pattern.var():Match(false)))).toBe(false)
		expect(Pattern.var():GetCaptureCount()).toBe(1)
	end)

	it("should capture nil", function()
		expect(select("#", Pattern.var():Match(nil))).toBe(2)
		expect((Pattern.var():Match(nil))).toBe(true)
		expect((select(2, Pattern.var():Match(nil)))).toBeNil()
	end)

	it("should capture NaN", function()
		expect((select(2, Pattern.var():Match(0 / 0)))).toBeNan()
	end)

	it("should always return the same object", function()
		expect(rawequal(Pattern.var(), Pattern.var())).toBe(true)
		expect(table.isfrozen(Pattern.var() :: any)).toBe(true)
	end)
end)

describe("Pattern.value(literal)", function()
	it("should match the values that are == to the literal", function()
		expect(Pattern.value(5):Test(5)).toBe(true)
		expect(Pattern.value(5):Test(6)).toBe(false)
		expect(Pattern.value("a"):Test("a")).toBe(true)
		expect(Pattern.value(true):Test(true)).toBe(true)
		expect(Pattern.value(false):Test(false)).toBe(true)
		expect(Pattern.value(false):Test(nil)).toBe(false)
	end)

	it("should not match a value of another type", function()
		expect(Pattern.value(1):Test("1")).toBe(false)
		expect(Pattern.value("1"):Test(1)).toBe(false)
		expect(Pattern.value(0):Test(false)).toBe(false)
	end)

	it("should compare value objects by value", function()
		expect(Pattern.value(Tuple.new(1, 2)):Test(Tuple.new(1, 2))).toBe(true)
		expect(Pattern.value(Tuple.new(1, 2)):Test(Tuple.new(1, 3))).toBe(false)
		expect(Pattern.value(Option.some(1)):Test(Option.some(1))).toBe(true)
		expect(Pattern.value(Point.new(1, 2)):Test(Point.new(1, 2))).toBe(true)
		expect(Pattern.value(Point.new(1, 2)):Test(Vector.new(1, 2))).toBe(false)
		expect(Pattern.value(List.of(1, 2)):Test(List.of(1, 2))).toBe(true)
	end)

	it("should match a table without __eq only by identity", function()
		local array = { 1, 2 }

		expect(Pattern.value(array):Test(array)).toBe(true)
		expect(Pattern.value(array):Test({ 1, 2 })).toBe(false)
	end)

	it("should match nil only for a nil literal", function()
		expect(Pattern.value(nil):Test(nil)).toBe(true)
		expect(Pattern.value(nil):Test(false)).toBe(false)
		expect(Pattern.value(nil):Test(Option.none())).toBe(false)
		expect(Pattern.value(5):Test(nil)).toBe(false)
	end)

	it("should never match NaN", function()
		expect(Pattern.value(0 / 0):Test(0 / 0)).toBe(false)
		expect(Pattern.value(Tuple.new(0 / 0)):Test(Tuple.new(0 / 0))).toBe(false)
	end)

	it("should match a pattern used as a literal only by identity", function()
		local any = Pattern.any()

		expect(Pattern.value(any):Test(any)).toBe(true)
		expect(Pattern.value(any):Test(5)).toBe(false)
		expect(Pattern.value(Pattern.var()):Test(nil)).toBe(false)
	end)

	it("should capture nothing", function()
		expect(select("#", Pattern.value(5):Match(5))).toBe(1)
		expect(Pattern.value(5):GetCaptureCount()).toBe(0)
	end)

	it("should compare the value with == exactly once for each match", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(): boolean
			comparisons += 1
			return true
		end
		local literal: any = setmetatable({}, Counted)
		local other: any = setmetatable({}, Counted)

		expect(Pattern.value(literal):Test(other)).toBe(true)
		expect(comparisons).toBe(1)
	end)

	it("should return a new immutable pattern", function()
		expect(rawequal(Pattern.value(1), Pattern.value(1))).toBe(false)
		expect(table.isfrozen(Pattern.value(1) :: any)).toBe(true)
	end)
end)

describe("Pattern.bind(pattern)", function()
	it("should capture the whole value before the captures of the pattern", function()
		local option = Option.some(5)
		local matched, whole, inner = Pattern.bind(Pattern.some(Pattern.var())):Match(option)

		expect(matched).toBe(true)
		expect(rawequal(whole, option)).toBe(true)
		expect(inner).toBe(5)
	end)

	it("should not match when the pattern does not", function()
		local pattern = Pattern.bind(Pattern.some(Pattern.var()))

		expect(select("#", pattern:Match(Option.none()))).toBe(1)
		expect((pattern:Match(Option.none()))).toBe(false)
	end)

	it("should take a literal", function()
		expect(select("#", Pattern.bind(5):Match(5))).toBe(2)
		expect((select(2, Pattern.bind(5):Match(5)))).toBe(5)
		expect((Pattern.bind(5):Match(6))).toBe(false)
	end)

	it("should capture nil", function()
		local pattern = Pattern.bind(Pattern.value(nil))

		expect(select("#", pattern:Match(nil))).toBe(2)
		expect((select(2, pattern:Match(nil)))).toBeNil()
	end)

	it("should keep the order of captures when nested", function()
		local inner = Tuple.new(2, 3)
		local pattern = Pattern.tuple(Pattern.var(), Pattern.bind(Pattern.tuple(Pattern.var(), Pattern.var())))
		local matched, first, whole, second, third = pattern:Match(Tuple.new(1, inner))

		expect(matched).toBe(true)
		expect(first).toBe(1)
		expect(rawequal(whole, inner)).toBe(true)
		expect(second).toBe(2)
		expect(third).toBe(3)
		expect(select("#", Pattern.bind(Pattern.bind(Pattern.var())):Match(1))).toBe(4)
	end)

	it("should count its capture and those of the pattern", function()
		expect(Pattern.bind(Pattern.any()):GetCaptureCount()).toBe(1)
		expect(Pattern.bind(Pattern.tuple(Pattern.var(), Pattern.var())):GetCaptureCount()).toBe(3)
	end)

	it("should reject a nil pattern", function()
		expect(function()
			Pattern.bind(nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.type(typeName, inner?)", function()
	it("should match a value of the type and capture it", function()
		local matched, value = Pattern.type("string"):Match("hello")

		expect(matched).toBe(true)
		expect(value).toBe("hello")
		expect(Pattern.type("number"):Test(5)).toBe(true)
		expect(Pattern.type("boolean"):Test(false)).toBe(true)
		expect(Pattern.type("table"):Test(Option.none())).toBe(true)
		expect(Pattern.type("function"):Test(print)).toBe(true)
	end)

	it("should not match a value of another type", function()
		expect((Pattern.type("string"):Match(5))).toBe(false)
		expect(Pattern.type("number"):Test("5")).toBe(false)
		expect(Pattern.type("table"):Test(nil)).toBe(false)
		expect(Pattern.type("nonsense"):Test(5)).toBe(false)
	end)

	it("should use typeof, so that Roblox types have their own names", function()
		local folder = Instance.new("Folder")

		expect(Pattern.type("Vector3"):Test(Vector3.new(1, 2, 3))).toBe(true)
		expect(Pattern.type("Instance"):Test(folder)).toBe(true)
		expect(Pattern.type("userdata"):Test(Vector3.new(1, 2, 3))).toBe(false)

		folder:Destroy()
	end)

	it("should match nil for the type name nil", function()
		expect(select("#", Pattern.type("nil"):Match(nil))).toBe(2)
		expect(Pattern.type("nil"):Test(false)).toBe(false)
	end)

	it("should also match the inner pattern", function()
		expect(Pattern.type("number", 5):Test(5)).toBe(true)
		expect(Pattern.type("number", 5):Test(6)).toBe(false)
		expect(select("#", Pattern.type("number", Pattern.any()):Match(5))).toBe(1)
		expect(Pattern.type("number", Pattern.any()):GetCaptureCount()).toBe(0)
		expect((Pattern.type("table", Pattern.some(Pattern.var())):Match(Option.some("x")))).toBe(true)
		expect((select(2, Pattern.type("table", Pattern.some(Pattern.var())):Match(Option.some("x"))))).toBe("x")
	end)

	it("should reject a type name that is not a string", function()
		expect(function()
			Pattern.type(nil :: any)
		end).toThrow("Bad typeName")
		expect(function()
			Pattern.type(5 :: any)
		end).toThrow("Bad typeName")
	end)
end)

describe("Pattern.isA(check, inner?)", function()
	it("should use a function as a predicate and capture the value", function()
		local option = Option.some(1)
		local matched, value = Pattern.isA(Option.isOption):Match(option)

		expect(matched).toBe(true)
		expect(rawequal(value, option)).toBe(true)
		expect(Pattern.isA(Option.isOption):Test(Option.none())).toBe(true)
		expect(Pattern.isA(Option.isOption):Test(5)).toBe(false)
	end)

	it("should read the result of the predicate as a condition", function()
		local function one(): any
			return 1
		end
		local function nothing(): any
			return nil
		end

		expect(Pattern.isA(one):Test("x")).toBe(true)
		expect(Pattern.isA(nothing):Test("x")).toBe(false)
	end)

	it("should only read the first result of the predicate", function()
		local function falseThenTrue(): any
			return false, true
		end

		expect(Pattern.isA(falseThenTrue :: any):Test("x")).toBe(false)
	end)

	it("should not match a table for which the predicate raises, and raise for any other value", function()
		local pattern = Pattern.isA(function(_value: any): boolean
			error("boom")
		end)

		expect(pattern:Test({})).toBe(false)
		expect(pattern:Test(Option.some(1))).toBe(false)
		expect(function()
			pattern:Test("x")
		end).toThrow("boom")
		expect(function()
			pattern:Test(nil)
		end).toThrow("boom")
	end)

	it("should call the predicate once for each match, with the value", function()
		local received: { any } = {}
		local pattern = Pattern.isA(function(value: any)
			table.insert(received, value)
			return true
		end)

		expect(pattern:Test("a")).toBe(true)
		expect(pattern:Test("b")).toBe(true)
		expect(received).toEqual({ "a", "b" })
	end)

	it("should ask a companion or an enum with its isInstance", function()
		expect(Pattern.isA(Point):Test(Point.new(1, 2))).toBe(true)
		expect(Pattern.isA(Point):Test(Vector.new(1, 2))).toBe(false)
		expect(Pattern.isA(Shape):Test(Shape.Empty)).toBe(true)
		expect(Pattern.isA(Shape):Test(Shape.Circle.new(1))).toBe(true)
		expect(Pattern.isA(Shape.Circle):Test(Shape.Circle.new(1))).toBe(true)
		expect(Pattern.isA(Shape.Circle):Test(Shape.Empty)).toBe(false)
		expect(Pattern.isA(Shape):Test(Point.new(1, 2))).toBe(false)
	end)

	it("should call an isInstance function of any table", function()
		local received: { any } = {}
		local checker = {
			isInstance = function(value: any): boolean
				table.insert(received, value)
				return value == "yes"
			end,
		}

		expect(Pattern.isA(checker):Test("yes")).toBe(true)
		expect(Pattern.isA(checker):Test("no")).toBe(false)
		expect(received).toEqual({ "yes", "no" })
	end)

	it("should compare the metatable of the value with any other table", function()
		local Class = {}
		Class.__index = Class
		local instance = setmetatable({}, Class)

		expect(Pattern.isA(Class):Test(instance)).toBe(true)
		expect(Pattern.isA(Class):Test({})).toBe(false)
		expect(Pattern.isA(Class):Test(nil)).toBe(false)
		expect(Pattern.isA(List):Test(List.of(1))).toBe(true)
		expect(Pattern.isA(List):Test(IArray.of(1))).toBe(false)
		expect(Pattern.isA(Option):Test(Option.some(1))).toBe(true)
	end)

	it("should read a table whose isInstance is not a function as a class", function()
		local Class = { isInstance = true }

		expect(Pattern.isA(Class):Test(setmetatable({}, Class))).toBe(true)
		expect(Pattern.isA(Class):Test({})).toBe(false)
	end)

	it("should only ask an isInstance function that the table holds itself", function()
		local Base = {}
		Base.__index = Base
		function Base.isInstance(_value: any): boolean
			return true
		end
		local Class: any = setmetatable({}, Base)
		Class.__index = Class

		expect(Pattern.isA(Class):Test(setmetatable({}, Class))).toBe(true)
		expect(Pattern.isA(Class):Test({})).toBe(false)
	end)

	it("should also match the inner pattern", function()
		local pattern = Pattern.isA(List, Pattern.seq(Pattern.var(), 2))

		expect((select(2, pattern:Match(List.of(1, 2))))).toBe(1)
		expect(pattern:Test(List.of(1, 3))).toBe(false)
		expect(select("#", Pattern.isA(List, Pattern.any()):Match(List.of(1)))).toBe(1)
		expect(pattern:GetCaptureCount()).toBe(1)
	end)

	it("should reject a check that is neither a function nor a table", function()
		expect(function()
			Pattern.isA(nil :: any)
		end).toThrow("Bad check")
		expect(function()
			Pattern.isA(5 :: any)
		end).toThrow("Bad check")
		expect(function()
			Pattern.isA("Point" :: any)
		end).toThrow("Bad check")
	end)
end)

describe("Pattern.instance(className, inner?)", function()
	it("should match an instance of the class and capture it", function()
		local part = Instance.new("Part")
		local matched, captured = Pattern.instance("BasePart"):Match(part)

		expect(matched).toBe(true)
		expect(rawequal(captured, part)).toBe(true)
		expect(Pattern.instance("Part"):Test(part)).toBe(true)
		expect(Pattern.instance("Instance"):Test(part)).toBe(true)

		part:Destroy()
	end)

	it("should not match an instance of another class", function()
		local part = Instance.new("Part")
		local folder = Instance.new("Folder")

		expect(Pattern.instance("Model"):Test(part)).toBe(false)
		expect(Pattern.instance("BasePart"):Test(folder)).toBe(false)

		part:Destroy()
		folder:Destroy()
	end)

	it("should not match a value that is not an instance", function()
		local impostor = {
			ClassName = "Part",
			IsA = function()
				return true
			end,
		}

		expect(Pattern.instance("Part"):Test(impostor)).toBe(false)
		expect(Pattern.instance("Part"):Test(nil)).toBe(false)
		expect(Pattern.instance("Part"):Test("Part")).toBe(false)
		expect(Pattern.instance("Vector3"):Test(Vector3.new(1, 2, 3))).toBe(false)
	end)

	it("should also match the inner pattern", function()
		local folder = Instance.new("Folder")
		folder.Name = "Stash"
		local other = Instance.new("Folder")
		local named = Pattern.instance(
			"Folder",
			Pattern.isA(function(value: any)
				return value.Name == "Stash"
			end, Pattern.any())
		)

		expect(select("#", named:Match(folder))).toBe(1)
		expect((named:Match(folder))).toBe(true)
		expect(named:Test(other)).toBe(false)
		expect(named:GetCaptureCount()).toBe(0)

		folder:Destroy()
		other:Destroy()
	end)

	it("should reject a class name that is not a string", function()
		local folder = Instance.new("Folder")

		expect(function()
			Pattern.instance(nil :: any)
		end).toThrow("Bad className")
		expect(function()
			Pattern.instance(folder :: any)
		end).toThrow("Bad className")

		folder:Destroy()
	end)
end)

describe("Pattern.some(inner)", function()
	it("should match a Some whose value the inner pattern matches", function()
		local matched, value = Pattern.some(Pattern.var()):Match(Option.some(5))

		expect(matched).toBe(true)
		expect(value).toBe(5)
		expect(Pattern.some(5):Test(Option.some(5))).toBe(true)
		expect(Pattern.some(5):Test(Option.some(6))).toBe(false)
	end)

	it("should capture the nil of a Some that holds nil", function()
		expect(select("#", Pattern.some(Pattern.var()):Match(Option.some(nil)))).toBe(2)
		expect((select(2, Pattern.some(Pattern.var()):Match(Option.some(nil))))).toBeNil()
		expect(Pattern.some(Pattern.value(nil)):Test(Option.some(nil))).toBe(true)
	end)

	it("should not match None or a value that is not an option", function()
		local pattern = Pattern.some(Pattern.any())

		expect(pattern:Test(Option.none())).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
		expect(pattern:Test(5)).toBe(false)
		expect(pattern:Test({ 5 })).toBe(false)
		expect(pattern:Test(Either.right(5))).toBe(false)
		expect(pattern:Test(Try.success(5))).toBe(false)
	end)

	it("should match nested options", function()
		local pattern = Pattern.some(Pattern.some(Pattern.var()))

		expect((select(2, pattern:Match(Option.some(Option.some(1)))))).toBe(1)
		expect(pattern:Test(Option.some(Option.none()))).toBe(false)
		expect(pattern:Test(Option.some(1))).toBe(false)
	end)

	it("should capture what the inner pattern captures", function()
		expect(Pattern.some(Pattern.var()):GetCaptureCount()).toBe(1)
		expect(Pattern.some(Pattern.any()):GetCaptureCount()).toBe(0)
		expect(select("#", Pattern.some(Pattern.any()):Match(Option.some(1)))).toBe(1)
	end)

	it("should reject a nil inner pattern", function()
		expect(function()
			Pattern.some(nil)
		end).toThrow("Bad inner")
	end)
end)

describe("Pattern.none()", function()
	it("should match None only", function()
		expect(Pattern.none():Test(Option.none())).toBe(true)
		expect(select("#", Pattern.none():Match(Option.none()))).toBe(1)
		expect(Pattern.none():Test(Option.some(nil))).toBe(false)
		expect(Pattern.none():Test(Option.some(1))).toBe(false)
		expect(Pattern.none():Test(nil)).toBe(false)
		expect(Pattern.none():Test(false)).toBe(false)
		expect(Pattern.none():Test({})).toBe(false)
		expect(Pattern.none():Test(List.empty())).toBe(false)
	end)

	it("should always return the same object", function()
		expect(rawequal(Pattern.none(), Pattern.none())).toBe(true)
		expect(Pattern.none():GetCaptureCount()).toBe(0)
	end)
end)

describe("Pattern.left(inner)", function()
	it("should match a Left whose value the inner pattern matches", function()
		local matched, value = Pattern.left(Pattern.var()):Match(Either.left("oops"))

		expect(matched).toBe(true)
		expect(value).toBe("oops")
		expect(Pattern.left("oops"):Test(Either.left("oops"))).toBe(true)
		expect(Pattern.left("oops"):Test(Either.left("other"))).toBe(false)
	end)

	it("should capture the nil of a Left that holds nil", function()
		expect(select("#", Pattern.left(Pattern.var()):Match(Either.left(nil)))).toBe(2)
		expect((select(2, Pattern.left(Pattern.var()):Match(Either.left(nil))))).toBeNil()
	end)

	it("should not match a Right or a value that is not an either", function()
		local pattern = Pattern.left(Pattern.any())

		expect(pattern:Test(Either.right("oops"))).toBe(false)
		expect(pattern:Test(Option.some("oops"))).toBe(false)
		expect(pattern:Test(Try.failure("oops"))).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
	end)

	it("should reject a nil inner pattern", function()
		expect(function()
			Pattern.left(nil)
		end).toThrow("Bad inner")
	end)
end)

describe("Pattern.right(inner)", function()
	it("should match a Right whose value the inner pattern matches", function()
		local matched, value = Pattern.right(Pattern.var()):Match(Either.right(5))

		expect(matched).toBe(true)
		expect(value).toBe(5)
		expect(Pattern.right(Pattern.some(Pattern.var())):Test(Either.right(Option.some(1)))).toBe(true)
		expect(Pattern.right(5):Test(Either.right(6))).toBe(false)
	end)

	it("should capture the nil of a Right that holds nil", function()
		expect(select("#", Pattern.right(Pattern.var()):Match(Either.right(nil)))).toBe(2)
		expect((select(2, Pattern.right(Pattern.var()):Match(Either.right(nil))))).toBeNil()
	end)

	it("should not match a Left or a value that is not an either", function()
		local pattern = Pattern.right(Pattern.any())

		expect(pattern:Test(Either.left(5))).toBe(false)
		expect(pattern:Test(Option.some(5))).toBe(false)
		expect(pattern:Test(Try.success(5))).toBe(false)
		expect(pattern:Test(5)).toBe(false)
	end)

	it("should reject a nil inner pattern", function()
		expect(function()
			Pattern.right(nil)
		end).toThrow("Bad inner")
	end)
end)

describe("Pattern.success(inner)", function()
	it("should match a Success whose value the inner pattern matches", function()
		local matched, value = Pattern.success(Pattern.var()):Match(Try.success(5))

		expect(matched).toBe(true)
		expect(value).toBe(5)
		expect(Pattern.success(5):Test(Try.of(function()
			return 5
		end))).toBe(true)
		expect(Pattern.success(5):Test(Try.success(6))).toBe(false)
	end)

	it("should capture the nil of a Success that holds nil", function()
		expect(select("#", Pattern.success(Pattern.var()):Match(Try.success(nil)))).toBe(2)
		expect((select(2, Pattern.success(Pattern.var()):Match(Try.success(nil))))).toBeNil()
	end)

	it("should not match a Failure or a value that is not a try", function()
		local pattern = Pattern.success(Pattern.any())

		expect(pattern:Test(Try.failure("boom"))).toBe(false)
		expect(pattern:Test(Either.right(5))).toBe(false)
		expect(pattern:Test(Option.some(5))).toBe(false)
		expect(pattern:Test(5)).toBe(false)
	end)

	it("should reject a nil inner pattern", function()
		expect(function()
			Pattern.success(nil)
		end).toThrow("Bad inner")
	end)
end)

describe("Pattern.failure(inner)", function()
	it("should match a Failure whose error the inner pattern matches", function()
		local matched, err = Pattern.failure(Pattern.var()):Match(Try.failure("boom"))

		expect(matched).toBe(true)
		expect(err).toBe("boom")
		expect(Pattern.failure("boom"):Test(Try.failure("boom"))).toBe(true)
		expect(Pattern.failure("boom"):Test(Try.failure("other"))).toBe(false)
	end)

	it("should capture exactly what was thrown", function()
		local thrown = { code = 404 }
		local caught = Try.of(function()
			error(thrown)
		end)

		expect(rawequal(select(2, Pattern.failure(Pattern.var()):Match(caught)), thrown)).toBe(true)
		expect(Pattern.failure(Pattern.stringMatch("out of stock")):Test(Try.of(function()
			error("out of stock")
		end))).toBe(true)
	end)

	it("should capture a nil error", function()
		expect(select("#", Pattern.failure(Pattern.var()):Match(Try.failure(nil)))).toBe(2)
		expect((select(2, Pattern.failure(Pattern.var()):Match(Try.failure(nil))))).toBeNil()
	end)

	it("should not match a Success or a value that is not a try", function()
		local pattern = Pattern.failure(Pattern.any())

		expect(pattern:Test(Try.success("boom"))).toBe(false)
		expect(pattern:Test(Either.left("boom"))).toBe(false)
		expect(pattern:Test("boom")).toBe(false)
	end)

	it("should reject a nil inner pattern", function()
		expect(function()
			Pattern.failure(nil)
		end).toThrow("Bad inner")
	end)
end)

describe("Pattern.cons(head, tail)", function()
	it("should match a list that is not empty and capture its head and its own tail", function()
		local list = List.of(1, 2, 3)
		local matched, head, tail = Pattern.cons(Pattern.var(), Pattern.var()):Match(list)

		expect(matched).toBe(true)
		expect(head).toBe(1)
		expect(rawequal(tail, list:Tail())).toBe(true)
	end)

	it("should give the empty list as the tail of a list of one element", function()
		local _, head, tail = Pattern.cons(Pattern.var(), Pattern.var()):Match(List.of("a"))

		expect(head).toBe("a")
		expect(rawequal(tail, List.empty())).toBe(true)
	end)

	it("should not match the empty list", function()
		expect(Pattern.cons(Pattern.any(), Pattern.any()):Test(List.empty())).toBe(false)
	end)

	it("should only match a list", function()
		local pattern = Pattern.cons(Pattern.any(), Pattern.any())

		expect(pattern:Test(IArray.of(1))).toBe(false)
		expect(pattern:Test({ 1 })).toBe(false)
		expect(pattern:Test(LazyList.of(1))).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 2))).toBe(false)
		expect(pattern:Test(Tuple.new(1, 2))).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
	end)

	it("should match the head and the tail against their patterns", function()
		local single = Pattern.cons(1, Pattern.empty())

		expect(single:Test(List.of(1))).toBe(true)
		expect(single:Test(List.of(1, 2))).toBe(false)
		expect(single:Test(List.of(2))).toBe(false)
		expect(Pattern.cons(Pattern.any(), List.of(2, 3)):Test(List.of(1, 2, 3))).toBe(true)
	end)

	it("should capture the head before the tail when nested", function()
		local pattern = Pattern.cons(Pattern.var(), Pattern.cons(Pattern.var(), Pattern.var()))
		local matched, first, second, rest = pattern:Match(List.of(1, 2, 3))

		expect(matched).toBe(true)
		expect(first).toBe(1)
		expect(second).toBe(2)
		expect(rest == List.of(3)).toBe(true)
		expect(pattern:GetCaptureCount()).toBe(3)
		expect(pattern:Test(List.of(1))).toBe(false)
	end)

	it("should take constant time on a long list", function()
		local long = List.range(1, 30001)
		local matched, head, tail = Pattern.cons(Pattern.var(), Pattern.var()):Match(long)

		expect(matched).toBe(true)
		expect(head).toBe(1)
		expect(tail:Size()).toBe(29999)
		expect(rawequal(tail, long:Tail())).toBe(true)
	end)

	it("should reject a nil head or tail", function()
		expect(function()
			Pattern.cons(nil, Pattern.any())
		end).toThrow("Bad head")
		expect(function()
			Pattern.cons(Pattern.any(), nil)
		end).toThrow("Bad tail")
	end)
end)

describe("Pattern.empty()", function()
	it("should match an empty sequence of every kind", function()
		expect(Pattern.empty():Test(List.empty())).toBe(true)
		expect(Pattern.empty():Test(IArray.empty())).toBe(true)
		expect(Pattern.empty():Test(LazyList.empty())).toBe(true)
		expect(Pattern.empty():Test(LazyList.of(1, 2):Filter(function()
			return false
		end))).toBe(true)
		expect(Pattern.empty():Test(Range.exclusive(1, 1))).toBe(true)
		expect(Pattern.empty():Test(Range.inclusive(2, 1))).toBe(true)
		expect(Pattern.empty():Test({})).toBe(true)
		expect(select("#", Pattern.empty():Match({}))).toBe(1)
	end)

	it("should not match a sequence that has elements", function()
		expect(Pattern.empty():Test(List.of(1))).toBe(false)
		expect(Pattern.empty():Test(IArray.of(1))).toBe(false)
		expect(Pattern.empty():Test(LazyList.of(1))).toBe(false)
		expect(Pattern.empty():Test(Range.inclusive(1, 1))).toBe(false)
		expect(Pattern.empty():Test({ 1 })).toBe(false)
	end)

	it("should not match a value that is not a sequence", function()
		expect(Pattern.empty():Test(Option.none())).toBe(false)
		expect(Pattern.empty():Test(HashSet.empty())).toBe(false)
		expect(Pattern.empty():Test(HashMap.empty())).toBe(false)
		expect(Pattern.empty():Test(Tuple.new())).toBe(false)
		expect(Pattern.empty():Test({ n = 0 })).toBe(false)
		expect(Pattern.empty():Test({ name = "a" })).toBe(false)
		expect(Pattern.empty():Test("")).toBe(false)
		expect(Pattern.empty():Test(nil)).toBe(false)
	end)

	it("should compute a lazy list up to its first element only", function()
		local naturals, computed = countingNaturals()

		expect(Pattern.empty():Test(naturals)).toBe(false)
		expect(computed()).toBe(1)
		expect(tostring(naturals)).toBe("LazyList(1, <not computed>)")
	end)

	it("should always return the same object", function()
		expect(rawequal(Pattern.empty(), Pattern.empty())).toBe(true)
		expect(Pattern.empty():GetCaptureCount()).toBe(0)
	end)
end)

describe("Pattern.seq(...)", function()
	it("should match a sequence of every kind with exactly as many elements", function()
		local pair = Pattern.seq(Pattern.var(), Pattern.var())

		expect({ select(2, pair:Match(List.of("a", "b"))) }).toEqual({ "a", "b" })
		expect({ select(2, pair:Match(IArray.of("a", "b"))) }).toEqual({ "a", "b" })
		expect({ select(2, pair:Match(LazyList.of("a", "b"))) }).toEqual({ "a", "b" })
		expect({ select(2, pair:Match(Range.inclusive(7, 8))) }).toEqual({ 7, 8 })
		expect({ select(2, pair:Match({ "a", "b" })) }).toEqual({ "a", "b" })
	end)

	it("should not match a sequence of another size", function()
		local pair = Pattern.seq(Pattern.any(), Pattern.any())

		for _, size in ipairs({ 0, 1, 3 }) do
			local elements = table.create(size, "x")

			expect(pair:Test(List.from(elements))).toBe(false)
			expect(pair:Test(IArray.from(elements))).toBe(false)
			expect(pair:Test(LazyList.from(elements))).toBe(false)
			expect(pair:Test(Range.inclusive(1, size))).toBe(false)
			expect(pair:Test(elements)).toBe(false)
		end
	end)

	it("should not match a value that is not a sequence", function()
		local pair = Pattern.seq(1, 2)

		expect(pair:Test(Tuple.new(1, 2))).toBe(false)
		expect(pair:Test(HashSet.of(1, 2))).toBe(false)
		expect(pair:Test(HashMap.of(1, 2))).toBe(false)
		expect(pair:Test("12")).toBe(false)
		expect(pair:Test(nil)).toBe(false)
		expect(Pattern.seq(1):Test(Option.some(1))).toBe(false)
		expect(Pattern.seq(Pattern.any()):Test({ a = 1 })).toBe(false)
	end)

	it("should match an empty sequence without patterns", function()
		expect(Pattern.seq():Test(List.empty())).toBe(true)
		expect(Pattern.seq():Test({})).toBe(true)
		expect(Pattern.seq():Test(LazyList.empty())).toBe(true)
		expect(Pattern.seq():Test({ 1 })).toBe(false)
		expect(Pattern.seq():Test({ n = 0 })).toBe(false)
		expect(Pattern.seq():GetCaptureCount()).toBe(0)
	end)

	it("should match the elements in order and capture from left to right", function()
		local pattern = Pattern.seq(1, Pattern.var(), Pattern.some(Pattern.var()))
		local matched, second, inner = pattern:Match({ 1, "a", Option.some("b") } :: { any })

		expect(matched).toBe(true)
		expect(second).toBe("a")
		expect(inner).toBe("b")
		expect(pattern:Test({ 2, "a", Option.some("b") } :: { any })).toBe(false)
		expect(pattern:Test({ 1, "a", Option.none() } :: { any })).toBe(false)
		expect(pattern:GetCaptureCount()).toBe(2)
	end)

	it("should match nested sequences", function()
		local pattern = Pattern.seq(Pattern.seq(Pattern.var(), Pattern.any()), Pattern.seq())

		expect((select(2, pattern:Match(List.of(IArray.of(1, 2) :: any, {} :: any))))).toBe(1)
		expect(pattern:Test(List.of(IArray.of(1, 2) :: any, { 3 } :: any))).toBe(false)
	end)

	it("should not match an array with a hole", function()
		local holey: { any } = { 1, nil, 3 }
		local trailing: { any } = { 1, 2, nil, 4 }
		local pastLength: { any } = { 1, 2, [4] = 4 }

		expect(Pattern.seq(1, Pattern.any(), 3):Test(holey)).toBe(false)
		expect(Pattern.seq(1, 2):Test(trailing)).toBe(false)
		expect(Pattern.seq(1, 2, Pattern.any(), 4):Test(trailing)).toBe(false)
		expect(Pattern.seq(1, 2):Test(pastLength)).toBe(false)
	end)

	it("should ignore the keys of an array that are not positions", function()
		local extraKeys: { [any]: any } = { 1, 2, [2.5] = "half", [0] = "zero", [-1] = "minus" }

		expect(Pattern.seq(1, 2):Test({ 1, 2, n = 2 })).toBe(true)
		expect(Pattern.seq(1, 2):Test(extraKeys)).toBe(true)
	end)

	it("should not match the elements of a strict sequence of another size", function()
		local counter, calls = countingExtractor()
		local pattern = Pattern.seq(counter, counter)

		expect(pattern:Test(List.of(1, 2, 3))).toBe(false)
		expect(pattern:Test(IArray.of(1))).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 3))).toBe(false)
		expect(pattern:Test({ 1, 2, 3 })).toBe(false)
		expect(calls()).toBe(0)
		expect(pattern:Test(List.of(1, 2))).toBe(true)
		expect(calls()).toBe(2)
	end)

	it("should compute a lazy list one element past the last pattern at most", function()
		local naturals, computed = countingNaturals()

		expect(Pattern.seq(1, 2):Test(naturals)).toBe(false)
		expect(computed()).toBe(3)
		expect(tostring(naturals)).toBe("LazyList(1, 2, 3, <not computed>)")
	end)

	it("should stop computing a lazy list at the first element that does not match", function()
		local naturals, computed = countingNaturals()

		expect(Pattern.seq(9, 9):Test(naturals)).toBe(false)
		expect(computed()).toBe(1)
	end)

	it("should match a lazy list of exactly as many elements", function()
		local naturals, computed = countingNaturals()
		local firstTwo = naturals:Take(2)

		expect({ select(2, Pattern.seq(Pattern.var(), Pattern.var()):Match(firstTwo)) }).toEqual({ 1, 2 })
		expect(computed()).toBe(2)
		expect(Pattern.seq(1, 2, 3):Test(firstTwo)).toBe(false)
	end)

	it("should match the elements of a range", function()
		expect(Pattern.seq(3, 2, 1):Test(Range.inclusive(3, 1, -1))).toBe(true)
		expect(Pattern.seq(0, 5):Test(Range.exclusive(0, 10, 5))).toBe(true)
	end)

	it("should not match a sequence of the same size whose element does not match", function()
		local pattern = Pattern.seq(1, 3)

		expect(pattern:Test(List.of(1, 2))).toBe(false)
		expect(pattern:Test(IArray.of(1, 2))).toBe(false)
		expect(pattern:Test(LazyList.of(1, 2))).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 2))).toBe(false)
		expect(pattern:Test({ 1, 2 })).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 3, 2))).toBe(true)
	end)

	it("should answer quickly for long sequences", function()
		local numbers = table.create(30000, 1)

		expect(Pattern.seq(1):Test(List.range(1, 30001))).toBe(false)
		expect(Pattern.seq(1):Test(IArray.from(numbers))).toBe(false)
		expect(Pattern.seq(1):Test(numbers)).toBe(false)
		expect(Pattern.seq(1):Test(LazyList.from(1))).toBe(false)
		expect(Pattern.seq(1):Test(Range.inclusive(1, 30000))).toBe(false)
	end)

	it("should reject a nil pattern in the middle or at the end", function()
		local ok, message = pcall(Pattern.seq, 1, nil)

		expect(ok).toBe(false)
		expect(string.match(tostring(message), "Bad pattern$")).toBe("Bad pattern")
		expect(function()
			Pattern.seq(1, nil, 3)
		end).toThrow("Bad pattern")
		expect(function()
			Pattern.seq(1, nil)
		end).toThrow("Bad pattern")
		expect(function()
			Pattern.seq(nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.seqRest(patterns, rest)", function()
	it("should hand the rest of an array over as a new array", function()
		local array = { 1, 2, 3, 4 }
		local matched, first, rest = Pattern.seqRest({ Pattern.var(), 2 }, Pattern.var()):Match(array)

		expect(matched).toBe(true)
		expect(first).toBe(1)
		expect(rest).toEqual({ 3, 4 })
		expect(rawequal(rest, array)).toBe(false)

		rest[1] = 30
		expect(array).toEqual({ 1, 2, 3, 4 })
	end)

	it("should leave out the keys of an array that are not positions", function()
		local _, rest = Pattern.seqRest({ 1 }, Pattern.var()):Match({ 1, 2, 3, n = 3 })

		expect(rest).toEqual({ 2, 3 })
	end)

	it("should hand the rest of a list over as its own tail", function()
		local list = List.of(1, 2, 3, 4)
		local _, rest = Pattern.seqRest({ 1, 2 }, Pattern.var()):Match(list)

		expect(rawequal(rest, list:Tail():Tail())).toBe(true)
	end)

	it("should hand the rest of an IArray over as an IArray", function()
		local _, rest = Pattern.seqRest({ 1, 2 }, Pattern.var()):Match(IArray.of(1, 2, 3, 4))

		expect(IArray.isIArray(rest)).toBe(true)
		expect(rest:ToArray()).toEqual({ 3, 4 })
	end)

	it("should hand the rest of a range over as a range", function()
		local _, rest = Pattern.seqRest({ 1, 2 }, Pattern.var()):Match(Range.inclusive(1, 5))

		expect(Range.isRange(rest)).toBe(true)
		expect(rest == Range.inclusive(3, 5)).toBe(true)
	end)

	it("should hand the rest of a lazy list over without computing it", function()
		local naturals, computed = countingNaturals()
		local matched, rest = Pattern.seqRest({ 1, 2 }, Pattern.var()):Match(naturals)

		expect(matched).toBe(true)
		expect(computed()).toBe(2)
		expect(tostring(rest)).toBe("LazyList(<not computed>)")
		expect(rawequal(rest, naturals:Tail():Tail())).toBe(true)
		expect(rest:Head()).toBe(3)
		expect(computed()).toBe(3)
	end)

	it("should hand an empty rest over when nothing remains", function()
		local pattern = Pattern.seqRest({ 1, 2 }, Pattern.var())

		expect((select(2, pattern:Match({ 1, 2 })))).toEqual({})
		expect(rawequal(select(2, pattern:Match(List.of(1, 2))), List.empty())).toBe(true)
		expect((select(2, pattern:Match(IArray.of(1, 2))):IsEmpty())).toBe(true)
		expect((select(2, pattern:Match(Range.inclusive(1, 2))):IsEmpty())).toBe(true)
		expect((select(2, pattern:Match(LazyList.of(1, 2))):IsEmpty())).toBe(true)
		expect(Pattern.seqRest({ 1, 2 }, Pattern.empty()):Test(List.of(1, 2))).toBe(true)
	end)

	it("should hand the whole sequence over without patterns", function()
		local pattern = Pattern.seqRest({}, Pattern.var())
		local list = List.of(1, 2)
		local lazy = LazyList.from(1)
		local iarray = IArray.of(1, 2)
		local array = { 1, 2 }

		expect(rawequal(select(2, pattern:Match(list)), list)).toBe(true)
		expect(rawequal(select(2, pattern:Match(lazy)), lazy)).toBe(true)
		expect(rawequal(select(2, pattern:Match(iarray)), iarray)).toBe(true)
		expect((select(2, pattern:Match(array)))).toEqual({ 1, 2 })
		expect(rawequal(select(2, pattern:Match(array)), array)).toBe(false)
		expect(pattern:Test({})).toBe(true)
		expect(pattern:Test(List.empty())).toBe(true)
	end)

	it("should not match a sequence that is too short", function()
		local counter, calls = countingExtractor()
		local pattern = Pattern.seqRest({ 1, 2 }, counter)

		expect(pattern:Test({ 1 })).toBe(false)
		expect(pattern:Test(List.of(1))).toBe(false)
		expect(pattern:Test(IArray.of(1))).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 1))).toBe(false)
		expect(pattern:Test(LazyList.of(1))).toBe(false)
		expect(pattern:Test(List.empty())).toBe(false)
		expect(calls()).toBe(0)
	end)

	it("should compare the size of a strict sequence before matching any element", function()
		local counter, calls = countingExtractor()
		local pattern = Pattern.seqRest({ counter, counter }, Pattern.any())

		expect(pattern:Test({ 1 })).toBe(false)
		expect(pattern:Test(List.of(1))).toBe(false)
		expect(pattern:Test(IArray.of(1))).toBe(false)
		expect(pattern:Test(Range.inclusive(1, 1))).toBe(false)
		expect(calls()).toBe(0)
		expect(pattern:Test(List.of(1, 2, 3))).toBe(true)
		expect(calls()).toBe(2)
	end)

	it("should not capture past the end of an array that is too short", function()
		local pattern = Pattern.seqRest({ Pattern.var(), Pattern.var() }, Pattern.var())

		expect(select("#", pattern:Match({ "only" }))).toBe(1)
		expect(pattern:Test({})).toBe(false)
	end)

	it("should not match when a leading pattern or the rest does not", function()
		local pattern = Pattern.seqRest({ 1, Pattern.var() }, Pattern.empty())

		expect(pattern:Test({ 2, 2 })).toBe(false)
		expect(pattern:Test(List.of(1, 2, 3))).toBe(false)
		expect(select("#", pattern:Match(List.of(1, 2, 3)))).toBe(1)
		expect((select(2, pattern:Match(List.of(1, 2))))).toBe(2)
	end)

	it("should not match a value that is not a sequence", function()
		local pattern = Pattern.seqRest({}, Pattern.any())
		local holey: { any } = { 1, nil, 3 }
		local pastLength: { any } = { 1, 2, [4] = 4 }

		expect(pattern:Test(Tuple.new(1, 2))).toBe(false)
		expect(pattern:Test(HashSet.of(1))).toBe(false)
		expect(pattern:Test(Option.some(1))).toBe(false)
		expect(pattern:Test("abc")).toBe(false)
		expect(pattern:Test({ a = 1 })).toBe(false)
		expect(pattern:Test(holey)).toBe(false)
		expect(pattern:Test(pastLength)).toBe(false)
		expect(Pattern.seqRest({ 1 }, Pattern.any()):Test(pastLength)).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
	end)

	it("should capture the leading elements before the rest", function()
		local pattern = Pattern.seqRest({ Pattern.var(), Pattern.var() }, Pattern.seq(Pattern.var()))
		local matched, first, second, third = pattern:Match(List.of("a", "b", "c"))

		expect(matched).toBe(true)
		expect({ first, second, third }).toEqual({ "a", "b", "c" })
		expect(pattern:GetCaptureCount()).toBe(3)
	end)

	it("should keep its own copy of the patterns", function()
		local patterns: { any } = { 1 }
		local pattern = Pattern.seqRest(patterns, Pattern.any())
		patterns[1] = 2

		expect(pattern:Test({ 1, 5 })).toBe(true)
		expect(pattern:Test({ 2, 5 })).toBe(false)
	end)

	it("should take long sequences without recursion", function()
		local long = List.range(1, 30001)
		local _, rest = Pattern.seqRest({ 1 }, Pattern.var()):Match(long)
		local _, restOfArray = Pattern.seqRest({ 1 }, Pattern.var()):Match(long:ToArray())

		expect(rawequal(rest, long:Tail())).toBe(true)
		expect(#restOfArray).toBe(29999)
		expect(restOfArray[29999]).toBe(30000)
	end)

	it("should reject patterns that are not a plain array without holes", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			Pattern.seqRest(nil :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest(5 :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest(List.of(1) :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest(Tuple.new(1, 2) :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest(IArray.of(1, 2) :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest({ a = 1 } :: any, Pattern.any())
		end).toThrow("Bad patterns")
		expect(function()
			Pattern.seqRest(holey, Pattern.any())
		end).toThrow("Bad patterns")
	end)

	it("should reject a nil rest", function()
		expect(function()
			Pattern.seqRest({ 1 }, nil)
		end).toThrow("Bad rest")
	end)
end)

describe("Pattern.tuple(...)", function()
	it("should match a tuple of exactly as many fields and capture in order", function()
		local pattern = Pattern.tuple(Pattern.var(), "b", Pattern.var())
		local matched, first, third = pattern:Match(Tuple.new("a", "b", "c"))

		expect(matched).toBe(true)
		expect(first).toBe("a")
		expect(third).toBe("c")
		expect(pattern:Test(Tuple.new("a", "x", "c"))).toBe(false)
	end)

	it("should capture nil fields in the middle and at the end", function()
		local pattern = Pattern.tuple(Pattern.var(), Pattern.var())

		expect(select("#", pattern:Match(Tuple.new(nil, nil)))).toBe(3)
		expect((pattern:Match(Tuple.new(nil, nil)))).toBe(true)
		expect((select(2, pattern:Match(Tuple.new(nil, nil))))).toBeNil()
		expect((select(3, pattern:Match(Tuple.new(nil, nil))))).toBeNil()
		expect((select(3, pattern:Match(Tuple.new(nil, 2))))).toBe(2)
		expect(select("#", pattern:Match(Tuple.new(1, nil)))).toBe(3)
		expect((select(3, pattern:Match(Tuple.new(1, nil))))).toBeNil()
	end)

	it("should not match a tuple of another size", function()
		local pattern = Pattern.tuple(Pattern.any(), Pattern.any())

		expect(pattern:Test(Tuple.new(1))).toBe(false)
		expect(pattern:Test(Tuple.new(1, 2, 3))).toBe(false)
		expect(pattern:Test(Tuple.new(1, nil, nil))).toBe(false)
	end)

	it("should match the empty tuple without patterns", function()
		expect(Pattern.tuple():Test(Tuple.new())).toBe(true)
		expect(Pattern.tuple():Test(Tuple.new(1))).toBe(false)
	end)

	it("should not match a value that is not a tuple", function()
		local pattern = Pattern.tuple(1, 2)

		expect(pattern:Test({ 1, 2 })).toBe(false)
		expect(pattern:Test(List.of(1, 2))).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
	end)

	it("should match nested tuples", function()
		local pattern = Pattern.tuple(Pattern.var(), Pattern.tuple(Pattern.var(), Pattern.var()))

		expect({ select(2, pattern:Match(Tuple.new(1, Tuple.new(2, 3)))) }).toEqual({ 1, 2, 3 })
		expect(Pattern.tuple(1, Tuple.new(2, 3)):Test(Tuple.new(1, Tuple.new(2, 3)))).toBe(true)
	end)

	it("should reject a nil pattern in the middle or at the end", function()
		expect(function()
			Pattern.tuple(1, nil, 3)
		end).toThrow("Bad pattern")
		expect(function()
			Pattern.tuple(1, nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.caseClass(companion, ...)", function()
	it("should match an instance whose fields match and capture in order", function()
		local pattern = Pattern.caseClass(Point, Pattern.var(), Pattern.var())
		local matched, x, y = pattern:Match(Point.new(1, 2))

		expect(matched).toBe(true)
		expect(x).toBe(1)
		expect(y).toBe(2)
		expect(Pattern.caseClass(Point, 1, Pattern.any()):Test(Point.new(2, 2))).toBe(false)
	end)

	it("should not match an instance of another class or a value that is not an instance", function()
		local pattern = Pattern.caseClass(Point, Pattern.any(), Pattern.any())

		expect(pattern:Test(Vector.new(1, 2))).toBe(false)
		expect(pattern:Test({ x = 1, y = 2 })).toBe(false)
		expect(pattern:Test(Point)).toBe(false)
		expect(pattern:Test(nil)).toBe(false)
	end)

	it("should capture a field that holds nil", function()
		local pattern = Pattern.caseClass(Point, Pattern.var(), Pattern.var())

		expect(select("#", pattern:Match(Point.new(nil, nil)))).toBe(3)
		expect((select(2, pattern:Match(Point.new(nil, 2))))).toBeNil()
		expect((select(3, pattern:Match(Point.new(1, nil))))).toBeNil()
	end)

	it("should match the class cases of an enum", function()
		local circle = Pattern.caseClass(Shape.Circle, Pattern.var())

		expect((select(2, circle:Match(Shape.Circle.new(2))))).toBe(2)
		expect(circle:Test(Shape.Rectangle.new(2, 2))).toBe(false)
		expect(circle:Test(Shape.Empty)).toBe(false)
		expect(Pattern.caseClass(Shape.Reset):Test(Shape.Reset.new())).toBe(true)
		expect(Pattern.caseClass(Shape.Reset):Test(Shape.Empty)).toBe(false)
	end)

	it("should match nested instances", function()
		local Line = CaseClass.define("Line", { "from", "to" })
		local fromOrigin =
			Pattern.caseClass(Line, Point.new(0, 0), Pattern.caseClass(Point, Pattern.var(), Pattern.var()))

		expect({ select(2, fromOrigin:Match(Line.new(Point.new(0, 0), Point.new(3, 4)))) }).toEqual({ 3, 4 })
		expect(fromOrigin:Test(Line.new(Point.new(1, 0), Point.new(3, 4)))).toBe(false)
		expect(fromOrigin:GetCaptureCount()).toBe(2)
	end)

	it("should check the number of patterns when it is built", function()
		expect(function()
			Pattern.caseClass(Point, Pattern.var())
		end).toThrow("[Pattern.caseClass] - expected 2 patterns for Point, got 1")
		expect(function()
			Pattern.caseClass(Point, 1, 2, 3)
		end).toThrow("[Pattern.caseClass] - expected 2 patterns for Point, got 3")
		expect(function()
			Pattern.caseClass(Shape.Circle)
		end).toThrow("[Pattern.caseClass] - expected 1 pattern for Circle, got 0")
		expect(function()
			Pattern.caseClass(Shape.Reset, 1)
		end).toThrow("[Pattern.caseClass] - expected 0 patterns for Reset, got 1")
	end)

	it("should reject a companion that is not one", function()
		expect(function()
			Pattern.caseClass(nil, 1, 2)
		end).toThrow("Bad companion")
		expect(function()
			Pattern.caseClass(Point.new(1, 2), 1, 2)
		end).toThrow("Bad companion")
		expect(function()
			Pattern.caseClass(Shape)
		end).toThrow("Bad companion")
		expect(function()
			Pattern.caseClass(Shape.Empty)
		end).toThrow("Bad companion")
		expect(function()
			Pattern.caseClass({}, 1)
		end).toThrow("Bad companion")
	end)

	it("should reject a nil pattern", function()
		expect(function()
			Pattern.caseClass(Point, nil, 2)
		end).toThrow("Bad pattern")
		expect(function()
			Pattern.caseClass(Point, 1, nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.anyOf(...)", function()
	it("should match what any alternative matches", function()
		local primary = Pattern.anyOf("red", "green", "blue")

		expect(primary:Test("red")).toBe(true)
		expect(primary:Test("blue")).toBe(true)
		expect(primary:Test("pink")).toBe(false)
		expect(select("#", primary:Match("red"))).toBe(1)
		expect(primary:GetCaptureCount()).toBe(0)
	end)

	it("should take patterns as alternatives", function()
		local nothing = Pattern.anyOf(Pattern.none(), Pattern.some(Pattern.value(nil)))

		expect(nothing:Test(Option.none())).toBe(true)
		expect(nothing:Test(Option.some(nil))).toBe(true)
		expect(nothing:Test(Option.some(1))).toBe(false)
		expect(Pattern.anyOf(Pattern.any()):Test(nil)).toBe(true)
	end)

	it("should leave the captures of the patterns around it in place", function()
		local pattern = Pattern.tuple(Pattern.anyOf("a", "b"), Pattern.var())

		expect({ pattern:Match(Tuple.new("b", "kept")) }).toEqual({ true, "kept" } :: { any })
		expect(pattern:Test(Tuple.new("c", "kept"))).toBe(false)
	end)

	it("should try the alternatives in order and stop at the first that matches", function()
		local tried: { string } = {}
		local function alternative(name: string, result: boolean)
			return Pattern.extractor(function(_value: any)
				table.insert(tried, name)
				return result
			end)
		end
		local pattern = Pattern.anyOf(alternative("a", false), alternative("b", true), alternative("c", true))

		expect(pattern:Test(1)).toBe(true)
		expect(tried).toEqual({ "a", "b" })
	end)

	it("should reject alternatives that capture when it is built", function()
		expect(function()
			Pattern.anyOf(Pattern.var(), 1)
		end).toThrow("[Pattern.anyOf] - alternative 1 captures 1 value, but an alternative cannot capture")
		expect(function()
			Pattern.anyOf(1, Pattern.some(Pattern.var()))
		end).toThrow("[Pattern.anyOf] - alternative 2 captures 1 value, but an alternative cannot capture")
		expect(function()
			Pattern.anyOf(1, 2, Pattern.bind(Pattern.var()))
		end).toThrow("[Pattern.anyOf] - alternative 3 captures 2 values, but an alternative cannot capture")
	end)

	it("should reject a call without alternatives", function()
		expect(function()
			Pattern.anyOf()
		end).toThrow("[Pattern.anyOf] - expected at least 1 alternative, got 0")
	end)

	it("should reject a nil alternative", function()
		expect(function()
			Pattern.anyOf(1, nil, 3)
		end).toThrow("Bad pattern")
		expect(function()
			Pattern.anyOf(1, nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.extractor(unapply, ...)", function()
	it("should read a boolean without patterns", function()
		local positive = Pattern.extractor(function(value: any)
			return type(value) == "number" and value > 0
		end)

		expect(positive:Test(5)).toBe(true)
		expect(positive:Test(-5)).toBe(false)
		expect(positive:Test("5")).toBe(false)
		expect(select("#", positive:Match(5))).toBe(1)
	end)

	it("should read an option without patterns", function()
		local number = Pattern.extractor(function(value: any)
			return Option.of(tonumber(value))
		end)

		expect(number:Test("42")).toBe(true)
		expect(number:Test("lots")).toBe(false)
		expect(select("#", number:Match("42"))).toBe(1)
		expect(Pattern.extractor(function(_value: any)
			return Option.some(nil)
		end):Test(1)).toBe(true)
	end)

	it("should match the value of the option against one pattern", function()
		local number = Pattern.extractor(function(value: any)
			return Option.of(tonumber(value))
		end, Pattern.var())

		expect({ select(2, number:Match("42")) }).toEqual({ 42 })
		expect((number:Match("lots"))).toBe(false)
		expect(Pattern.extractor(function(value: any)
			return Option.of(tonumber(value))
		end, 42):Test("42")).toBe(true)
		expect(Pattern.extractor(function(value: any)
			return Option.of(tonumber(value))
		end, 42):Test("43")).toBe(false)
	end)

	it("should leave the captures of the patterns around it in place", function()
		local pattern = Pattern.tuple(
			Pattern.extractor(function(value: any)
				return Option.of(tonumber(value))
			end),
			Pattern.var()
		)

		expect({ pattern:Match(Tuple.new("1", "kept")) }).toEqual({ true, "kept" } :: { any })
	end)

	it("should capture the nil of a Some that holds nil", function()
		local pattern = Pattern.extractor(function(_value: any)
			return Option.some(nil)
		end, Pattern.var())

		expect(select("#", pattern:Match(1))).toBe(2)
		expect((select(2, pattern:Match(1)))).toBeNil()
	end)

	it("should hand a tuple to a single pattern", function()
		local pattern = Pattern.extractor(function(_value: any)
			return Option.some(Tuple.new(1, 2))
		end, Pattern.var())

		expect((select(2, pattern:Match("x")) == Tuple.new(1, 2))).toBe(true)
	end)

	it("should match the fields of a tuple against several patterns", function()
		local function split(value: any): Option.Option<any>
			local first, last = string.match(tostring(value), "^(%a+) (%a+)$")
			if first == nil then
				return Option.none()
			end

			return Option.some(Tuple.new(first, last))
		end
		local fullName = Pattern.extractor(split, Pattern.var(), Pattern.var())

		expect({ select(2, fullName:Match("Ada Lovelace")) }).toEqual({ "Ada", "Lovelace" })
		expect(fullName:Test("Ada")).toBe(false)
		expect(Pattern.extractor(split, "Ada", Pattern.any()):Test("Grace Hopper")).toBe(false)
		expect(fullName:GetCaptureCount()).toBe(2)
	end)

	it("should capture nil fields of the tuple", function()
		local pattern = Pattern.extractor(function(_value: any)
			return Option.some(Tuple.new(nil, nil))
		end, Pattern.var(), Pattern.var())

		expect(select("#", pattern:Match(1))).toBe(3)
		expect((pattern:Match(1))).toBe(true)
	end)

	it("should call unapply once for each match, with the value", function()
		local received: { any } = {}
		local pattern = Pattern.extractor(function(value: any)
			table.insert(received, value)
			return Option.some(value)
		end, Pattern.var())

		pattern:Match("a")
		pattern:Test("b")
		expect(received).toEqual({ "a", "b" })
	end)

	it("should only read the first result of unapply", function()
		local function firstNone(): any
			return Option.none(), Option.some(1)
		end
		local function firstFalse(): any
			return false, true
		end

		expect(Pattern.extractor(firstNone :: any, Pattern.any()):Test(1)).toBe(false)
		expect(Pattern.extractor(firstFalse :: any):Test(1)).toBe(false)
	end)

	it("should reject what unapply returns when it is not what the patterns need", function()
		local function returning(result: any): (value: any) -> any
			return function(_value: any): any
				return result
			end
		end

		expect(function()
			Pattern.extractor(returning(nil)):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(5)):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(true), Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(5), Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(Option.some(5)), Pattern.any(), Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(Option.some(Tuple.new(1, 2, 3))), Pattern.any(), Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(returning(Option.some({ 1, 2 })), Pattern.any(), Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
	end)

	it("should not check the value of None", function()
		local pattern = Pattern.extractor(function(_value: any)
			return Option.none()
		end, Pattern.any(), Pattern.any())

		expect(pattern:Test(1)).toBe(false)
	end)

	it("should let an error of unapply through", function()
		local pattern = Pattern.extractor(function(_value: any): any
			error("unapply failed")
		end)

		expect(function()
			pattern:Test(1)
		end).toThrow("unapply failed")
	end)

	it("should reject an unapply that is not a function", function()
		expect(function()
			Pattern.extractor(nil :: any)
		end).toThrow("Bad unapply")
		expect(function()
			Pattern.extractor(Option.some(1) :: any)
		end).toThrow("Bad unapply")
	end)

	it("should reject a nil pattern", function()
		expect(function()
			Pattern.extractor(Option.of, nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.stringMatch(luaPattern, ...)", function()
	it("should match the captures in order", function()
		local setting = Pattern.stringMatch("^(%a+)=(%d+)$", Pattern.var(), Pattern.var())

		expect({ select(2, setting:Match("speed=16")) }).toEqual({ "speed", "16" })
		expect((setting:Match("speed"))).toBe(false)
		expect(select("#", setting:Match("speed"))).toBe(1)
		expect(Pattern.stringMatch("^(%a+)=(%d+)$", "speed", Pattern.var()):Test("jump=2")).toBe(false)
	end)

	it("should match the whole match when the Lua pattern has no captures", function()
		expect((select(2, Pattern.stringMatch("%d+", Pattern.var()):Match("level 12")))).toBe("12")
		expect(Pattern.stringMatch("%d+", "12"):Test("level 12")).toBe(true)
		expect(Pattern.stringMatch("%d+", "13"):Test("level 12")).toBe(false)
	end)

	it("should only test the string without patterns", function()
		expect(Pattern.stringMatch("^/"):Test("/dance")).toBe(true)
		expect(Pattern.stringMatch("^/"):Test("dance")).toBe(false)
		expect(select("#", Pattern.stringMatch("^(%a+)=(%d+)$"):Match("speed=16"))).toBe(1)
		expect(Pattern.stringMatch("^(%a+)=(%d+)$"):GetCaptureCount()).toBe(0)
	end)

	it("should match position captures and empty captures", function()
		expect({ select(2, Pattern.stringMatch("()b()", Pattern.var(), Pattern.var()):Match("abc")) }).toEqual({ 2, 3 })
		expect((select(2, Pattern.stringMatch("^(%d*)$", Pattern.var()):Match("")))).toBe("")
	end)

	it("should only match strings", function()
		local digits = Pattern.stringMatch("%d+")

		expect(digits:Test(12)).toBe(false)
		expect(digits:Test(nil)).toBe(false)
		expect(digits:Test({ "12" })).toBe(false)
		expect(digits:Test(setmetatable({}, {
			__tostring = function()
				return "12"
			end,
		}))).toBe(false)
	end)

	it("should error when a matching string has a different number of captures than patterns", function()
		expect(function()
			Pattern.stringMatch("^(%a+)=(%d+)$", Pattern.var()):Match("speed=16")
		end).toThrow("[Pattern.stringMatch] - expected 2 patterns for ^(%a+)=(%d+)$, got 1")
		expect(function()
			Pattern.stringMatch("%d+", Pattern.var(), Pattern.var()):Match("12")
		end).toThrow("[Pattern.stringMatch] - expected 1 pattern for %d+, got 2")
	end)

	it("should not error for a string that does not match", function()
		expect(Pattern.stringMatch("^(%a+)=(%d+)$", Pattern.var()):Test("speed")).toBe(false)
	end)

	it("should only error for an invalid Lua pattern when matching reaches the invalid part", function()
		local unclosed = Pattern.stringMatch("a[")
		local unfinished = Pattern.stringMatch("(%d+", Pattern.var())

		expect(unclosed:Test("b")).toBe(false)
		expect(function()
			unclosed:Test("a")
		end).toThrow("malformed pattern (missing ']')")
		expect((unfinished:Match("x"))).toBe(false)
		expect(function()
			unfinished:Match("1")
		end).toThrow("unfinished capture")
	end)

	it("should reject a Lua pattern that is not a string", function()
		expect(function()
			Pattern.stringMatch(nil :: any)
		end).toThrow("Bad luaPattern")
		expect(function()
			Pattern.stringMatch(5 :: any)
		end).toThrow("Bad luaPattern")
	end)

	it("should reject a nil pattern", function()
		expect(function()
			Pattern.stringMatch("(%a+)", nil)
		end).toThrow("Bad pattern")
	end)
end)

describe("Pattern.isPattern(value)", function()
	it("should accept patterns of every kind", function()
		expect(Pattern.isPattern(Pattern.any())).toBe(true)
		expect(Pattern.isPattern(Pattern.value(nil))).toBe(true)
		expect(Pattern.isPattern(Pattern.seq(1, 2))).toBe(true)
		expect(Pattern.isPattern(Pattern.caseClass(Point, 1, 2))).toBe(true)
	end)

	it("should reject other values", function()
		expect(Pattern.isPattern(nil)).toBe(false)
		expect(Pattern.isPattern(5)).toBe(false)
		expect(Pattern.isPattern("var")).toBe(false)
		expect(Pattern.isPattern({})).toBe(false)
		expect(Pattern.isPattern(Option.some(1))).toBe(false)
		expect(Pattern.isPattern(print)).toBe(false)
	end)
end)

describe("Pattern.from(value)", function()
	it("should return a pattern itself", function()
		local pattern = Pattern.some(Pattern.var())

		expect(rawequal(Pattern.from(pattern), pattern)).toBe(true)
	end)

	it("should read any other value as a literal", function()
		local array = {}

		expect(Pattern.from(5):Test(5)).toBe(true)
		expect(Pattern.from(5):Test(6)).toBe(false)
		expect(Pattern.from(Tuple.new(1, 2)):Test(Tuple.new(1, 2))).toBe(true)
		expect(Pattern.from(array):Test(array)).toBe(true)
		expect(Pattern.from(array):Test({})).toBe(false)
		expect(Pattern.from(nil):Test(nil)).toBe(true)
		expect(Pattern.from(nil):Test(false)).toBe(false)
		expect(Pattern.from(5):GetCaptureCount()).toBe(0)
	end)

	it("should read false as a literal", function()
		expect(Pattern.from(false):Test(false)).toBe(true)
		expect(Pattern.from(false):Test(nil)).toBe(false)
		expect(Pattern.seq(false):Test({ false })).toBe(true)
		expect(Pattern.some(false):Test(Option.some(false))).toBe(true)
		expect(Pattern.some(false):Test(Option.some(nil))).toBe(false)
	end)
end)

describe("Pattern:Test(value)", function()
	it("should return exactly one boolean", function()
		local capturing = Pattern.tuple(Pattern.var(), Pattern.var())

		expect(select("#", capturing:Test(Tuple.new(1, 2)))).toBe(1)
		expect(capturing:Test(Tuple.new(1, 2))).toBe(true)
		expect(select("#", capturing:Test(5))).toBe(1)
		expect(capturing:Test(5)).toBe(false)
		expect(select("#", Pattern.any():Test(5))).toBe(1)
	end)
end)

describe("Pattern:Match(value)", function()
	it("should return true followed by exactly the captured values", function()
		local pattern = Pattern.seq(Pattern.var(), Pattern.any(), Pattern.var())

		expect(select("#", pattern:Match({ 1, 2, 3 }))).toBe(3)
		expect({ pattern:Match({ 1, 2, 3 }) }).toEqual({ true, 1, 3 } :: { any })
	end)

	it("should keep a captured nil in the middle and at the end", function()
		local pattern = Pattern.tuple(Pattern.var(), Pattern.var(), Pattern.var())
		local matched, first, second, third = pattern:Match(Tuple.new(1, nil, nil))

		expect(select("#", pattern:Match(Tuple.new(1, nil, nil)))).toBe(4)
		expect(matched).toBe(true)
		expect(first).toBe(1)
		expect(second).toBeNil()
		expect(third).toBeNil()
		expect(select("#", Pattern.some(Pattern.var()):Match(Option.some(nil)))).toBe(2)
	end)

	it("should return false alone when the value does not match", function()
		expect(select("#", Pattern.some(Pattern.var()):Match(Option.none()))).toBe(1)
		expect((Pattern.some(Pattern.var()):Match(Option.none()))).toBe(false)
	end)

	it("should leave no trace of a part that matched before another failed", function()
		local pattern = Pattern.tuple(Pattern.var(), Pattern.var(), 3)

		expect(select("#", pattern:Match(Tuple.new(1, 2, 4)))).toBe(1)
		expect({ pattern:Match(Tuple.new(5, 6, 3)) }).toEqual({ true, 5, 6 } :: { any })
	end)

	it("should allow one pattern to be used for several parts of another", function()
		local inner = Pattern.some(Pattern.var())
		local pattern = Pattern.tuple(inner, inner)

		expect({ pattern:Match(Tuple.new(Option.some(1), Option.some(2))) }).toEqual({ true, 1, 2 } :: { any })
		expect(pattern:Test(Tuple.new(Option.some(1), Option.none()))).toBe(false)
		expect(pattern:GetCaptureCount()).toBe(2)
	end)

	it("should give independent results for every call", function()
		local pattern = Pattern.some(Pattern.var())
		local _, first = pattern:Match(Option.some("a"))
		local _, second = pattern:Match(Option.some("b"))

		expect(first).toBe("a")
		expect(second).toBe("b")
	end)

	it("should allow a pattern to be matched again while it is matching", function()
		local inner: any = nil
		local pattern = Pattern.tuple(
			Pattern.var(),
			Pattern.extractor(function(value: any): Option.Option<any>
				if Tuple.isTuple(value) then
					return Option.some(Tuple.new(inner:Match(value)))
				end

				return Option.none()
			end, Pattern.var())
		)
		inner = pattern

		local matched, outer, nested = pattern:Match(Tuple.new("a", Tuple.new("b", 5)))

		expect(matched).toBe(true)
		expect(outer).toBe("a")
		expect(nested == Tuple.new(false)).toBe(true)
	end)
end)

describe("Pattern:GetCaptureCount()", function()
	it("should count every value a pattern captures", function()
		expect(Pattern.any():GetCaptureCount()).toBe(0)
		expect(Pattern.var():GetCaptureCount()).toBe(1)
		expect(Pattern.value(1):GetCaptureCount()).toBe(0)
		expect(Pattern.type("number"):GetCaptureCount()).toBe(1)
		expect(Pattern.isA(Point):GetCaptureCount()).toBe(1)
		expect(Pattern.instance("Part"):GetCaptureCount()).toBe(1)
		expect(Pattern.left(Pattern.var()):GetCaptureCount()).toBe(1)
		expect(Pattern.right(Pattern.any()):GetCaptureCount()).toBe(0)
		expect(Pattern.success(Pattern.var()):GetCaptureCount()).toBe(1)
		expect(Pattern.failure(Pattern.var()):GetCaptureCount()).toBe(1)
		expect(Pattern.cons(Pattern.var(), Pattern.var()):GetCaptureCount()).toBe(2)
		expect(Pattern.seq(Pattern.var(), 1, Pattern.var()):GetCaptureCount()).toBe(2)
		expect(Pattern.seqRest({ Pattern.var() }, Pattern.var()):GetCaptureCount()).toBe(2)
		expect(Pattern.tuple(Pattern.var(), Pattern.tuple(Pattern.var(), Pattern.var())):GetCaptureCount()).toBe(3)
		expect(Pattern.caseClass(Point, Pattern.var(), Pattern.bind(Pattern.var())):GetCaptureCount()).toBe(3)
		expect(Pattern.anyOf(1, 2):GetCaptureCount()).toBe(0)
		expect(Pattern.extractor(Option.of, Pattern.var()):GetCaptureCount()).toBe(1)
		expect(Pattern.stringMatch("(%a)(%a)", Pattern.var(), Pattern.var()):GetCaptureCount()).toBe(2)
	end)
end)

describe("Pattern:_matchInto(value, captures, count)", function()
	it("should write the captures after position count and return the count after them", function()
		local captures: { any } = { "kept" }
		local matched, count = Pattern.tuple(Pattern.var(), Pattern.var()):_matchInto(Tuple.new(1, 2), captures, 1)

		expect(matched).toBe(true)
		expect(count).toBe(3)
		expect(captures).toEqual({ "kept", 1, 2 } :: { any })
	end)

	it("should return false and the count it was given when the value does not match", function()
		local captures: { any } = { "kept" }
		local matched, count = Pattern.tuple(Pattern.var(), 3):_matchInto(Tuple.new(1, 2), captures, 1)

		expect(matched).toBe(false)
		expect(count).toBe(1)
		expect(captures[1]).toBe("kept")
	end)

	it("should not write to the table for a pattern that captures nothing", function()
		local captures: { any } = {}
		local matched, count = Pattern.some(1):_matchInto(Option.some(1), captures, 0)

		expect(matched).toBe(true)
		expect(count).toBe(0)
		expect(next(captures)).toBeNil()
	end)
end)

describe("matching a value made by another copy of this package", function()
	it("should recognize options, eithers and tries by their methods", function()
		expect({ select(2, Pattern.some(Pattern.var()):Match(fromAnotherCopy(Option.some(1)))) }).toEqual({ 1 })
		expect(Pattern.none():Test(fromAnotherCopy(Option.none()))).toBe(true)
		expect(Pattern.left(1):Test(fromAnotherCopy(Either.left(1)))).toBe(true)
		expect(Pattern.right(1):Test(fromAnotherCopy(Either.right(1)))).toBe(true)
		expect(Pattern.success(1):Test(fromAnotherCopy(Try.success(1)))).toBe(true)
		expect(Pattern.failure("boom"):Test(fromAnotherCopy(Try.failure("boom")))).toBe(true)
	end)

	it("should recognize every kind of sequence by its methods", function()
		local pair = Pattern.seq(Pattern.var(), Pattern.var())

		expect({ select(2, pair:Match(fromAnotherCopy(List.of(1, 2)))) }).toEqual({ 1, 2 })
		expect({ select(2, pair:Match(fromAnotherCopy(LazyList.of(1, 2)))) }).toEqual({ 1, 2 })
		expect({ select(2, pair:Match(fromAnotherCopy(IArray.of(1, 2)))) }).toEqual({ 1, 2 })
		expect({ select(2, pair:Match(fromAnotherCopy(Range.inclusive(1, 2)))) }).toEqual({ 1, 2 })
		expect(Pattern.cons(1, Pattern.any()):Test(fromAnotherCopy(List.of(1, 2)))).toBe(true)
		expect(Pattern.empty():Test(fromAnotherCopy(IArray.empty()))).toBe(true)
		expect(Pattern.seqRest({ 1 }, Pattern.any()):Test(fromAnotherCopy(LazyList.of(1, 2)))).toBe(true)
	end)

	it("should only look the methods of a class named like a sequence class up on a value", function()
		local reads = 0
		local Counted = {}
		Counted.__index = Counted
		setmetatable(Counted, {
			__index = function(_self: any, _key: any): any
				reads += 1
				return nil
			end,
		})
		local object = setmetatable({}, Counted)

		expect(Pattern.seq():Test(object)).toBe(false)
		expect(Pattern.seqRest({}, Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.empty():Test(object)).toBe(false)
		expect(reads).toBe(0)

		Counted.ClassName = "List"
		expect(Pattern.seq():Test(object)).toBe(false)
		expect(reads).toBeGreaterThan(0)
	end)
end)

describe("matching an object whose class raises on a missing member", function()
	it("should not match the patterns of the classes of this package", function()
		local object = newStrictObject()

		expect(Pattern.some(Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.none():Test(object)).toBe(false)
		expect(Pattern.left(Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.right(Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.success(Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.failure(Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.cons(Pattern.any(), Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.empty():Test(object)).toBe(false)
		expect(Pattern.seq():Test(object)).toBe(false)
		expect(Pattern.seqRest({}, Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.tuple():Test(object)).toBe(false)
		expect(Pattern.caseClass(Point, Pattern.any(), Pattern.any()):Test(object)).toBe(false)
		expect(Pattern.stringMatch("x"):Test(object)).toBe(false)
	end)

	it("should read the object as a literal", function()
		local object = newStrictObject()

		expect(Pattern.from(object):Test(object)).toBe(true)
		expect(Pattern.seq(object):Test({ object })).toBe(true)
		expect(Pattern.some(object):Test(Option.some(object))).toBe(true)
		expect(Pattern.some(object):Test(Option.some({}))).toBe(false)
	end)

	it("should not match a predicate that raises for the object", function()
		local object = newStrictObject()
		local result = Match.of(object, {
			Match.case(Pattern.isA(Option.isOption), function()
				return "option"
			end),
			Match.case(Pattern.isA(List.isList, Pattern.any()), function()
				return "list"
			end),
			Match.case(Pattern.any(), function()
				return "other"
			end),
		})

		expect(Pattern.isA(Option.isOption):Test(object)).toBe(false)
		expect((Pattern.isA(Option.isOption):Match(object))).toBe(false)
		expect(Pattern.some(Pattern.isA(List.isList)):Test(Option.some(object))).toBe(false)
		expect(result).toBe("other")
	end)

	it("should read the class of the object as a class", function()
		local object = newStrictObject()
		local matched, captured = Pattern.isA(StrictClass):Match(object)

		expect(matched).toBe(true)
		expect(rawequal(captured, object)).toBe(true)
		expect(Pattern.isA(StrictClass):Test({})).toBe(false)
	end)

	it("should reject the object where a companion or the result of unapply is needed", function()
		local object = newStrictObject()

		expect(function()
			Pattern.caseClass(object)
		end).toThrow("Bad companion")
		expect(function()
			Pattern.extractor(function(_value: any): any
				return object
			end):Test(1)
		end).toThrow("Bad unapply result")
		expect(function()
			Pattern.extractor(function(_value: any): any
				return object
			end, Pattern.any()):Test(1)
		end).toThrow("Bad unapply result")
	end)
end)

describe("pattern immutability", function()
	it("should freeze every pattern", function()
		local patterns: { any } = {
			Pattern.bind(Pattern.var()),
			Pattern.some(1),
			Pattern.seq(1, 2),
			Pattern.seqRest({ 1 }, Pattern.any()),
			Pattern.caseClass(Point, 1, 2),
			Pattern.anyOf(1, 2),
			Pattern.stringMatch("x"),
		}

		for _, pattern in ipairs(patterns) do
			expect(table.isfrozen(pattern)).toBe(true)
		end
	end)
end)
