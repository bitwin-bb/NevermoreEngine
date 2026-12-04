--!strict
--[[
	@class Try.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local Jest = require("Jest")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local Try = require("Try")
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

local function add(first: number, second: number): number
	return first + second
end

local function half(value: number)
	if isEven(value) then
		return Try.success(value / 2)
	end

	return Try.failure(string.format("%d is odd", value))
end

local function errorOf(attempt: any): any
	return attempt:Failed():Get()
end

local function contains(text: any, fragment: string): boolean
	return type(text) == "string" and string.find(text, fragment, 1, true) ~= nil
end

local function never(_value: any): boolean
	return false
end

local unprintable = setmetatable({}, {
	__tostring = function(): string
		error("cannot render", 0)
	end,
})

describe("Try.of(f, ...)", function()
	it("should hold the result of f in a Success", function()
		local attempt = Try.of(function()
			return 5
		end)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBe(5)
	end)

	it("should call f once, straight away", function()
		local calls = 0
		Try.of(function()
			calls += 1
			return nil
		end)

		expect(calls).toBe(1)
	end)

	it("should pass the arguments to f", function()
		expect(Try.of(add, 1, 2):Get()).toBe(3)
	end)

	it("should pass nil arguments to f", function()
		local count = 0
		local last
		Try.of(function(...: any)
			count = select("#", ...)
			last = select(3, ...)
			return nil
		end, nil, nil, "c")

		expect(count).toBe(3)
		expect(last).toBe("c")
	end)

	it("should pass trailing nil arguments to f", function()
		local function countArguments(...: any): number
			return select("#", ...)
		end

		expect(Try.of(countArguments, "a", nil, nil):Get()).toBe(3)
		expect(Try.of(countArguments):Get()).toBe(0)
	end)

	it("should keep only the first result of f", function()
		local attempt = Try.of(function()
			return 1, 2, 3
		end)

		expect(attempt == Try.success(1)).toBe(true)
	end)

	it("should hold nil when f returns nothing", function()
		local attempt = Try.of(function() end)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBeNil()
	end)

	it("should hold exactly one value, whatever f returns", function()
		local function both()
			return 1, "extra"
		end
		local function nothing() end

		expect(select("#", Try.of(both :: any))).toBe(1)
		expect(select("#", Try.of(nothing))).toBe(1)
		expect(select("#", Try.of(both :: any):Get())).toBe(1)
		expect(select("#", Try.of(nothing):Get())).toBe(1)
		expect(Try.of(both :: any):Get()).toBe(1)
	end)

	it("should hold false when f returns false", function()
		local attempt = Try.of(function()
			return false
		end)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBe(false)
	end)

	it("should hold a try that f returns without flattening it", function()
		local inner = Try.failure("boom")
		local attempt = Try.of(function()
			return inner
		end)

		expect(attempt:IsSuccess()).toBe(true)
		expect(rawequal(attempt:Get(), inner)).toBe(true)
	end)

	it("should let f yield", function()
		local thread = coroutine.create(function()
			return Try.of(function()
				local received: number = coroutine.yield()
				return received + 1
			end)
		end)
		coroutine.resume(thread)
		local ok: boolean, attempt: any = coroutine.resume(thread, 4)

		expect(ok).toBe(true)
		expect(attempt == Try.success(5)).toBe(true)
	end)

	it("should catch an error that f throws after it yielded", function()
		local thread = coroutine.create(function()
			return Try.of(function()
				coroutine.yield()
				error("late", 0)
			end)
		end)
		coroutine.resume(thread)
		local ok: boolean, attempt: any = coroutine.resume(thread)

		expect(ok).toBe(true)
		expect(attempt == Try.failure("late")).toBe(true)
	end)

	it("should hold what f threw in a Failure", function()
		local attempt = Try.of(function()
			error("boom", 0)
		end)

		expect(attempt:IsFailure()).toBe(true)
		expect(errorOf(attempt)).toBe("boom")
	end)

	it("should hold an error that carries its position as it was thrown", function()
		local attempt = Try.of(function()
			error("boom")
		end)
		local err = errorOf(attempt)

		expect(type(err)).toBe("string")
		expect(contains(err, "boom")).toBe(true)
		expect(err == "boom").toBe(false)
	end)

	it("should hold a thrown table itself", function()
		local thrown = { code = 404 }
		local attempt = Try.of(function()
			error(thrown)
		end)

		expect(attempt:IsFailure()).toBe(true)
		expect(rawequal(errorOf(attempt), thrown)).toBe(true)
	end)

	it("should hold a thrown nil", function()
		local attempt = Try.of(function()
			error(nil)
		end)

		expect(attempt:IsFailure()).toBe(true)
		expect(errorOf(attempt)).toBeNil()
	end)

	it("should hold a thrown number or boolean as it is", function()
		local fromNumber = Try.of(function()
			error(404, 0)
		end)
		local fromBoolean = Try.of(function()
			error(false)
		end)

		expect(fromNumber:IsFailure()).toBe(true)
		expect(errorOf(fromNumber)).toBe(404)
		expect(fromBoolean:IsFailure()).toBe(true)
		expect(errorOf(fromBoolean)).toBe(false)
	end)

	it("should run a built-in function", function()
		expect(Try.of(tostring, 5) == Try.success("5")).toBe(true)
		expect(errorOf(Try.of(error, "boom", 0))).toBe("boom")
	end)

	it("should catch an error raised by the code f runs", function()
		local attempt = Try.of(function()
			local missing: any = nil
			return missing.field
		end)

		expect(attempt:IsFailure()).toBe(true)
		expect(type(errorOf(attempt))).toBe("string")
	end)

	it("should reject an f that is not a function", function()
		local callable = setmetatable({}, {
			__call = function()
				return 5
			end,
		})

		expect(function()
			Try.of(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.of(nil :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.of(callable :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Try.success(value)", function()
	it("should hold the value", function()
		local attempt = Try.success(5)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:IsFailure()).toBe(false)
		expect(attempt:Get()).toBe(5)
	end)

	it("should hold nil", function()
		local attempt = Try.success(nil)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBeNil()
	end)

	it("should hold false", function()
		local attempt = Try.success(false)

		expect(attempt:IsSuccess()).toBe(true)
		expect(attempt:Get()).toBe(false)
	end)

	it("should hold a table itself and leave it as it is", function()
		local held = { 1, 2 }
		local attempt = Try.success(held)
		table.insert(held, 3)

		expect(rawequal(attempt:Get(), held)).toBe(true)
		expect(table.isfrozen(held)).toBe(false)
		expect(attempt:Get()).toEqual({ 1, 2, 3 })
	end)

	it("should be immutable", function()
		local attempt: any = Try.success(5)

		expect(table.isfrozen(attempt)).toBe(true)
		expect(function()
			attempt._value = 6
		end).toThrow()
		expect(function()
			attempt.extra = 6
		end).toThrow()
		expect(attempt:Get()).toBe(5)
	end)
end)

describe("Try.failure(err)", function()
	it("should hold the error without throwing it", function()
		local attempt = Try.failure("boom")

		expect(attempt:IsFailure()).toBe(true)
		expect(attempt:IsSuccess()).toBe(false)
		expect(errorOf(attempt)).toBe("boom")
	end)

	it("should hold any value as the error", function()
		local thrown = {}

		expect(rawequal(errorOf(Try.failure(thrown)), thrown)).toBe(true)
		expect(errorOf(Try.failure(false))).toBe(false)
		expect(errorOf(Try.failure(404))).toBe(404)
	end)

	it("should hold nil as the error", function()
		local attempt = Try.failure(nil)

		expect(attempt:IsFailure()).toBe(true)
		expect(errorOf(attempt)).toBeNil()
	end)

	it("should be immutable", function()
		local attempt: any = Try.failure("boom")

		expect(table.isfrozen(attempt)).toBe(true)
		expect(function()
			attempt._error = "changed"
		end).toThrow()
		expect(errorOf(attempt)).toBe("boom")
	end)
end)

describe("Try.fromEither(either)", function()
	it("should turn a Right into a Success", function()
		expect(Try.fromEither(Either.right(5)) == Try.success(5)).toBe(true)
	end)

	it("should turn a Left into a Failure of its value", function()
		expect(Try.fromEither(Either.left("boom")) == Try.failure("boom")).toBe(true)
	end)

	it("should keep the held value itself", function()
		local held = {}

		expect(rawequal(Try.fromEither(Either.right(held)):Get(), held)).toBe(true)
		expect(rawequal(errorOf(Try.fromEither(Either.left(held))), held)).toBe(true)
	end)

	it("should keep a held nil", function()
		expect(Try.fromEither(Either.right(nil)) == Try.success(nil)).toBe(true)
		expect(Try.fromEither(Either.left(nil)) == Try.failure(nil)).toBe(true)
	end)

	it("should be the inverse of ToEither", function()
		local success = Try.success(5)
		local failure = Try.failure("boom")

		expect(Try.fromEither(success:ToEither()) == success).toBe(true)
		expect(Try.fromEither(failure:ToEither()) == failure).toBe(true)
	end)

	it("should reject a value that is not an either", function()
		expect(function()
			Try.fromEither(5 :: any)
		end).toThrow("Bad either")
		expect(function()
			Try.fromEither(Option.some(5) :: any)
		end).toThrow("Bad either")
		expect(function()
			Try.fromEither(Try.success(5) :: any)
		end).toThrow("Bad either")
	end)
end)

describe("Try.isTry(value)", function()
	it("should accept tries", function()
		expect(Try.isTry(Try.success(1))).toBe(true)
		expect(Try.isTry(Try.failure("boom"))).toBe(true)
	end)

	it("should reject other values", function()
		expect(Try.isTry(nil)).toBe(false)
		expect(Try.isTry(1)).toBe(false)
		expect(Try.isTry({})).toBe(false)
		expect(Try.isTry({ _isSuccess = true, _value = 1 })).toBe(false)
		expect(Try.isTry(Option.some(1))).toBe(false)
		expect(Try.isTry(Either.right(1))).toBe(false)
		expect(Try.isTry(Tuple.new(1))).toBe(false)
	end)
end)

describe("Try:IsSuccess()", function()
	it("should be true only for a Success", function()
		expect(Try.success(1):IsSuccess()).toBe(true)
		expect(Try.failure("boom"):IsSuccess()).toBe(false)
	end)
end)

describe("Try:IsFailure()", function()
	it("should be true only for a Failure", function()
		expect(Try.failure("boom"):IsFailure()).toBe(true)
		expect(Try.success(1):IsFailure()).toBe(false)
	end)
end)

describe("Try:Get()", function()
	it("should return the value of a Success", function()
		expect(Try.success(5):Get()).toBe(5)
		expect(Try.success(nil):Get()).toBeNil()
	end)

	it("should throw the error of a Failure", function()
		expect(function()
			Try.failure("boom"):Get()
		end).toThrow("boom")
	end)

	it("should throw the error exactly as it is held", function()
		local ok, err = pcall(function()
			return Try.failure("boom"):Get()
		end)

		expect(ok).toBe(false)
		expect(err).toBe("boom")
	end)

	it("should throw a held table itself", function()
		local thrown = {}
		local ok, err = pcall(function()
			return Try.failure(thrown):Get()
		end)

		expect(ok).toBe(false)
		expect(rawequal(err, thrown)).toBe(true)
	end)

	it("should throw a held number, false or nil as it is", function()
		local numberOk, numberErr = pcall(function()
			return Try.failure(404):Get()
		end)
		local falseOk, falseErr = pcall(function()
			return Try.failure(false):Get()
		end)
		local nilOk, nilErr = pcall(function()
			return Try.failure(nil):Get()
		end)

		expect(numberOk).toBe(false)
		expect(numberErr).toBe(404)
		expect(falseOk).toBe(false)
		expect(falseErr).toBe(false)
		expect(nilOk).toBe(false)
		expect(nilErr).toBeNil()
	end)

	it("should rethrow what Try.of caught without adding to it", function()
		local attempt = Try.of(function()
			error("boom")
		end)
		local ok, err = pcall(function()
			return attempt:Get()
		end)

		expect(ok).toBe(false)
		expect(err).toBe(errorOf(attempt))
	end)
end)

describe("Try:GetOrElse(default)", function()
	it("should return the value of a Success", function()
		expect(Try.success(5):GetOrElse(0)).toBe(5)
	end)

	it("should return the default for a Failure", function()
		expect(Try.failure("boom"):GetOrElse(0)).toBe(0)
	end)

	it("should return a held nil or false instead of the default", function()
		expect(Try.success(nil :: number?):GetOrElse(0)).toBeNil()
		expect(Try.success(false):GetOrElse(true)).toBe(false)
	end)

	it("should return a default that is nil", function()
		expect(Try.failure("boom"):GetOrElse(nil)).toBeNil()
	end)
end)

describe("Try:GetOrElseLazy(default)", function()
	it("should not compute the default for a Success", function()
		local calls = 0
		local value = Try.success(5):GetOrElseLazy(function()
			calls += 1
			return 0
		end)

		expect(value).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should not compute the default for a Success that holds nil", function()
		local calls = 0
		local value = Try.success(nil :: number?):GetOrElseLazy(function()
			calls += 1
			return 0
		end)

		expect(value).toBeNil()
		expect(calls).toBe(0)
	end)

	it("should compute the default once for a Failure", function()
		local calls = 0
		local value = Try.failure("boom"):GetOrElseLazy(function()
			calls += 1
			return 7
		end)

		expect(value).toBe(7)
		expect(calls).toBe(1)
	end)

	it("should call the default with no arguments", function()
		local arguments = -1
		Try.failure("boom"):GetOrElseLazy(function(...: any)
			arguments = select("#", ...)
			return 7
		end)

		expect(arguments).toBe(0)
	end)

	it("should return exactly one value, the first result of the default", function()
		local function both()
			return 7, "extra"
		end
		local function nothing() end

		expect(select("#", Try.failure("boom"):GetOrElseLazy(both :: any))).toBe(1)
		expect(select("#", Try.failure("boom"):GetOrElseLazy(nothing :: any))).toBe(1)
		expect(select("#", Try.success(5):GetOrElseLazy(both :: any))).toBe(1)
		expect(Try.failure("boom"):GetOrElseLazy(both :: any)).toBe(7)
		expect(Try.failure("boom"):GetOrElseLazy(nothing :: any)).toBeNil()
	end)

	it("should let an error thrown by the default through", function()
		expect(function()
			Try.failure("boom"):GetOrElseLazy(function()
				error("no default")
			end)
		end).toThrow("no default")
	end)

	it("should reject a default that is not a function", function()
		expect(function()
			Try.failure("boom"):GetOrElseLazy(7 :: any)
		end).toThrow("Bad default")
		expect(function()
			Try.success(5):GetOrElseLazy(7 :: any)
		end).toThrow("Bad default")
	end)
end)

describe("Try:OrElse(alternative)", function()
	it("should keep a Success", function()
		local attempt = Try.success(1)

		expect(rawequal(attempt:OrElse(Try.success(2)), attempt)).toBe(true)
	end)

	it("should return the alternative for a Failure", function()
		local success = Try.success(2)
		local failure = Try.failure("worse")

		expect(rawequal(Try.failure("boom"):OrElse(success), success)).toBe(true)
		expect(rawequal(Try.failure("boom"):OrElse(failure), failure)).toBe(true)
	end)

	it("should reject an alternative that is not a try", function()
		expect(function()
			Try.failure("boom"):OrElse(2 :: any)
		end).toThrow("Bad alternative")
		expect(function()
			Try.success(1):OrElse(Either.right(2) :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Try:OrElseLazy(alternative)", function()
	it("should not compute the alternative for a Success", function()
		local calls = 0
		local attempt = Try.success(1)
		local result = attempt:OrElseLazy(function()
			calls += 1
			return Try.success(2)
		end)

		expect(rawequal(result, attempt)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should compute the alternative once for a Failure", function()
		local calls = 0
		local alternative = Try.success(2)
		local result = Try.failure("boom"):OrElseLazy(function()
			calls += 1
			return alternative
		end)

		expect(rawequal(result, alternative)).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should return a Failure that the alternative returns", function()
		local worse = Try.failure("worse")
		local result = Try.failure("boom"):OrElseLazy(function()
			return worse
		end)

		expect(rawequal(result, worse)).toBe(true)
	end)

	it("should return a Failure of what the alternative threw", function()
		local thrown = {}
		local result = Try.failure("boom"):OrElseLazy(function()
			error("worse", 0)
		end)
		local fromTable = Try.failure("boom"):OrElseLazy(function()
			error(thrown)
		end)

		expect(result == Try.failure("worse")).toBe(true)
		expect(fromTable:IsFailure()).toBe(true)
		expect(rawequal(errorOf(fromTable), thrown)).toBe(true)
	end)

	it("should call the alternative with no arguments", function()
		local arguments = -1
		Try.failure("boom"):OrElseLazy(function(...: any)
			arguments = select("#", ...)
			return Try.success(2)
		end)

		expect(arguments).toBe(0)
	end)

	it("should return exactly one value, the first try the alternative returns", function()
		local first = Try.success(2)
		local function both()
			return first, Try.success(3)
		end

		expect(select("#", Try.failure("boom"):OrElseLazy(both :: any))).toBe(1)
		expect(select("#", Try.success(1):OrElseLazy(both :: any))).toBe(1)
		expect(rawequal(Try.failure("boom"):OrElseLazy(both :: any), first)).toBe(true)
	end)

	it("should reject an alternative that does not return a try", function()
		expect(function()
			Try.failure("boom"):OrElseLazy(function()
				return 2 :: any
			end)
		end).toThrow("Bad alternative result")
		expect(function()
			Try.failure("boom"):OrElseLazy(function()
				return nil :: any
			end)
		end).toThrow("Bad alternative result")
	end)

	it("should reject an alternative that returns nothing", function()
		local function nothing() end

		expect(function()
			Try.failure("boom"):OrElseLazy(nothing :: any)
		end).toThrow("Bad alternative result")
	end)

	it("should reject an alternative that is not a function", function()
		expect(function()
			Try.failure("boom"):OrElseLazy(Try.success(2) :: any)
		end).toThrow("Bad alternative")
		expect(function()
			Try.success(1):OrElseLazy(5 :: any)
		end).toThrow("Bad alternative")
	end)
end)

describe("Try:Map(f)", function()
	it("should transform the value of a Success", function()
		expect(Try.success(2):Map(double) == Try.success(4)).toBe(true)
	end)

	it("should return a Failure itself without calling f", function()
		local calls = 0
		local failure = Try.failure("boom")
		local result = failure:Map(function(value: number)
			calls += 1
			return value
		end)

		expect(rawequal(result, failure)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a Failure of what f threw", function()
		local thrown = {}
		local result = Try.success(2):Map(function(_value: number)
			error("boom", 0)
		end)
		local fromTable = Try.success(2):Map(function(_value: number)
			error(thrown)
		end)

		expect(result == Try.failure("boom")).toBe(true)
		expect(fromTable:IsFailure()).toBe(true)
		expect(rawequal(errorOf(fromTable), thrown)).toBe(true)
	end)

	it("should call f once with the value of a Success that holds nil", function()
		local calls = 0
		local result = Try.success(nil):Map(function(value: any)
			calls += 1
			return value == nil
		end)

		expect(result == Try.success(true)).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should let f yield", function()
		local thread = coroutine.create(function()
			return Try.success(2):Map(function(value: number)
				local received: number = coroutine.yield()
				return value + received
			end)
		end)
		coroutine.resume(thread)
		local ok: boolean, result: any = coroutine.resume(thread, 3)

		expect(ok).toBe(true)
		expect(result == Try.success(5)).toBe(true)
	end)

	it("should keep a nil result inside a Success", function()
		local result = Try.success(2):Map(function(_value: number)
			return nil
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should keep only the first result of f", function()
		local result = Try.success(2):Map(function(value: number)
			return value, value * 2
		end)

		expect(result == Try.success(2)).toBe(true)
		expect(select("#", result:Get())).toBe(1)
	end)

	it("should hold nil when f returns nothing", function()
		local function nothing() end
		local result = Try.success(2):Map(nothing :: any)

		expect(result:IsSuccess()).toBe(true)
		expect(select("#", result:Get())).toBe(1)
		expect(result:Get()).toBeNil()
	end)

	it("should leave the original unchanged", function()
		local attempt = Try.success(2)
		attempt:Map(double)

		expect(attempt == Try.success(2)).toBe(true)
	end)

	it("should satisfy the functor laws", function()
		local attempt = Try.success(3)
		local identity = attempt:Map(function(value: number)
			return value
		end)
		local composed = attempt:Map(function(value: number)
			return addOne(double(value))
		end)

		expect(identity == attempt).toBe(true)
		expect(attempt:Map(double):Map(addOne) == composed).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Try.success(2):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.failure("boom"):Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Try:FlatMap(f)", function()
	it("should return the try f makes of the value of a Success", function()
		expect(Try.success(8):FlatMap(half) == Try.success(4)).toBe(true)
		expect(Try.success(3):FlatMap(half) == Try.failure("3 is odd")).toBe(true)
	end)

	it("should return the try f made itself", function()
		local made = Try.success(1)
		local result = Try.success(2):FlatMap(function(_value: number)
			return made
		end)

		expect(rawequal(result, made)).toBe(true)
	end)

	it("should stop calling f after the first Failure", function()
		local calls = 0
		local function counted(value: number)
			calls += 1
			return half(value)
		end

		local result = Try.success(6):FlatMap(counted):FlatMap(counted):FlatMap(counted)

		expect(result == Try.failure("3 is odd")).toBe(true)
		expect(calls).toBe(2)
	end)

	it("should return a Failure itself without calling f", function()
		local calls = 0
		local failure = Try.failure("boom")
		local result = failure:FlatMap(function(value: number)
			calls += 1
			return half(value)
		end)

		expect(rawequal(result, failure)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a Failure of what f threw", function()
		local result = Try.success(2):FlatMap(function(_value: number)
			error("boom", 0)
		end)

		expect(result == Try.failure("boom")).toBe(true)
	end)

	it("should return exactly one value, the first try f returns", function()
		local first = Try.success(1)
		local function both(_value: number)
			return first, Try.success(2)
		end

		expect(select("#", Try.success(2):FlatMap(both :: any))).toBe(1)
		expect(select("#", Try.failure("boom"):FlatMap(both :: any))).toBe(1)
		expect(rawequal(Try.success(2):FlatMap(both :: any), first)).toBe(true)
	end)

	it("should reject an f that does not return a try", function()
		expect(function()
			Try.success(2):FlatMap(function(value: number)
				return value :: any
			end)
		end).toThrow("Bad f result")
		expect(function()
			Try.success(2):FlatMap(function(value: number)
				return Option.some(value) :: any
			end)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that returns nothing", function()
		local function nothing() end

		expect(function()
			Try.success(2):FlatMap(nothing :: any)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Try.success(2):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.failure("boom"):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number)
			return Try.success(value + 1)
		end
		local success = Try.success(4)
		local failure = Try.failure("boom")

		expect(Try.success(4):FlatMap(f) == f(4)).toBe(true)
		expect(success:FlatMap(Try.success) == success).toBe(true)
		expect(failure:FlatMap(Try.success) == failure).toBe(true)
		expect(success:FlatMap(f):FlatMap(half) == success:FlatMap(function(value: number)
			return f(value):FlatMap(half)
		end)).toBe(true)
		expect(success:FlatMap(half):FlatMap(half) == success:FlatMap(function(value: number)
			return half(value):FlatMap(half)
		end)).toBe(true)
	end)
end)

describe("Try:Filter(predicate)", function()
	it("should keep a Success that passes", function()
		local attempt = Try.success(4)

		expect(rawequal(attempt:Filter(isEven), attempt)).toBe(true)
	end)

	it("should turn a Success that fails into a Failure that says so", function()
		local result = Try.success(3):Filter(isEven)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for 3")
	end)

	it("should name a tuple in parentheses", function()
		local result = Try.success(Tuple.new(1, "a")):Filter(never)

		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for (1, a)")
	end)

	it("should name a tuple inside a tuple in its own parentheses", function()
		local result = Try.success(Tuple.new(1, Tuple.new(2, 3))):Filter(never)
		local leading = Try.success(Tuple.new(Tuple.new(1, 2), 3)):Filter(never)

		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for (1, (2, 3))")
		expect(errorOf(leading)).toBe("[Try.Filter] - Predicate does not hold for ((1, 2), 3)")
		expect(tostring(result)).toBe("Failure([Try.Filter] - Predicate does not hold for (1, (2, 3)))")
	end)

	it("should name a held nil, false or text as it prints", function()
		expect(errorOf(Try.success(nil):Filter(never))).toBe("[Try.Filter] - Predicate does not hold for nil")
		expect(errorOf(Try.success(false):Filter(never))).toBe("[Try.Filter] - Predicate does not hold for false")
		expect(errorOf(Try.success("50%s"):Filter(never))).toBe("[Try.Filter] - Predicate does not hold for 50%s")
	end)

	it("should call the predicate once with the value", function()
		local seen: { any } = {}
		Try.success(4):Filter(function(value: number)
			table.insert(seen, value)
			return true
		end)

		expect(seen).toEqual({ 4 })
	end)

	it("should treat a predicate that returns nil as failing", function()
		local result = Try.success(3):Filter(function(_value: number)
			return nil :: any
		end)

		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for 3")
	end)

	it("should treat a predicate that returns nothing as failing", function()
		local function nothing() end
		local result = Try.success(3):Filter(nothing :: any)

		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for 3")
	end)

	it("should go by the first value the predicate returns", function()
		local attempt = Try.success(3)
		local function passing(_value: number)
			return true, false
		end
		local function failing(_value: number)
			return false, true
		end

		expect(select("#", attempt:Filter(passing :: any))).toBe(1)
		expect(rawequal(attempt:Filter(passing :: any), attempt)).toBe(true)
		expect(errorOf(attempt:Filter(failing :: any))).toBe("[Try.Filter] - Predicate does not hold for 3")
	end)

	it("should return a Failure itself without calling the predicate", function()
		local calls = 0
		local failure = Try.failure("boom")
		local result = failure:Filter(function(_value: number)
			calls += 1
			return true
		end)

		expect(rawequal(result, failure)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a Failure of what the predicate threw", function()
		local result = Try.success(3):Filter(function(_value: number)
			error("boom", 0)
		end)

		expect(result == Try.failure("boom")).toBe(true)
	end)

	it("should return a Failure of what rendering the value threw", function()
		local result = Try.success(unprintable):Filter(never)

		expect(result == Try.failure("cannot render")).toBe(true)
	end)

	it("should return a Failure of what rendering a field of a tuple threw", function()
		local result = Try.success(Tuple.new(1, Tuple.new(2, unprintable))):Filter(never)

		expect(result == Try.failure("cannot render")).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Try.success(3):Filter(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Try.failure("boom"):Filter(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Try:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		local attempt = Try.success(4)
		local failure = Try.failure("boom")

		expect(rawequal(attempt:WithFilter(isEven), attempt)).toBe(true)
		expect(rawequal(failure:WithFilter(isEven), failure)).toBe(true)
		expect(errorOf(Try.success(3):WithFilter(isEven))).toBe("[Try.Filter] - Predicate does not hold for 3")
	end)

	it("should name a tuple inside a tuple in its own parentheses", function()
		local result = Try.success(Tuple.new(1, Tuple.new(2, 3))):WithFilter(never)

		expect(errorOf(result)).toBe("[Try.Filter] - Predicate does not hold for (1, (2, 3))")
	end)

	it("should return a Failure of what the predicate threw", function()
		local result = Try.success(3):WithFilter(function(_value: number)
			error("boom", 0)
		end)

		expect(result == Try.failure("boom")).toBe(true)
	end)

	it("should return a Failure of what rendering the value threw", function()
		local result = Try.success(unprintable):WithFilter(never)

		expect(result == Try.failure("cannot render")).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			Try.success(3):WithFilter(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Try:Collect(partialFunction)", function()
	local halve = PartialFunction.new(isEven, function(value: number)
		return value / 2
	end)
	local undefined = PartialFunction.new(never, function(_value: any)
		return 0
	end)

	it("should apply the partial function where it is defined", function()
		expect(Try.success(8):Collect(halve) == Try.success(4)).toBe(true)
	end)

	it("should return a Failure that says so where it is not defined", function()
		local result = Try.success(3):Collect(halve)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("[Try.Collect] - Predicate does not hold for 3")
	end)

	it("should name a tuple in parentheses", function()
		local result = Try.success(Tuple.new(1, "a")):Collect(undefined)

		expect(errorOf(result)).toBe("[Try.Collect] - Predicate does not hold for (1, a)")
	end)

	it("should name a tuple inside a tuple in its own parentheses", function()
		local result = Try.success(Tuple.new(1, Tuple.new(2, 3))):Collect(undefined)
		local leading = Try.success(Tuple.new(Tuple.new(1, 2), 3)):Collect(undefined)

		expect(errorOf(result)).toBe("[Try.Collect] - Predicate does not hold for (1, (2, 3))")
		expect(errorOf(leading)).toBe("[Try.Collect] - Predicate does not hold for ((1, 2), 3)")
	end)

	it("should name a held nil, false or text as it prints", function()
		expect(errorOf(Try.success(nil):Collect(undefined))).toBe("[Try.Collect] - Predicate does not hold for nil")
		expect(errorOf(Try.success(false):Collect(undefined))).toBe("[Try.Collect] - Predicate does not hold for false")
		expect(errorOf(Try.success("50%s"):Collect(undefined))).toBe("[Try.Collect] - Predicate does not hold for 50%s")
	end)

	it("should return a Failure itself without consulting the partial function", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)
		local failure = Try.failure("boom")

		expect(rawequal(failure:Collect(counted), failure)).toBe(true)
		expect(checks).toBe(0)
	end)

	it("should check the domain only once", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		expect(Try.success(2):Collect(counted) == Try.success(4)).toBe(true)
		expect(checks).toBe(1)
	end)

	it("should use the single step form of a partial function", function()
		local checks = 0
		local steps = 0
		local single = PartialFunction.new(
			function(value: number)
				checks += 1
				return isEven(value)
			end,
			double,
			function(value: number, default: (value: number) -> number)
				steps += 1
				if isEven(value) then
					return double(value)
				end

				return default(value)
			end
		)

		expect(Try.success(2):Collect(single) == Try.success(4)).toBe(true)
		expect(errorOf(Try.success(3):Collect(single))).toBe("[Try.Collect] - Predicate does not hold for 3")
		expect(steps).toBe(2)
		expect(checks).toBe(0)
	end)

	it("should keep a nil or a false result inside a Success", function()
		local toNil = PartialFunction.new(isEven, function(_value: number)
			return nil
		end)
		local toFalse = PartialFunction.new(isEven, function(_value: number)
			return false
		end)
		local result = Try.success(2):Collect(toNil)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
		expect(Try.success(2):Collect(toFalse) == Try.success(false)).toBe(true)
	end)

	it("should return a Failure of what the partial function threw", function()
		local throwingBody = PartialFunction.new(isEven, function(_value: number): number
			error("bad body", 0)
		end)
		local throwingCheck = PartialFunction.new(function(_value: number): boolean
			error("bad check", 0)
		end, double)

		expect(Try.success(8):Collect(throwingBody) == Try.failure("bad body")).toBe(true)
		expect(Try.success(8):Collect(throwingCheck) == Try.failure("bad check")).toBe(true)
	end)

	it("should keep only the first result of the partial function", function()
		local function both(value: number)
			return value / 2, "extra"
		end
		local result = Try.success(8):Collect(PartialFunction.new(isEven, both :: any))

		expect(result == Try.success(4)).toBe(true)
		expect(select("#", result:Get())).toBe(1)
	end)

	it("should hold nil when the partial function returns nothing", function()
		local function nothing() end
		local result = Try.success(8):Collect(PartialFunction.new(isEven, nothing :: any))

		expect(result:IsSuccess()).toBe(true)
		expect(select("#", result:Get())).toBe(1)
		expect(result:Get()).toBeNil()
	end)

	it("should return a Failure of what rendering the value threw", function()
		local result = Try.success(unprintable):Collect(undefined)

		expect(result == Try.failure("cannot render")).toBe(true)
	end)

	it("should return a Failure of what rendering a field of a tuple threw", function()
		local result = Try.success(Tuple.new(1, Tuple.new(2, unprintable))):Collect(undefined)

		expect(result == Try.failure("cannot render")).toBe(true)
	end)

	it("should reject a plain function", function()
		expect(function()
			Try.success(8):Collect(double :: any)
		end).toThrow("Bad partialFunction")
		expect(function()
			Try.failure("boom"):Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("Try:Recover(f)", function()
	local whenMissing = PartialFunction.new(function(err: any)
		return err == "missing"
	end, function(_err: any)
		return 0
	end)

	it("should return a Success itself without calling f", function()
		local calls = 0
		local attempt = Try.success(5)
		local result = attempt:Recover(function(_err: any)
			calls += 1
			return 0
		end)

		expect(rawequal(result, attempt)).toBe(true)
		expect(rawequal(attempt:Recover(whenMissing), attempt)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should turn a Failure into a Success of what a function returns", function()
		local received
		local result = Try.failure("boom"):Recover(function(err: any)
			received = err
			return 0
		end)

		expect(result == Try.success(0)).toBe(true)
		expect(received).toBe("boom")
	end)

	it("should apply a function to every error", function()
		local function toZero(_err: any): number
			return 0
		end

		expect(Try.failure("missing"):Recover(toZero) == Try.success(0)).toBe(true)
		expect(Try.failure(nil):Recover(toZero) == Try.success(0)).toBe(true)
		expect(Try.failure({}):Recover(toZero) == Try.success(0)).toBe(true)
	end)

	it("should apply a partial function where it is defined", function()
		expect(Try.failure("missing"):Recover(whenMissing) == Try.success(0)).toBe(true)
	end)

	it("should return the Failure itself where a partial function is not defined", function()
		local failure = Try.failure("corrupt")

		expect(rawequal(failure:Recover(whenMissing), failure)).toBe(true)
	end)

	it("should check the domain of a partial function only once", function()
		local checks = 0
		local counted = PartialFunction.new(function(_err: any)
			checks += 1
			return true
		end, function(_err: any)
			return 0
		end)

		expect(Try.failure("boom"):Recover(counted) == Try.success(0)).toBe(true)
		expect(checks).toBe(1)
	end)

	it("should pass the held error itself", function()
		local thrown = {}
		local received
		Try.failure(thrown):Recover(function(err: any)
			received = err
			return 0
		end)

		expect(rawequal(received, thrown)).toBe(true)
	end)

	it("should keep a nil result inside a Success", function()
		local result = Try.failure("boom"):Recover(function(_err: any)
			return nil
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should keep only the first result of f", function()
		local function both(_err: any)
			return 0, "extra"
		end
		local fromFunction = Try.failure("boom"):Recover(both :: any)
		local fromPartialFunction = Try.failure("boom"):Recover(PartialFunction.new(function(_err: any)
			return true
		end, both :: any))

		expect(fromFunction == Try.success(0)).toBe(true)
		expect(select("#", fromFunction:Get())).toBe(1)
		expect(fromPartialFunction == Try.success(0)).toBe(true)
		expect(select("#", fromPartialFunction:Get())).toBe(1)
	end)

	it("should hold nil when f returns nothing", function()
		local function nothing() end
		local fromFunction = Try.failure("boom"):Recover(nothing :: any)
		local fromPartialFunction = Try.failure("boom"):Recover(PartialFunction.new(function(_err: any)
			return true
		end, nothing :: any))

		expect(fromFunction:IsSuccess()).toBe(true)
		expect(select("#", fromFunction:Get())).toBe(1)
		expect(fromFunction:Get()).toBeNil()
		expect(fromPartialFunction:IsSuccess()).toBe(true)
		expect(fromPartialFunction:Get()).toBeNil()
	end)

	it("should return a Failure of what f threw", function()
		local throwing = PartialFunction.new(function(_err: any)
			return true
		end, function(_err: any): number
			error("worse", 0)
		end)
		local fromFunction = Try.failure("boom"):Recover(function(_err: any): number
			error("worse", 0)
		end)

		expect(fromFunction == Try.failure("worse")).toBe(true)
		expect(Try.failure("boom"):Recover(throwing) == Try.failure("worse")).toBe(true)
	end)

	it("should return a Failure of what the domain check of a partial function threw", function()
		local throwingCheck = PartialFunction.new(function(_err: any): boolean
			error("bad check", 0)
		end, function(_err: any)
			return 0
		end)

		expect(Try.failure("boom"):Recover(throwingCheck) == Try.failure("bad check")).toBe(true)
	end)

	it("should consult a partial function about an error that is nil or false", function()
		local whenNil = PartialFunction.new(function(err: any)
			return err == nil
		end, function(_err: any)
			return 0
		end)
		local kept = Try.failure(false)

		expect(Try.failure(nil):Recover(whenNil) == Try.success(0)).toBe(true)
		expect(rawequal(kept:Recover(whenNil), kept)).toBe(true)
	end)

	it("should hold a try that f returns without flattening it", function()
		local made = Try.success(0)
		local result = Try.failure("boom"):Recover(function(_err: any)
			return made
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(rawequal(result:Get(), made)).toBe(true)
	end)

	it("should reject an f that is neither a function nor a partial function", function()
		expect(function()
			Try.failure("boom"):Recover(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.failure("boom"):Recover({} :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.success(1):Recover(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Try:RecoverWith(f)", function()
	local whenMissing = PartialFunction.new(function(err: any)
		return err == "missing"
	end, function(_err: any)
		return Try.success(0)
	end)

	it("should return a Success itself without calling f", function()
		local calls = 0
		local attempt = Try.success(5)
		local result = attempt:RecoverWith(function(_err: any)
			calls += 1
			return Try.success(0)
		end)

		expect(rawequal(result, attempt)).toBe(true)
		expect(rawequal(attempt:RecoverWith(whenMissing), attempt)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should turn a Failure into the try a function makes", function()
		local received
		local made = Try.success(0)
		local result = Try.failure("boom"):RecoverWith(function(err: any)
			received = err
			return made
		end)

		expect(rawequal(result, made)).toBe(true)
		expect(received).toBe("boom")
	end)

	it("should allow f to fail in turn", function()
		local result = Try.failure("boom"):RecoverWith(function(err: any)
			return Try.failure(err .. " again")
		end)

		expect(result == Try.failure("boom again")).toBe(true)
	end)

	it("should apply a partial function where it is defined", function()
		expect(Try.failure("missing"):RecoverWith(whenMissing) == Try.success(0)).toBe(true)
	end)

	it("should return the Failure itself where a partial function is not defined", function()
		local failure = Try.failure("corrupt")

		expect(rawequal(failure:RecoverWith(whenMissing), failure)).toBe(true)
	end)

	it("should apply a function to every error", function()
		local function toZero(_err: any)
			return Try.success(0)
		end

		expect(Try.failure("missing"):RecoverWith(toZero) == Try.success(0)).toBe(true)
		expect(Try.failure(nil):RecoverWith(toZero) == Try.success(0)).toBe(true)
		expect(Try.failure(false):RecoverWith(toZero) == Try.success(0)).toBe(true)
	end)

	it("should check the domain of a partial function only once", function()
		local checks = 0
		local counted = PartialFunction.new(function(_err: any)
			checks += 1
			return true
		end, function(_err: any)
			return Try.success(0)
		end)

		expect(Try.failure("boom"):RecoverWith(counted) == Try.success(0)).toBe(true)
		expect(checks).toBe(1)
	end)

	it("should pass the held error itself", function()
		local thrown = {}
		local received
		Try.failure(thrown):RecoverWith(function(err: any)
			received = err
			return Try.success(0)
		end)

		expect(rawequal(received, thrown)).toBe(true)
	end)

	it("should return a Failure of what f threw", function()
		local throwing = PartialFunction.new(function(_err: any)
			return true
		end, function(_err: any)
			error("worse", 0)
		end)
		local throwingCheck = PartialFunction.new(function(_err: any): boolean
			error("bad check", 0)
		end, function(_err: any)
			return Try.success(0)
		end)
		local fromFunction = Try.failure("boom"):RecoverWith(function(_err: any)
			error("worse", 0)
		end)

		expect(fromFunction == Try.failure("worse")).toBe(true)
		expect(Try.failure("boom"):RecoverWith(throwing :: any) == Try.failure("worse")).toBe(true)
		expect(Try.failure("boom"):RecoverWith(throwingCheck) == Try.failure("bad check")).toBe(true)
	end)

	it("should return exactly one value, the first try f returns", function()
		local first = Try.success(0)
		local function both(_err: any)
			return first, Try.success(1)
		end
		local partial = PartialFunction.new(function(_err: any)
			return true
		end, both :: any)

		expect(select("#", Try.failure("boom"):RecoverWith(both :: any))).toBe(1)
		expect(select("#", Try.success(5):RecoverWith(both :: any))).toBe(1)
		expect(rawequal(Try.failure("boom"):RecoverWith(both :: any), first)).toBe(true)
		expect(select("#", Try.failure("boom"):RecoverWith(partial))).toBe(1)
		expect(rawequal(Try.failure("boom"):RecoverWith(partial), first)).toBe(true)
	end)

	it("should reject an f that does not return a try", function()
		local toNumber = PartialFunction.new(function(_err: any)
			return true
		end, function(_err: any)
			return 0
		end)

		expect(function()
			Try.failure("boom"):RecoverWith(function(_err: any)
				return 0 :: any
			end)
		end).toThrow("Bad f result")
		expect(function()
			Try.failure("boom"):RecoverWith(toNumber :: any)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that returns nothing", function()
		local function nothing() end

		expect(function()
			Try.failure("boom"):RecoverWith(nothing :: any)
		end).toThrow("Bad f result")
	end)

	it("should reject an f that is neither a function nor a partial function", function()
		expect(function()
			Try.failure("boom"):RecoverWith(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.success(1):RecoverWith(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Try:Transform(ifSuccess, ifFailure)", function()
	it("should return the try ifSuccess makes of the value of a Success", function()
		local failureCalls = 0
		local result = Try.success(5):Transform(function(value: number)
			return Try.success(value + 1)
		end, function(_err: any)
			failureCalls += 1
			return Try.success(0)
		end)

		expect(result == Try.success(6)).toBe(true)
		expect(failureCalls).toBe(0)
	end)

	it("should return the try ifFailure makes of the error of a Failure", function()
		local successCalls = 0
		local result = Try.failure("boom"):Transform(function(value: number)
			successCalls += 1
			return Try.success(tostring(value))
		end, function(err: any)
			return Try.success("recovered from " .. err)
		end)

		expect(result == Try.success("recovered from boom")).toBe(true)
		expect(successCalls).toBe(0)
	end)

	it("should let either function fail", function()
		local fromSuccess = Try.success(5):Transform(function(_value: number)
			return Try.failure("rejected")
		end, function(_err: any)
			return Try.success(0)
		end)
		local fromFailure = Try.failure("boom"):Transform(function(_value: number)
			return Try.success(0)
		end, function(err: any)
			return Try.failure(err .. " again")
		end)

		expect(fromSuccess == Try.failure("rejected")).toBe(true)
		expect(fromFailure == Try.failure("boom again")).toBe(true)
	end)

	it("should return the try that was made itself", function()
		local made = Try.success(0)
		local function make(_held: any)
			return made
		end

		expect(rawequal(Try.success(5):Transform(make, make), made)).toBe(true)
		expect(rawequal(Try.failure("boom"):Transform(make, make), made)).toBe(true)
	end)

	it("should pass the held value or error itself", function()
		local held = {}
		local seen: { any } = {}
		local function record(value: any)
			table.insert(seen, value)
			return Try.success(0)
		end

		Try.success(held):Transform(record, record)
		Try.failure(held):Transform(record, record)
		Try.failure(nil):Transform(record, function(err: any)
			table.insert(seen, err == nil)
			return Try.success(0)
		end)

		expect(#seen).toBe(3)
		expect(rawequal(seen[1], held)).toBe(true)
		expect(rawequal(seen[2], held)).toBe(true)
		expect(seen[3]).toBe(true)
	end)

	it("should return a Failure of what ifSuccess threw without calling ifFailure", function()
		local failureCalls = 0
		local result = Try.success(5):Transform(function(_value: number)
			error("boom", 0)
		end, function(_err: any)
			failureCalls += 1
			return Try.success(0)
		end)

		expect(result == Try.failure("boom")).toBe(true)
		expect(failureCalls).toBe(0)
	end)

	it("should return a Failure of what ifFailure threw", function()
		local result = Try.failure("boom"):Transform(function(_value: number)
			return Try.success(0)
		end, function(_err: any)
			error("worse", 0)
		end)

		expect(result == Try.failure("worse")).toBe(true)
	end)

	it("should return exactly one value, the first try the function it calls returns", function()
		local first = Try.success(0)
		local function both(_held: any)
			return first, Try.success(1)
		end

		expect(select("#", Try.success(5):Transform(both :: any, both :: any))).toBe(1)
		expect(select("#", Try.failure("boom"):Transform(both :: any, both :: any))).toBe(1)
		expect(rawequal(Try.success(5):Transform(both :: any, both :: any), first)).toBe(true)
		expect(rawequal(Try.failure("boom"):Transform(both :: any, both :: any), first)).toBe(true)
	end)

	it("should reject a function that returns nothing", function()
		local function nothing() end
		local function make(_held: any)
			return Try.success(0)
		end

		expect(function()
			Try.success(5):Transform(nothing :: any, make)
		end).toThrow("Bad ifSuccess result")
		expect(function()
			Try.failure("boom"):Transform(make, nothing :: any)
		end).toThrow("Bad ifFailure result")
	end)

	it("should reject a function that does not return a try", function()
		expect(function()
			Try.success(5):Transform(function(value: number)
				return value :: any
			end, function(_err: any)
				return Try.success(0)
			end)
		end).toThrow("Bad ifSuccess result")
		expect(function()
			Try.failure("boom"):Transform(function(_value: number)
				return Try.success(0)
			end, function(err: any)
				return err :: any
			end)
		end).toThrow("Bad ifFailure result")
	end)

	it("should reject an ifSuccess or an ifFailure that is not a function", function()
		expect(function()
			Try.success(5):Transform(nil :: any, function(_err: any)
				return Try.success(0)
			end)
		end).toThrow("Bad ifSuccess")
		expect(function()
			Try.success(5):Transform(function(_value: number)
				return Try.success(0)
			end, nil :: any)
		end).toThrow("Bad ifFailure")
	end)
end)

describe("Try:Flatten()", function()
	it("should give the try that a Success holds", function()
		expect(Try.success(Try.success(1)):Flatten() == Try.success(1)).toBe(true)
		expect(Try.success(Try.failure("boom")):Flatten() == Try.failure("boom")).toBe(true)
	end)

	it("should return the inner try itself", function()
		local inner = Try.success(1)

		expect(rawequal(Try.success(inner):Flatten(), inner)).toBe(true)
	end)

	it("should return a Failure itself", function()
		local failure: any = Try.failure("boom")

		expect(rawequal(failure:Flatten(), failure)).toBe(true)
	end)

	it("should remove only one level of nesting", function()
		local nested = Try.success(Try.success(Try.success(1)))

		expect(nested:Flatten() == Try.success(Try.success(1))).toBe(true)
	end)

	it("should make Map followed by Flatten the same as FlatMap", function()
		expect(Try.success(8):Map(half):Flatten() == Try.success(8):FlatMap(half)).toBe(true)
		expect(Try.success(3):Map(half):Flatten() == Try.success(3):FlatMap(half)).toBe(true)
	end)

	it("should reject a Success that does not hold a try", function()
		expect(function()
			(Try.success(1) :: any):Flatten()
		end).toThrow("Bad nested try")
	end)
end)

describe("Try:ForEach(f)", function()
	it("should call f once with the value of a Success", function()
		local seen = {}
		Try.success(5):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 5 })
	end)

	it("should call f for a Success that holds nil", function()
		local calls = 0
		Try.success(nil):ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(1)
	end)

	it("should not call f for a Failure", function()
		local calls = 0
		Try.failure("boom"):ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should let an error thrown by f through", function()
		expect(function()
			Try.success(5):ForEach(function()
				error("boom")
			end)
		end).toThrow("boom")
	end)

	it("should return nothing", function()
		local function returnsValues(_value: number)
			return 1, 2
		end

		expect(select("#", Try.success(5):ForEach(returnsValues :: any))).toBe(0)
		expect(select("#", Try.failure("boom"):ForEach(returnsValues :: any))).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Try.success(5):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Try.failure("boom"):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Try:Fold(ifFailure, ifSuccess)", function()
	it("should apply ifSuccess to the value of a Success", function()
		local failureCalls = 0
		local result = Try.success(5):Fold(function(_err: any)
			failureCalls += 1
			return "failed"
		end, function(value: number)
			return "got " .. tostring(value)
		end)

		expect(result).toBe("got 5")
		expect(failureCalls).toBe(0)
	end)

	it("should apply ifFailure to the error of a Failure", function()
		local successCalls = 0
		local result = Try.failure("boom"):Fold(function(err: any)
			return "failed with " .. err
		end, function(value: number)
			successCalls += 1
			return "got " .. tostring(value)
		end)

		expect(result).toBe("failed with boom")
		expect(successCalls).toBe(0)
	end)

	it("should call ifFailure with what ifSuccess threw", function()
		local received
		local result = Try.success(5):Fold(function(err: any)
			received = err
			return "failed"
		end, function(_value: number): string
			error("boom", 0)
		end)

		expect(result).toBe("failed")
		expect(received).toBe("boom")
	end)

	it("should let an error thrown by ifFailure through", function()
		expect(function()
			Try.failure("boom"):Fold(function(_err: any): string
				error("worse")
			end, function(value: number)
				return tostring(value)
			end)
		end).toThrow("worse")
	end)

	it("should let an error thrown by ifFailure through after ifSuccess threw", function()
		expect(function()
			Try.success(5):Fold(function(err: any): string
				error("worse than " .. err, 0)
			end, function(_value: number): string
				error("boom", 0)
			end)
		end).toThrow("worse than boom")
	end)

	it("should return a false or a nil that ifSuccess returns without calling ifFailure", function()
		local failureCalls = 0
		local function onFailure(_err: any): any
			failureCalls += 1
			return "failed"
		end

		expect(Try.success(5):Fold(onFailure, function(_value: number): any
			return false
		end)).toBe(false)
		expect(Try.success(5):Fold(onFailure, function(_value: number): any
			return nil
		end)).toBeNil()
		expect(failureCalls).toBe(0)
	end)

	it("should pass the held error itself to ifFailure", function()
		local thrown = {}
		local seen: { any } = {}
		local function record(err: any): number
			table.insert(seen, err)
			return #seen
		end

		Try.failure(thrown):Fold(record, double)
		Try.success(5):Fold(record, function(_value: number): number
			error(thrown)
		end)

		expect(#seen).toBe(2)
		expect(rawequal(seen[1], thrown)).toBe(true)
		expect(rawequal(seen[2], thrown)).toBe(true)
		expect(Try.failure(nil):Fold(function(err: any)
			return err == nil
		end, function(_value: any)
			return false
		end)).toBe(true)
	end)

	it("should return only the first result of the function it calls", function()
		local function both(_value: any): (string, string)
			return "first", "second"
		end
		local function throw(_value: any): string
			error("boom", 0)
		end

		expect(select("#", Try.success(5):Fold(both, both))).toBe(1)
		expect(select("#", Try.failure("boom"):Fold(both, both))).toBe(1)
		expect(select("#", Try.success(5):Fold(both, throw))).toBe(1)
		expect(Try.failure("boom"):Fold(both, both)).toBe("first")
	end)

	it("should return exactly one value when the function it calls returns nothing", function()
		local function nothing() end
		local function throw(_value: any): string
			error("boom", 0)
		end

		expect(select("#", Try.success(5):Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(select("#", Try.failure("boom"):Fold(nothing :: any, nothing :: any))).toBe(1)
		expect(select("#", Try.success(5):Fold(nothing :: any, throw))).toBe(1)
		expect(Try.success(5):Fold(nothing :: any, nothing :: any)).toBeNil()
		expect(Try.failure("boom"):Fold(nothing :: any, nothing :: any)).toBeNil()
	end)

	it("should reject an ifFailure or an ifSuccess that is not a function", function()
		expect(function()
			Try.success(5):Fold(nil :: any, double)
		end).toThrow("Bad ifFailure")
		expect(function()
			Try.success(5):Fold(double, nil :: any)
		end).toThrow("Bad ifSuccess")
	end)
end)

describe("Try:Failed()", function()
	it("should turn a Failure into a Success of its error", function()
		local thrown = {}

		expect(Try.failure("boom"):Failed() == Try.success("boom")).toBe(true)
		expect(rawequal(Try.failure(thrown):Failed():Get(), thrown)).toBe(true)
	end)

	it("should turn a Success into a Failure that says so", function()
		local result = Try.success(5):Failed()

		expect(result:IsFailure()).toBe(true)
		expect(result == Try.failure("[Try.Failed] - Success.failed")).toBe(true)
	end)

	it("should turn a Failure that holds nil into a Success that holds nil", function()
		local result = Try.failure(nil):Failed()

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should not give the Failure back when it is applied twice", function()
		local result = Try.failure("boom"):Failed():Failed()

		expect(result == Try.failure("[Try.Failed] - Success.failed")).toBe(true)
	end)
end)

describe("Try:ToOption()", function()
	it("should turn a Success into a Some", function()
		expect((Try.success(5):ToOption() :: any) == Option.some(5)).toBe(true)
	end)

	it("should turn a Failure into None", function()
		expect(rawequal(Try.failure("boom"):ToOption(), Option.none())).toBe(true)
	end)

	it("should keep a nil or a false held by a Success", function()
		local option = Try.success(nil):ToOption()

		expect(option:IsDefined()).toBe(true)
		expect(option:Get()).toBeNil()
		expect((Try.success(false):ToOption() :: any) == Option.some(false)).toBe(true)
	end)

	it("should drop the error of a Failure that holds nil", function()
		expect(rawequal(Try.failure(nil):ToOption(), Option.none())).toBe(true)
	end)
end)

describe("Try:ToEither()", function()
	it("should turn a Success into a Right", function()
		expect((Try.success(5):ToEither() :: any) == Either.right(5)).toBe(true)
	end)

	it("should turn a Failure into a Left of its error", function()
		local thrown = {}

		expect((Try.failure("boom"):ToEither() :: any) == Either.left("boom")).toBe(true)
		expect(rawequal(Try.failure(thrown):ToEither():Merge(), thrown)).toBe(true)
	end)

	it("should keep a held nil", function()
		expect(Try.success(nil):ToEither():IsRight()).toBe(true)
		expect(Try.failure(nil):ToEither():IsLeft()).toBe(true)
	end)
end)

describe("Try equality", function()
	it("should compare by side and value", function()
		expect(Try.success(1) == Try.success(1)).toBe(true)
		expect(Try.success(1) == Try.success(2)).toBe(false)
		expect(Try.failure("a") == Try.failure("a")).toBe(true)
		expect(Try.failure("a") == Try.failure("b")).toBe(false)
	end)

	it("should support the ~= operator", function()
		expect(Try.success(1) ~= Try.success(2)).toBe(true)
		expect(Try.success(1) ~= Try.success(1)).toBe(false)
		expect(Try.failure("a") ~= Try.failure("a")).toBe(false)
		expect(Try.success("a") ~= Try.failure("a")).toBe(true)
	end)

	it("should equal itself", function()
		local success = Try.success(1)
		local failure = Try.failure("a")

		expect(success == success).toBe(true)
		expect(failure == failure).toBe(true)
		expect(success ~= success).toBe(false)
	end)

	it("should compare a try that Try.of made by what it holds", function()
		local function parse(text: string): number
			return tonumber(text) or error("not a number", 0)
		end

		expect(Try.of(parse, "12") == Try.success(12)).toBe(true)
		expect(Try.of(parse, "twelve") == Try.failure("not a number")).toBe(true)
		expect(Try.of(parse, "twelve") == Try.of(parse, "thirteen")).toBe(true)
	end)

	it("should tell a Success from a Failure that holds the same value", function()
		expect(Try.success("a") == Try.failure("a")).toBe(false)
		expect(Try.success(nil) == Try.failure(nil)).toBe(false)
	end)

	it("should compare held nils", function()
		expect(Try.success(nil) == Try.success(nil)).toBe(true)
		expect(Try.failure(nil) == Try.failure(nil)).toBe(true)
		expect((Try.success(nil) :: any) == Try.success(false)).toBe(false)
	end)

	it("should compare a held table by identity", function()
		local thrown = {}

		expect(Try.failure(thrown) == Try.failure(thrown)).toBe(true)
		expect(Try.failure({}) == Try.failure({})).toBe(false)
	end)

	it("should compare nested values", function()
		expect(Try.success(Try.failure("a")) == Try.success(Try.failure("a"))).toBe(true)
		expect(Try.success(Try.failure("a")) == Try.success(Try.failure("b"))).toBe(false)
		expect(Try.success(Option.some(1)) == Try.success(Option.some(1))).toBe(true)
		expect(Try.success(Tuple.new(1, 2)) == Try.success(Tuple.new(1, 2))).toBe(true)
	end)

	it("should not equal the value it holds or another class that holds it", function()
		expect((Try.success(1) :: any) == 1).toBe(false)
		expect((Try.success(1) :: any) == Option.some(1)).toBe(false)
		expect((Try.success(1) :: any) == Either.right(1)).toBe(false)
	end)

	it("should not equal another try that holds NaN", function()
		expect(Try.success(0 / 0) == Try.success(0 / 0)).toBe(false)
		expect(Try.failure(0 / 0) == Try.failure(0 / 0)).toBe(false)
	end)

	it("should equal itself even when it holds NaN", function()
		local success = Try.success(0 / 0)
		local failure = Try.failure(0 / 0)

		expect(success == success).toBe(true)
		expect(failure == failure).toBe(true)
		expect(success ~= success).toBe(false)
		expect(Try.success(success) == Try.success(success)).toBe(true)
		expect(Try.failure(failure) == Try.failure(failure)).toBe(true)
		expect(table.find({ success }, success)).toBe(1)
	end)

	it("should compare what two tries hold with == and not by identity", function()
		local NeverEqual = {}
		NeverEqual.__eq = function(_first: any, _second: any): boolean
			return false
		end
		local held = setmetatable({}, NeverEqual)
		local tuple = Tuple.new(0 / 0)

		expect(Try.success(held) == Try.success(held)).toBe(false)
		expect(Try.failure(held) == Try.failure(held)).toBe(false)
		expect(Try.success(tuple) == Try.success(tuple)).toBe(false)
		expect(Try.failure(tuple) == Try.failure(tuple)).toBe(false)
	end)

	it("should compare what two tries hold exactly once", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(_first: any, _second: any): boolean
			comparisons += 1
			return true
		end
		local first = setmetatable({}, Counted)
		local second = setmetatable({}, Counted)

		expect(Try.success(first) == Try.success(second)).toBe(true)
		expect(comparisons).toBe(1)
		expect(Try.failure(first) == Try.failure(second)).toBe(true)
		expect(comparisons).toBe(2)
		expect(Try.success(first) == Try.success(first)).toBe(true)
		expect(comparisons).toBe(3)
	end)

	it("should not compare what a try holds with itself or across the two sides", function()
		local comparisons = 0
		local Counted = {}
		Counted.__eq = function(_first: any, _second: any): boolean
			comparisons += 1
			return true
		end
		local held = setmetatable({}, Counted)
		local success = Try.success(held)
		local failure = Try.failure(held)

		expect(success == success).toBe(true)
		expect(failure == failure).toBe(true)
		expect(success == failure).toBe(false)
		expect(comparisons).toBe(0)
	end)

	it("should answer false when the metamethod is called with a value that is not a try", function()
		local class: any = Try

		expect(class.__eq(Try.success(1), 1)).toBe(false)
		expect(class.__eq(Try.success(1), nil)).toBe(false)
		expect(class.__eq(Try.success(1), { _isSuccess = true, _value = 1 })).toBe(false)
		expect(class.__eq(Try.success(1), Either.right(1))).toBe(false)
	end)
end)

describe("tostring(try)", function()
	it("should read like Scala", function()
		expect(tostring(Try.success(1))).toBe("Success(1)")
		expect(tostring(Try.failure("boom"))).toBe("Failure(boom)")
		expect(tostring(Try.success(Try.failure("boom")))).toBe("Success(Failure(boom))")
		expect(tostring(Try.success(Option.some(1)))).toBe("Success(Some(1))")
		expect(tostring(Try.success(nil))).toBe("Success(nil)")
		expect(tostring(Try.failure(nil))).toBe("Failure(nil)")
	end)

	it("should render a tuple in parentheses", function()
		expect(tostring(Try.success(Tuple.new(1, "a")))).toBe("Success((1, a))")
		expect(tostring(Try.failure(Tuple.new(1, "a")))).toBe("Failure((1, a))")
		expect(tostring(Try.success(Tuple.new()))).toBe("Success(())")
	end)

	it("should render a tuple inside a tuple in its own parentheses", function()
		expect(tostring(Try.success(Tuple.new(1, Tuple.new(2, 3))))).toBe("Success((1, (2, 3)))")
		expect(tostring(Try.failure(Tuple.new(Tuple.new(1, 2), 3)))).toBe("Failure(((1, 2), 3))")
		expect(tostring(Try.success(Try.success(Tuple.new(1, Tuple.new(2, 3)))))).toBe("Success(Success((1, (2, 3))))")
	end)

	it("should render a tuple that holds nil", function()
		expect(tostring(Try.success(Tuple.new(nil)))).toBe("Success((nil))")
		expect(tostring(Try.failure(Tuple.new(1, nil)))).toBe("Failure((1, nil))")
		expect(tostring(Try.success(Tuple.new(nil, Tuple.new())))).toBe("Success((nil, ()))")
	end)

	it("should render a try between an either and an option the way each of them renders", function()
		expect(tostring(Try.success(Either.right(Option.some(Tuple.new(1, Tuple.new(2, 3))))))).toBe(
			"Success(Right(Some((1, (2, 3)))))"
		)
		expect(tostring(Either.left(Try.failure(Option.some(Tuple.new(nil, Tuple.new())))))).toBe(
			"Left(Failure(Some((nil, ()))))"
		)
	end)

	it("should render false and text as they print", function()
		expect(tostring(Try.success(false))).toBe("Success(false)")
		expect(tostring(Try.success("a b"))).toBe("Success(a b)")
		expect(tostring(Try.failure("50%s"))).toBe("Failure(50%s)")
		expect(tostring(Try.success(Either.left("a")))).toBe("Success(Left(a))")
	end)

	it("should render the error exactly as Try.of caught it", function()
		local attempt = Try.of(function()
			error("boom")
		end)

		expect(tostring(attempt)).toBe(string.format("Failure(%s)", errorOf(attempt)))
	end)
end)

describe("Try as a collection", function()
	it("should have none of the members that make a value iterable", function()
		local class: any = Try

		expect(class.ToArray).toBeNil()
		expect(class.Size).toBeNil()
		expect(class.To).toBeNil()
		expect(class.__iter).toBeNil()
		expect(class.__len).toBeNil()
	end)

	it("should let a generic for loop walk the raw fields and give a length of 0", function()
		for _, attempt: any in { Try.success(5), Try.failure("boom") } do
			local walked = 0
			for key, value in attempt do
				walked += 1
				expect(type(key)).toBe("string")
				expect(value).toBe(rawget(attempt, key))
			end

			local raw = 0
			for _ in next, attempt do
				raw += 1
			end

			expect(walked).toBeGreaterThan(0)
			expect(walked).toBe(raw)
			expect(#attempt).toBe(0)
		end
	end)
end)
