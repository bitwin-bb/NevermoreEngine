--!strict
--[[
	@class PartialFunction.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local PartialFunction = require("PartialFunction")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function halve(value: number): number
	return value / 2
end

local function isPositive(value: number): boolean
	return value > 0
end

local function negate(value: number): number
	return -value
end

local function double(value: number): number
	return value * 2
end

local function isAboveTen(value: number): boolean
	return value > 10
end

local function fallbackToZero(_value: number): number
	return 0
end

local function halveAndMore(value: number): (number, string)
	return value / 2, "extra"
end

local function zeroAndMore(_value: number): (number, string)
	return 0, "extra"
end

local function nothing() end

local function unshowable(): any
	return setmetatable({}, {
		__tostring = function(): string
			error("tostring boom")
		end,
	})
end

local function nestedTooDeep(): any
	local nested: any = 0
	for _ = 1, 300 do
		nested = setmetatable({ inner = nested }, {
			__tostring = function(self: any): string
				return "[" .. tostring(self.inner) .. "]"
			end,
		})
	end

	return nested
end

describe("PartialFunction.new(isDefinedAt, apply)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should report where it is defined", function()
		expect(half:IsDefinedAt(4)).toBe(true)
		expect(half:IsDefinedAt(3)).toBe(false)
	end)

	it("should apply where it is defined", function()
		expect(half:Apply(8)).toBe(4)
	end)

	it("should error with a MatchError where it is not defined", function()
		expect(function()
			half:Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 3")
	end)

	it("should not call the body where it is not defined", function()
		local calls = 0
		local counted = PartialFunction.new(isEven, function(value: number)
			calls += 1
			return value
		end)

		expect(function()
			counted:Apply(3)
		end).toThrow()
		expect(counted:ApplyOrElse(3, fallbackToZero)).toBe(0)
		expect(calls).toBe(0)
	end)

	it("should treat any truthy domain result as defined", function()
		local matched = PartialFunction.new(function(text: string): any
			return string.match(text, "^%d+$")
		end, function(text: string)
			return tonumber(text)
		end)

		expect(matched:IsDefinedAt("12")).toBe(true)
		expect(matched:IsDefinedAt("ab")).toBe(false)
		expect(matched:Apply("12")).toBe(12)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(half :: any)).toBe(true)
	end)

	it("should reject bad arguments", function()
		expect(function()
			PartialFunction.new(nil :: any, halve)
		end).toThrow("Bad isDefinedAt")
		expect(function()
			PartialFunction.new(isEven, nil :: any)
		end).toThrow("Bad apply")
		expect(function()
			PartialFunction.new(isEven, halve, 5 :: any)
		end).toThrow("Bad applyOrElse")
	end)
end)

describe("PartialFunction.new(isDefinedAt, apply, applyOrElse)", function()
	it("should use the single step form for Apply and ApplyOrElse", function()
		local checks = 0
		local steps = 0
		local half = PartialFunction.new(
			function(value: number)
				checks += 1
				return isEven(value)
			end,
			halve,
			function(value: number, default: (value: number) -> number)
				steps += 1
				if isEven(value) then
					return halve(value)
				end

				return default(value)
			end
		)

		expect(half:Apply(8)).toBe(4)
		expect(half:ApplyOrElse(3, fallbackToZero)).toBe(0)
		expect(function()
			half:Apply(3)
		end).toThrow("MatchError")
		expect(steps).toBe(3)
		expect(checks).toBe(0)
	end)

	it("should pass the value and the default to the single step form, and nothing else", function()
		local arguments = -1
		local receivedValue
		local receivedDefault
		local stepped = PartialFunction.new(isEven, halve, function(...: any)
			arguments = select("#", ...)
			receivedValue, receivedDefault = ...
			return 0
		end)
		stepped:ApplyOrElse(3, fallbackToZero)

		expect(arguments).toBe(2)
		expect(receivedValue).toBe(3)
		expect(receivedDefault).toBe(fallbackToZero)
	end)
end)

describe("PartialFunction.fromFunction(f)", function()
	it("should be defined everywhere", function()
		local total = PartialFunction.fromFunction(negate)

		expect(total:IsDefinedAt(1)).toBe(true)
		expect(total:IsDefinedAt(-1)).toBe(true)
		expect(total:Apply(2)).toBe(-2)
	end)

	it("should return exactly one value, the first result of f", function()
		local total = PartialFunction.fromFunction(halveAndMore :: any)
		local silent = PartialFunction.fromFunction(nothing :: any)

		expect(select("#", total:Apply(8))).toBe(1)
		expect(select("#", silent:Apply(8))).toBe(1)
		expect(select("#", total:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", silent:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(total:Apply(8)).toBe(4)
		expect(silent:Apply(8)).toBeNil()
	end)

	it("should reject a value that is not a function", function()
		expect(function()
			PartialFunction.fromFunction(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("PartialFunction.empty()", function()
	it("should be defined nowhere", function()
		local empty = PartialFunction.empty()

		expect(empty:IsDefinedAt(1)).toBe(false)
		expect(empty:ApplyOrElse(1, fallbackToZero)).toBe(0)
		expect(function()
			empty:Apply(1)
		end).toThrow("MatchError")
	end)

	it("should show a tuple in a MatchError the way a collection shows it", function()
		local empty: any = PartialFunction.empty()

		expect(function()
			empty:Apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, (2, 3))")
		expect(function()
			empty._apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, (2, 3))")
	end)

	it("should name the type of a value that cannot be shown in a MatchError", function()
		local empty: any = PartialFunction.empty()

		expect(function()
			empty:Apply(unshowable())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
		expect(function()
			empty._apply(unshowable())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
	end)
end)

describe("PartialFunction.cond(value, partialFunction)", function()
	local isSmallEven = PartialFunction.new(isEven, function(value: number)
		return value < 10
	end)

	it("should be true only where defined and true", function()
		expect(PartialFunction.cond(4, isSmallEven)).toBe(true)
		expect(PartialFunction.cond(12, isSmallEven)).toBe(false)
		expect(PartialFunction.cond(3, isSmallEven)).toBe(false)
	end)

	it("should return exactly one boolean, whatever the partial function returns", function()
		local truthy = PartialFunction.new(isEven, function(_value: number): any
			return "yes", "extra"
		end)
		local silent = PartialFunction.new(isEven, nothing :: any)

		expect(select("#", PartialFunction.cond(4, truthy))).toBe(1)
		expect(select("#", PartialFunction.cond(4, silent))).toBe(1)
		expect(select("#", PartialFunction.cond(3, truthy))).toBe(1)
		expect(PartialFunction.cond(4, truthy)).toBe(true)
		expect(PartialFunction.cond(4, silent)).toBe(false)
		expect(PartialFunction.cond(3, truthy)).toBe(false)
	end)

	it("should reject a plain function", function()
		expect(function()
			PartialFunction.cond(4, isEven :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("PartialFunction.isPartialFunction(value)", function()
	it("should accept partial functions only", function()
		expect(PartialFunction.isPartialFunction(PartialFunction.empty())).toBe(true)
		expect(PartialFunction.isPartialFunction(halve)).toBe(false)
		expect(PartialFunction.isPartialFunction({})).toBe(false)
		expect(PartialFunction.isPartialFunction(nil)).toBe(false)
	end)
end)

describe("PartialFunction:IsDefinedAt(value)", function()
	it("should return exactly one boolean, whatever the domain check returns", function()
		local truthy = PartialFunction.new(function(_value: number): any
			return "yes", "extra"
		end, halve)
		local silent = PartialFunction.new(nothing :: any, halve)

		expect(select("#", truthy:IsDefinedAt(4))).toBe(1)
		expect(select("#", silent:IsDefinedAt(4))).toBe(1)
		expect(truthy:IsDefinedAt(4)).toBe(true)
		expect(silent:IsDefinedAt(4)).toBe(false)
	end)

	it("should pass exactly the value to the domain check, also when it is nil", function()
		local arguments = -1
		local counted = PartialFunction.new(function(...: any)
			arguments = select("#", ...)
			return true
		end, halve)
		counted:IsDefinedAt(nil :: any)

		expect(arguments).toBe(1)
	end)
end)

describe("PartialFunction:Apply(value)", function()
	it("should return exactly one value, the first result of the body", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local silent = PartialFunction.new(isEven, nothing :: any)

		expect(select("#", halfAndMore:Apply(8))).toBe(1)
		expect(select("#", silent:Apply(8))).toBe(1)
		expect(halfAndMore:Apply(8)).toBe(4)
		expect(silent:Apply(8)).toBeNil()
	end)

	it("should return exactly one value, the first result of the single step form", function()
		local stepped = PartialFunction.new(isEven, halve, halveAndMore :: any)
		local silent = PartialFunction.new(isEven, halve, nothing :: any)

		expect(select("#", stepped:Apply(8))).toBe(1)
		expect(select("#", silent:Apply(8))).toBe(1)
		expect(stepped:Apply(8)).toBe(4)
		expect(silent:Apply(8)).toBeNil()
	end)

	it("should pass exactly the value to the domain check and to the body, also when it is nil", function()
		local checkArguments = -1
		local bodyArguments = -1
		local counted = PartialFunction.new(function(...: any)
			checkArguments = select("#", ...)
			return true
		end, function(...: any)
			bodyArguments = select("#", ...)
			return 0
		end)
		counted:Apply(nil)

		expect(checkArguments).toBe(1)
		expect(bodyArguments).toBe(1)
	end)

	it("should show the value in a MatchError the way a collection shows it", function()
		local never = PartialFunction.new(function(_value: any)
			return false
		end, function(value: any)
			return value
		end)

		expect(function()
			never:Apply(Tuple.new(1, "a"))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, a)")
		expect(function()
			never:Apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, (2, 3))")
		expect(function()
			never:Apply(Tuple.new())
		end).toThrow("[PartialFunction.Apply] - MatchError: ()")
		expect(function()
			never:Apply(nil)
		end).toThrow("[PartialFunction.Apply] - MatchError: nil")
		expect(function()
			never:Apply("50% off")
		end).toThrow("[PartialFunction.Apply] - MatchError: 50% off")
	end)

	it("should name the type of a value that cannot be shown in a MatchError", function()
		local never = PartialFunction.new(function(_value: any)
			return false
		end, function(value: any)
			return value
		end)
		local stepped = PartialFunction.new(function(_value: any)
			return false
		end, function(value: any)
			return value
		end, function(value: any, default: (value: any) -> any)
			return default(value)
		end)

		expect(function()
			never:Apply(unshowable())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
		expect(function()
			never:Apply(nestedTooDeep())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
		expect(function()
			stepped:Apply(unshowable())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
		expect(function()
			never:OrElse(stepped):Apply(unshowable())
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
	end)

	it("should show the value in a MatchError of the single step form the same way", function()
		local never = PartialFunction.new(function(_value: any)
			return false
		end, function(value: any)
			return value
		end, function(value: any, default: (value: any) -> any)
			return default(value)
		end)

		expect(function()
			never:Apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, (2, 3))")
		expect(function()
			never:Apply(nil)
		end).toThrow("[PartialFunction.Apply] - MatchError: nil")
	end)
end)

describe("PartialFunction:ApplyOrElse(value, default)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should apply where defined", function()
		expect(half:ApplyOrElse(8, fallbackToZero)).toBe(4)
	end)

	it("should call the default with the value elsewhere", function()
		local received
		local result = half:ApplyOrElse(3, function(value: number)
			received = value
			return -1
		end)

		expect(result).toBe(-1)
		expect(received).toBe(3)
	end)

	it("should check the domain only once", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, halve)

		counted:ApplyOrElse(8, fallbackToZero)

		expect(checks).toBe(1)
	end)

	it("should return exactly one value, the first result of the body", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local silent = PartialFunction.new(isEven, nothing :: any)

		expect(select("#", halfAndMore:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", silent:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(halfAndMore:ApplyOrElse(8, fallbackToZero)).toBe(4)
		expect(silent:ApplyOrElse(8, fallbackToZero)).toBeNil()
	end)

	it("should return exactly one value, the first result of the default", function()
		expect(select("#", half:ApplyOrElse(3, zeroAndMore :: any))).toBe(1)
		expect(select("#", half:ApplyOrElse(3, nothing :: any))).toBe(1)
		expect(half:ApplyOrElse(3, zeroAndMore :: any)).toBe(0)
		expect(half:ApplyOrElse(3, nothing :: any)).toBeNil()
	end)

	it("should return exactly one value, the first result of the single step form", function()
		local stepped = PartialFunction.new(
			isEven,
			halve,
			function(value: number, default: (value: number) -> number): any
				if isEven(value) then
					return value / 2, "extra"
				end

				return default(value)
			end
		)
		local silent = PartialFunction.new(isEven, halve, nothing :: any)

		expect(select("#", stepped:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", stepped:ApplyOrElse(3, zeroAndMore :: any))).toBe(1)
		expect(select("#", stepped:ApplyOrElse(3, nothing :: any))).toBe(1)
		expect(select("#", silent:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(stepped:ApplyOrElse(8, fallbackToZero)).toBe(4)
		expect(stepped:ApplyOrElse(3, zeroAndMore :: any)).toBe(0)
		expect(silent:ApplyOrElse(8, fallbackToZero)).toBeNil()
	end)

	it("should pass exactly the value to the domain check, to the body and to the default", function()
		local checkArguments = -1
		local bodyArguments = -1
		local defaultArguments = -1
		local counted = PartialFunction.new(function(...: any)
			checkArguments = select("#", ...)
			return (...) ~= nil
		end, function(...: any)
			bodyArguments = select("#", ...)
			return 0
		end)
		counted:ApplyOrElse(8, fallbackToZero)

		expect(checkArguments).toBe(1)
		expect(bodyArguments).toBe(1)

		checkArguments = -1
		counted:ApplyOrElse(nil, function(...: any)
			defaultArguments = select("#", ...)
			return 0
		end)

		expect(checkArguments).toBe(1)
		expect(defaultArguments).toBe(1)
	end)

	it("should reject a default that is not a function", function()
		expect(function()
			half:ApplyOrElse(3, 0 :: any)
		end).toThrow("Bad default")
		expect(function()
			half:ApplyOrElse(8, nil :: any)
		end).toThrow("Bad default")
	end)
end)

describe("PartialFunction:OrElse(that)", function()
	local half = PartialFunction.new(isEven, halve)
	local negated = PartialFunction.new(isPositive, negate)
	local combined = half:OrElse(negated)

	it("should prefer the first function", function()
		expect(combined:Apply(4)).toBe(2)
	end)

	it("should fall back to the second function", function()
		expect(combined:Apply(3)).toBe(-3)
	end)

	it("should be defined where either is", function()
		expect(combined:IsDefinedAt(4)).toBe(true)
		expect(combined:IsDefinedAt(3)).toBe(true)
		expect(combined:IsDefinedAt(-3)).toBe(false)
	end)

	it("should reach the default when neither is defined", function()
		expect(combined:ApplyOrElse(-3, fallbackToZero)).toBe(0)
		expect(function()
			combined:Apply(-3)
		end).toThrow("MatchError")
	end)

	it("should return exactly one value from either function and from the default", function()
		local first = PartialFunction.new(isEven, halveAndMore :: any)
		local second = PartialFunction.new(isPositive, halveAndMore :: any)
		local either = first:OrElse(second)
		local silent = PartialFunction.new(isEven, nothing :: any)
			:OrElse(PartialFunction.new(isPositive, nothing :: any))

		expect(select("#", either:Apply(8))).toBe(1)
		expect(select("#", either:Apply(3))).toBe(1)
		expect(select("#", either:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", either:ApplyOrElse(3, fallbackToZero))).toBe(1)
		expect(select("#", either:ApplyOrElse(-3, zeroAndMore :: any))).toBe(1)
		expect(select("#", either:ApplyOrElse(-3, nothing :: any))).toBe(1)
		expect(select("#", silent:Apply(8))).toBe(1)
		expect(select("#", silent:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", silent:ApplyOrElse(3, fallbackToZero))).toBe(1)
		expect(either:ApplyOrElse(8, fallbackToZero)).toBe(4)
		expect(either:ApplyOrElse(3, fallbackToZero)).toBe(1.5)
		expect(either:ApplyOrElse(-3, zeroAndMore :: any)).toBe(0)
		expect(silent:ApplyOrElse(3, fallbackToZero)).toBeNil()
	end)

	it("should call the default once, with exactly the value, when neither is defined", function()
		local calls = 0
		local arguments = -1
		local received
		combined:ApplyOrElse(-3, function(...: any)
			calls += 1
			arguments = select("#", ...)
			received = ...
			return 0
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(1)
		expect(received).toBe(-3)
	end)

	it("should reject a plain function", function()
		expect(function()
			half:OrElse(negate :: any)
		end).toThrow("Bad that")
	end)

	it("should try the alternatives in order, each once, whatever the shape of the chain", function()
		local tried: { number } = {}
		local function alternative(index: number)
			return PartialFunction.new(function(value: number)
				table.insert(tried, index)
				return value == index
			end, function(value: number)
				return value * 10
			end)
		end
		local chain = alternative(1)
			:OrElse(alternative(2))
			:OrElse(alternative(3):OrElse(alternative(4):OrElse(alternative(5))))
			:OrElse(alternative(6))

		expect(chain:Apply(5)).toBe(50)
		expect(tried).toEqual({ 1, 2, 3, 4, 5 })
		table.clear(tried)
		expect(chain:ApplyOrElse(7, fallbackToZero)).toBe(0)
		expect(tried).toEqual({ 1, 2, 3, 4, 5, 6 })
		table.clear(tried)
		expect(chain:IsDefinedAt(4)).toBe(true)
		expect(tried).toEqual({ 1, 2, 3, 4 })
		table.clear(tried)
		expect(chain:IsDefinedAt(7)).toBe(false)
		expect(tried).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("should apply a chain of 30,000 alternatives built from the left without overflowing", function()
		local chain: any = PartialFunction.new(function(value: number)
			return value == 0
		end, function(_value: number)
			return "n0"
		end)
		for index = 1, 30000 do
			chain = chain:OrElse(PartialFunction.new(function(value: number)
				return value == index
			end, function(_value: number)
				return "n" .. index
			end))
		end

		expect(chain:Apply(30000)).toBe("n30000")
		expect(chain:Apply(0)).toBe("n0")
		expect(chain:ApplyOrElse(-1, function(_value: number)
			return "none"
		end)).toBe("none")
		expect(chain:IsDefinedAt(30000)).toBe(true)
		expect(chain:IsDefinedAt(-1)).toBe(false)
		expect(function()
			chain:Apply(-1)
		end).toThrow("[PartialFunction.Apply] - MatchError: -1")
	end)

	it("should apply a chain of 30,000 alternatives built from the right without overflowing", function()
		local chain: any = PartialFunction.new(function(value: number)
			return value == 30000
		end, function(_value: number)
			return "n30000"
		end)
		for index = 29999, 0, -1 do
			chain = PartialFunction.new(function(value: number)
				return value == index
			end, function(_value: number)
				return "n" .. index
			end):OrElse(chain)
		end

		expect(chain:Apply(30000)).toBe("n30000")
		expect(chain:Apply(0)).toBe("n0")
		expect(chain:ApplyOrElse(-1, function(_value: number)
			return "none"
		end)).toBe("none")
		expect(chain:IsDefinedAt(30000)).toBe(true)
		expect(chain:IsDefinedAt(-1)).toBe(false)
		expect(function()
			chain:Apply(-1)
		end).toThrow("[PartialFunction.Apply] - MatchError: -1")
	end)
end)

describe("PartialFunction:AndThen(f)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should pass the result to a function", function()
		local halfThenNegate = half:AndThen(negate)

		expect(halfThenNegate:Apply(8)).toBe(-4)
		expect(halfThenNegate:IsDefinedAt(3)).toBe(false)
		expect(halfThenNegate:ApplyOrElse(3, fallbackToZero)).toBe(0)
	end)

	it("should narrow the domain with a partial function", function()
		local quarter = half:AndThen(half)

		expect(quarter:IsDefinedAt(8)).toBe(true)
		expect(quarter:IsDefinedAt(6)).toBe(false)
		expect(quarter:IsDefinedAt(3)).toBe(false)
		expect(quarter:Apply(8)).toBe(2)
		expect(quarter:ApplyOrElse(6, fallbackToZero)).toBe(0)
		expect(function()
			quarter:Apply(6)
		end).toThrow("MatchError")
	end)

	it("should return exactly one value when f is a function", function()
		local halfThenMore = half:AndThen(halveAndMore :: any)
		local halfThenNothing = half:AndThen(nothing :: any)

		expect(select("#", halfThenMore:Apply(8))).toBe(1)
		expect(select("#", halfThenNothing:Apply(8))).toBe(1)
		expect(select("#", halfThenMore:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", halfThenNothing:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", halfThenMore:ApplyOrElse(3, zeroAndMore :: any))).toBe(1)
		expect(select("#", halfThenMore:ApplyOrElse(3, nothing :: any))).toBe(1)
		expect(halfThenMore:ApplyOrElse(8, fallbackToZero)).toBe(2)
		expect(halfThenNothing:ApplyOrElse(8, fallbackToZero)).toBeNil()
		expect(halfThenMore:ApplyOrElse(3, zeroAndMore :: any)).toBe(0)
	end)

	it("should return exactly one value when f is a partial function", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local quarter = halfAndMore:AndThen(halfAndMore)
		local silent = half:AndThen(PartialFunction.new(isEven, nothing :: any))

		expect(select("#", quarter:Apply(8))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(6, zeroAndMore :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(3, zeroAndMore :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(6, nothing :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(3, nothing :: any))).toBe(1)
		expect(select("#", silent:Apply(8))).toBe(1)
		expect(select("#", silent:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(quarter:ApplyOrElse(8, fallbackToZero)).toBe(2)
		expect(quarter:ApplyOrElse(6, zeroAndMore :: any)).toBe(0)
		expect(quarter:ApplyOrElse(3, zeroAndMore :: any)).toBe(0)
		expect(silent:ApplyOrElse(8, fallbackToZero)).toBeNil()
	end)

	it("should pass exactly the first result of this function to f", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local arguments = -1
		local received
		local counted = halfAndMore:AndThen(function(...: any)
			arguments = select("#", ...)
			received = ...
			return 0
		end)

		counted:Apply(8)
		expect(arguments).toBe(1)
		expect(received).toBe(4)

		arguments = -1
		counted:ApplyOrElse(12, fallbackToZero)
		expect(arguments).toBe(1)
		expect(received).toBe(6)
	end)

	it("should pass a nil result of this function to f", function()
		local arguments = -1
		local counted = PartialFunction.new(isEven, nothing :: any):AndThen(function(...: any)
			arguments = select("#", ...)
			return 0
		end)
		counted:Apply(8)

		expect(arguments).toBe(1)
	end)

	it("should call the default with exactly the value", function()
		local arguments = -1
		local received
		local function default(...: any)
			arguments = select("#", ...)
			received = ...
			return 0
		end

		half:AndThen(negate):ApplyOrElse(3, default)
		expect(arguments).toBe(1)
		expect(received).toBe(3)

		arguments = -1
		half:AndThen(half):ApplyOrElse(6, default)
		expect(arguments).toBe(1)
		expect(received).toBe(6)

		arguments = -1
		half:AndThen(half):ApplyOrElse(3, default)
		expect(arguments).toBe(1)
		expect(received).toBe(3)
	end)

	it("should show the value that was not matched in a MatchError", function()
		local calls = 0
		local doubled = PartialFunction.fromFunction(function(value: number)
			calls += 1
			return double(value)
		end)
		local big = PartialFunction.new(isAboveTen, negate)

		expect(function()
			doubled:AndThen(big):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 6")
		expect(calls).toBe(1)
		expect(function()
			half:AndThen(big):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 3")
		expect(function()
			half:AndThen(negate):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 3")
		expect(doubled:AndThen(big):Apply(6)).toBe(-12)
	end)

	it("should reject other values", function()
		expect(function()
			half:AndThen(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("PartialFunction:Compose(f)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should apply a function first", function()
		local halfOfLength = half:Compose(function(text: string)
			return #text
		end)

		expect(halfOfLength:IsDefinedAt("abcd")).toBe(true)
		expect(halfOfLength:IsDefinedAt("abc")).toBe(false)
		expect(halfOfLength:Apply("abcd")).toBe(2)
		expect(halfOfLength:ApplyOrElse("abc", function(_text: string)
			return -1
		end)).toBe(-1)
	end)

	it("should require both partial functions to be defined", function()
		local positiveNegated = PartialFunction.new(isPositive, negate)
		local composed = half:Compose(positiveNegated)

		expect(composed:IsDefinedAt(4)).toBe(true)
		expect(composed:IsDefinedAt(3)).toBe(false)
		expect(composed:IsDefinedAt(-4)).toBe(false)
		expect(composed:Apply(4)).toBe(-2)
		expect(composed:ApplyOrElse(3, fallbackToZero)).toBe(0)
		expect(composed:ApplyOrElse(-4, fallbackToZero)).toBe(0)
	end)

	it("should return exactly one value when f is a function", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local halfOfLength = halfAndMore:Compose(function(text: string)
			return #text
		end)
		local silent = PartialFunction.new(isEven, nothing :: any):Compose(function(text: string)
			return #text
		end)

		expect(select("#", halfOfLength:Apply("abcd"))).toBe(1)
		expect(select("#", halfOfLength:ApplyOrElse("abcd", fallbackToZero :: any))).toBe(1)
		expect(select("#", halfOfLength:ApplyOrElse("abc", zeroAndMore :: any))).toBe(1)
		expect(select("#", halfOfLength:ApplyOrElse("abc", nothing :: any))).toBe(1)
		expect(select("#", silent:Apply("abcd"))).toBe(1)
		expect(select("#", silent:ApplyOrElse("abcd", fallbackToZero :: any))).toBe(1)
		expect(halfOfLength:ApplyOrElse("abcd", fallbackToZero :: any)).toBe(2)
		expect(halfOfLength:ApplyOrElse("abc", zeroAndMore :: any)).toBe(0)
		expect(silent:ApplyOrElse("abcd", fallbackToZero :: any)).toBeNil()
	end)

	it("should return exactly one value when f is a partial function", function()
		local halfAndMore = PartialFunction.new(isEven, halveAndMore :: any)
		local quarter = halfAndMore:Compose(halfAndMore)

		expect(select("#", quarter:Apply(8))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(8, fallbackToZero))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(6, zeroAndMore :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(3, zeroAndMore :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(6, nothing :: any))).toBe(1)
		expect(select("#", quarter:ApplyOrElse(3, nothing :: any))).toBe(1)
		expect(quarter:ApplyOrElse(8, fallbackToZero)).toBe(2)
		expect(quarter:ApplyOrElse(6, zeroAndMore :: any)).toBe(0)
		expect(quarter:ApplyOrElse(3, zeroAndMore :: any)).toBe(0)
	end)

	it("should pass exactly the first result of f to this function", function()
		local checkArguments = -1
		local bodyArguments = -1
		local counted = PartialFunction.new(function(...: any)
			checkArguments = select("#", ...)
			return true
		end, function(...: any)
			bodyArguments = select("#", ...)
			return (...)
		end)
		local lengthAndMore = counted:Compose(function(text: string): any
			return #text, "extra"
		end)
		local silent = counted:Compose(nothing :: any)

		expect(lengthAndMore:IsDefinedAt("abcd")).toBe(true)
		expect(checkArguments).toBe(1)

		checkArguments = -1
		expect(lengthAndMore:Apply("abcd")).toBe(4)
		expect(checkArguments).toBe(1)
		expect(bodyArguments).toBe(1)

		checkArguments = -1
		expect(silent:IsDefinedAt("abcd")).toBe(true)
		expect(checkArguments).toBe(1)

		checkArguments = -1
		bodyArguments = -1
		expect(silent:Apply("abcd")).toBeNil()
		expect(checkArguments).toBe(1)
		expect(bodyArguments).toBe(1)
	end)

	it("should pass exactly the value to f and to the default", function()
		local arguments = -1
		local defaultArguments = -1
		local received
		local halfOfLength = half:Compose(function(...: any)
			arguments = select("#", ...)
			return #(...)
		end)
		halfOfLength:ApplyOrElse("abc", function(...: any)
			defaultArguments = select("#", ...)
			received = ...
			return 0
		end)

		expect(arguments).toBe(1)
		expect(defaultArguments).toBe(1)
		expect(received).toBe("abc")
	end)

	it("should call the default with exactly the value when f is a partial function", function()
		local arguments = -1
		local received
		local function default(...: any)
			arguments = select("#", ...)
			received = ...
			return 0
		end
		local composed = half:Compose(PartialFunction.new(isPositive, negate))

		composed:ApplyOrElse(-4, default)
		expect(arguments).toBe(1)
		expect(received).toBe(-4)

		arguments = -1
		composed:ApplyOrElse(3, default)
		expect(arguments).toBe(1)
		expect(received).toBe(3)
	end)

	it("should show the value that was not matched in a MatchError", function()
		local calls = 0
		local function countedDouble(value: number): number
			calls += 1
			return double(value)
		end
		local big = PartialFunction.new(isAboveTen, negate)

		expect(function()
			big:Compose(countedDouble):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 6")
		expect(calls).toBe(1)
		expect(function()
			big:Compose(PartialFunction.fromFunction(countedDouble)):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 6")
		expect(calls).toBe(2)
		expect(function()
			big:Compose(half):Apply(3)
		end).toThrow("[PartialFunction.Apply] - MatchError: 3")
		expect(function()
			big:Compose(half):Apply(8)
		end).toThrow("[PartialFunction.Apply] - MatchError: 4")
		expect(big:Compose(half):Apply(24)).toBe(-12)
	end)

	it("should reject other values", function()
		expect(function()
			half:Compose(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("PartialFunction:RunWith(action)", function()
	local half = PartialFunction.new(isEven, halve)

	it("should run the action only where defined", function()
		local seen = {}
		local run = half:RunWith(function(result: number)
			table.insert(seen, result)
		end)

		expect(run(8)).toBe(true)
		expect(run(3)).toBe(false)
		expect(seen).toEqual({ 4 })
	end)

	it("should return exactly one boolean, whatever the action returns", function()
		local run = half:RunWith(halveAndMore :: any)

		expect(select("#", run(8))).toBe(1)
		expect(select("#", run(3))).toBe(1)
		expect(run(8)).toBe(true)
		expect(run(3)).toBe(false)
	end)

	it("should pass exactly the first result of the function to the action", function()
		local arguments = -1
		local received
		local run = PartialFunction.new(isEven, halveAndMore :: any):RunWith(function(...: any)
			arguments = select("#", ...)
			received = ...
		end)

		expect(run(8)).toBe(true)
		expect(arguments).toBe(1)
		expect(received).toBe(4)
	end)

	it("should run the action for a nil result", function()
		local arguments = -1
		local run = PartialFunction.new(isEven, nothing :: any):RunWith(function(...: any)
			arguments = select("#", ...)
		end)

		expect(run(8)).toBe(true)
		expect(arguments).toBe(1)
	end)

	it("should reject an action that is not a function", function()
		expect(function()
			half:RunWith(5 :: any)
		end).toThrow("Bad action")
	end)
end)

describe("PartialFunction as a collection", function()
	it("should have none of the members that make a value iterable", function()
		local class: any = PartialFunction

		expect(class.ToArray).toBeNil()
		expect(class.Size).toBeNil()
		expect(class.To).toBeNil()
		expect(class.__iter).toBeNil()
		expect(class.__len).toBeNil()
	end)
end)

describe("tostring(partialFunction)", function()
	it("should read like Scala", function()
		expect(tostring(PartialFunction.empty())).toBe("<function1>")
	end)
end)
