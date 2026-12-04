--!strict
--[[
	@class Either.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local Jest = require("Jest")
local Option = require("Option")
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

local function addOne(value: number): number
	return value + 1
end

local function half(value: number): Either.Either<string, number>
	if isEven(value) then
		return Either.right(value / 2)
	end

	return Either.left(string.format("%d is odd", value))
end

describe("Either.left(value)", function()
	it("should hold the value on the left", function()
		local either = Either.left("oops")

		expect(either:IsLeft()).toBe(true)
		expect(either:IsRight()).toBe(false)
		expect(either:Merge()).toBe("oops")
	end)

	it("should hold nil", function()
		local either = Either.left(nil)

		expect(either:IsLeft()).toBe(true)
		expect(either:Merge()).toBeNil()
	end)

	it("should hold false", function()
		local either = Either.left(false)

		expect(either:IsLeft()).toBe(true)
		expect(either:Merge()).toBe(false)
	end)

	it("should be immutable", function()
		local either: any = Either.left("oops")

		expect(table.isfrozen(either)).toBe(true)
		expect(function()
			either._left = "changed"
		end).toThrow()
		expect(either:Merge()).toBe("oops")
	end)
end)

describe("Either.right(value)", function()
	it("should hold the value on the right", function()
		local either = Either.right(5)

		expect(either:IsRight()).toBe(true)
		expect(either:IsLeft()).toBe(false)
		expect(either:Merge()).toBe(5)
	end)

	it("should hold nil", function()
		local either = Either.right(nil)

		expect(either:IsRight()).toBe(true)
		expect(either:Merge()).toBeNil()
	end)

	it("should hold false", function()
		local either = Either.right(false)

		expect(either:IsRight()).toBe(true)
		expect(either:Merge()).toBe(false)
	end)

	it("should be immutable", function()
		local either: any = Either.right(5)

		expect(table.isfrozen(either)).toBe(true)
		expect(function()
			either._right = 6
		end).toThrow()
		expect(either:Merge()).toBe(5)
	end)
end)

describe("Either.cond(test, right, left)", function()
	it("should return a Right of the right result when the test is true", function()
		local rightCalls = 0
		local leftCalls = 0
		local either = Either.cond(true, function()
			rightCalls += 1
			return 5
		end, function()
			leftCalls += 1
			return "oops"
		end)

		expect(either == Either.right(5)).toBe(true)
		expect(rightCalls).toBe(1)
		expect(leftCalls).toBe(0)
	end)

	it("should return a Left of the left result when the test is false", function()
		local rightCalls = 0
		local leftCalls = 0
		local either = Either.cond(false, function()
			rightCalls += 1
			return 5
		end, function()
			leftCalls += 1
			return "oops"
		end)

		expect(either == Either.left("oops")).toBe(true)
		expect(rightCalls).toBe(0)
		expect(leftCalls).toBe(1)
	end)

	it("should keep a nil result on the chosen side", function()
		local right = Either.cond(true, function()
			return nil
		end, function()
			return "oops"
		end)
		local left = Either.cond(false, function()
			return 5
		end, function()
			return nil
		end)

		expect(right:IsRight()).toBe(true)
		expect(right:Merge()).toBeNil()
		expect(left:IsLeft()).toBe(true)
		expect(left:Merge()).toBeNil()
	end)

	it("should keep only the first result of the chosen function", function()
		local function both()
			return 1, 2
		end

		local right = Either.cond(true, both :: any, both :: any)
		local left = Either.cond(false, both :: any, both :: any)

		expect(right:IsRight()).toBe(true)
		expect(right:Merge()).toBe(1)
		expect(left:IsLeft()).toBe(true)
		expect(left:Merge()).toBe(1)
	end)

	it("should return exactly one value, whatever the chosen function returns", function()
		local function both()
			return 1, 2
		end
		local function nothing() end

		expect(select("#", Either.cond(true, both :: any, both :: any))).toBe(1)
		expect(select("#", Either.cond(false, both :: any, both :: any))).toBe(1)
		expect(select("#", Either.cond(true, nothing :: any, nothing :: any))).toBe(1)
		expect(select("#", Either.cond(false, nothing :: any, nothing :: any))).toBe(1)
		expect(Either.cond(true, nothing :: any, nothing :: any) == Either.right(nil)).toBe(true)
		expect(Either.cond(false, nothing :: any, nothing :: any) == Either.left(nil)).toBe(true)
	end)

	it("should call the chosen function with no arguments", function()
		local rightArguments = -1
		local leftArguments = -1
		Either.cond(true, function(...: any)
			rightArguments = select("#", ...)
			return 5
		end, function()
			return "oops"
		end)
		Either.cond(false, function()
			return 5
		end, function(...: any)
			leftArguments = select("#", ...)
			return "oops"
		end)

		expect(rightArguments).toBe(0)
		expect(leftArguments).toBe(0)
	end)

	it("should go by the truthiness of a test that is not a boolean", function()
		local function five()
			return 5
		end
		local function oops()
			return "oops"
		end

		expect(Either.cond(nil :: any, five, oops) == Either.left("oops")).toBe(true)
		expect(Either.cond(0 :: any, five, oops) == Either.right(5)).toBe(true)
		expect(Either.cond("" :: any, five, oops) == Either.right(5)).toBe(true)
	end)

	it("should let an error thrown by the chosen function through", function()
		expect(function()
			Either.cond(true, function()
				error("boom")
			end, function()
				return "oops"
			end)
		end).toThrow("boom")
		expect(function()
			Either.cond(false, function()
				return 5
			end, function()
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject a right or a left that is not a function", function()
		expect(function()
			Either.cond(true, 5 :: any, function()
				return "oops"
			end)
		end).toThrow("Bad right")
		expect(function()
			Either.cond(true, function()
				return 5
			end, "oops" :: any)
		end).toThrow("Bad left")
	end)

	it("should reject the function that is not chosen as well", function()
		local calls = 0
		local function counted()
			calls += 1
			return 5
		end

		expect(function()
			Either.cond(false, 5 :: any, counted)
		end).toThrow("Bad right")
		expect(function()
			Either.cond(true, counted, "oops" :: any)
		end).toThrow("Bad left")
		expect(calls).toBe(0)
	end)
end)

describe("Either.fromOption(option, left)", function()
	it("should turn a Some into a Right", function()
		expect(Either.fromOption(Option.some(5), "missing") == Either.right(5)).toBe(true)
	end)

	it("should turn None into a Left of the given value", function()
		expect(Either.fromOption(Option.none(), "missing") == Either.left("missing")).toBe(true)
	end)

	it("should keep a nil held by a Some", function()
		local either = Either.fromOption(Option.some(nil), "missing")

		expect(either:IsRight()).toBe(true)
		expect(either:Merge()).toBeNil()
	end)

	it("should keep a false held by a Some", function()
		local either = Either.fromOption(Option.some(false), "missing")

		expect(either:IsRight()).toBe(true)
		expect(either:Merge()).toBe(false)
	end)

	it("should hold the left value itself", function()
		local held = {}

		expect(rawequal(Either.fromOption(Option.none(), held):Merge(), held)).toBe(true)
		expect(rawequal(Either.fromOption(Option.some(held), "missing"):Merge(), held)).toBe(true)
	end)

	it("should give an equal option back through ToOption", function()
		local some = Option.some(5)

		expect((Either.fromOption(some, "missing"):ToOption() :: any) == some).toBe(true)
		expect(rawequal(Either.fromOption(Option.none(), "missing"):ToOption(), Option.none())).toBe(true)
	end)

	it("should accept nil as the left value", function()
		local either = Either.fromOption(Option.none(), nil)

		expect(either:IsLeft()).toBe(true)
		expect(either:Merge()).toBeNil()
	end)

	it("should reject a value that is not an option", function()
		expect(function()
			Either.fromOption(5 :: any, "missing")
		end).toThrow("Bad option")
		expect(function()
			Either.fromOption(Either.right(5) :: any, "missing")
		end).toThrow("Bad option")
	end)
end)

describe("Either.isEither(value)", function()
	it("should accept eithers", function()
		expect(Either.isEither(Either.left(1))).toBe(true)
		expect(Either.isEither(Either.right(1))).toBe(true)
	end)

	it("should reject other values", function()
		expect(Either.isEither(nil)).toBe(false)
		expect(Either.isEither(1)).toBe(false)
		expect(Either.isEither({})).toBe(false)
		expect(Either.isEither({ _isRight = true, _right = 1 })).toBe(false)
		expect(Either.isEither(Option.some(1))).toBe(false)
		expect(Either.isEither(Tuple.new(1))).toBe(false)
		expect(Either.isEither(Either.right(1):Left())).toBe(false)
	end)

	it("should reject a value of another type", function()
		expect(Either.isEither("Right(1)")).toBe(false)
		expect(Either.isEither(true)).toBe(false)
		expect(Either.isEither(function() end)).toBe(false)
	end)

	it("should accept an either made by another copy of the class", function()
		local OtherEither: any = table.clone(Either)
		OtherEither.__index = OtherEither

		local foreign: any = setmetatable({ _isRight = true, _right = 1 }, OtherEither)

		expect(Either.isEither(foreign)).toBe(true)
		expect(rawequal(Either.right(foreign):Flatten(), foreign)).toBe(true)
		expect(rawequal(Either.left("oops"):OrElse(foreign), foreign)).toBe(true)
	end)
end)

describe("Either.ClassName", function()
	it("should name the class", function()
		local projection: any = Either.left("oops"):Left()

		expect(Either.ClassName).toBe("Either")
		expect(projection.ClassName).toBe("LeftProjection")
	end)
end)

describe("Either:IsLeft()", function()
	it("should be true only for a Left", function()
		expect(Either.left(1):IsLeft()).toBe(true)
		expect(Either.right(1):IsLeft()).toBe(false)
	end)

	it("should go by the side when the value held is nil or false", function()
		expect(Either.left(nil):IsLeft()).toBe(true)
		expect(Either.left(false):IsLeft()).toBe(true)
		expect(Either.right(nil):IsLeft()).toBe(false)
		expect(Either.right(false):IsLeft()).toBe(false)
	end)
end)

describe("Either:IsRight()", function()
	it("should be true only for a Right", function()
		expect(Either.right(1):IsRight()).toBe(true)
		expect(Either.left(1):IsRight()).toBe(false)
	end)

	it("should go by the side when the value held is nil or false", function()
		expect(Either.right(nil):IsRight()).toBe(true)
		expect(Either.right(false):IsRight()).toBe(true)
		expect(Either.left(nil):IsRight()).toBe(false)
		expect(Either.left(false):IsRight()).toBe(false)
	end)
end)

describe("Either:Fold(ifLeft, ifRight)", function()
	it("should apply ifLeft once to the value of a Left", function()
		local leftCalls = 0
		local rightCalls = 0
		local result = Either.left("oops"):Fold(function(problem: string)
			leftCalls += 1
			return "left " .. problem
		end, function(value: number)
			rightCalls += 1
			return "right " .. tostring(value)
		end)

		expect(result).toBe("left oops")
		expect(leftCalls).toBe(1)
		expect(rightCalls).toBe(0)
	end)

	it("should apply ifRight once to the value of a Right", function()
		local leftCalls = 0
		local rightCalls = 0
		local result = Either.right(5):Fold(function(problem: string)
			leftCalls += 1
			return "left " .. problem
		end, function(value: number)
			rightCalls += 1
			return "right " .. tostring(value)
		end)

		expect(result).toBe("right 5")
		expect(leftCalls).toBe(0)
		expect(rightCalls).toBe(1)
	end)

	it("should pass a held nil", function()
		local leftArguments = 0
		local rightArguments = 0
		Either.left(nil):Fold(function(...: any)
			leftArguments = select("#", ...)
			return nil
		end, function()
			return nil
		end)
		Either.right(nil):Fold(function()
			return nil
		end, function(...: any)
			rightArguments = select("#", ...)
			return nil
		end)

		expect(leftArguments).toBe(1)
		expect(rightArguments).toBe(1)
	end)

	it("should return exactly one value, the first result of the chosen function", function()
		local function both(value: any)
			return value, "extra"
		end
		local function nothing() end

		expect(select("#", Either.right(5):Fold(both :: any, both :: any))).toBe(1)
		expect(select("#", Either.left("oops"):Fold(both :: any, both :: any))).toBe(1)
		expect(select("#", Either.right(5):Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(select("#", Either.left("oops"):Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(Either.right(5):Fold(both :: any, both :: any)).toBe(5)
		expect(Either.left("oops"):Fold(both :: any, both :: any)).toBe("oops")
	end)

	it("should return a false result as it is", function()
		local fromLeft = Either.left("oops"):Fold(function(_problem: string)
			return false
		end, function(_value: number)
			return true
		end)
		local fromRight = Either.right(5):Fold(function(_problem: string)
			return true
		end, function(_value: number)
			return false
		end)

		expect(fromLeft).toBe(false)
		expect(fromRight).toBe(false)
	end)

	it("should let an error thrown by the chosen function through", function()
		expect(function()
			Either.right(5):Fold(function(_problem: string)
				return "left"
			end, function(_value: number)
				error("boom")
			end)
		end).toThrow("boom")
		expect(function()
			Either.left("oops"):Fold(function(_problem: string): string
				error("boom")
			end, function(_value: number)
				return "right"
			end)
		end).toThrow("boom")
	end)

	it("should reject an ifLeft or an ifRight that is not a function", function()
		expect(function()
			Either.right(1):Fold(nil :: any, double)
		end).toThrow("Bad ifLeft")
		expect(function()
			Either.right(1):Fold(double, nil :: any)
		end).toThrow("Bad ifRight")
		expect(function()
			Either.left(1):Fold(double, nil :: any)
		end).toThrow("Bad ifRight")
	end)
end)

describe("Either:Swap()", function()
	it("should turn a Left into a Right", function()
		expect(Either.left("a"):Swap() == Either.right("a")).toBe(true)
	end)

	it("should turn a Right into a Left", function()
		expect(Either.right(1):Swap() == Either.left(1)).toBe(true)
	end)

	it("should give an equal either back when applied twice", function()
		local left = Either.left("a")
		local right = Either.right(1)

		expect(left:Swap():Swap() == left).toBe(true)
		expect(right:Swap():Swap() == right).toBe(true)
	end)

	it("should keep a held nil and a held false", function()
		local leftNil = Either.left(nil):Swap()
		local rightNil = Either.right(nil):Swap()
		local leftFalse = Either.left(false):Swap()
		local rightFalse = Either.right(false):Swap()

		expect(leftNil:IsRight()).toBe(true)
		expect(leftNil:Merge()).toBeNil()
		expect(rightNil:IsLeft()).toBe(true)
		expect(rightNil:Merge()).toBeNil()
		expect(leftFalse:IsRight()).toBe(true)
		expect(leftFalse:Merge()).toBe(false)
		expect(rightFalse:IsLeft()).toBe(true)
		expect(rightFalse:Merge()).toBe(false)
	end)

	it("should hold the same value on the other side", function()
		local held = {}

		expect(rawequal(Either.left(held):Swap():Merge(), held)).toBe(true)
		expect(rawequal(Either.right(held):Swap():Merge(), held)).toBe(true)
	end)

	it("should leave the original unchanged", function()
		local either = Either.right(1)
		either:Swap()

		expect(either:IsRight()).toBe(true)
		expect(either:Merge()).toBe(1)
	end)
end)

describe("Either:Map(f)", function()
	it("should transform the value of a Right", function()
		expect(Either.right(2):Map(double) == Either.right(4)).toBe(true)
	end)

	it("should return a Left itself without calling f", function()
		local calls = 0
		local either = Either.left("oops")
		local result = either:Map(function(value: number)
			calls += 1
			return value
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep a nil result inside a Right", function()
		local result = Either.right(2):Map(function(_value: number)
			return nil
		end)

		expect(result:IsRight()).toBe(true)
		expect(result:Merge()).toBeNil()
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.right(nil):Map(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return "called"
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
		expect(result:IsRight()).toBe(true)
		expect(result:Merge()).toBe("called")
	end)

	it("should return a Left that holds nil itself without calling f", function()
		local calls = 0
		local either = Either.left(nil)
		local result = either:Map(function(value: number)
			calls += 1
			return value
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value, value + 1
		end

		local result = Either.right(1):Map(both :: any)

		expect(result:IsRight()).toBe(true)
		expect(result:Merge()).toBe(1)
	end)

	it("should return exactly one value, whatever f returns", function()
		local function both(value: number)
			return value, value + 1
		end
		local function nothing() end

		expect(select("#", Either.right(1):Map(both :: any))).toBe(1)
		expect(select("#", Either.right(1):Map(nothing :: any))).toBe(1)
		expect(select("#", Either.left("oops"):Map(both :: any))).toBe(1)
		expect(Either.right(1):Map(nothing :: any) == Either.right(nil)).toBe(true)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.right(2):Map(function(_value: number)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should leave the original unchanged", function()
		local either = Either.right(2)
		either:Map(double)

		expect(either == Either.right(2)).toBe(true)
	end)

	it("should satisfy the functor laws", function()
		local either = Either.right(3)
		local identity = either:Map(function(value: number)
			return value
		end)
		local composed = either:Map(function(value: number)
			return addOne(double(value))
		end)

		expect(identity == either).toBe(true)
		expect(either:Map(double):Map(addOne) == composed).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.right(2):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.left("oops"):Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Either:FlatMap(f)", function()
	it("should return the either f makes of the value of a Right", function()
		expect(Either.right(8):FlatMap(half) == Either.right(4)).toBe(true)
		expect(Either.right(3):FlatMap(half) == Either.left("3 is odd")).toBe(true)
	end)

	it("should return the either f made itself", function()
		local made: Either.Either<string, number> = Either.right(1)
		local result = Either.right(2):FlatMap(function(_value: number)
			return made
		end)

		expect(rawequal(result, made)).toBe(true)
	end)

	it("should stop calling f after the first Left", function()
		local calls = 0
		local function counted(value: number): Either.Either<string, number>
			calls += 1
			return half(value)
		end

		local result = Either.right(6):FlatMap(counted):FlatMap(counted):FlatMap(counted)

		expect(result == Either.left("3 is odd")).toBe(true)
		expect(calls).toBe(2)
	end)

	it("should return a Left itself without calling f", function()
		local calls = 0
		local either: Either.Either<string, number> = Either.left("oops")
		local result = either:FlatMap(function(value: number)
			calls += 1
			return half(value)
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should reject an f that does not return an either", function()
		expect(function()
			Either.right(2):FlatMap(function(value: number)
				return value :: any
			end)
		end).toThrow("Bad f result")
		expect(function()
			Either.right(2):FlatMap(function(value: number)
				return Option.some(value) :: any
			end)
		end).toThrow("Bad f result")
	end)

	it("should return exactly one value, the first either f returns", function()
		local first = Either.right(1)
		local function both(_value: number)
			return first, Either.right(2)
		end
		local function nothing() end

		expect(select("#", Either.right(2):FlatMap(both :: any))).toBe(1)
		expect(select("#", Either.left("oops"):FlatMap(both :: any))).toBe(1)
		expect(rawequal(Either.right(2):FlatMap(both :: any), first)).toBe(true)
		expect(function()
			Either.right(2):FlatMap(nothing :: any)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.right(2):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.left("oops"):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.right(2):FlatMap(function(_value: number)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.right(nil):FlatMap(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return Either.right("called")
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
		expect(result:IsRight()).toBe(true)
		expect(result:Merge()).toBe("called")
	end)

	it("should return a Left that holds nil itself without calling f", function()
		local calls = 0
		local either = Either.left(nil)
		local result = either:FlatMap(function(value: number)
			calls += 1
			return Either.right(value)
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number): Either.Either<string, number>
			return Either.right(value + 1)
		end
		local function g(value: number): Either.Either<string, number>
			return if isEven(value) then Either.right(value * 10) else Either.left("odd")
		end
		local right: Either.Either<string, number> = Either.right(3)
		local left: Either.Either<string, number> = Either.left("oops")

		expect((Either.right(3):FlatMap(f) :: any) == f(3)).toBe(true)
		expect(right:FlatMap(Either.right) == right).toBe(true)
		expect(left:FlatMap(Either.right) == left).toBe(true)
		expect(right:FlatMap(f):FlatMap(g) == right:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)).toBe(true)
		expect(right:FlatMap(g):FlatMap(f) == right:FlatMap(function(value: number)
			return g(value):FlatMap(f)
		end)).toBe(true)
	end)
end)

describe("Either:Flatten()", function()
	it("should give the either that a Right holds", function()
		expect(Either.right(Either.right(1)):Flatten() == Either.right(1)).toBe(true)
		expect(Either.right(Either.left("oops")):Flatten() == Either.left("oops")).toBe(true)
	end)

	it("should return the inner either itself", function()
		local inner = Either.right(1)

		expect(rawequal(Either.right(inner):Flatten(), inner)).toBe(true)
	end)

	it("should return a Left itself", function()
		local either: any = Either.left("oops")

		expect(rawequal(either:Flatten(), either)).toBe(true)
	end)

	it("should not unwrap a Left that holds an either", function()
		local either: any = Either.left(Either.right(1))

		expect(rawequal(either:Flatten(), either)).toBe(true)
	end)

	it("should remove only one level of nesting", function()
		local nested = Either.right(Either.right(Either.right(1)))

		expect(nested:Flatten() == Either.right(Either.right(1))).toBe(true)
	end)

	it("should reject a Right that does not hold an either", function()
		expect(function()
			(Either.right(1) :: any):Flatten()
		end).toThrow("Bad nested either")
	end)

	it("should go by the side when the value held is nil", function()
		local left: any = Either.left(nil)
		local right: any = Either.right(nil)

		expect(rawequal(left:Flatten(), left)).toBe(true)
		expect(function()
			right:Flatten()
		end).toThrow("Bad nested either")
	end)
end)

describe("Either:JoinRight()", function()
	it("should give the either that a Right holds", function()
		expect(Either.right(Either.right(1)):JoinRight() == Either.right(1)).toBe(true)
		expect(Either.right(Either.left("oops")):JoinRight() == Either.left("oops")).toBe(true)
	end)

	it("should return the inner either itself", function()
		local inner = Either.left("oops")

		expect(rawequal(Either.right(inner):JoinRight(), inner)).toBe(true)
	end)

	it("should return a Left itself", function()
		local either: any = Either.left(Either.right(1))

		expect(rawequal(either:JoinRight(), either)).toBe(true)
	end)

	it("should remove only one level of nesting", function()
		local nested = Either.right(Either.right(Either.right(1)))

		expect(nested:JoinRight() == Either.right(Either.right(1))).toBe(true)
	end)

	it("should reject a Right that does not hold an either", function()
		expect(function()
			(Either.right(1) :: any):JoinRight()
		end).toThrow("Bad nested either")
	end)

	it("should go by the side when the value held is nil", function()
		local left: any = Either.left(nil)
		local right: any = Either.right(nil)

		expect(rawequal(left:JoinRight(), left)).toBe(true)
		expect(function()
			right:JoinRight()
		end).toThrow("Bad nested either")
	end)
end)

describe("Either:JoinLeft()", function()
	it("should give the either that a Left holds", function()
		expect(Either.left(Either.left("oops")):JoinLeft() == Either.left("oops")).toBe(true)
		expect(Either.left(Either.right(1)):JoinLeft() == Either.right(1)).toBe(true)
	end)

	it("should return the inner either itself", function()
		local inner = Either.left("oops")

		expect(rawequal(Either.left(inner):JoinLeft(), inner)).toBe(true)
	end)

	it("should return a Right itself", function()
		local either: any = Either.right(Either.left("oops"))

		expect(rawequal(either:JoinLeft(), either)).toBe(true)
	end)

	it("should remove only one level of nesting", function()
		local nested = Either.left(Either.left(Either.left("oops")))

		expect(nested:JoinLeft() == Either.left(Either.left("oops"))).toBe(true)
	end)

	it("should reject a Left that does not hold an either", function()
		expect(function()
			(Either.left("oops") :: any):JoinLeft()
		end).toThrow("Bad nested either")
	end)

	it("should go by the side when the value held is nil", function()
		local left: any = Either.left(nil)
		local right: any = Either.right(nil)

		expect(rawequal(right:JoinLeft(), right)).toBe(true)
		expect(function()
			left:JoinLeft()
		end).toThrow("Bad nested either")
	end)
end)

describe("Either:ForEach(f)", function()
	it("should call f once with the value of a Right", function()
		local seen = {}
		Either.right(5):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 5 })
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		Either.right(nil):ForEach(function(...: any)
			calls += 1
			arguments = select("#", ...)
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should not call f for a Left", function()
		local calls = 0
		Either.left("oops"):ForEach(function()
			calls += 1
		end)
		Either.left(nil):ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing", function()
		expect(select("#", Either.right(5):ForEach(double :: any))).toBe(0)
		expect(select("#", Either.left("oops"):ForEach(double :: any))).toBe(0)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.right(5):ForEach(function(_value: number)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.right(5):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.left("oops"):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Either:GetOrElse(default)", function()
	it("should return the value of a Right", function()
		expect(Either.right(5):GetOrElse(0)).toBe(5)
	end)

	it("should return the default for a Left", function()
		expect(Either.left("oops"):GetOrElse(0)).toBe(0)
	end)

	it("should return a held nil instead of the default", function()
		expect(Either.right(nil :: number?):GetOrElse(0)).toBeNil()
	end)

	it("should return a held false instead of the default", function()
		expect(Either.right(false):GetOrElse(true)).toBe(false)
	end)

	it("should not return the value of a Left", function()
		expect(Either.left(5):GetOrElse(0)).toBe(0)
	end)

	it("should return the default for a Left that holds nil", function()
		expect(Either.left(nil):GetOrElse(0)).toBe(0)
	end)
end)

describe("Either:GetOrElseLazy(default)", function()
	it("should not compute the default for a Right", function()
		local calls = 0
		local value = Either.right(5):GetOrElseLazy(function()
			calls += 1
			return 0
		end)

		expect(value).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should compute the default once for a Left", function()
		local calls = 0
		local arguments = -1
		local value = Either.left("oops"):GetOrElseLazy(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return 7
		end)

		expect(value).toBe(7)
		expect(calls).toBe(1)
		expect(arguments).toBe(0)
	end)

	it("should compute the default for a Left that holds nil", function()
		local value = Either.left(nil):GetOrElseLazy(function()
			return 7
		end)

		expect(value).toBe(7)
	end)

	it("should return exactly one value, the first result of the default", function()
		local function both()
			return 7, "extra"
		end
		local function nothing() end

		expect(select("#", Either.left("oops"):GetOrElseLazy(both :: any))).toBe(1)
		expect(select("#", Either.left("oops"):GetOrElseLazy(nothing :: any))).toBe(1)
		expect(Either.left("oops"):GetOrElseLazy(both :: any)).toBe(7)
	end)

	it("should return a held nil without computing the default", function()
		local calls = 0
		local value = Either.right(nil :: number?):GetOrElseLazy(function()
			calls += 1
			return 0
		end)

		expect(value).toBeNil()
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the default through", function()
		expect(function()
			Either.left("oops"):GetOrElseLazy(function()
				error("no default")
			end)
		end).toThrow("no default")
	end)

	it("should reject a default that is not a function", function()
		expect(function()
			Either.left("oops"):GetOrElseLazy(7 :: any)
		end).toThrow("Bad default")
		expect(function()
			Either.right(5):GetOrElseLazy(7 :: any)
		end).toThrow("Bad default")
	end)
end)

describe("Either:OrElse(alternative)", function()
	it("should keep a Right", function()
		local either = Either.right(1)

		expect(rawequal(either:OrElse(Either.right(2)), either)).toBe(true)
	end)

	it("should return the alternative for a Left", function()
		local right = Either.right(2)
		local left = Either.left("worse")

		expect(rawequal(Either.left("oops"):OrElse(right), right)).toBe(true)
		expect(rawequal(Either.left("oops"):OrElse(left), left)).toBe(true)
	end)

	it("should go by the side when the value held is nil", function()
		local right = Either.right(nil)
		local alternative = Either.right(2)

		expect(rawequal(right:OrElse(Either.right(nil)), right)).toBe(true)
		expect(rawequal(Either.left(nil):OrElse(alternative), alternative)).toBe(true)
	end)

	it("should reject an alternative that is not an either", function()
		expect(function()
			Either.left("oops"):OrElse(2 :: any)
		end).toThrow("Bad alternative")
		expect(function()
			Either.right(1):OrElse(Option.some(2) :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Either:OrElseLazy(alternative)", function()
	it("should not compute the alternative for a Right", function()
		local calls = 0
		local either = Either.right(1)
		local result = either:OrElseLazy(function()
			calls += 1
			return Either.right(2)
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should compute the alternative once for a Left", function()
		local calls = 0
		local arguments = -1
		local result = Either.left("oops"):OrElseLazy(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return Either.right(2)
		end)

		expect(result == Either.right(2)).toBe(true)
		expect(calls).toBe(1)
		expect(arguments).toBe(0)
	end)

	it("should go by the side when the value held is nil", function()
		local calls = 0
		local right = Either.right(nil)
		local alternative = Either.right(2)
		local kept = right:OrElseLazy(function()
			calls += 1
			return Either.right(nil)
		end)
		local replaced = Either.left(nil):OrElseLazy(function()
			calls += 1
			return alternative
		end)

		expect(rawequal(kept, right)).toBe(true)
		expect(rawequal(replaced, alternative)).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should return the either the alternative made itself", function()
		local right = Either.right(2)
		local left = Either.left("worse")

		expect(rawequal(
			Either.left("oops"):OrElseLazy(function()
				return right
			end),
			right
		)).toBe(true)
		expect(rawequal(
			Either.left("oops"):OrElseLazy(function()
				return left
			end),
			left
		)).toBe(true)
	end)

	it("should let an error thrown by the alternative through", function()
		expect(function()
			Either.left("oops"):OrElseLazy(function()
				error("no alternative")
			end)
		end).toThrow("no alternative")
	end)

	it("should reject an alternative that does not return an either", function()
		expect(function()
			Either.left("oops"):OrElseLazy(function()
				return 2 :: any
			end)
		end).toThrow("Bad alternative result")
	end)

	it("should return exactly one value, the first either the alternative returns", function()
		local first = Either.right(2)
		local function both()
			return first, Either.right(3)
		end
		local function nothing() end

		expect(select("#", Either.left("oops"):OrElseLazy(both :: any))).toBe(1)
		expect(select("#", Either.right(1):OrElseLazy(both :: any))).toBe(1)
		expect(rawequal(Either.left("oops"):OrElseLazy(both :: any), first)).toBe(true)
		expect(function()
			Either.left("oops"):OrElseLazy(nothing :: any)
		end).toThrow("Bad alternative result")
	end)

	it("should reject an alternative that is not a function", function()
		expect(function()
			Either.left("oops"):OrElseLazy(Either.right(2) :: any)
		end).toThrow("Bad alternative")
		expect(function()
			Either.right(1):OrElseLazy(Either.right(2) :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Either:Contains(value)", function()
	it("should compare the value of a Right", function()
		expect(Either.right(5):Contains(5)).toBe(true)
		expect(Either.right(5):Contains(6)).toBe(false)
	end)

	it("should be false for a Left that holds the value", function()
		expect(Either.left(5):Contains(5)).toBe(false)
	end)

	it("should compare with value equality", function()
		expect(Either.right(Option.some(1)):Contains(Option.some(1))).toBe(true)
		expect(Either.right(Tuple.new(1, 2)):Contains(Tuple.new(1, 2))).toBe(true)
	end)

	it("should find a nil held by a Right but not by a Left", function()
		expect(Either.right(nil):Contains(nil)).toBe(true)
		expect(Either.left(nil):Contains(nil)).toBe(false)
		expect(Either.left("oops"):Contains(nil)).toBe(false)
	end)

	it("should tell a held false from nil", function()
		expect(Either.right(false):Contains(false)).toBe(true)
		expect(Either.right(false):Contains(nil :: any)).toBe(false)
		expect(Either.right(nil):Contains(false :: any)).toBe(false)
	end)

	it("should never find NaN", function()
		expect(Either.right(0 / 0):Contains(0 / 0)).toBe(false)
	end)
end)

describe("Either:Exists(predicate)", function()
	it("should be true only for a Right that passes", function()
		expect(Either.right(4):Exists(isEven)).toBe(true)
		expect(Either.right(3):Exists(isEven)).toBe(false)
	end)

	it("should be false for a Left without calling the predicate", function()
		local calls = 0
		local result = Either.left(4):Exists(function(_value: number)
			calls += 1
			return true
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should return a boolean for a truthy predicate result", function()
		local result = Either.right(4):Exists(function(value: number): any
			return value
		end)

		expect(result).toBe(true)
	end)

	it("should return false for a nil predicate result", function()
		local result = Either.right(4):Exists(function(_value: number): any
			return nil
		end)

		expect(result).toBe(false)
	end)

	it("should call the predicate once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.right(nil):Exists(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return true
		end)

		expect(result).toBe(true)
		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should be false for a Left that holds nil without calling the predicate", function()
		local calls = 0
		local result = Either.left(nil):Exists(function()
			calls += 1
			return true
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.right(4):Exists(function(_value: number): boolean
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.right(4):Exists(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Either.left(4):Exists(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Either:ForAll(predicate)", function()
	it("should be true for a Right that passes and false for one that fails", function()
		expect(Either.right(4):ForAll(isEven)).toBe(true)
		expect(Either.right(3):ForAll(isEven)).toBe(false)
	end)

	it("should be true for a Left without calling the predicate", function()
		local calls = 0
		local result = Either.left(3):ForAll(function(_value: number)
			calls += 1
			return false
		end)

		expect(result).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a boolean for a truthy or a nil predicate result", function()
		local truthy = Either.right(4):ForAll(function(value: number): any
			return value
		end)
		local falsy = Either.right(4):ForAll(function(_value: number): any
			return nil
		end)

		expect(truthy).toBe(true)
		expect(falsy).toBe(false)
	end)

	it("should call the predicate once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.right(nil):ForAll(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return false
		end)

		expect(result).toBe(false)
		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should be true for a Left that holds nil without calling the predicate", function()
		local calls = 0
		local result = Either.left(nil):ForAll(function()
			calls += 1
			return false
		end)

		expect(result).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.right(4):ForAll(function(_value: number): boolean
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.right(4):ForAll(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Either.left(4):ForAll(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Either:FilterOrElse(predicate, zero)", function()
	it("should keep a Right that passes", function()
		local either = Either.right(4)

		expect(rawequal(either:FilterOrElse(isEven, "odd"), either)).toBe(true)
	end)

	it("should turn a Right that fails into a Left of zero", function()
		expect(Either.right(3):FilterOrElse(isEven, "odd") == Either.left("odd")).toBe(true)
	end)

	it("should return a Left itself without calling the predicate", function()
		local calls = 0
		local either = Either.left("oops")
		local result = either:FilterOrElse(function(_value: number)
			calls += 1
			return false
		end, "odd")

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should accept nil as zero", function()
		local result = Either.right(3):FilterOrElse(isEven, nil)

		expect(result:IsLeft()).toBe(true)
		expect(result:Merge()).toBeNil()
	end)

	it("should hold zero itself", function()
		local zero = {}

		expect(rawequal(Either.right(3):FilterOrElse(isEven, zero):Merge(), zero)).toBe(true)
	end)

	it("should keep a Right for a truthy predicate result and drop it for a nil one", function()
		local either = Either.right(3)
		local kept = either:FilterOrElse(function(value: number): any
			return value
		end, "dropped")
		local dropped = either:FilterOrElse(function(_value: number): any
			return nil
		end, "dropped")

		expect(rawequal(kept, either)).toBe(true)
		expect(dropped == Either.left("dropped")).toBe(true)
	end)

	it("should call the predicate once", function()
		local calls = 0
		Either.right(3):FilterOrElse(function(value: number)
			calls += 1
			return isEven(value)
		end, "odd")

		expect(calls).toBe(1)
	end)

	it("should test a nil held by a Right", function()
		local arguments = 0
		local either = Either.right(nil)
		local dropped = either:FilterOrElse(function(...: any)
			arguments = select("#", ...)
			return false
		end, "dropped")
		local kept = either:FilterOrElse(function(value: any)
			return value == nil
		end, "dropped")

		expect(dropped == Either.left("dropped")).toBe(true)
		expect(arguments).toBe(1)
		expect(rawequal(kept, either)).toBe(true)
	end)

	it("should return a Left that holds nil itself without calling the predicate", function()
		local calls = 0
		local either = Either.left(nil :: string?)
		local result = either:FilterOrElse(function(_value: number)
			calls += 1
			return false
		end, "odd")

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.right(3):FilterOrElse(function(_value: number): boolean
				error("boom")
			end, "odd")
		end).toThrow("boom")
	end)

	it("should leave the original unchanged", function()
		local either = Either.right(3)
		either:FilterOrElse(isEven, "odd")

		expect(either == Either.right(3)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.right(3):FilterOrElse(5 :: any, "odd")
		end).toThrow("Bad predicate")
		expect(function()
			Either.left("oops"):FilterOrElse(5 :: any, "odd")
		end).toThrow("Bad predicate")
	end)
end)

describe("Either:ToOption()", function()
	it("should turn a Right into a Some", function()
		expect((Either.right(5):ToOption() :: any) == Option.some(5)).toBe(true)
	end)

	it("should turn a Left into None", function()
		expect(rawequal(Either.left("oops"):ToOption(), Option.none())).toBe(true)
	end)

	it("should keep a nil held by a Right", function()
		local option = Either.right(nil):ToOption()

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBeNil()
	end)

	it("should keep a false held by a Right", function()
		local option = Either.right(false):ToOption()

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBe(false)
	end)

	it("should drop the value of a Left", function()
		expect(Either.left(5):ToOption():IsEmpty()).toBe(true)
	end)

	it("should turn a Left that holds nil into None", function()
		expect(Either.left(nil):ToOption():IsEmpty()).toBe(true)
	end)
end)

describe("Either:Merge()", function()
	it("should return the value held on either side", function()
		expect(Either.right(5):Merge()).toBe(5)
		expect(Either.left("oops"):Merge()).toBe("oops")
	end)

	it("should return the held value itself", function()
		local held = {}

		expect(rawequal(Either.left(held):Merge(), held)).toBe(true)
		expect(rawequal(Either.right(held):Merge(), held)).toBe(true)
	end)
end)

describe("Either:Left()", function()
	it("should return a projection onto the left value", function()
		expect(Either.left("oops"):Left():GetOrElse("fine")).toBe("oops")
		expect(Either.right(5):Left():GetOrElse("fine")).toBe("fine")
	end)

	it("should return an immutable projection", function()
		local projection: any = Either.left("oops"):Left()

		expect(table.isfrozen(projection)).toBe(true)
		expect(function()
			projection._either = Either.right(5)
		end).toThrow()
		expect(projection:GetOrElse("fine")).toBe("oops")
	end)

	it("should leave the either unchanged", function()
		local either = Either.left("oops")
		either:Left():Map(string.upper)

		expect(either == Either.left("oops")).toBe(true)
	end)

	it("should return equal projections for the same either", function()
		local either = Either.left("oops")

		expect(either:Left() == either:Left()).toBe(true)
	end)
end)

describe("Either as a collection", function()
	it("should have none of the members that make a value iterable", function()
		local class: any = Either

		expect(class.ToArray).toBeNil()
		expect(class.Size).toBeNil()
		expect(class.To).toBeNil()
		expect(class.__iter).toBeNil()
		expect(class.__len).toBeNil()
	end)

	it("should run a generic for over its private fields, never over its value", function()
		for _, either in ipairs({ Either.right(5), Either.left(5) }) do
			local visited = 0
			for key in either :: any do
				visited += 1
				expect(type(key)).toBe("string")
				expect(string.sub(key, 1, 1)).toBe("_")
			end
			expect(visited).toBeGreaterThan(0)
		end
	end)

	it("should have a length of 0", function()
		expect(#(Either.right(5) :: any)).toBe(0)
		expect(#(Either.left(5) :: any)).toBe(0)
		expect(#(Either.right(nil) :: any)).toBe(0)
	end)
end)

describe("Either as a generator of a for comprehension", function()
	it("should have no WithFilter, so that it cannot be guarded", function()
		local class: any = Either

		expect(class.WithFilter).toBeNil()
		expect(class.Filter).toBeNil()
	end)
end)

describe("Either equality", function()
	it("should compare by side and value", function()
		expect(Either.right(1) == Either.right(1)).toBe(true)
		expect(Either.right(1) == Either.right(2)).toBe(false)
		expect(Either.left("a") == Either.left("a")).toBe(true)
		expect(Either.left("a") == Either.left("b")).toBe(false)
	end)

	it("should answer the ~= operator", function()
		expect(Either.right(1) ~= Either.right(1)).toBe(false)
		expect(Either.right(1) ~= Either.right(2)).toBe(true)
		expect(Either.left(1) ~= Either.right(1)).toBe(true)
	end)

	it("should equal itself", function()
		local left = Either.left("a")
		local right = Either.right(1)

		expect(left == left).toBe(true)
		expect(right == right).toBe(true)
	end)

	it("should tell a held false from a held nil", function()
		expect(Either.left(false) == Either.left(false)).toBe(true)
		expect((Either.left(false) :: any) == Either.left(nil)).toBe(false)
	end)

	it("should tell a Left from a Right that holds the same value", function()
		expect(Either.left(1) == Either.right(1)).toBe(false)
		expect(Either.left(nil) == Either.right(nil)).toBe(false)
	end)

	it("should compare held nils", function()
		expect(Either.right(nil) == Either.right(nil)).toBe(true)
		expect(Either.left(nil) == Either.left(nil)).toBe(true)
		expect((Either.right(nil) :: any) == Either.right(false)).toBe(false)
		expect((Either.right(nil) :: any) == Either.right(1)).toBe(false)
		expect((Either.left(nil) :: any) == Either.left(1)).toBe(false)
		expect((Either.left(1) :: any) == Either.left(nil)).toBe(false)
	end)

	it("should compare nested values", function()
		expect(Either.right(Either.left("a")) == Either.right(Either.left("a"))).toBe(true)
		expect(Either.right(Either.left("a")) == Either.right(Either.left("b"))).toBe(false)
		expect(Either.right(Option.some(1)) == Either.right(Option.some(1))).toBe(true)
		expect(Either.left(Tuple.new(1, 2)) == Either.left(Tuple.new(1, 2))).toBe(true)
	end)

	it("should not equal the value it holds or another class that holds it", function()
		expect((Either.right(1) :: any) == 1).toBe(false)
		expect((Either.right(1) :: any) == Option.some(1)).toBe(false)
		expect((Either.left(1) :: any) == Either.left(1):Left()).toBe(false)
	end)

	it("should not equal another either that holds NaN", function()
		expect(Either.right(0 / 0) == Either.right(0 / 0)).toBe(false)
		expect(Either.left(0 / 0) == Either.left(0 / 0)).toBe(false)
	end)

	it("should equal itself even when it holds NaN", function()
		local right = Either.right(0 / 0)
		local left = Either.left(0 / 0)

		expect(right == right).toBe(true)
		expect(left == left).toBe(true)
		expect(Either.right(right) == Either.right(right)).toBe(true)
		expect(Either.right(right):Contains(right)).toBe(true)
	end)

	it("should compare what two eithers hold with == and not by identity", function()
		local NeverEqual = {}
		NeverEqual.__eq = function(_first: any, _second: any): boolean
			return false
		end
		local held = setmetatable({}, NeverEqual)
		local tuple = Tuple.new(0 / 0)

		expect(Either.right(held) == Either.right(held)).toBe(false)
		expect(Either.left(held) == Either.left(held)).toBe(false)
		expect(Either.right(tuple) == Either.right(tuple)).toBe(false)
		expect(Either.left(tuple) == Either.left(tuple)).toBe(false)
	end)

	it("should compare what two eithers hold exactly once", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(_first: any, _second: any): boolean
			comparisons += 1
			return true
		end
		local first = setmetatable({}, Counted)
		local second = setmetatable({}, Counted)

		expect(Either.right(first) == Either.right(second)).toBe(true)
		expect(comparisons).toBe(1)
		expect(Either.left(first) == Either.left(second)).toBe(true)
		expect(comparisons).toBe(2)
		expect(Either.right(first) == Either.right(first)).toBe(true)
		expect(comparisons).toBe(3)
	end)

	it("should not compare what an either holds with itself or across the two sides", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(_first: any, _second: any): boolean
			comparisons += 1
			return true
		end
		local held = setmetatable({}, Counted)
		local right = Either.right(held)
		local left = Either.left(held)

		expect(right == right).toBe(true)
		expect(left == left).toBe(true)
		expect((left :: any) == right).toBe(false)
		expect(comparisons).toBe(0)
	end)

	it("should answer false when the metamethod is called with a value that is not an either", function()
		local class: any = Either

		expect(class.__eq(Either.right(1), 1)).toBe(false)
		expect(class.__eq(Either.right(1), nil)).toBe(false)
		expect(class.__eq(Either.right(1), { _isRight = true, _right = 1 })).toBe(false)
	end)
end)

describe("tostring(either)", function()
	it("should read like Scala", function()
		expect(tostring(Either.left("a"))).toBe("Left(a)")
		expect(tostring(Either.right(1))).toBe("Right(1)")
		expect(tostring(Either.right(Either.left("a")))).toBe("Right(Left(a))")
		expect(tostring(Either.left(Option.some(1)))).toBe("Left(Some(1))")
		expect(tostring(Either.right(nil))).toBe("Right(nil)")
		expect(tostring(Either.left(nil))).toBe("Left(nil)")
	end)

	it("should render a tuple in parentheses", function()
		expect(tostring(Either.right(Tuple.new(1, "a")))).toBe("Right((1, a))")
		expect(tostring(Either.left(Tuple.new(1, "a")))).toBe("Left((1, a))")
	end)

	it("should render a tuple inside a tuple in its own parentheses", function()
		expect(tostring(Either.right(Tuple.new(1, Tuple.new(2, 3))))).toBe("Right((1, (2, 3)))")
		expect(tostring(Either.left(Tuple.new(Tuple.new(1, 2), 3)))).toBe("Left(((1, 2), 3))")
		expect(tostring(Either.right(Option.some(Tuple.new(1, Tuple.new(2, 3)))))).toBe("Right(Some((1, (2, 3))))")
	end)

	it("should render an empty tuple and a tuple that holds nil", function()
		expect(tostring(Either.right(Tuple.new()))).toBe("Right(())")
		expect(tostring(Either.left(Tuple.new(nil)))).toBe("Left((nil))")
		expect(tostring(Either.right(Tuple.new(1, nil)))).toBe("Right((1, nil))")
	end)

	it("should render a boolean", function()
		expect(tostring(Either.right(false))).toBe("Right(false)")
		expect(tostring(Either.left(true))).toBe("Left(true)")
	end)

	it("should render a string as it is", function()
		expect(tostring(Either.right("50% off"))).toBe("Right(50% off)")
		expect(tostring(Either.left("%s %d"))).toBe("Left(%s %d)")
		expect(tostring(Either.right(""))).toBe("Right()")
	end)
end)

describe("LeftProjection:Map(f)", function()
	it("should transform the value of a Left", function()
		expect(Either.left(2):Left():Map(double) == Either.left(4)).toBe(true)
	end)

	it("should return a Right itself without calling f", function()
		local calls = 0
		local either = Either.right(5)
		local result = either:Left():Map(function(value: number)
			calls += 1
			return value
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep a nil result inside a Left", function()
		local result = Either.left(2):Left():Map(function(_value: number)
			return nil
		end)

		expect(result:IsLeft()).toBe(true)
		expect(result:Merge()).toBeNil()
	end)

	it("should satisfy the functor laws", function()
		local either = Either.left(3)
		local identity = either:Left():Map(function(value: number)
			return value
		end)
		local composed = either:Left():Map(function(value: number)
			return addOne(double(value))
		end)

		expect(identity == either).toBe(true)
		expect(either:Left():Map(double):Left():Map(addOne) == composed).toBe(true)
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.left(nil):Left():Map(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return "called"
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
		expect(result:IsLeft()).toBe(true)
		expect(result:Merge()).toBe("called")
	end)

	it("should return a Right that holds nil itself without calling f", function()
		local calls = 0
		local either = Either.right(nil)
		local result = either:Left():Map(function(problem: string)
			calls += 1
			return problem
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value, value + 1
		end

		local result = Either.left(1):Left():Map(both :: any)

		expect(result:IsLeft()).toBe(true)
		expect(result:Merge()).toBe(1)
	end)

	it("should return exactly one value, whatever f returns", function()
		local function both(value: number)
			return value, value + 1
		end
		local function nothing() end

		expect(select("#", Either.left(1):Left():Map(both :: any))).toBe(1)
		expect(select("#", Either.left(1):Left():Map(nothing :: any))).toBe(1)
		expect(select("#", Either.right(1):Left():Map(both :: any))).toBe(1)
		expect(Either.left(1):Left():Map(nothing :: any) == Either.left(nil)).toBe(true)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.left(2):Left():Map(function(_value: number)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.left(2):Left():Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.right(2):Left():Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LeftProjection:FlatMap(f)", function()
	local function useDefault(problem: string): Either.Either<string, number>
		if problem == "missing" then
			return Either.right(0)
		end

		return Either.left("fatal: " .. problem)
	end

	it("should return the either f makes of the value of a Left", function()
		expect(Either.left("missing"):Left():FlatMap(useDefault) == Either.right(0)).toBe(true)
		expect(Either.left("corrupt"):Left():FlatMap(useDefault) == Either.left("fatal: corrupt")).toBe(true)
	end)

	it("should return a Right itself without calling f", function()
		local calls = 0
		local either: Either.Either<string, number> = Either.right(5)
		local result = either:Left():FlatMap(function(problem: string)
			calls += 1
			return useDefault(problem)
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return the either f made itself", function()
		local made: Either.Either<string, number> = Either.right(1)
		local result = Either.left("missing"):Left():FlatMap(function(_problem: string)
			return made
		end)

		expect(rawequal(result, made)).toBe(true)
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.left(nil):Left():FlatMap(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return Either.left("called")
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
		expect(result:IsLeft()).toBe(true)
		expect(result:Merge()).toBe("called")
	end)

	it("should return a Right that holds nil itself without calling f", function()
		local calls = 0
		local either = Either.right(nil)
		local result = either:Left():FlatMap(function(problem: string)
			calls += 1
			return Either.left(problem)
		end)

		expect(rawequal(result, either)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.left("missing"):Left():FlatMap(function(_problem: string)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject an f that does not return an either", function()
		expect(function()
			Either.left("missing"):Left():FlatMap(function(problem: string)
				return problem :: any
			end)
		end).toThrow("Bad f result")
		expect(function()
			Either.left("missing"):Left():FlatMap(function(problem: string)
				return Option.some(problem) :: any
			end)
		end).toThrow("Bad f result")
	end)

	it("should return exactly one value, the first either f returns", function()
		local first = Either.right(1)
		local function both(_problem: string)
			return first, Either.right(2)
		end
		local function nothing() end

		expect(select("#", Either.left("missing"):Left():FlatMap(both :: any))).toBe(1)
		expect(select("#", Either.right(5):Left():FlatMap(both :: any))).toBe(1)
		expect(rawequal(Either.left("missing"):Left():FlatMap(both :: any), first)).toBe(true)
		expect(function()
			Either.left("missing"):Left():FlatMap(nothing :: any)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.left("missing"):Left():FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.right(5):Left():FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should satisfy the monad laws on the left side", function()
		local function f(problem: string): Either.Either<string, number>
			return Either.left(problem .. "!")
		end
		local function g(problem: string): Either.Either<string, number>
			return if #problem > 4 then Either.right(#problem) else Either.left(problem .. "?")
		end
		local left: Either.Either<string, number> = Either.left("oops")
		local right: Either.Either<string, number> = Either.right(5)

		expect((Either.left("oops"):Left():FlatMap(f) :: any) == f("oops")).toBe(true)
		expect(left:Left():FlatMap(Either.left) == left).toBe(true)
		expect(right:Left():FlatMap(Either.left) == right).toBe(true)
		expect(left:Left():FlatMap(f):Left():FlatMap(g) == left:Left():FlatMap(function(problem: string)
			return f(problem):Left():FlatMap(g)
		end)).toBe(true)
		expect(left:Left():FlatMap(g):Left():FlatMap(f) == left:Left():FlatMap(function(problem: string)
			return g(problem):Left():FlatMap(f)
		end)).toBe(true)
	end)
end)

describe("LeftProjection:GetOrElse(default)", function()
	it("should return the value of a Left", function()
		expect(Either.left("oops"):Left():GetOrElse("fine")).toBe("oops")
	end)

	it("should return the default for a Right", function()
		expect(Either.right(5):Left():GetOrElse("fine")).toBe("fine")
	end)

	it("should return a held nil instead of the default", function()
		expect(Either.left(nil :: string?):Left():GetOrElse("fine")).toBeNil()
	end)

	it("should return a held false instead of the default", function()
		expect(Either.left(false):Left():GetOrElse(true)).toBe(false)
	end)

	it("should not return the value of a Right", function()
		expect(Either.right("oops"):Left():GetOrElse("fine")).toBe("fine")
	end)

	it("should return the default for a Right that holds nil", function()
		expect(Either.right(nil):Left():GetOrElse("fine")).toBe("fine")
	end)
end)

describe("LeftProjection:ForEach(f)", function()
	it("should call f once with the value of a Left", function()
		local seen = {}
		Either.left("oops"):Left():ForEach(function(problem: string)
			table.insert(seen, problem)
		end)

		expect(seen).toEqual({ "oops" })
	end)

	it("should call f once with a held nil", function()
		local calls = 0
		local arguments = 0
		Either.left(nil):Left():ForEach(function(...: any)
			calls += 1
			arguments = select("#", ...)
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should not call f for a Right", function()
		local calls = 0
		Either.right(5):Left():ForEach(function()
			calls += 1
		end)
		Either.right(nil):Left():ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing", function()
		expect(select("#", Either.left(5):Left():ForEach(double :: any))).toBe(0)
		expect(select("#", Either.right(5):Left():ForEach(double :: any))).toBe(0)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Either.left("oops"):Left():ForEach(function(_problem: string)
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Either.left("oops"):Left():ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Either.right(5):Left():ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LeftProjection:Exists(predicate)", function()
	it("should be true only for a Left that passes", function()
		expect(Either.left(4):Left():Exists(isEven)).toBe(true)
		expect(Either.left(3):Left():Exists(isEven)).toBe(false)
	end)

	it("should be false for a Right without calling the predicate", function()
		local calls = 0
		local result = Either.right(4):Left():Exists(function(_value: number)
			calls += 1
			return true
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should return a boolean for a truthy or a nil predicate result", function()
		local truthy = Either.left(4):Left():Exists(function(value: number): any
			return value
		end)
		local falsy = Either.left(4):Left():Exists(function(_value: number): any
			return nil
		end)

		expect(truthy).toBe(true)
		expect(falsy).toBe(false)
	end)

	it("should call the predicate once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.left(nil):Left():Exists(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return true
		end)

		expect(result).toBe(true)
		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should be false for a Right that holds nil without calling the predicate", function()
		local calls = 0
		local result = Either.right(nil):Left():Exists(function()
			calls += 1
			return true
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.left(4):Left():Exists(function(_value: number): boolean
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.left(4):Left():Exists(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Either.right(4):Left():Exists(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LeftProjection:ForAll(predicate)", function()
	it("should be true for a Left that passes and false for one that fails", function()
		expect(Either.left(4):Left():ForAll(isEven)).toBe(true)
		expect(Either.left(3):Left():ForAll(isEven)).toBe(false)
	end)

	it("should be true for a Right without calling the predicate", function()
		local calls = 0
		local result = Either.right(3):Left():ForAll(function(_value: number)
			calls += 1
			return false
		end)

		expect(result).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a boolean for a truthy or a nil predicate result", function()
		local truthy = Either.left(4):Left():ForAll(function(value: number): any
			return value
		end)
		local falsy = Either.left(4):Left():ForAll(function(_value: number): any
			return nil
		end)

		expect(truthy).toBe(true)
		expect(falsy).toBe(false)
	end)

	it("should call the predicate once with a held nil", function()
		local calls = 0
		local arguments = 0
		local result = Either.left(nil):Left():ForAll(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return false
		end)

		expect(result).toBe(false)
		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should be true for a Right that holds nil without calling the predicate", function()
		local calls = 0
		local result = Either.right(nil):Left():ForAll(function()
			calls += 1
			return false
		end)

		expect(result).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.left(4):Left():ForAll(function(_value: number): boolean
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.left(4):Left():ForAll(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Either.right(4):Left():ForAll(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LeftProjection:ToOption()", function()
	it("should turn a Left into a Some", function()
		expect((Either.left("oops"):Left():ToOption() :: any) == Option.some("oops")).toBe(true)
	end)

	it("should turn a Right into None", function()
		expect(rawequal(Either.right(5):Left():ToOption(), Option.none())).toBe(true)
	end)

	it("should keep a nil held by a Left", function()
		local option = Either.left(nil):Left():ToOption()

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBeNil()
	end)

	it("should keep a false held by a Left", function()
		local option = Either.left(false):Left():ToOption()

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBe(false)
	end)

	it("should turn a Right that holds nil into None", function()
		expect(Either.right(nil):Left():ToOption():IsEmpty()).toBe(true)
	end)

	it("should be the ToOption of the swapped either", function()
		local left = Either.left("oops")
		local right = Either.right(5)

		expect(left:Left():ToOption() == left:Swap():ToOption()).toBe(true)
		expect(rawequal(right:Left():ToOption(), right:Swap():ToOption())).toBe(true)
	end)
end)

describe("LeftProjection:FilterToOption(predicate)", function()
	it("should return a Some of the either itself for a Left that passes", function()
		local either = Either.left(4)
		local option = either:Left():FilterToOption(isEven)

		expect(option:IsDefined()).toBe(true)
		expect(rawequal(option:Get(), either)).toBe(true)
	end)

	it("should return None for a Left that fails", function()
		expect(Either.left(3):Left():FilterToOption(isEven):IsEmpty()).toBe(true)
	end)

	it("should return None for a Right without calling the predicate", function()
		local calls = 0
		local option = Either.right(4):Left():FilterToOption(function(_value: number)
			calls += 1
			return true
		end)

		expect(option:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep a Left that holds nil when the predicate passes", function()
		local calls = 0
		local arguments = 0
		local either = Either.left(nil)
		local option = either:Left():FilterToOption(function(...: any)
			calls += 1
			arguments = select("#", ...)
			return (...) == nil
		end)

		expect(option:IsDefined()).toBe(true)
		expect(rawequal(option:Get(), either)).toBe(true)
		expect(calls).toBe(1)
		expect(arguments).toBe(1)
	end)

	it("should return None for a Right that holds nil without calling the predicate", function()
		local calls = 0
		local option = Either.right(nil):Left():FilterToOption(function()
			calls += 1
			return true
		end)

		expect(option:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should let an error thrown by the predicate through", function()
		expect(function()
			Either.left(4):Left():FilterToOption(function(_value: number): boolean
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should keep a Left for a truthy predicate result and drop it for a nil one", function()
		local kept = Either.left(4):Left():FilterToOption(function(value: number): any
			return value
		end)
		local dropped = Either.left(4):Left():FilterToOption(function(_value: number): any
			return nil
		end)

		expect(kept:IsDefined()).toBe(true)
		expect(dropped:IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Either.left(4):Left():FilterToOption(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Either.right(4):Left():FilterToOption(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LeftProjection equality", function()
	it("should compare the eithers the projections view", function()
		expect(Either.left(1):Left() == Either.left(1):Left()).toBe(true)
		expect(Either.left(1):Left() == Either.left(2):Left()).toBe(false)
		expect(Either.left(1):Left() == Either.right(1):Left()).toBe(false)
		expect(Either.right(1):Left() == Either.right(1):Left()).toBe(true)
	end)

	it("should compare nested values", function()
		expect(Either.left(Tuple.new(1, 2)):Left() == Either.left(Tuple.new(1, 2)):Left()).toBe(true)
		expect(Either.left(Tuple.new(1, 2)):Left() == Either.left(Tuple.new(1, 3)):Left()).toBe(false)
	end)

	it("should not equal the either it views", function()
		local either = Either.left(1)

		expect((either:Left() :: any) == either).toBe(false)
	end)

	it("should go by the equality of the eithers when they hold NaN", function()
		local either = Either.left(0 / 0)
		local projection = either:Left()

		expect(projection == projection).toBe(true)
		expect(projection == either:Left()).toBe(true)
		expect(projection == Either.left(0 / 0):Left()).toBe(false)
	end)

	it("should answer false when the metamethod is called with a value that is not a projection", function()
		local projection: any = Either.left(1):Left()
		local equals = getmetatable(projection).__eq

		expect(equals(projection, 1)).toBe(false)
		expect(equals(projection, nil)).toBe(false)
		expect(equals(projection, { _either = Either.left(1) })).toBe(false)
	end)
end)

describe("tostring(leftProjection)", function()
	it("should read like Scala", function()
		expect(tostring(Either.left("a"):Left())).toBe("LeftProjection(Left(a))")
		expect(tostring(Either.right(1):Left())).toBe("LeftProjection(Right(1))")
	end)

	it("should render a tuple in parentheses", function()
		expect(tostring(Either.left(Tuple.new(1, "a")):Left())).toBe("LeftProjection(Left((1, a)))")
		expect(tostring(Either.left(Tuple.new(1, Tuple.new(2, 3))):Left())).toBe("LeftProjection(Left((1, (2, 3))))")
	end)
end)
