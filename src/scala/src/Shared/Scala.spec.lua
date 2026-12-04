--!strict
--[[
	@class Scala.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local Lazy = require("Lazy")
local LazyList = require("LazyList")
local List = require("List")
local Match = require("Match")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local Pattern = require("Pattern")
local Range = require("Range")
local Scala = require("Scala")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaEnum = require("ScalaEnum")
local Try = require("Try")
local Tuple = require("Tuple")
local Using = require("Using")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function addOne(value: number): number
	return value + 1
end

local function double(value: number): number
	return value * 2
end

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function halve(value: number): number
	return value / 2
end

local function twoResults(): (number, string)
	return 1, "extra"
end

local function noResult() end

local function countArguments(...: any): number
	return select("#", ...)
end

describe("Scala.Option", function()
	it("should be the Option module", function()
		expect(rawequal(Scala.Option, Option)).toBe(true)
	end)
end)

describe("Scala.Either", function()
	it("should be the Either module", function()
		expect(rawequal(Scala.Either, Either)).toBe(true)
	end)
end)

describe("Scala.Try", function()
	it("should be the Try module", function()
		expect(rawequal(Scala.Try, Try)).toBe(true)
	end)
end)

describe("Scala.Lazy", function()
	it("should be the Lazy module", function()
		expect(rawequal(Scala.Lazy, Lazy)).toBe(true)
	end)
end)

describe("Scala.PartialFunction", function()
	it("should be the PartialFunction module", function()
		expect(rawequal(Scala.PartialFunction, PartialFunction)).toBe(true)
	end)
end)

describe("Scala.Ordering", function()
	it("should be the Ordering module", function()
		expect(rawequal(Scala.Ordering, Ordering)).toBe(true)
	end)
end)

describe("Scala.Using", function()
	it("should be the Using module", function()
		expect(rawequal(Scala.Using, Using)).toBe(true)
	end)
end)

describe("Scala.List", function()
	it("should be the List module", function()
		expect(rawequal(Scala.List, List)).toBe(true)
	end)
end)

describe("Scala.LazyList", function()
	it("should be the LazyList module", function()
		expect(rawequal(Scala.LazyList, LazyList)).toBe(true)
	end)
end)

describe("Scala.IArray", function()
	it("should be the IArray module", function()
		expect(rawequal(Scala.IArray, IArray)).toBe(true)
	end)
end)

describe("Scala.HashMap", function()
	it("should be the HashMap module", function()
		expect(rawequal(Scala.HashMap, HashMap)).toBe(true)
	end)
end)

describe("Scala.HashSet", function()
	it("should be the HashSet module", function()
		expect(rawequal(Scala.HashSet, HashSet)).toBe(true)
	end)
end)

describe("Scala.Range", function()
	it("should be the Range module", function()
		expect(rawequal(Scala.Range, Range)).toBe(true)
	end)
end)

describe("Scala.CaseClass", function()
	it("should be the CaseClass module", function()
		expect(rawequal(Scala.CaseClass, CaseClass)).toBe(true)
	end)
end)

describe("Scala.Enum", function()
	it("should be the ScalaEnum module", function()
		expect(rawequal(Scala.Enum, ScalaEnum)).toBe(true)
	end)

	it("should take class cases and singleton cases in one list", function()
		local Shape =
			Scala.Enum.define("ScalaShape", { { "Circle", "radius" }, { "Rectangle", "width", "height" }, "Empty" })

		expect(Shape.cases()).toEqual({ "Circle", "Rectangle", "Empty" })
		expect(Shape.Rectangle.new(2, 3):Match({
			Rectangle = function(width: number, height: number)
				return width * height
			end,
			_ = function() end,
		})).toBe(6)
	end)
end)

describe("Scala.Pattern", function()
	it("should be the Pattern module", function()
		expect(rawequal(Scala.Pattern, Pattern)).toBe(true)
	end)
end)

describe("Scala.Match", function()
	it("should be the Match module", function()
		expect(rawequal(Scala.Match, Match)).toBe(true)
	end)
end)

describe("Scala.For", function()
	it("should be the For module", function()
		expect(rawequal(Scala.For, For)).toBe(true)
	end)
end)

describe("Scala.Tuple", function()
	it("should be the Tuple module", function()
		expect(rawequal(Scala.Tuple, Tuple)).toBe(true)
	end)
end)

describe("Scala.ArrayOps", function()
	it("should be the ScalaArrayOps module", function()
		expect(rawequal(Scala.ArrayOps, ScalaArrayOps)).toBe(true)
	end)
end)

describe("Scala.Some(value)", function()
	it("should be Option.some", function()
		expect(rawequal(Scala.Some, Option.some)).toBe(true)
	end)

	it("should hold the value", function()
		local option = Scala.Some(5)

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBe(5)
		expect(option == Option.some(5)).toBe(true)
	end)

	it("should hold nil, which makes a Some and not None", function()
		local option = Scala.Some(nil)

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBeNil()
		expect(option == Scala.None).toBe(false)
	end)

	it("should hold false", function()
		expect(Scala.Some(false):IsDefined()).toBe(true)
		expect(Scala.Some(false):Get()).toBe(false)
	end)
end)

describe("Scala.None", function()
	it("should be the one None that Option.none returns", function()
		expect(rawequal(Scala.None, Option.none())).toBe(true)
		expect(rawequal(Scala.None, Option.of(nil))).toBe(true)
	end)

	it("should be a value that holds nothing", function()
		expect(Option.isOption(Scala.None)).toBe(true)
		expect(Scala.None:IsEmpty()).toBe(true)
		expect(tostring(Scala.None)).toBe("None")
	end)

	it("should fit an option of any type", function()
		local missingNumber: Scala.Option<number> = Scala.None
		local missingText: Scala.Option<string> = Scala.None

		expect(missingNumber:GetOrElse(1)).toBe(1)
		expect(missingText:GetOrElse("a")).toBe("a")
	end)
end)

describe("Scala.Left(value)", function()
	it("should be Either.left", function()
		expect(rawequal(Scala.Left, Either.left)).toBe(true)
	end)

	it("should hold the value on the left", function()
		local either = Scala.Left("not found")

		expect(either:IsLeft()).toBe(true)
		expect(either == Either.left("not found")).toBe(true)
		expect(tostring(either)).toBe("Left(not found)")
	end)

	it("should hold nil", function()
		local either = Scala.Left(nil)

		expect(either:IsLeft()).toBe(true)
		expect(either:Swap():GetOrElse(5 :: any)).toBeNil()
	end)
end)

describe("Scala.Right(value)", function()
	it("should be Either.right", function()
		expect(rawequal(Scala.Right, Either.right)).toBe(true)
	end)

	it("should hold the value on the right", function()
		local either = Scala.Right(5)

		expect(either:IsRight()).toBe(true)
		expect(either == Either.right(5)).toBe(true)
		expect(tostring(either)).toBe("Right(5)")
	end)

	it("should hold nil", function()
		local either = Scala.Right(nil)

		expect(either:IsRight()).toBe(true)
		expect(either:GetOrElse(5 :: any)).toBeNil()
	end)
end)

describe("Scala.Success(value)", function()
	it("should be Try.success", function()
		expect(rawequal(Scala.Success, Try.success)).toBe(true)
	end)

	it("should hold the value", function()
		local attempt = Scala.Success(5)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBe(5)
		expect(attempt == Try.success(5)).toBe(true)
	end)

	it("should hold nil", function()
		local attempt = Scala.Success(nil)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBeNil()
	end)
end)

describe("Scala.Failure(err)", function()
	it("should be Try.failure", function()
		expect(rawequal(Scala.Failure, Try.failure)).toBe(true)
	end)

	it("should hold the error without throwing it", function()
		local attempt = Scala.Failure("out of stock")

		expect(attempt:IsFailure()).toBe(true)
		expect(tostring(attempt)).toBe("Failure(out of stock)")
		expect(attempt == Try.failure("out of stock")).toBe(true)
	end)

	it("should hold an error that is not a string as it is", function()
		local problem = { code = 404 }
		local held = Scala.Failure(problem):Failed():Get()

		expect(rawequal(held, problem)).toBe(true)
	end)

	it("should hold a number or nil as the error as it is", function()
		local numbered = Scala.Failure(404)
		local empty = Scala.Failure(nil)

		expect(numbered:Failed():Get()).toBe(404)
		expect(empty:IsFailure()).toBe(true)
		expect(empty:Failed():Get()).toBeNil()
		expect(tostring(empty)).toBe("Failure(nil)")
	end)
end)

describe("Scala.Nil", function()
	it("should be the one empty list that List.empty returns", function()
		expect(rawequal(Scala.Nil, List.empty())).toBe(true)
		expect(rawequal(Scala.Nil, List.of(1):Tail())).toBe(true)
	end)

	it("should be an empty list", function()
		expect(List.isList(Scala.Nil)).toBe(true)
		expect(Scala.Nil:IsEmpty()).toBe(true)
		expect(tostring(Scala.Nil)).toBe("List()")
	end)

	it("should build a list by prepending to it", function()
		expect(Scala.Nil:Prepended(2):Prepended(1) == List.of(1, 2)).toBe(true)
	end)

	it("should fit a list of any type", function()
		local numbers: Scala.List<number> = Scala.Nil
		local words: Scala.List<string> = Scala.Nil

		expect(numbers:Size()).toBe(0)
		expect(words:Size()).toBe(0)
	end)
end)

describe("Scala.identity(...)", function()
	it("should return its argument", function()
		expect(Scala.identity(5)).toBe(5)
	end)

	it("should return every argument in order", function()
		local first, second, third = Scala.identity(1, "a", true)

		expect(countArguments(Scala.identity(1, "a", true))).toBe(3)
		expect(first).toBe(1)
		expect(second).toBe("a")
		expect(third).toBe(true)
	end)

	it("should keep nil arguments, also the last ones", function()
		expect(countArguments(Scala.identity(nil))).toBe(1)
		expect(countArguments(Scala.identity(nil, nil))).toBe(2)
		expect(countArguments(Scala.identity(1, nil, nil))).toBe(3)
	end)

	it("should return nothing for no arguments", function()
		expect(countArguments(Scala.identity())).toBe(0)
	end)

	it("should return the same objects", function()
		local value = {}

		expect(rawequal(Scala.identity(value), value)).toBe(true)
	end)
end)

describe("Scala.constant(value)", function()
	it("should return a function that returns the value", function()
		expect(Scala.constant(5)()).toBe(5)
	end)

	it("should ignore the arguments of the function", function()
		local alwaysFive = Scala.constant(5)

		expect(alwaysFive(1)).toBe(5)
		expect(alwaysFive(1, 2, 3)).toBe(5)
		expect(alwaysFive(nil)).toBe(5)
	end)

	it("should return the same object on every call", function()
		local value = {}
		local alwaysValue = Scala.constant(value)

		expect(rawequal(alwaysValue(), value)).toBe(true)
		expect(rawequal(alwaysValue("again"), value)).toBe(true)
	end)

	it("should return exactly one value", function()
		expect(countArguments(Scala.constant(5)())).toBe(1)
		expect(countArguments(Scala.constant(5)(1, 2, 3))).toBe(1)
		expect(countArguments(Scala.constant(nil)())).toBe(1)
		expect(countArguments(Scala.constant(nil)(nil, nil))).toBe(1)
		expect(Scala.constant(nil)()).toBeNil()
		expect(Scala.constant(false)()).toBe(false)
	end)
end)

describe("Scala.andThen(f, g)", function()
	it("should call f first and then g with its result", function()
		expect(Scala.andThen(addOne, double)(5)).toBe(12)
		expect(Scala.andThen(double, addOne)(5)).toBe(11)
	end)

	it("should call each function once per call, f before g", function()
		local calls = {}
		local combined = Scala.andThen(function(value: number)
			table.insert(calls, "f")
			return value
		end, function(value: number)
			table.insert(calls, "g")
			return value
		end)

		expect(calls).toEqual({})
		combined(1)
		expect(calls).toEqual({ "f", "g" })
		combined(2)
		expect(calls).toEqual({ "f", "g", "f", "g" })
	end)

	it("should pass every argument to f, nil included", function()
		local received = 0
		Scala.andThen(function(...: any)
			received = select("#", ...)
			return 1
		end, Scala.identity)(1, nil, nil)

		expect(received).toBe(3)
	end)

	it("should pass no argument and a single nil to f as they are", function()
		local countFirst = Scala.andThen(countArguments, Scala.identity)

		expect(countFirst()).toBe(0)
		expect(countFirst(nil)).toBe(1)
	end)

	it("should pass every result of f to g, nil included", function()
		local received = 0
		local second
		Scala.andThen(function()
			return 1, "b", nil
		end, function(...: any)
			received = select("#", ...)
			second = select(2, ...)
			return nil
		end)()

		expect(received).toBe(3)
		expect(second).toBe("b")
	end)

	it("should return every result of g", function()
		local function pair(value: number): (number, number)
			return value, value
		end
		local function nothing(_value: number) end

		expect(countArguments(Scala.andThen(double, pair)(5))).toBe(2)
		expect(countArguments(Scala.andThen(double, nothing)(5))).toBe(0)
	end)

	it("should satisfy the identity and associativity laws", function()
		local function triple(value: number): number
			return value * 3
		end

		expect(Scala.andThen(Scala.identity, double)(5)).toBe(double(5))
		expect(Scala.andThen(double, Scala.identity)(5)).toBe(double(5))
		expect(Scala.andThen(Scala.andThen(addOne, double), triple)(5)).toBe(
			Scala.andThen(addOne, Scala.andThen(double, triple))(5)
		)
	end)

	it("should reject an f or a g that is not a function when it is called", function()
		expect(function()
			Scala.andThen(5 :: any, double)
		end).toThrow("Bad f")
		expect(function()
			Scala.andThen(double, nil :: any)
		end).toThrow("Bad g")
	end)
end)

describe("Scala.compose(f, g)", function()
	it("should call g first and then f with its result", function()
		expect(Scala.compose(addOne, double)(5)).toBe(11)
		expect(Scala.compose(double, addOne)(5)).toBe(12)
	end)

	it("should call each function once per call, g before f", function()
		local calls = {}
		local combined = Scala.compose(function(value: number)
			table.insert(calls, "f")
			return value
		end, function(value: number)
			table.insert(calls, "g")
			return value
		end)

		expect(calls).toEqual({})
		combined(1)
		expect(calls).toEqual({ "g", "f" })
	end)

	it("should pass every argument to g and every result of g to f", function()
		local receivedByG = 0
		local receivedByF = 0
		Scala.compose(function(...: any)
			receivedByF = select("#", ...)
			return nil
		end, function(...: any)
			receivedByG = select("#", ...)
			return 1, nil
		end)(nil, nil, 3)

		expect(receivedByG).toBe(3)
		expect(receivedByF).toBe(2)
	end)

	it("should pass no argument and a single nil to g as they are", function()
		local countFirst = Scala.compose(Scala.identity, countArguments)

		expect(countFirst()).toBe(0)
		expect(countFirst(nil)).toBe(1)
	end)

	it("should return every result of f", function()
		local function pair(value: number): (number, number)
			return value, value
		end
		local function nothing(_value: number) end

		expect(countArguments(Scala.compose(pair, double)(5))).toBe(2)
		expect(countArguments(Scala.compose(nothing, double)(5))).toBe(0)
	end)

	it("should be andThen with its functions swapped", function()
		expect(Scala.compose(addOne, double)(7)).toBe(Scala.andThen(double, addOne)(7))
	end)

	it("should reject an f or a g that is not a function when it is called", function()
		expect(function()
			Scala.compose("f" :: any, double)
		end).toThrow("Bad f")
		expect(function()
			Scala.compose(double, {} :: any)
		end).toThrow("Bad g")
	end)
end)

describe("Scala.chain(functions)", function()
	it("should apply the functions from the first to the last", function()
		expect(Scala.chain({ addOne, double, addOne })(5)).toBe(13)
		expect(Scala.chain({ double, addOne, addOne })(5)).toBe(12)
	end)

	it("should behave like the function itself for an array of one", function()
		expect(Scala.chain({ double })(5)).toBe(10)
	end)

	it("should return its arguments for an empty array", function()
		local passThrough: any = Scala.chain({})
		local first, second, third = passThrough(1, nil, 3)

		expect(Scala.chain({})(5)).toBe(5)
		expect(countArguments(passThrough(1, nil, 3))).toBe(3)
		expect(first).toBe(1)
		expect(second).toBeNil()
		expect(third).toBe(3)
		expect(countArguments(passThrough(nil))).toBe(1)
		expect(countArguments(passThrough())).toBe(0)
	end)

	it("should pass every argument to the first function", function()
		local received = 0
		local chained: any = Scala.chain({
			function(...: any)
				received = select("#", ...)
				return 1
			end,
		})

		chained(1, nil, nil)

		expect(received).toBe(3)
	end)

	it("should pass every result of a function to the next one", function()
		local received = 0
		local third
		local chained: any = Scala.chain({
			function()
				return 1, nil, 3
			end,
			function(...: any)
				received = select("#", ...)
				third = select(3, ...)
				return 1
			end,
		})

		chained()

		expect(received).toBe(3)
		expect(third).toBe(3)
	end)

	it("should return every result of the last function", function()
		local endsWithTwo: { any } = { double, twoResults }
		local endsWithNone: { any } = { double, noResult }

		expect(countArguments(Scala.chain(endsWithTwo)(5))).toBe(2)
		expect(countArguments(Scala.chain(endsWithNone)(5))).toBe(0)
	end)

	it("should call each function once per call, in order", function()
		local calls = {}
		local function record(name: string)
			return function(value: number): number
				table.insert(calls, name)
				return value
			end
		end
		local chained = Scala.chain({ record("a"), record("b"), record("c") })

		expect(calls).toEqual({})
		chained(1)
		expect(calls).toEqual({ "a", "b", "c" })
	end)

	it("should keep the functions it was given when the array changes afterwards", function()
		local functions = { addOne, double }
		local chained = Scala.chain(functions)
		functions[1] = double
		functions[3] = addOne

		expect(chained(5)).toBe(12)
	end)

	it("should not change the array", function()
		local functions = { addOne, double }
		Scala.chain(functions)

		expect(#functions).toBe(2)
		expect(rawequal(functions[1], addOne)).toBe(true)
		expect(table.isfrozen(functions)).toBe(false)
	end)

	it("should ignore keys that are not positions", function()
		local functions: any = { addOne, double, name = "steps", [2.5] = double, [0] = double, [-1] = double }

		expect(Scala.chain(functions)(5)).toBe(12)
	end)

	it("should run a long chain without recursion", function()
		local functions = table.create(30000, addOne)

		expect(Scala.chain(functions)(0)).toBe(30000)
	end)

	it("should let the error of a function through and work again afterwards", function()
		local chained = Scala.chain({
			addOne,
			function(value: number): number
				if value > 10 then
					error("too large")
				end
				return value
			end,
			double,
		})

		expect(function()
			chained(20)
		end).toThrow("too large")
		expect(chained(1)).toBe(4)
	end)

	it("should let a function of the chain yield", function()
		local chained = Scala.chain({
			addOne,
			function(value: number): number
				return coroutine.yield(value)
			end,
			double,
		})
		local thread = coroutine.create(chained)
		local _, yielded = coroutine.resume(thread, 1)
		local _, result = coroutine.resume(thread, 10)

		expect(yielded).toBe(2)
		expect(result).toBe(20)
		expect(coroutine.status(thread)).toBe("dead")
	end)

	it("should reject anything but a plain array of functions", function()
		local notAllFunctions: { any } = { addOne, 5 }
		local holeInTheMiddle: { any } = { addOne, nil, double }
		local holeAtTheStart: { any } = { nil, addOne }
		local afterTheLength: { any } = { addOne }
		afterTheLength[3] = double
		local withMetatable = setmetatable({ addOne }, {})
		local candidates: { any } = {
			addOne,
			5,
			"functions",
			notAllFunctions,
			{ first = addOne },
			holeInTheMiddle,
			holeAtTheStart,
			afterTheLength,
			withMetatable,
			List.of(addOne),
		}

		for _, functions in ipairs(candidates) do
			expect(function()
				Scala.chain(functions)
			end).toThrow("Bad functions")
		end
		expect(function()
			Scala.chain(nil :: any)
		end).toThrow("Bad functions")
	end)
end)

describe("Scala.curried(f, arity)", function()
	local function subtract3(a: number, b: number, c: number): number
		return a - b - c
	end

	it("should collect one argument per call and then call f with all of them", function()
		expect(Scala.curried(subtract3, 3)(10)(2)(3)).toBe(5)
	end)

	it("should call f only once every argument is collected", function()
		local calls = 0
		local curried = Scala.curried(function(a: number, b: number)
			calls += 1
			return a + b
		end, 2)

		local partial = curried(1)
		expect(calls).toBe(0)
		expect(partial(2)).toBe(3)
		expect(calls).toBe(1)
		expect(partial(5)).toBe(6)
		expect(calls).toBe(2)
	end)

	it("should take only the first argument of each call", function()
		local received = 0
		local second
		local curried: any = Scala.curried(function(...: any)
			received = select("#", ...)
			second = select(2, ...)
			return nil
		end, 2)

		curried(1, "ignored")(2, "ignored")

		expect(received).toBe(2)
		expect(second).toBe(2)
	end)

	it("should count a nil argument and a call without arguments", function()
		local received = 0
		local values: { any } = {}
		local curried = Scala.curried(function(...: any)
			received = select("#", ...)
			values = { ... }
			return nil
		end, 3)

		curried(nil)()(3)

		expect(received).toBe(3)
		expect(values[1]).toBeNil()
		expect(values[2]).toBeNil()
		expect(values[3]).toBe(3)
	end)

	it("should call f with exactly arity arguments when the last ones are nil", function()
		local received = 0
		Scala.curried(function(...: any)
			received = select("#", ...)
			return nil
		end, 3)(1)(nil)(nil)

		expect(received).toBe(3)
	end)

	it("should return every result of f", function()
		expect(countArguments(Scala.curried(twoResults, 2)(1)(2))).toBe(2)
		expect(countArguments(Scala.curried(noResult, 2)(1)(2))).toBe(0)
	end)

	it("should return a function for each argument but the last", function()
		local curried = Scala.curried(subtract3, 3)

		expect(type(curried)).toBe("function")
		expect(type(curried(1))).toBe("function")
		expect(type(curried(1)(2))).toBe("function")
		expect(type(curried(1)(2)(3))).toBe("number")
	end)

	it("should let every partial application be reused independently", function()
		local fromTen = Scala.curried(subtract3, 3)(10)
		local fromTenMinusOne = fromTen(1)
		local fromTenMinusFive = fromTen(5)

		expect(fromTenMinusOne(2)).toBe(7)
		expect(fromTenMinusFive(2)).toBe(3)
		expect(fromTenMinusOne(3)).toBe(6)
		expect(fromTen(0)(0)).toBe(10)
	end)

	it("should call f with one argument for an arity of 1", function()
		local received = 0
		local curried: any = Scala.curried(function(...: any)
			received = select("#", ...)
			return (...)
		end, 1)

		expect(curried(7, "ignored")).toBe(7)
		expect(received).toBe(1)
	end)

	it("should collect many arguments without recursion", function()
		local function sum(...: number): number
			local total = 0
			for _, value in { ... } do
				total += value
			end
			return total
		end
		local curried: any = Scala.curried(sum, 1000)
		for _ = 1, 1000 do
			curried = curried(1)
		end

		expect(curried).toBe(1000)
	end)

	it("should let the error of f through and stay usable", function()
		local divideTen = Scala.curried(function(a: number, b: number): number
			if b == 0 then
				error("division by zero")
			end
			return a / b
		end, 2)(10)

		expect(function()
			divideTen(0)
		end).toThrow("division by zero")
		expect(divideTen(2)).toBe(5)
	end)

	it("should reject an arity that is not a whole number of at least 1", function()
		local arities: { any } = { 0, -1, 0.5, 1.5, 0 / 0, math.huge, -math.huge, "2" }

		for _, arity in ipairs(arities) do
			expect(function()
				Scala.curried(subtract3, arity)
			end).toThrow("Bad arity")
		end
		expect(function()
			Scala.curried(subtract3, nil :: any)
		end).toThrow("Bad arity")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.curried(5 :: any, 2)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.uncurried(f, arity)", function()
	local function subtract(a: number)
		return function(b: number)
			return function(c: number)
				return a - b - c
			end
		end
	end

	it("should apply the chain to one argument at a time", function()
		expect(Scala.uncurried(subtract, 3)(10, 2, 3)).toBe(5)
	end)

	it("should pass exactly one argument to each function of the chain", function()
		local received = {}
		local function chain(...: any)
			table.insert(received, select("#", ...))
			return function(...: any)
				table.insert(received, select("#", ...))
				return nil
			end
		end

		Scala.uncurried(chain, 2)(1, nil, 3)
		Scala.uncurried(chain, 2)()

		expect(received).toEqual({ 1, 1, 1, 1 })
	end)

	it("should pass nil for missing arguments and ignore extra ones", function()
		local seen: { any } = {}
		local function chain(a: any)
			return function(b: any)
				seen = { a, b }
				return nil
			end
		end

		Scala.uncurried(chain, 2)(1)
		expect(seen[1]).toBe(1)
		expect(seen[2]).toBeNil()

		Scala.uncurried(chain, 2)(1, 2, 3)
		expect(seen).toEqual({ 1, 2 })
	end)

	it("should return every result of the last call", function()
		local function chain()
			return twoResults
		end
		local function chainToNothing()
			return noResult
		end

		expect(countArguments(Scala.uncurried(chain, 2)(1, 2))).toBe(2)
		expect(countArguments(Scala.uncurried(chainToNothing, 2)(1, 2))).toBe(0)
	end)

	it("should take only the first result of each function of the chain", function()
		local function chain(a: number)
			return function(b: number)
				return a + b
			end, "extra"
		end

		expect(Scala.uncurried(chain, 2)(1, 2)).toBe(3)
	end)

	it("should call f with one argument for an arity of 1", function()
		local received = 0
		local result = Scala.uncurried(function(...: any)
			received = select("#", ...)
			return (...)
		end, 1)(7, "ignored")

		expect(result).toBe(7)
		expect(received).toBe(1)
	end)

	it("should be the inverse of curried", function()
		local function subtract3(a: number, b: number, c: number): number
			return a - b - c
		end

		expect(Scala.uncurried(Scala.curried(subtract3, 3), 3)(10, 2, 3)).toBe(5)
		expect(Scala.curried(Scala.uncurried(subtract, 3), 3)(10)(2)(3)).toBe(5)
	end)

	it("should reject a function of the chain that does not return a function", function()
		local function chain(_a: number): any
			return 5
		end

		expect(function()
			Scala.uncurried(chain, 2)(1, 2)
		end).toThrow("Bad f result")
		expect(function()
			Scala.uncurried(subtract, 4)(1, 2, 3, 4)
		end).toThrow("Bad f result")
	end)

	it("should not call f until the result is called", function()
		local calls = 0
		local uncurried = Scala.uncurried(function(a: number)
			calls += 1
			return a
		end, 1)

		expect(calls).toBe(0)
		expect(uncurried(4)).toBe(4)
		expect(calls).toBe(1)
	end)

	it("should reject an arity that is not a whole number of at least 1", function()
		local arities: { any } = { 0, -1, 0.5, 2.5, 0 / 0, math.huge, -math.huge, "2" }

		for _, arity in ipairs(arities) do
			expect(function()
				Scala.uncurried(subtract, arity)
			end).toThrow("Bad arity")
		end
		expect(function()
			Scala.uncurried(subtract, nil :: any)
		end).toThrow("Bad arity")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.uncurried({} :: any, 2)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.tupled(f)", function()
	local function area(width: number, height: number): number
		return width * height
	end

	it("should call f with the fields of the tuple", function()
		expect(Scala.tupled(area)(Tuple.new(3, 4))).toBe(12)
	end)

	it("should pass every field, nil included", function()
		local received = 0
		local third
		Scala.tupled(function(...: any)
			received = select("#", ...)
			third = select(3, ...)
			return nil
		end)(Tuple.new(nil, 2, "c", nil))

		expect(received).toBe(4)
		expect(third).toBe("c")
	end)

	it("should pass no arguments for an empty tuple", function()
		expect(Scala.tupled(countArguments)(Tuple.new())).toBe(0)
	end)

	it("should return every result of f", function()
		expect(countArguments(Scala.tupled(twoResults)(Tuple.new()))).toBe(2)
		expect(countArguments(Scala.tupled(noResult)(Tuple.new()))).toBe(0)
	end)

	it("should reject a value that is not a tuple", function()
		local tupledArea: any = Scala.tupled(area)
		local values: { any } = { 5, "3, 4", { 3, 4 }, { n = 2, 3, 4 }, Option.some(3), List.of(3, 4) }

		for _, value in ipairs(values) do
			expect(function()
				tupledArea(value)
			end).toThrow("Bad tuple")
		end
		expect(function()
			tupledArea(nil)
		end).toThrow("Bad tuple")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.tupled(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.untupled(f)", function()
	it("should pack the arguments into one tuple", function()
		local received = 0
		local tuple
		Scala.untupled(function(...: any)
			received = select("#", ...)
			tuple = ...
			return nil
		end)(1, "a")

		expect(received).toBe(1)
		expect(Tuple.isTuple(tuple)).toBe(true)
		expect(tuple == Tuple.new(1, "a")).toBe(true)
	end)

	it("should keep nil arguments in the tuple", function()
		local function count(tuple: Tuple.Tuple<...any>): number
			return tuple.n
		end

		expect(Scala.untupled(count)(nil, 2, nil)).toBe(3)
		expect(Scala.untupled(count)(nil)).toBe(1)
	end)

	it("should pass an empty tuple when there are no arguments", function()
		local function count(tuple: Tuple.Tuple<...any>): number
			return tuple.n
		end

		expect(Scala.untupled(count)()).toBe(0)
	end)

	it("should make a new tuple for every call", function()
		local tuples = {}
		local untupled = Scala.untupled(function(tuple: Tuple.Tuple<...any>)
			table.insert(tuples, tuple)
			return nil
		end)

		untupled(1)
		untupled(1)

		expect(rawequal(tuples[1], tuples[2])).toBe(false)
	end)

	it("should return every result of f", function()
		expect(countArguments(Scala.untupled(twoResults)(1))).toBe(2)
		expect(countArguments(Scala.untupled(noResult)(1))).toBe(0)
	end)

	it("should be the inverse of tupled", function()
		local function area(width: number, height: number): number
			return width * height
		end
		local function first(tuple: Tuple.Tuple<...any>): any
			return (tuple:Unpack())
		end

		expect(Scala.untupled(Scala.tupled(area))(3, 4)).toBe(12)
		expect(Scala.tupled(Scala.untupled(first))(Tuple.new("a", "b"))).toBe("a")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.untupled(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.pipe(value, f)", function()
	it("should return what f returns for the value", function()
		expect(Scala.pipe(5, double)).toBe(10)
		expect(Scala.pipe("a", string.upper)).toBe("A")
	end)

	it("should call f once with exactly the value", function()
		local calls = 0
		local received = 0
		Scala.pipe(nil, function(...: any)
			calls += 1
			received = select("#", ...)
			return nil
		end)

		expect(calls).toBe(1)
		expect(received).toBe(1)
	end)

	it("should return every result of f", function()
		expect(countArguments(Scala.pipe(5, twoResults))).toBe(2)
		expect(countArguments(Scala.pipe(5, noResult))).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.pipe(5, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.tap(value, f)", function()
	it("should call f with the value and return the value", function()
		local seen = {}
		local result = Scala.tap(5, function(value: number)
			table.insert(seen, value)
		end)

		expect(result).toBe(5)
		expect(seen).toEqual({ 5 })
	end)

	it("should return the same object", function()
		local value = {}

		expect(rawequal(Scala.tap(value, noResult), value)).toBe(true)
	end)

	it("should return exactly one value, whatever f returns", function()
		expect(countArguments(Scala.tap(5, twoResults :: any))).toBe(1)
		expect(countArguments(Scala.tap(5, noResult))).toBe(1)
		expect(Scala.tap(5, twoResults :: any)).toBe(5)
	end)

	it("should pass nil to f and return it", function()
		local received = 0
		local result = Scala.tap(nil, function(...: any)
			received = select("#", ...)
		end)

		expect(result).toBeNil()
		expect(received).toBe(1)
		expect(countArguments(Scala.tap(nil, noResult))).toBe(1)
	end)

	it("should call f once and let its errors through", function()
		local calls = 0
		Scala.tap(5, function()
			calls += 1
		end)

		expect(calls).toBe(1)
		expect(function()
			Scala.tap(5, function()
				error("tap failed")
			end)
		end).toThrow("tap failed")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.tap(5, "print" :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.lift(partialFunction)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should return Some of the result where the partial function is defined", function()
		expect((Scala.lift(half)(8) :: any) == Option.some(4)).toBe(true)
	end)

	it("should return None where it is not defined", function()
		expect(rawequal(Scala.lift(half)(3), Option.none())).toBe(true)
	end)

	it("should check the domain and apply the body once per call", function()
		local checks = 0
		local applications = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, function(value: number)
			applications += 1
			return value / 2
		end)
		local lifted = Scala.lift(counted)

		expect(checks).toBe(0)
		expect((lifted(8) :: any) == Option.some(4)).toBe(true)
		expect(checks).toBe(1)
		expect(applications).toBe(1)
		expect(lifted(3):IsEmpty()).toBe(true)
		expect(checks).toBe(2)
		expect(applications).toBe(1)
	end)

	it("should decide and apply in one step when the partial function can", function()
		local steps = 0
		local checks = 0
		local singleStep = PartialFunction.new(
			function(value: number)
				checks += 1
				return isEven(value)
			end,
			halve,
			function(value: number, default: (value: number) -> number): number
				steps += 1
				if isEven(value) then
					return value / 2
				end
				return default(value)
			end
		)
		local lifted = Scala.lift(singleStep)

		expect((lifted(8) :: any) == Option.some(4)).toBe(true)
		expect(lifted(3):IsEmpty()).toBe(true)
		expect(steps).toBe(2)
		expect(checks).toBe(0)
	end)

	it("should keep a nil result inside a Some", function()
		local toNil = PartialFunction.new(isEven, function(_value: number)
			return nil
		end)
		local result = Scala.lift(toNil)(2)

		expect(result:IsDefined()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should keep a false result inside a Some", function()
		local isSmall = PartialFunction.new(isEven, function(value: number)
			return value < 10
		end)
		local result = Scala.lift(isSmall)(20)

		expect(result:IsDefined()).toBe(true)
		expect(result:Get()).toBe(false)
	end)

	it("should keep any table the partial function returns", function()
		local made = table.freeze({})
		local result = Scala.lift(PartialFunction.fromFunction(function(_value: number)
			return made
		end))(1)

		expect(rawequal(result:Get(), made)).toBe(true)
	end)

	it("should return exactly one value, with the first result of the partial function", function()
		local halfAndMore = PartialFunction.new(
			isEven,
			function(value: number)
				return value / 2, "extra"
			end :: any
		)

		expect(countArguments(Scala.lift(halfAndMore)(8))).toBe(1)
		expect(countArguments(Scala.lift(halfAndMore)(3))).toBe(1)
		expect((Scala.lift(halfAndMore)(8) :: any) == Option.some(4)).toBe(true)
	end)

	it("should apply the partial function to the first argument only", function()
		local lifted: any = Scala.lift(half)

		expect(lifted(8, 3) == Option.some(4)).toBe(true)
	end)

	it("should lift the cases of a match", function()
		local sign = Scala.lift(Match.cases({
			Match.caseIf(Pattern.var(), function(value: number)
				return value > 0
			end, function()
				return "positive"
			end),
			Match.case(0, function()
				return "zero"
			end),
		}))

		expect((sign(5) :: any) == Option.some("positive")).toBe(true)
		expect((sign(0) :: any) == Option.some("zero")).toBe(true)
		expect(sign(-5):IsEmpty()).toBe(true)
	end)

	it("should reject a value that is not a partial function", function()
		expect(function()
			Scala.lift(halve :: any)
		end).toThrow("Bad partialFunction")
		expect(function()
			Scala.lift(nil :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("Scala.unlift(f)", function()
	local function parse(text: string): Option.Option<number>
		return Option.of(tonumber(text))
	end

	it("should be a partial function defined where f returns a Some", function()
		local asNumber = Scala.unlift(parse)

		expect(PartialFunction.isPartialFunction(asNumber)).toBe(true)
		expect(asNumber:IsDefinedAt("12")).toBe(true)
		expect(asNumber:IsDefinedAt("twelve")).toBe(false)
	end)

	it("should apply to the value of the Some", function()
		expect(Scala.unlift(parse):Apply("12")).toBe(12)
	end)

	it("should raise a MatchError where f returns None", function()
		expect(function()
			Scala.unlift(parse):Apply("twelve")
		end).toThrow("[PartialFunction.Apply] - MatchError: twelve")
	end)

	it("should call default where f returns None", function()
		local received
		local result = Scala.unlift(parse):ApplyOrElse("twelve", function(value: string)
			received = value
			return -1
		end)

		expect(result).toBe(-1)
		expect(received).toBe("twelve")
	end)

	it("should not call default where f returns a Some", function()
		local calls = 0
		local result = Scala.unlift(parse):ApplyOrElse("12", function()
			calls += 1
			return -1
		end)

		expect(result).toBe(12)
		expect(calls).toBe(0)
	end)

	it("should call f once for each Apply, ApplyOrElse and IsDefinedAt", function()
		local calls = 0
		local asNumber = Scala.unlift(function(text: string)
			calls += 1
			return parse(text)
		end)

		expect(calls).toBe(0)
		asNumber:Apply("1")
		expect(calls).toBe(1)
		asNumber:ApplyOrElse("x", function()
			return 0
		end)
		expect(calls).toBe(2)
		asNumber:IsDefinedAt("2")
		expect(calls).toBe(3)
		expect(function()
			asNumber:Apply("y")
		end).toThrow("MatchError")
		expect(calls).toBe(4)
	end)

	it("should collect with one call of f per element", function()
		local calls = 0
		local asNumber = Scala.unlift(function(text: string)
			calls += 1
			return parse(text)
		end)

		expect(List.of("1", "two", "3"):Collect(asNumber) == List.of(1, 3)).toBe(true)
		expect(calls).toBe(3)
	end)

	it("should treat Some(nil) as defined", function()
		local alwaysNil = Scala.unlift(function(_value: any): Option.Option<any>
			return Option.some(nil)
		end)
		local calls = 0
		local result = alwaysNil:ApplyOrElse(1, function()
			calls += 1
			return 5
		end)

		expect(alwaysNil:IsDefinedAt(1)).toBe(true)
		expect(alwaysNil:Apply(1)).toBeNil()
		expect(result).toBeNil()
		expect(calls).toBe(0)
	end)

	it("should treat Some(false) as defined and give false", function()
		local alwaysFalse = Scala.unlift(function(_value: any): Option.Option<boolean>
			return Option.some(false)
		end)
		local result = alwaysFalse:ApplyOrElse(1, function()
			return true
		end)

		expect(alwaysFalse:IsDefinedAt(1)).toBe(true)
		expect(alwaysFalse:Apply(1)).toBe(false)
		expect(result).toBe(false)
	end)

	it("should use only the first result of f", function()
		local asNumber = Scala.unlift(function(text: string)
			return parse(text), "extra"
		end :: any)

		expect(countArguments(asNumber:Apply("4"))).toBe(1)
		expect(asNumber:Apply("4")).toBe(4)
	end)

	it("should reject an f result that is not an option", function()
		local broken = Scala.unlift(function(text: string): any
			return tonumber(text)
		end)

		expect(function()
			broken:Apply("1")
		end).toThrow("Bad f result")
		expect(function()
			broken:ApplyOrElse("1", function()
				return 0
			end)
		end).toThrow("Bad f result")
		expect(function()
			broken:IsDefinedAt("1")
		end).toThrow("Bad f result")
	end)

	it("should be the inverse of lift", function()
		local half = PartialFunction.new(isEven, halve)
		local roundTrip = Scala.unlift(Scala.lift(half))

		expect(roundTrip:Apply(8)).toBe(4)
		expect(roundTrip:IsDefinedAt(3)).toBe(false)
		expect(Scala.lift(Scala.unlift(parse))("12") == parse("12")).toBe(true)
		expect(Scala.lift(Scala.unlift(parse))("x") == parse("x")).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Scala.unlift(Option.some(1) :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Scala.condOpt(value, partialFunction)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should return Some of the result where the partial function is defined", function()
		expect((Scala.condOpt(8, half) :: any) == Option.some(4)).toBe(true)
	end)

	it("should return None where it is not defined", function()
		expect(rawequal(Scala.condOpt(3, half), Option.none())).toBe(true)
	end)

	it("should agree with lift", function()
		for value = -3, 3 do
			expect(Scala.condOpt(value, half) == Scala.lift(half)(value)).toBe(true)
		end
	end)

	it("should evaluate the partial function once", function()
		local checks = 0
		local applications = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, function(value: number)
			applications += 1
			return value / 2
		end)

		expect((Scala.condOpt(8, counted) :: any) == Option.some(4)).toBe(true)
		expect(checks).toBe(1)
		expect(applications).toBe(1)
	end)

	it("should pass a nil value to the partial function", function()
		local describeNil = PartialFunction.new(function(value: any)
			return value == nil
		end, function()
			return "nothing"
		end)

		expect((Scala.condOpt(nil, describeNil) :: any) == Option.some("nothing")).toBe(true)
	end)

	it("should return exactly one value", function()
		expect(countArguments(Scala.condOpt(8, half))).toBe(1)
		expect(countArguments(Scala.condOpt(3, half))).toBe(1)
	end)

	it("should reject a value that is not a partial function", function()
		expect(function()
			Scala.condOpt(8, halve :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("type Scala.Option<T>", function()
	it("should be the same type as Option.Option<T>", function()
		local function orZero(option: Option.Option<number>): number
			return option:GetOrElse(0)
		end
		local some: Scala.Option<number> = Option.some(5)
		local none: Scala.Option<number> = Scala.None

		expect(orZero(some)).toBe(5)
		expect(orZero(none)).toBe(0)
	end)
end)

describe("type Scala.Either<L, R>", function()
	it("should be the same type as Either.Either<L, R>", function()
		local function orZero(either: Either.Either<string, number>): number
			return either:GetOrElse(0)
		end
		local right: Scala.Either<string, number> = Either.right(5)
		local left: Scala.Either<string, number> = Either.left("missing")

		expect(orZero(right)).toBe(5)
		expect(orZero(left)).toBe(0)
	end)
end)

describe("type Scala.LeftProjection<L, R>", function()
	it("should be the same type as Either.LeftProjection<L, R>", function()
		local function orNone(projection: Either.LeftProjection<string, number>): string
			return projection:GetOrElse("none")
		end
		local left: Scala.Either<string, number> = Either.left("missing")
		local projection: Scala.LeftProjection<string, number> = left:Left()

		expect(orNone(projection)).toBe("missing")
	end)
end)

describe("type Scala.Try<T>", function()
	it("should be the same type as Try.Try<T>", function()
		local function orZero(attempt: Try.Try<number>): number
			return attempt:GetOrElse(0)
		end
		local success: Scala.Try<number> = Try.success(5)
		local failure: Scala.Try<number> = Try.failure("broken")

		expect(orZero(success)).toBe(5)
		expect(orZero(failure)).toBe(0)
	end)
end)

describe("type Scala.Lazy<T>", function()
	it("should be the same type as Lazy.Lazy<T>", function()
		local function read(value: Lazy.Lazy<number>): number
			return value:Get()
		end
		local answer: Scala.Lazy<number> = Lazy.new(function()
			return 42
		end)

		expect(read(answer)).toBe(42)
	end)
end)

describe("type Scala.PartialFunction<A, B>", function()
	it("should be the same type as PartialFunction.PartialFunction<A, B>", function()
		local function applyToEight(partialFunction: PartialFunction.PartialFunction<number, number>): number
			return partialFunction:Apply(8)
		end
		local half: Scala.PartialFunction<number, number> = PartialFunction.new(isEven, halve)

		expect(applyToEight(half)).toBe(4)
	end)
end)

describe("type Scala.Ordering<T>", function()
	it("should be the same type as Ordering.Ordering<T>", function()
		local function larger(ordering: Ordering.Ordering<number>): number
			return ordering:Max(3, 7)
		end
		local natural: Scala.Ordering<number> = Ordering.natural()

		expect(larger(natural)).toBe(7)
	end)
end)

describe("type Scala.List<T>", function()
	it("should be the same type as List.List<T>", function()
		local function total(list: List.List<number>): number
			return list:Sum()
		end
		local numbers: Scala.List<number> = List.of(1, 2, 3)
		local empty: Scala.List<number> = Scala.Nil

		expect(total(numbers)).toBe(6)
		expect(total(empty)).toBe(0)
	end)
end)

describe("type Scala.LazyList<T>", function()
	it("should be the same type as LazyList.LazyList<T>", function()
		local function total(list: LazyList.LazyList<number>): number
			return list:Sum()
		end
		local numbers: Scala.LazyList<number> = LazyList.of(1, 2, 3)

		expect(total(numbers)).toBe(6)
	end)
end)

describe("type Scala.IArray<T>", function()
	it("should be the same type as IArray.IArray<T>", function()
		local function second(array: IArray.IArray<string>): string
			return array:Apply(2)
		end
		local letters: Scala.IArray<string> = IArray.of("a", "b")

		expect(second(letters)).toBe("b")
	end)
end)

describe("type Scala.HashMap<K, V>", function()
	it("should be the same type as HashMap.HashMap<K, V>", function()
		local function gold(map: HashMap.HashMap<string, number>): number
			return map:Get("gold"):GetOrElse(0)
		end
		local loot: Scala.HashMap<string, number> = HashMap.of("gold", 10)

		expect(gold(loot)).toBe(10)
	end)
end)

describe("type Scala.HashSet<T>", function()
	it("should be the same type as HashSet.HashSet<T>", function()
		local function hasTwo(set: HashSet.HashSet<number>): boolean
			return set:Contains(2)
		end
		local numbers: Scala.HashSet<number> = HashSet.of(1, 2)

		expect(hasTwo(numbers)).toBe(true)
	end)
end)

describe("type Scala.Range", function()
	it("should be the same type as Range.Range", function()
		local function total(range: Range.Range): number
			return range:Sum()
		end
		local oneToFour: Scala.Range = Range.inclusive(1, 4)

		expect(total(oneToFour)).toBe(10)
	end)
end)

describe("type Scala.Companion<T, Fields...>", function()
	it("should be the same type as CaseClass.Companion<T, Fields...>", function()
		type Point = Scala.Instance & { x: number, y: number }
		local function make(companion: CaseClass.Companion<Point, (number, number)>): Point
			return companion.new(1, 2)
		end
		local Point = CaseClass.define("TypedPoint", { "x", "y" }) :: Scala.Companion<Point, (number, number)>

		expect(make(Point).y).toBe(2)
	end)

	it("should take any fields when Fields is left out", function()
		type Point = Scala.Instance & { x: number, y: number }
		local LoosePoint = CaseClass.define("LoosePoint", { "x", "y" }) :: Scala.Companion<Point>

		expect(LoosePoint.new(3, 4).x).toBe(3)
	end)
end)

describe("type Scala.Product", function()
	it("should be the same type as CaseClass.Product", function()
		local function arity(product: Scala.Product): number
			return product:ProductArity()
		end
		local Pair = CaseClass.define("ProductPair", { "first", "second" })
		local product: CaseClass.Product = Pair.new(1, 2)

		expect(arity(product)).toBe(2)
	end)
end)

describe("type Scala.Instance", function()
	it("should be the same type as CaseClass.Instance", function()
		type Point = Scala.Instance & { x: number, y: number }
		local function arity(instance: CaseClass.Instance): number
			return instance:ProductArity()
		end
		local Point = CaseClass.define("InstancePoint", { "x", "y" }) :: Scala.Companion<Point, (number, number)>
		local point: Point = Point.new(1, 2)
		local moved: Point = point:Copy({ x = 5 })

		expect(arity(point)).toBe(2)
		expect(moved.x).toBe(5)
		expect(moved.y).toBe(2)
	end)
end)

describe("type Scala.Case", function()
	it("should be the same type as ScalaEnum.Case", function()
		local function ordinal(value: ScalaEnum.Case): number
			return value:Ordinal()
		end
		local Weather = ScalaEnum.define("CaseWeather", { "Clear", "Rain" })
		local rain: Scala.Case = Weather.valueOf("Rain")

		expect(ordinal(rain)).toBe(2)
	end)
end)

describe("type Scala.Enum<T>", function()
	it("should be the same type as ScalaEnum.Enum<T>", function()
		type Weather = Scala.Case
		local function size(definition: ScalaEnum.Enum<Weather>): number
			return #definition.values()
		end
		local Weather = ScalaEnum.define("EnumWeather", { "Clear", "Rain" }) :: Scala.Enum<Weather> & {
			Rain: Weather,
		}

		expect(size(Weather)).toBe(2)
		expect(Weather.Rain:CaseName()).toBe("Rain")
	end)
end)

describe("type Scala.Pattern", function()
	it("should be the same type as Pattern.Pattern", function()
		local function captured(pattern: Pattern.Pattern): any
			local _, value = pattern:Match(Option.some(5))
			return value
		end
		local somePattern: Scala.Pattern = Pattern.some(Pattern.var())

		expect(captured(somePattern)).toBe(5)
	end)
end)

describe("type Scala.MatchCase<U>", function()
	it("should be the same type as Match.MatchCase<U>", function()
		local function run(cases: { Match.MatchCase<string> }): string
			return Match.of(1, cases)
		end
		local one: Scala.MatchCase<string> = Match.case(1, function()
			return "one"
		end)

		expect(run({ one })).toBe("one")
	end)

	it("should handle any result when U is left out", function()
		local anything: Scala.MatchCase = Match.case(Pattern.any(), function()
			return "other"
		end)

		expect(Match.of(2, { anything })).toBe("other")
	end)
end)

describe("type Scala.For", function()
	it("should be the same type as For.For", function()
		local function tenTimes(comprehension: For.For): any
			return comprehension:Yield(function(value: number)
				return value * 10
			end)
		end
		local overSome: Scala.For = For.new():Bind(Option.some(2))

		expect(tenTimes(overSome) == Option.some(20)).toBe(true)
	end)
end)

describe("type Scala.Tuple<T...>", function()
	it("should be the same type as Tuple.Tuple<T...>", function()
		local function first(tuple: Tuple.Tuple<number, string>): number
			return (tuple:Unpack())
		end
		local pair: Scala.Tuple<number, string> = Tuple.new(1, "a")
		local loose: Scala.Tuple<...any> = Tuple.new(1, nil, 3)

		expect(first(pair)).toBe(1)
		expect(loose.n).toBe(3)
	end)
end)

describe("the members of Scala", function()
	it("should be the classes, the case constructors and the functions, and nothing else", function()
		local names: { string } = {}
		for name in pairs(Scala :: any) do
			table.insert(names, name)
		end
		table.sort(names)

		expect(names).toEqual({
			"ArrayOps",
			"CaseClass",
			"Either",
			"Enum",
			"Failure",
			"For",
			"HashMap",
			"HashSet",
			"IArray",
			"Lazy",
			"LazyList",
			"Left",
			"List",
			"Match",
			"Nil",
			"None",
			"Option",
			"Ordering",
			"PartialFunction",
			"Pattern",
			"Range",
			"Right",
			"Some",
			"Success",
			"Try",
			"Tuple",
			"Using",
			"andThen",
			"chain",
			"compose",
			"condOpt",
			"constant",
			"curried",
			"identity",
			"lift",
			"pipe",
			"tap",
			"tupled",
			"uncurried",
			"unlift",
			"untupled",
		})
	end)
end)

describe("using the package through Scala", function()
	type Kill = Scala.Instance & { enemy: string, level: number }

	local Kill = Scala.CaseClass.define("Kill", { "enemy", "level" }) :: Scala.Companion<Kill, (string, number)>
	local experience = Scala.HashMap.of("Slime", 5, "Golem", 40)

	local function reward(kills: Scala.List<Kill>): Scala.Either<string, number>
		local points = Scala.For
			.new()
			:Bind(kills)
			:If(function(kill: Kill)
				return kill.level > 0
			end)
			:Bind(function(kill: Kill)
				return experience:Get(kill.enemy)
			end)
			:Let(function(kill: Kill, base: number)
				return base * kill.level
			end)
			:Yield(function(_kill: Kill, _base: number, total: number)
				return total
			end)

		return Scala.Match.of(points, {
			Scala.Match.case(Scala.Pattern.empty(), function(): Scala.Either<string, number>
				return Scala.Left("no experience")
			end),
			Scala.Match.case(Scala.Pattern.any(), function(): Scala.Either<string, number>
				return Scala.Right(points:Sum())
			end),
		})
	end

	local title = Scala.Match.cases({
		Scala.Match.caseIf(Scala.Pattern.caseClass(Kill, "Golem", Scala.Pattern.var()), function(level: number)
			return level >= 10
		end, function(level: number)
			return "golem master " .. level
		end),
		Scala.Match.case(
			Scala.Pattern.caseClass(Kill, Scala.Pattern.var(), Scala.Pattern.any()),
			function(enemy: string)
				return enemy .. " hunter"
			end
		),
	})

	local summary = Scala.Match.cases({
		Scala.Match.case(Scala.Pattern.right(Scala.Pattern.var()), function(points: number)
			return string.format("+%d experience", points)
		end),
		Scala.Match.case(Scala.Pattern.left(Scala.Pattern.var()), function(reason: string)
			return reason
		end),
	})

	it("should total the experience of the kills that give some", function()
		local kills = Scala.List.of(Kill.new("Slime", 2), Kill.new("Bat", 3), Kill.new("Golem", 1))

		expect((reward(kills) :: any) == Scala.Right(50)).toBe(true)
	end)

	it("should leave out the kills that the guard rejects", function()
		local kills = Scala.List.of(Kill.new("Golem", 0), Kill.new("Slime", 1))

		expect((reward(kills) :: any) == Scala.Right(5)).toBe(true)
	end)

	it("should explain with a Left when no kill gives experience", function()
		expect((reward(Scala.Nil) :: any) == Scala.Left("no experience")).toBe(true)
		expect((reward(Scala.List.of(Kill.new("Bat", 4))) :: any) == Scala.Left("no experience")).toBe(true)
	end)

	it("should describe a kill by matching its fields", function()
		expect(title:Apply(Kill.new("Golem", 12))).toBe("golem master 12")
		expect(title:Apply(Kill.new("Golem", 3))).toBe("Golem hunter")
		expect(title:Apply(Kill.new("Slime", 1))).toBe("Slime hunter")
		expect(title:IsDefinedAt("Golem")).toBe(false)
		expect(Scala.condOpt("Golem", title) == Scala.None).toBe(true)
	end)

	it("should read the result by matching the Either", function()
		local describeReward = Scala.andThen(reward, function(result: Scala.Either<string, number>)
			return summary:Apply(result)
		end)

		expect(describeReward(Scala.List.of(Kill.new("Slime", 2), Kill.new("Golem", 1)))).toBe("+50 experience")
		expect(describeReward(Scala.Nil)).toBe("no experience")
	end)

	it("should compare and print the case class instances by value", function()
		local kill = Kill.new("Slime", 2)

		expect(kill == Kill.new("Slime", 2)).toBe(true)
		expect(tostring(Scala.List.of(kill, Kill.new("Bat", 1)))).toBe("List(Kill(Slime, 2), Kill(Bat, 1))")
		expect((Scala.Tuple.new(kill.enemy, kill.level) :: any) == kill:ToTuple()).toBe(true)
	end)
end)
