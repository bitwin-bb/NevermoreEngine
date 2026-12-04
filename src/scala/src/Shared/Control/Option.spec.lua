--!strict
--[[
	@class Option.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

describe("Option.some(value)", function()
	it("should hold the value", function()
		local option = Option.some(5)

		expect(option:IsDefined()).toBe(true)
		expect(option:NonEmpty()).toBe(true)
		expect(option:IsEmpty()).toBe(false)
		expect(option:Get()).toBe(5)
	end)

	it("should hold nil", function()
		local option = Option.some(nil)

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBeNil()
		expect(option == Option.none()).toBe(false)
	end)

	it("should hold false", function()
		local option = Option.some(false)

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBe(false)
	end)

	it("should be immutable", function()
		local option: any = Option.some(5)

		expect(table.isfrozen(option)).toBe(true)
		expect(function()
			option._value = 6
		end).toThrow()
	end)
end)

describe("Option.none()", function()
	it("should hold nothing", function()
		local option = Option.none()

		expect(option:IsEmpty()).toBe(true)
		expect(option:IsDefined()).toBe(false)
		expect(option:NonEmpty()).toBe(false)
	end)

	it("should always return the same object", function()
		expect(rawequal(Option.none(), Option.none())).toBe(true)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(Option.none() :: any)).toBe(true)
	end)
end)

describe("Option.empty()", function()
	it("should return None", function()
		local option = Option.empty()

		expect(rawequal(option, Option.none())).toBe(true)
		expect(option:IsEmpty()).toBe(true)
		expect(option:IsDefined()).toBe(false)
	end)

	it("should always return the same object", function()
		expect(rawequal(Option.empty(), Option.empty())).toBe(true)
	end)
end)

describe("Option.of(value)", function()
	it("should return None for nil", function()
		expect(rawequal(Option.of(nil), Option.none())).toBe(true)
	end)

	it("should return a Some for a value", function()
		expect(Option.of(5) == Option.some(5)).toBe(true)
	end)

	it("should return a Some for false", function()
		expect(Option.of(false) == Option.some(false)).toBe(true)
	end)
end)

describe("Option.when(condition, value)", function()
	it("should compute the value when the condition is true", function()
		local option = Option.when(true, function()
			return 5
		end)

		expect(option == Option.some(5)).toBe(true)
	end)

	it("should not compute the value when the condition is false", function()
		local calls = 0
		local option = Option.when(false, function()
			calls += 1
			return 5
		end)

		expect(option:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of the value function", function()
		local function both()
			return 5, "extra"
		end
		local function nothing() end

		expect(select("#", Option.when(true, both :: any))).toBe(1)
		expect(select("#", Option.when(true, nothing :: any))).toBe(1)
		expect(Option.when(true, both :: any):Get()).toBe(5)
		expect(Option.when(true, nothing :: any):IsDefined()).toBe(true)
		expect(Option.when(true, nothing :: any):Get()).toBeNil()
	end)

	it("should reject a value that is not a function", function()
		expect(function()
			Option.when(true, 5 :: any)
		end).toThrow("Bad value")
	end)
end)

describe("Option.unless(condition, value)", function()
	it("should compute the value when the condition is false", function()
		local option = Option.unless(false, function()
			return 5
		end)

		expect(option == Option.some(5)).toBe(true)
	end)

	it("should not compute the value when the condition is true", function()
		local calls = 0
		local option = Option.unless(true, function()
			calls += 1
			return 5
		end)

		expect(option:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of the value function", function()
		local function both()
			return 5, "extra"
		end
		local function nothing() end

		expect(select("#", Option.unless(false, both :: any))).toBe(1)
		expect(select("#", Option.unless(false, nothing :: any))).toBe(1)
		expect(Option.unless(false, both :: any):Get()).toBe(5)
		expect(Option.unless(false, nothing :: any):IsDefined()).toBe(true)
		expect(Option.unless(false, nothing :: any):Get()).toBeNil()
	end)
end)

describe("Option.isOption(value)", function()
	it("should accept options", function()
		expect(Option.isOption(Option.some(1))).toBe(true)
		expect(Option.isOption(Option.none())).toBe(true)
	end)

	it("should reject other values", function()
		expect(Option.isOption(nil)).toBe(false)
		expect(Option.isOption(1)).toBe(false)
		expect(Option.isOption({})).toBe(false)
		expect(Option.isOption({ _defined = true, _value = 1 })).toBe(false)
		expect(Option.isOption(Tuple.new(1))).toBe(false)
	end)
end)

describe("Option:IsEmpty()", function()
	it("should be false for Some", function()
		expect(Option.some(5):IsEmpty()).toBe(false)
	end)

	it("should be false for a Some that holds nil or false", function()
		expect(Option.some(nil):IsEmpty()).toBe(false)
		expect(Option.some(false):IsEmpty()).toBe(false)
	end)

	it("should be true for None", function()
		expect(Option.none():IsEmpty()).toBe(true)
	end)
end)

describe("Option:IsDefined()", function()
	it("should be true for Some", function()
		expect(Option.some(5):IsDefined()).toBe(true)
	end)

	it("should be true for a Some that holds nil or false", function()
		expect(Option.some(nil):IsDefined()).toBe(true)
		expect(Option.some(false):IsDefined()).toBe(true)
	end)

	it("should be false for None", function()
		expect(Option.none():IsDefined()).toBe(false)
	end)
end)

describe("Option:NonEmpty()", function()
	it("should be true for Some", function()
		expect(Option.some(5):NonEmpty()).toBe(true)
	end)

	it("should be true for a Some that holds nil or false", function()
		expect(Option.some(nil):NonEmpty()).toBe(true)
		expect(Option.some(false):NonEmpty()).toBe(true)
	end)

	it("should be false for None", function()
		expect(Option.none():NonEmpty()).toBe(false)
	end)
end)

describe("Option:Size()", function()
	it("should be 1 for Some and 0 for None", function()
		expect(Option.some("a"):Size()).toBe(1)
		expect(Option.none():Size()).toBe(0)
		expect(#Option.some("a")).toBe(1)
		expect(#Option.none()).toBe(0)
	end)
end)

describe("Option:Get()", function()
	it("should error for None", function()
		expect(function()
			Option.none():Get()
		end).toThrow("[Option.Get] - None has no value")
	end)
end)

describe("Option:GetOrElse(default)", function()
	it("should return the value for Some", function()
		expect(Option.some(5):GetOrElse(0)).toBe(5)
	end)

	it("should return the default for None", function()
		expect(Option.none():GetOrElse(0)).toBe(0)
	end)

	it("should return a held nil instead of the default", function()
		expect(Option.some(nil :: number?):GetOrElse(0)).toBeNil()
	end)
end)

describe("Option:GetOrElseLazy(default)", function()
	it("should not compute the default for Some", function()
		local calls = 0
		local value = Option.some(5):GetOrElseLazy(function()
			calls += 1
			return 0
		end)

		expect(value).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should compute the default for None", function()
		local value = Option.none():GetOrElseLazy(function()
			return 7
		end)

		expect(value).toBe(7)
	end)

	it("should return exactly one value, the first result of the default", function()
		local function both()
			return 7, "extra"
		end
		local function nothing() end

		expect(select("#", Option.none():GetOrElseLazy(both :: any))).toBe(1)
		expect(select("#", Option.none():GetOrElseLazy(nothing :: any))).toBe(1)
		expect(select("#", Option.some(5):GetOrElseLazy(both :: any))).toBe(1)
		expect(Option.none():GetOrElseLazy(both :: any)).toBe(7)
		expect(Option.none():GetOrElseLazy(nothing :: any)).toBeNil()
	end)

	it("should reject a default that is not a function", function()
		expect(function()
			Option.some(5):GetOrElseLazy(0 :: any)
		end).toThrow("Bad default")
		expect(function()
			Option.none():GetOrElseLazy(0 :: any)
		end).toThrow("Bad default")
	end)
end)

describe("Option:OrNil()", function()
	it("should return the value or nil", function()
		expect(Option.some(5):OrNil()).toBe(5)
		expect(Option.none():OrNil()).toBeNil()
	end)
end)

describe("Option:OrElse(alternative)", function()
	it("should keep a Some", function()
		local option = Option.some(1)

		expect(rawequal(option:OrElse(Option.some(2)), option)).toBe(true)
	end)

	it("should return the alternative for None", function()
		local alternative = Option.some(2)

		expect(rawequal(Option.none():OrElse(alternative), alternative)).toBe(true)
	end)

	it("should reject an alternative that is not an option", function()
		expect(function()
			Option.none():OrElse(2 :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Option:OrElseLazy(alternative)", function()
	it("should not compute the alternative for Some", function()
		local calls = 0
		local option = Option.some(1)
		local result = option:OrElseLazy(function()
			calls += 1
			return Option.some(2)
		end)

		expect(rawequal(result, option)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should compute the alternative for None", function()
		local result = Option.none():OrElseLazy(function()
			return Option.some(2)
		end)

		expect(result == Option.some(2)).toBe(true)
	end)

	it("should reject an alternative that does not return an option", function()
		expect(function()
			Option.none():OrElseLazy(function()
				return 2 :: any
			end)
		end).toThrow("Bad alternative result")
	end)

	it("should return exactly one value, the first result of the alternative", function()
		local alternative = Option.some(2)
		local function both()
			return alternative, "extra"
		end
		local function nothing() end

		expect(select("#", Option.none():OrElseLazy(both :: any))).toBe(1)
		expect(rawequal(Option.none():OrElseLazy(both :: any), alternative)).toBe(true)
		expect(function()
			Option.none():OrElseLazy(nothing :: any)
		end).toThrow("Bad alternative result")
	end)

	it("should reject an alternative that is not a function", function()
		expect(function()
			Option.some(1):OrElseLazy(Option.some(2) :: any)
		end).toThrow("Bad alternative")
		expect(function()
			Option.none():OrElseLazy(Option.some(2) :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Option:Map(f)", function()
	it("should transform the value of a Some", function()
		expect(Option.some(2):Map(double) == Option.some(4)).toBe(true)
	end)

	it("should not call f for None", function()
		local calls = 0
		local result = Option.none():Map(function(value: number)
			calls += 1
			return value
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep a nil result inside a Some", function()
		local result = Option.some(2):Map(function(_value: number)
			return nil
		end)

		expect(result:IsDefined()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value * 2, "extra"
		end
		local function nothing() end

		expect(select("#", Option.some(2):Map(both :: any))).toBe(1)
		expect(select("#", Option.some(2):Map(nothing :: any))).toBe(1)
		expect(Option.some(2):Map(both :: any):Get()).toBe(4)
		expect(Option.some(2):Map(nothing :: any):IsDefined()).toBe(true)
		expect(Option.some(2):Map(nothing :: any):Get()).toBeNil()
	end)

	it("should satisfy the functor identity law", function()
		local option = Option.some(3)
		local mapped = option:Map(function(value: number)
			return value
		end)

		expect(mapped == option).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Option.some(2):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Option.none():Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Option:FlatMap(f)", function()
	it("should return the option f makes", function()
		local result = Option.some(2):FlatMap(function(value: number)
			return Option.some(value + 1)
		end)

		expect(result == Option.some(3)).toBe(true)
	end)

	it("should return None when f returns None", function()
		local result = Option.some(2):FlatMap(function(_value: number)
			return Option.none()
		end)

		expect(result:IsEmpty()).toBe(true)
	end)

	it("should not call f for None", function()
		local calls = 0
		local result = Option.none():FlatMap(function(value: number)
			calls += 1
			return Option.some(value)
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should reject an f that does not return an option", function()
		expect(function()
			Option.some(2):FlatMap(function(value: number)
				return value :: any
			end)
		end).toThrow("Bad f result")
	end)

	it("should return exactly one value, the first result of f", function()
		local made = Option.some(3)
		local function both()
			return made, "extra"
		end
		local function nothing() end

		expect(select("#", Option.some(2):FlatMap(both :: any))).toBe(1)
		expect(rawequal(Option.some(2):FlatMap(both :: any), made)).toBe(true)
		expect(function()
			Option.some(2):FlatMap(nothing :: any)
		end).toThrow("Bad f result")
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number)
			return Option.some(value + 1)
		end
		local function g(value: number)
			return Option.some(value * 10)
		end
		local option = Option.some(3)

		expect(Option.some(3):FlatMap(f) == f(3)).toBe(true)
		expect(option:FlatMap(Option.some) == option).toBe(true)
		expect(option:FlatMap(f):FlatMap(g) == option:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Option.some(2):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Option.none():FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Option:Flatten()", function()
	it("should remove one level of nesting", function()
		expect(Option.some(Option.some(1)):Flatten() == Option.some(1)).toBe(true)
		expect(Option.some(Option.none()):Flatten():IsEmpty()).toBe(true)
		expect((Option.none() :: any):Flatten():IsEmpty()).toBe(true)
	end)

	it("should reject a Some that does not hold an option", function()
		expect(function()
			(Option.some(1) :: any):Flatten()
		end).toThrow("Bad nested option")
	end)
end)

describe("Option:Filter(predicate)", function()
	it("should keep a Some that passes", function()
		local option = Option.some(4)

		expect(rawequal(option:Filter(isEven), option)).toBe(true)
	end)

	it("should drop a Some that fails", function()
		expect(Option.some(3):Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should not call the predicate for None", function()
		local calls = 0
		local result = Option.none():Filter(function(_value: number)
			calls += 1
			return true
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Option.some(4):Filter(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Option.none():Filter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Option:FilterNot(predicate)", function()
	it("should keep a Some that fails the predicate", function()
		expect(Option.some(3):FilterNot(isEven) == Option.some(3)).toBe(true)
		expect(Option.some(4):FilterNot(isEven):IsEmpty()).toBe(true)
		expect(Option.none():FilterNot(isEven):IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Option.some(3):FilterNot(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Option.none():FilterNot(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Option:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		expect(Option.some(4):WithFilter(isEven) == Option.some(4)).toBe(true)
		expect(Option.some(3):WithFilter(isEven):IsEmpty()).toBe(true)
	end)
end)

describe("Option:Collect(partialFunction)", function()
	local half = PartialFunction.new(isEven, function(value: number)
		return value / 2
	end)

	it("should apply the partial function where it is defined", function()
		expect(Option.some(8):Collect(half) == Option.some(4)).toBe(true)
	end)

	it("should return None where it is not defined", function()
		expect(Option.some(3):Collect(half):IsEmpty()).toBe(true)
		expect(Option.none():Collect(half):IsEmpty()).toBe(true)
	end)

	it("should check the domain only once", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		expect(Option.some(2):Collect(counted) == Option.some(4)).toBe(true)
		expect(checks).toBe(1)
	end)

	it("should keep only the first result of the partial function", function()
		local function both(value: number)
			return value / 2, "extra"
		end
		local function nothing() end
		local halfAndMore = PartialFunction.new(isEven, both :: any)
		local nothingAtAll = PartialFunction.new(isEven, nothing :: any)

		expect(select("#", Option.some(8):Collect(halfAndMore))).toBe(1)
		expect(select("#", Option.some(8):Collect(nothingAtAll))).toBe(1)
		expect(Option.some(8):Collect(halfAndMore):Get()).toBe(4)
		expect(Option.some(8):Collect(nothingAtAll):IsDefined()).toBe(true)
		expect(Option.some(8):Collect(nothingAtAll):Get()).toBeNil()
	end)

	it("should reject a plain function", function()
		expect(function()
			Option.some(8):Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("Option:Contains(value)", function()
	it("should compare the held value", function()
		expect(Option.some(5):Contains(5)).toBe(true)
		expect(Option.some(5):Contains(6)).toBe(false)
		expect(Option.none():Contains(5)).toBe(false)
	end)

	it("should compare with value equality", function()
		expect(Option.some(Option.some(1)):Contains(Option.some(1))).toBe(true)
	end)

	it("should not find nil in None", function()
		expect(Option.none():Contains(nil)).toBe(false)
	end)
end)

describe("Option:Exists(predicate)", function()
	it("should be true only for a Some that passes", function()
		expect(Option.some(4):Exists(isEven)).toBe(true)
		expect(Option.some(3):Exists(isEven)).toBe(false)
		expect(Option.none():Exists(isEven)).toBe(false)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Option.some(4):Exists(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Option.none():Exists(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Option:ForAll(predicate)", function()
	it("should be true for None and for a Some that passes", function()
		expect(Option.some(4):ForAll(isEven)).toBe(true)
		expect(Option.some(3):ForAll(isEven)).toBe(false)
		expect(Option.none():ForAll(isEven)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Option.some(4):ForAll(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Option.none():ForAll(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Option:ForEach(f)", function()
	it("should call f once for Some", function()
		local seen = {}
		Option.some(5):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 5 })
	end)

	it("should not call f for None", function()
		local calls = 0
		Option.none():ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing, whatever f returns", function()
		expect(select("#", Option.some(5):ForEach(double :: any))).toBe(0)
		expect(select("#", Option.none():ForEach(double :: any))).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Option.some(5):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Option.none():ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Option:Fold(ifEmpty, f)", function()
	it("should apply f for Some", function()
		local result = Option.some(3):Fold(function()
			return "none"
		end, function(value: number)
			return tostring(value)
		end)

		expect(result).toBe("3")
	end)

	it("should call ifEmpty for None", function()
		local result = Option.none():Fold(function()
			return "none"
		end, function(value: number)
			return tostring(value)
		end)

		expect(result).toBe("none")
	end)

	it("should return exactly one value, the first result of the chosen function", function()
		local function both(value: number?)
			return value or 0, "extra"
		end
		local function nothing() end

		expect(select("#", Option.some(5):Fold(both :: any, both :: any))).toBe(1)
		expect(select("#", Option.none():Fold(both :: any, both :: any))).toBe(1)
		expect(select("#", Option.some(5):Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(select("#", Option.none():Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(Option.some(5):Fold(both :: any, both :: any)).toBe(5)
		expect(Option.none():Fold(both :: any, both :: any)).toBe(0)
	end)

	it("should reject an ifEmpty or an f that is not a function", function()
		local function zero()
			return 0
		end

		expect(function()
			Option.some(5):Fold(0 :: any, double)
		end).toThrow("Bad ifEmpty")
		expect(function()
			Option.none():Fold(0 :: any, double)
		end).toThrow("Bad ifEmpty")
		expect(function()
			Option.some(5):Fold(zero, 0 :: any)
		end).toThrow("Bad f")
		expect(function()
			Option.none():Fold(zero, 0 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Option:Zip(other)", function()
	it("should pair two Somes", function()
		local zipped = Option.some(1):Zip(Option.some("a"))

		expect(zipped:IsDefined()).toBe(true)
		expect((zipped:Get() :: any) == Tuple.new(1, "a")).toBe(true)
	end)

	it("should return None when either side is None", function()
		expect(Option.some(1):Zip(Option.none()):IsEmpty()).toBe(true)
		expect(Option.none():Zip(Option.some(1)):IsEmpty()).toBe(true)
	end)

	it("should reject an other that is not an option", function()
		expect(function()
			Option.some(1):Zip(1 :: any)
		end).toThrow("Bad other")
		expect(function()
			Option.none():Zip(1 :: any)
		end).toThrow("Bad other")
	end)
end)

describe("Option:Unzip()", function()
	it("should split a Some of a pair", function()
		local first, second = Option.some(Tuple.new(1, "a")):Unzip()

		expect(first == Option.some(1)).toBe(true)
		expect(second == Option.some("a")).toBe(true)
	end)

	it("should return two Nones for None", function()
		local first, second = (Option.none() :: any):Unzip()

		expect(first:IsEmpty()).toBe(true)
		expect(second:IsEmpty()).toBe(true)
	end)

	it("should reject a Some that does not hold a pair", function()
		expect(function()
			(Option.some(Tuple.new(1, 2, 3)) :: any):Unzip()
		end).toThrow("Bad pair")
	end)
end)

describe("Option:ToArray()", function()
	it("should return a new array each time", function()
		local option = Option.some(5)
		local array = option:ToArray()

		expect(array).toEqual({ 5 })
		expect(rawequal(array, option:ToArray())).toBe(false)
		expect(Option.none():ToArray()).toEqual({})
	end)
end)

describe("Option:To(factory)", function()
	it("should hand itself to the factory", function()
		local option = Option.some(5)
		local received
		local result = option:To({
			from = function(source: any)
				received = source
				return "built"
			end,
		})

		expect(result).toBe("built")
		expect(rawequal(received, option)).toBe(true)
	end)

	it("should return exactly one value, the first result of the factory", function()
		local both = {
			from = function(_source: any)
				return "built", "extra"
			end,
		}
		local nothing = {
			from = function(_source: any) end,
		}

		expect(select("#", Option.some(5):To(both :: any))).toBe(1)
		expect(select("#", Option.some(5):To(nothing :: any))).toBe(1)
		expect(Option.some(5):To(both :: any)).toBe("built")
		expect(Option.some(5):To(nothing :: any)).toBeNil()
	end)

	it("should reject a factory without from", function()
		expect(function()
			Option.some(5):To({} :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("Option equality", function()
	it("should compare by value", function()
		expect(Option.some(1) == Option.some(1)).toBe(true)
		expect(Option.some(1) == Option.some(2)).toBe(false)
		expect(Option.some(1) == Option.none()).toBe(false)
		expect(Option.none() == Option.none()).toBe(true)
	end)

	it("should compare nested values", function()
		expect(Option.some(Option.some(1)) == Option.some(Option.some(1))).toBe(true)
		expect(Option.some(Tuple.new(1, 2)) == Option.some(Tuple.new(1, 2))).toBe(true)
	end)

	it("should not equal the value it holds", function()
		expect((Option.some(1) :: any) == 1).toBe(false)
	end)

	it("should equal itself", function()
		local option = Option.some(1)

		expect(option == option).toBe(true)
		expect(table.find({ option }, option)).toBe(1)
	end)

	it("should not equal another option that holds NaN", function()
		expect(Option.some(0 / 0) == Option.some(0 / 0)).toBe(false)
	end)

	it("should equal itself even when it holds NaN", function()
		local option = Option.some(0 / 0)

		expect(option == option).toBe(true)
		expect(option ~= option).toBe(false)
		expect(table.find({ option }, option)).toBe(1)
		expect(Option.some(option) == Option.some(option)).toBe(true)
		expect(Option.some(option):Contains(option)).toBe(true)
	end)

	it("should compare the value held with == even when both options hold the same object", function()
		local tuple = Tuple.new(0 / 0)
		local option = Option.some(tuple)

		expect(Option.some(tuple) == Option.some(tuple)).toBe(false)
		expect(option == option).toBe(true)
	end)

	it("should compare the value held exactly once", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(): boolean
			comparisons += 1
			return true
		end
		local first: any = setmetatable({}, Counted)
		local second: any = setmetatable({}, Counted)

		expect(Option.some(first) == Option.some(second)).toBe(true)
		expect(comparisons).toBe(1)
		expect(Option.some(first) == Option.some(first)).toBe(true)
		expect(comparisons).toBe(2)
	end)

	it("should not compare the value held when an option is compared with itself", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(): boolean
			comparisons += 1
			return false
		end
		local option = Option.some(setmetatable({}, Counted))

		expect(option == option).toBe(true)
		expect(comparisons).toBe(0)
	end)

	it("should answer false when the metamethod is called with a value that is not an option", function()
		local class: any = Option

		expect(class.__eq(Option.some(1), 1)).toBe(false)
		expect(class.__eq(Option.some(1), nil)).toBe(false)
		expect(class.__eq(Option.some(1), { _defined = true, _value = 1 })).toBe(false)
		expect(class.__eq(Option.none(), { _defined = false })).toBe(false)
	end)
end)

describe("tostring(option)", function()
	it("should read like Scala", function()
		expect(tostring(Option.some(1))).toBe("Some(1)")
		expect(tostring(Option.some("a"))).toBe("Some(a)")
		expect(tostring(Option.none())).toBe("None")
		expect(tostring(Option.some(Option.some(1)))).toBe("Some(Some(1))")
		expect(tostring(Option.some(Tuple.new(1, "a")))).toBe("Some((1, a))")
		expect(tostring(Option.some(nil))).toBe("Some(nil)")
	end)

	it("should render a tuple inside a tuple in its own parentheses", function()
		expect(tostring(Option.some(Tuple.new(1, Tuple.new(2, 3))))).toBe("Some((1, (2, 3)))")
		expect(tostring(Option.some(Tuple.new(Tuple.new(1, 2), 3)))).toBe("Some(((1, 2), 3))")
		expect(tostring(Option.some(Tuple.new(Option.some(Tuple.new(1, 2)), 3)))).toBe("Some((Some((1, 2)), 3))")
	end)

	it("should render an empty tuple and a tuple that holds nil", function()
		expect(tostring(Option.some(Tuple.new()))).toBe("Some(())")
		expect(tostring(Option.some(Tuple.new(nil)))).toBe("Some((nil))")
		expect(tostring(Option.some(Tuple.new(1, nil)))).toBe("Some((1, nil))")
		expect(tostring(Option.some(Tuple.new(nil, 2)))).toBe("Some((nil, 2))")
	end)

	it("should render a boolean", function()
		expect(tostring(Option.some(false))).toBe("Some(false)")
		expect(tostring(Option.some(true))).toBe("Some(true)")
	end)

	it("should render a string as it is", function()
		expect(tostring(Option.some("50% off"))).toBe("Some(50% off)")
		expect(tostring(Option.some("%s %d"))).toBe("Some(%s %d)")
		expect(tostring(Option.some(""))).toBe("Some()")
	end)
end)

describe("iterating an option", function()
	it("should visit the value of a Some once", function()
		local indexes = {}
		local values = {}
		for index, value in Option.some("a") do
			table.insert(indexes, index)
			table.insert(values, value)
		end

		expect(indexes).toEqual({ 1 })
		expect(values).toEqual({ "a" })
	end)

	it("should visit a held nil", function()
		local visits = 0
		for _ in Option.some(nil) do
			visits += 1
		end

		expect(visits).toBe(1)
	end)

	it("should not visit None", function()
		local visits = 0
		for _ in Option.none() do
			visits += 1
		end

		expect(visits).toBe(0)
	end)
end)
