--!strict
--[[
	@class Lazy.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Lazy = require("Lazy")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function double(value: number): number
	return value * 2
end

local function increment(value: number): number
	return value + 1
end

local function yieldUnlessIn(thread: thread): ()
	if coroutine.running() ~= thread then
		coroutine.yield()
	end
end

describe("Lazy.new(thunk)", function()
	it("should not run the thunk", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return 5
		end)

		expect(calls).toBe(0)
		expect(lazy:IsEvaluated()).toBe(false)
	end)

	it("should compute the value when it is read", function()
		local lazy = Lazy.new(function()
			return 5
		end)

		expect(lazy:Get()).toBe(5)
	end)

	it("should make a separate lazy value on every call", function()
		local calls = 0
		local function thunk(): number
			calls += 1
			return calls
		end
		local first = Lazy.new(thunk)
		local second = Lazy.new(thunk)

		expect(rawequal(first, second)).toBe(false)
		expect(first:Get()).toBe(1)
		expect(second:Get()).toBe(2)
		expect(first:Get()).toBe(1)
	end)

	it("should reject a thunk that is not a function", function()
		expect(function()
			Lazy.new(5 :: any)
		end).toThrow("Bad thunk")
		expect(function()
			Lazy.new(nil :: any)
		end).toThrow("Bad thunk")
		expect(function()
			Lazy.new(Lazy.evaluated(5) :: any)
		end).toThrow("Bad thunk")
	end)
end)

describe("Lazy.evaluated(value)", function()
	it("should hold the value", function()
		local lazy = Lazy.evaluated(5)

		expect(lazy:IsEvaluated()).toBe(true)
		expect(lazy:Get()).toBe(5)
	end)

	it("should hold nil", function()
		local lazy = Lazy.evaluated(nil)

		expect(lazy:IsEvaluated()).toBe(true)
		expect(lazy:Get()).toBeNil()
	end)

	it("should hold false", function()
		local lazy = Lazy.evaluated(false)

		expect(lazy:IsEvaluated()).toBe(true)
		expect(lazy:Get()).toBe(false)
	end)

	it("should hold a function without calling it", function()
		local calls = 0
		local function callback(): number
			calls += 1
			return 5
		end
		local lazy = Lazy.evaluated(callback)

		expect(rawequal(lazy:Get(), callback)).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return the same object every time", function()
		local value = {}
		local lazy = Lazy.evaluated(value)

		expect(rawequal(lazy:Get(), value)).toBe(true)
		expect(rawequal(lazy:Get(), value)).toBe(true)
	end)
end)

describe("Lazy.isLazy(value)", function()
	it("should accept lazy values", function()
		expect(Lazy.isLazy(Lazy.new(function()
			return 1
		end))).toBe(true)
		expect(Lazy.isLazy(Lazy.evaluated(1))).toBe(true)
		expect(Lazy.isLazy(Lazy.evaluated(1):Map(double))).toBe(true)
	end)

	it("should reject other values", function()
		expect(Lazy.isLazy(nil)).toBe(false)
		expect(Lazy.isLazy(1)).toBe(false)
		expect(Lazy.isLazy(true)).toBe(false)
		expect(Lazy.isLazy("Lazy")).toBe(false)
		expect(Lazy.isLazy({})).toBe(false)
		expect(Lazy.isLazy(function()
			return 1
		end)).toBe(false)
		expect(Lazy.isLazy({ _value = 1 })).toBe(false)
		expect(Lazy.isLazy(Tuple.new(1))).toBe(false)
	end)

	it("should not compute the value", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return 5
		end)

		expect(Lazy.isLazy(lazy)).toBe(true)
		expect(calls).toBe(0)
	end)
end)

describe("Lazy.ClassName", function()
	it("should name the class", function()
		expect(Lazy.ClassName).toBe("Lazy")
		expect(Lazy.evaluated(1).ClassName).toBe("Lazy")
	end)
end)

describe("Lazy:Get()", function()
	it("should run the thunk once and remember the value", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return calls * 10
		end)

		expect(lazy:Get()).toBe(10)
		expect(lazy:Get()).toBe(10)
		expect(lazy:Get()).toBe(10)
		expect(calls).toBe(1)
	end)

	it("should return the same object every time", function()
		local lazy = Lazy.new(function()
			return {}
		end)

		expect(rawequal(lazy:Get(), lazy:Get())).toBe(true)
	end)

	it("should remember nil", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return nil
		end)

		expect(lazy:Get()).toBeNil()
		expect(lazy:Get()).toBeNil()
		expect(lazy:IsEvaluated()).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should remember false", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return false
		end)

		expect(lazy:Get()).toBe(false)
		expect(lazy:Get()).toBe(false)
		expect(calls).toBe(1)
	end)

	it("should call the thunk without arguments", function()
		local count
		local lazy = Lazy.new(function(...: any)
			count = select("#", ...)
			return 5
		end)

		expect(lazy:Get()).toBe(5)
		expect(count).toBe(0)
	end)

	it("should keep only the first value the thunk returns", function()
		local lazy = Lazy.new((function()
			return 1, 2, 3
		end) :: any)

		expect(select("#", lazy:Get())).toBe(1)
		expect(lazy:Get()).toBe(1)
		expect(select("#", lazy:Get())).toBe(1)
	end)

	it("should hold nil when the thunk returns nothing", function()
		local calls = 0
		local lazy = Lazy.new((function()
			calls += 1
		end) :: any)

		expect(select("#", lazy:Get())).toBe(1)
		expect(lazy:Get()).toBeNil()
		expect(lazy:IsEvaluated()).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should let go of the thunk once the value is computed", function()
		local lazy = Lazy.new(function()
			return 5
		end)
		local mapped = lazy:Map(double)

		expect((lazy :: any)._thunk).toBeDefined()
		expect((mapped :: any)._thunk).toBeDefined()
		expect((mapped :: any)._source).toBeDefined()

		mapped:Get()

		expect((lazy :: any)._thunk).toBeNil()
		expect((mapped :: any)._thunk).toBeNil()
		expect((mapped :: any)._source).toBeNil()
		expect((Lazy.evaluated(5) :: any)._thunk).toBeNil()
	end)

	it("should let go of the thread that computed the value", function()
		local during
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			during = (lazy :: any)._evaluatingThread
			return 5
		end)

		lazy:Get()

		expect(during).toBe(coroutine.running())
		expect((lazy :: any)._evaluatingThread).toBeNil()
	end)

	it("should let a thunk read other lazy values", function()
		local calls = 0
		local base = Lazy.new(function()
			calls += 1
			return 2
		end)
		local sum = Lazy.new(function()
			return base:Get() + base:Get()
		end)

		expect(sum:Get()).toBe(4)
		expect(base:IsEvaluated()).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should remember nothing and stay readable when thunks read each other too deep", function()
		local lazies: { Lazy.Lazy<number> } = {}
		lazies[1] = Lazy.new(function()
			return 1
		end)
		for index = 2, 50000 do
			local below = lazies[index - 1]
			lazies[index] = Lazy.new(function()
				return below:Get() + 1
			end)
		end

		local ok, message = pcall(function()
			return lazies[50000]:Get()
		end)

		expect(ok).toBe(false)
		expect(tostring(message)).toContain("stack overflow")
		expect(lazies[50000]:IsEvaluated()).toBe(false)

		for index = 1, 50000 do
			lazies[index]:Get()
		end

		expect(lazies[50000]:IsEvaluated()).toBe(true)
		expect(lazies[50000]:Get()).toBe(50000)
	end)

	it("should not flatten a lazy value that the thunk returns", function()
		local inner = Lazy.new(function()
			return 5
		end)
		local outer = Lazy.new(function()
			return inner
		end)

		expect(rawequal(outer:Get(), inner)).toBe(true)
		expect(inner:IsEvaluated()).toBe(false)
	end)

	it("should pass on an error from the thunk", function()
		local lazy = Lazy.new(function(): number
			error("boom")
		end)

		expect(function()
			lazy:Get()
		end).toThrow("boom")
	end)

	it("should pass on the error exactly as it was thrown", function()
		local problem = { code = 404 }
		local failing = Lazy.new(function(): number
			error(problem)
		end)
		local plain = Lazy.new(function(): number
			error("boom", 0)
		end)
		local empty = Lazy.new(function(): number
			error(nil)
		end)

		local failingOk, failingError = pcall(function()
			return failing:Get()
		end)
		local plainOk, plainError = pcall(function()
			return plain:Get()
		end)
		local emptyOk, emptyError = pcall(function()
			return empty:Get()
		end)

		expect(failingOk).toBe(false)
		expect(rawequal(failingError, problem)).toBe(true)
		expect(plainOk).toBe(false)
		expect(plainError).toBe("boom")
		expect(emptyOk).toBe(false)
		expect(emptyError).toBeNil()
		expect(empty:IsEvaluated()).toBe(false)
	end)

	it("should remember nothing when the thunk errors", function()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			error("boom")
		end)

		expect(function()
			lazy:Get()
		end).toThrow("boom")
		expect(lazy:IsEvaluated()).toBe(false)
		expect(function()
			lazy:Get()
		end).toThrow("boom")
		expect(calls).toBe(2)
	end)

	it("should remember the value of the first attempt that succeeds", function()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			if calls < 3 then
				error("boom")
			end

			return calls
		end)

		expect(function()
			lazy:Get()
		end).toThrow("boom")
		expect(function()
			lazy:Get()
		end).toThrow("boom")
		expect(lazy:Get()).toBe(3)
		expect(lazy:Get()).toBe(3)
		expect(lazy:IsEvaluated()).toBe(true)
		expect(calls).toBe(3)
	end)

	it("should error when the thunk reads the value it is computing", function()
		local calls = 0
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			calls += 1
			return lazy:Get() + 1
		end)

		expect(function()
			lazy:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(lazy:IsEvaluated()).toBe(false)
		expect(calls).toBe(1)
	end)

	it("should error when two lazy values read each other", function()
		local first: Lazy.Lazy<number>
		local second = Lazy.new(function(): number
			return first:Get() + 1
		end)
		first = Lazy.new(function(): number
			return second:Get() + 1
		end)

		expect(function()
			first:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(first:IsEvaluated()).toBe(false)
		expect(second:IsEvaluated()).toBe(false)
		expect(function()
			second:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
	end)

	it("should error when a coroutine started by the thunk reads the value", function()
		local ok, message
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			ok, message = coroutine.resume(coroutine.create(function()
				return lazy:Get()
			end))

			return 5
		end)

		expect(lazy:Get()).toBe(5)
		expect(ok).toBe(false)
		expect(message).toContain("[Lazy.Get] - recursive evaluation")
	end)

	it("should run the thunk again after a recursive read", function()
		local calls = 0
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			calls += 1
			if calls == 1 then
				return lazy:Get()
			end

			return 5
		end)

		expect(function()
			lazy:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(lazy:Get()).toBe(5)
		expect(calls).toBe(2)
	end)

	it("should keep computing when the thunk catches its own recursive read", function()
		local caught = false
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			caught = not pcall(function()
				return lazy:Get()
			end)

			return 5
		end)

		expect(lazy:Get()).toBe(5)
		expect(caught).toBe(true)
		expect(lazy:IsEvaluated()).toBe(true)
	end)

	it("should yield with a thunk that yields", function()
		local testThread = coroutine.running()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			if coroutine.running() == testThread then
				return -1
			end

			return (coroutine.yield("waiting"))
		end)
		local thread = coroutine.create(function()
			return lazy:Get()
		end)

		local started, yielded = coroutine.resume(thread)

		expect(started).toBe(true)
		expect(yielded).toBe("waiting")
		expect(coroutine.status(thread)).toBe("suspended")
		expect(lazy:IsEvaluated()).toBe(false)

		local finished, value = coroutine.resume(thread, 5)

		expect(finished).toBe(true)
		expect(value).toBe(5)
		expect(coroutine.status(thread)).toBe("dead")
		expect(lazy:IsEvaluated()).toBe(true)
		expect(lazy:Get()).toBe(5)
		expect(calls).toBe(1)
	end)

	it("should error when another thread reads the value while the thunk is suspended", function()
		local testThread = coroutine.running()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			yieldUnlessIn(testThread)

			return 5
		end)
		local thread = coroutine.create(function()
			return lazy:Get()
		end)
		coroutine.resume(thread)

		expect(function()
			lazy:Get()
		end).toThrow("[Lazy.Get] - concurrent evaluation")
		expect(lazy:IsEvaluated()).toBe(false)

		local finished, value = coroutine.resume(thread)

		expect(finished).toBe(true)
		expect(value).toBe(5)
		expect(lazy:Get()).toBe(5)
		expect(calls).toBe(1)
	end)

	it("should run the thunk again when the thread that was computing it was closed", function()
		local testThread = coroutine.running()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			yieldUnlessIn(testThread)

			return calls
		end)
		local thread = coroutine.create(function()
			return lazy:Get()
		end)
		coroutine.resume(thread)
		coroutine.close(thread)

		expect(coroutine.status(thread)).toBe("dead")
		expect(lazy:IsEvaluated()).toBe(false)
		expect(lazy:Get()).toBe(2)
		expect(lazy:Get()).toBe(2)
		expect(calls).toBe(2)
	end)

	it("should remember nothing when the thunk errors after it yielded", function()
		local testThread = coroutine.running()
		local calls = 0
		local lazy = Lazy.new(function(): number
			calls += 1
			if calls == 1 then
				yieldUnlessIn(testThread)
				error("boom")
			end

			return calls
		end)
		local thread = coroutine.create(function()
			return lazy:Get()
		end)
		coroutine.resume(thread)

		local finished, message = coroutine.resume(thread)

		expect(finished).toBe(false)
		expect(message).toContain("boom")
		expect(lazy:IsEvaluated()).toBe(false)
		expect(lazy:Get()).toBe(2)
		expect(calls).toBe(2)
	end)
end)

describe("Lazy:IsEvaluated()", function()
	it("should be false until the value is read", function()
		local lazy = Lazy.new(function()
			return 5
		end)

		expect(lazy:IsEvaluated()).toBe(false)
		lazy:Get()
		expect(lazy:IsEvaluated()).toBe(true)
	end)

	it("should not run the thunk", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return 5
		end)

		lazy:IsEvaluated()
		lazy:IsEvaluated()

		expect(calls).toBe(0)
	end)

	it("should be false while the thunk is running", function()
		local during
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			during = lazy:IsEvaluated()
			return 5
		end)

		lazy:Get()

		expect(during).toBe(false)
		expect(lazy:IsEvaluated()).toBe(true)
	end)

	it("should be false after the thunk errored", function()
		local lazy = Lazy.new(function(): number
			error("boom")
		end)

		pcall(function()
			return lazy:Get()
		end)

		expect(lazy:IsEvaluated()).toBe(false)
	end)
end)

describe("Lazy:Map(f)", function()
	it("should apply f to the value", function()
		expect(Lazy.evaluated(2):Map(double):Get()).toBe(4)
	end)

	it("should not run anything until the result is read", function()
		local thunkCalls = 0
		local mapCalls = 0
		local lazy = Lazy.new(function()
			thunkCalls += 1
			return 2
		end)
		local mapped = lazy:Map(function(value: number)
			mapCalls += 1
			return value * 2
		end)

		expect(thunkCalls).toBe(0)
		expect(mapCalls).toBe(0)
		expect(lazy:IsEvaluated()).toBe(false)
		expect(mapped:IsEvaluated()).toBe(false)
	end)

	it("should compute the value and apply f only once", function()
		local thunkCalls = 0
		local mapCalls = 0
		local lazy = Lazy.new(function()
			thunkCalls += 1
			return 2
		end)
		local mapped = lazy:Map(function(value: number)
			mapCalls += 1
			return value * 2
		end)

		expect(mapped:Get()).toBe(4)
		expect(mapped:Get()).toBe(4)
		expect(lazy:IsEvaluated()).toBe(true)
		expect(mapped:IsEvaluated()).toBe(true)
		expect(thunkCalls).toBe(1)
		expect(mapCalls).toBe(1)
	end)

	it("should wait for the result to be read even when the value is already computed", function()
		local calls = 0
		local mapped = Lazy.evaluated(2):Map(function(value: number)
			calls += 1
			return value * 2
		end)

		expect(calls).toBe(0)
		expect(mapped:IsEvaluated()).toBe(false)
		expect(mapped:Get()).toBe(4)
		expect(calls).toBe(1)
	end)

	it("should pass f the value and nothing else", function()
		local count
		local mapped = Lazy.evaluated(2):Map(function(...: number)
			count = select("#", ...)
			return (...)
		end)

		expect(mapped:Get()).toBe(2)
		expect(count).toBe(1)
	end)

	it("should keep only the first value f returns", function()
		local mapped = Lazy.evaluated(1):Map((function(value: number)
			return value + 1, "extra"
		end) :: any)

		expect(select("#", mapped:Get())).toBe(1)
		expect(mapped:Get()).toBe(2)
		expect(select("#", mapped:Get())).toBe(1)
	end)

	it("should leave the original unchanged", function()
		local lazy = Lazy.evaluated(2)
		local mapped = lazy:Map(double)

		expect(rawequal(mapped, lazy)).toBe(false)
		expect(mapped:Get()).toBe(4)
		expect(lazy:Get()).toBe(2)
	end)

	it("should keep a nil result", function()
		local calls = 0
		local mapped = Lazy.evaluated(2):Map(function(_value: number)
			calls += 1
			return nil
		end)

		expect(mapped:Get()).toBeNil()
		expect(mapped:Get()).toBeNil()
		expect(mapped:IsEvaluated()).toBe(true)
		expect(calls).toBe(1)
	end)

	it("should pass a nil value on to f", function()
		local count
		local mapped = Lazy.evaluated(2)
			:Map(function(_value: number)
				return nil
			end)
			:Map(function(...: any)
				count = select("#", ...)
				return (...) == nil
			end)

		expect(mapped:Get()).toBe(true)
		expect(count).toBe(1)
	end)

	it("should not flatten a lazy value that f returns", function()
		local inner = Lazy.new(function()
			return 5
		end)
		local mapped = Lazy.evaluated(2):Map(function(_value: number)
			return inner
		end)

		expect(rawequal(mapped:Get(), inner)).toBe(true)
		expect(inner:IsEvaluated()).toBe(false)
	end)

	it("should apply f again after it errored, without computing the value again", function()
		local thunkCalls = 0
		local mapCalls = 0
		local lazy = Lazy.new(function()
			thunkCalls += 1
			return 2
		end)
		local mapped = lazy:Map(function(value: number)
			mapCalls += 1
			if mapCalls == 1 then
				error("boom")
			end

			return value * 2
		end)

		expect(function()
			mapped:Get()
		end).toThrow("boom")
		expect(mapped:IsEvaluated()).toBe(false)
		expect(lazy:IsEvaluated()).toBe(true)
		expect(mapped:Get()).toBe(4)
		expect(thunkCalls).toBe(1)
		expect(mapCalls).toBe(2)
	end)

	it("should pass on an error from the thunk without calling f", function()
		local thunkCalls = 0
		local mapCalls = 0
		local lazy = Lazy.new(function(): number
			thunkCalls += 1
			if thunkCalls == 1 then
				error("boom")
			end

			return 2
		end)
		local mapped = lazy:Map(function(value: number)
			mapCalls += 1
			return value * 2
		end)

		expect(function()
			mapped:Get()
		end).toThrow("boom")
		expect(mapCalls).toBe(0)
		expect(mapped:IsEvaluated()).toBe(false)
		expect(mapped:Get()).toBe(4)
		expect(thunkCalls).toBe(2)
		expect(mapCalls).toBe(1)
	end)

	it("should satisfy the functor laws", function()
		local lazy = Lazy.evaluated(3)
		local identity = lazy:Map(function(value: number)
			return value
		end)
		local composed = lazy:Map(function(value: number)
			return increment(double(value))
		end)

		expect(identity:Get()).toBe(lazy:Get())
		expect(lazy:Map(double):Map(increment):Get()).toBe(composed:Get())
	end)

	it("should compute every result of a chain once, from its start", function()
		local order = {}
		local base = Lazy.new(function()
			table.insert(order, "thunk")
			return 1
		end)
		local first = base:Map(function(value: number)
			table.insert(order, "first")
			return value + 1
		end)
		local second = first:Map(function(value: number)
			table.insert(order, "second")
			return value * 10
		end)
		local third = second:Map(function(value: number)
			table.insert(order, "third")
			return value + 5
		end)

		expect(third:Get()).toBe(25)
		expect(order).toEqual({ "thunk", "first", "second", "third" })
		expect(base:IsEvaluated()).toBe(true)
		expect(first:IsEvaluated()).toBe(true)
		expect(second:IsEvaluated()).toBe(true)
		expect(first:Get()).toBe(2)
		expect(second:Get()).toBe(20)
		expect(third:Get()).toBe(25)
		expect(order).toEqual({ "thunk", "first", "second", "third" })
	end)

	it("should continue a chain from the last result that is computed", function()
		local calls = 0
		local function countedIncrement(value: number): number
			calls += 1
			return value + 1
		end
		local first = Lazy.evaluated(1):Map(countedIncrement)
		local second = first:Map(countedIncrement)
		local third = second:Map(countedIncrement)

		expect(first:Get()).toBe(2)
		expect(calls).toBe(1)
		expect(second:IsEvaluated()).toBe(false)
		expect(third:Get()).toBe(4)
		expect(calls).toBe(3)
	end)

	it("should remember the results below the one whose f errored", function()
		local firstCalls = 0
		local secondCalls = 0
		local thirdCalls = 0
		local first = Lazy.evaluated(1):Map(function(value: number)
			firstCalls += 1
			return value + 1
		end)
		local second = first:Map(function(value: number)
			secondCalls += 1
			if secondCalls == 1 then
				error("boom")
			end

			return value * 10
		end)
		local third = second:Map(function(value: number)
			thirdCalls += 1
			return value + 5
		end)

		expect(function()
			third:Get()
		end).toThrow("boom")
		expect(first:IsEvaluated()).toBe(true)
		expect(second:IsEvaluated()).toBe(false)
		expect(third:IsEvaluated()).toBe(false)
		expect(thirdCalls).toBe(0)
		expect(third:Get()).toBe(25)
		expect(firstCalls).toBe(1)
		expect(secondCalls).toBe(2)
		expect(thirdCalls).toBe(1)
	end)

	it("should compute a value that two results share only once", function()
		local calls = 0
		local base = Lazy.new(function()
			calls += 1
			return 2
		end)
		local doubled = base:Map(double)
		local incremented = base:Map(increment)

		expect(doubled:Get()).toBe(4)
		expect(incremented:Get()).toBe(3)
		expect(calls).toBe(1)
	end)

	it("should compute a chain of 30,000 results without overflowing the stack", function()
		local lazy = Lazy.new(function()
			return 0
		end)
		for _ = 1, 30000 do
			lazy = lazy:Map(increment)
		end

		expect(lazy:Get()).toBe(30000)
	end)

	it("should error when f reads the result it is computing", function()
		local mapped: Lazy.Lazy<number>
		mapped = Lazy.evaluated(2):Map(function(value: number)
			return value + mapped:Get()
		end)

		expect(function()
			mapped:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(mapped:IsEvaluated()).toBe(false)
	end)

	it("should error when f reads a later result of its own chain", function()
		local last: Lazy.Lazy<number>
		local first = Lazy.evaluated(1):Map(function(value: number)
			return value + last:Get()
		end)
		last = first:Map(increment):Map(increment)

		expect(function()
			last:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(first:IsEvaluated()).toBe(false)
		expect(last:IsEvaluated()).toBe(false)
	end)

	it("should error when the thunk reads a result derived from its own value", function()
		local mapped: Lazy.Lazy<number>
		local base = Lazy.new(function(): number
			return mapped:Get() + 1
		end)
		mapped = base:Map(increment):Map(increment)

		expect(function()
			mapped:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(function()
			base:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(base:IsEvaluated()).toBe(false)
		expect(mapped:IsEvaluated()).toBe(false)
	end)

	it("should error when another thread reads a result while its f is suspended", function()
		local testThread = coroutine.running()
		local calls = 0
		local first = Lazy.evaluated(1):Map(increment)
		local second = first:Map(function(value: number)
			calls += 1
			yieldUnlessIn(testThread)

			return value * 10
		end)
		local third = second:Map(increment)
		local thread = coroutine.create(function()
			return third:Get()
		end)
		coroutine.resume(thread)

		expect(first:Get()).toBe(2)
		expect(function()
			second:Get()
		end).toThrow("[Lazy.Get] - concurrent evaluation")
		expect(function()
			third:Get()
		end).toThrow("[Lazy.Get] - concurrent evaluation")

		local finished, value = coroutine.resume(thread)

		expect(finished).toBe(true)
		expect(value).toBe(21)
		expect(third:Get()).toBe(21)
		expect(calls).toBe(1)
	end)

	it("should continue a chain after the thread that was computing it was closed", function()
		local testThread = coroutine.running()
		local firstCalls = 0
		local secondCalls = 0
		local first = Lazy.evaluated(1):Map(function(value: number)
			firstCalls += 1
			return value + 1
		end)
		local second = first:Map(function(value: number)
			secondCalls += 1
			yieldUnlessIn(testThread)

			return value * 10
		end)
		local third = second:Map(increment)
		local thread = coroutine.create(function()
			return third:Get()
		end)
		coroutine.resume(thread)
		coroutine.close(thread)

		expect(third:Get()).toBe(21)
		expect(firstCalls).toBe(1)
		expect(secondCalls).toBe(2)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Lazy.evaluated(2):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Lazy.evaluated(2):Map(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Lazy:FlatMap(f)", function()
	it("should hold the value of the lazy value f makes", function()
		local result = Lazy.evaluated(2):FlatMap(function(value: number)
			return Lazy.evaluated(value + 1)
		end)

		expect(result:Get()).toBe(3)
	end)

	it("should not run anything until the result is read", function()
		local outerCalls = 0
		local innerCalls = 0
		local flatMapCalls = 0
		local outer = Lazy.new(function()
			outerCalls += 1
			return 2
		end)
		local inner = Lazy.new(function()
			innerCalls += 1
			return 10
		end)
		local combined = outer:FlatMap(function(value: number)
			flatMapCalls += 1
			return inner:Map(function(other: number)
				return value + other
			end)
		end)

		expect(outerCalls).toBe(0)
		expect(innerCalls).toBe(0)
		expect(flatMapCalls).toBe(0)
		expect(outer:IsEvaluated()).toBe(false)
		expect(inner:IsEvaluated()).toBe(false)
		expect(combined:IsEvaluated()).toBe(false)
	end)

	it("should compute every part only once", function()
		local outerCalls = 0
		local innerCalls = 0
		local flatMapCalls = 0
		local outer = Lazy.new(function()
			outerCalls += 1
			return 2
		end)
		local inner = Lazy.new(function()
			innerCalls += 1
			return 10
		end)
		local combined = outer:FlatMap(function(value: number)
			flatMapCalls += 1
			return inner:Map(function(other: number)
				return value + other
			end)
		end)

		expect(combined:Get()).toBe(12)
		expect(combined:Get()).toBe(12)
		expect(outer:IsEvaluated()).toBe(true)
		expect(inner:IsEvaluated()).toBe(true)
		expect(combined:IsEvaluated()).toBe(true)
		expect(outerCalls).toBe(1)
		expect(innerCalls).toBe(1)
		expect(flatMapCalls).toBe(1)
	end)

	it("should compute the lazy value f makes when it is not computed yet", function()
		local innerCalls = 0
		local result = Lazy.evaluated(2):FlatMap(function(value: number)
			return Lazy.new(function()
				innerCalls += 1
				return value * 10
			end)
		end)

		expect(innerCalls).toBe(0)
		expect(result:Get()).toBe(20)
		expect(innerCalls).toBe(1)
	end)

	it("should flatten one level only", function()
		local innermost = Lazy.new(function()
			return 5
		end)
		local result = Lazy.evaluated(2):FlatMap(function(_value: number)
			return Lazy.evaluated(innermost)
		end)

		expect(rawequal(result:Get(), innermost)).toBe(true)
		expect(innermost:IsEvaluated()).toBe(false)
	end)

	it("should leave the original unchanged", function()
		local lazy = Lazy.evaluated(2)
		local result = lazy:FlatMap(function(value: number)
			return Lazy.evaluated(value + 1)
		end)

		expect(rawequal(result, lazy)).toBe(false)
		expect(result:Get()).toBe(3)
		expect(lazy:Get()).toBe(2)
	end)

	it("should keep a nil value", function()
		local result = Lazy.evaluated(2):FlatMap(function(_value: number)
			return Lazy.evaluated(nil)
		end)

		expect(result:Get()).toBeNil()
		expect(result:IsEvaluated()).toBe(true)
	end)

	it("should pass on an error from f and call it again on the next read", function()
		local calls = 0
		local result = Lazy.evaluated(2):FlatMap(function(value: number)
			calls += 1
			if calls == 1 then
				error("boom")
			end

			return Lazy.evaluated(value + 1)
		end)

		expect(function()
			result:Get()
		end).toThrow("boom")
		expect(result:IsEvaluated()).toBe(false)
		expect(result:Get()).toBe(3)
		expect(calls).toBe(2)
	end)

	it("should pass on an error from the lazy value f makes and call f again on the next read", function()
		local calls = 0
		local result = Lazy.evaluated(2):FlatMap(function(value: number)
			calls += 1
			local attempt = calls

			return Lazy.new(function(): number
				if attempt == 1 then
					error("boom")
				end

				return value * 10
			end)
		end)

		expect(function()
			result:Get()
		end).toThrow("boom")
		expect(result:IsEvaluated()).toBe(false)
		expect(result:Get()).toBe(20)
		expect(result:Get()).toBe(20)
		expect(calls).toBe(2)
	end)

	it("should pass on an error from this value without calling f", function()
		local thunkCalls = 0
		local flatMapCalls = 0
		local lazy = Lazy.new(function(): number
			thunkCalls += 1
			if thunkCalls == 1 then
				error("boom")
			end

			return 2
		end)
		local result = lazy:FlatMap(function(value: number)
			flatMapCalls += 1
			return Lazy.evaluated(value * 10)
		end)

		expect(function()
			result:Get()
		end).toThrow("boom")
		expect(flatMapCalls).toBe(0)
		expect(result:IsEvaluated()).toBe(false)
		expect(result:Get()).toBe(20)
		expect(thunkCalls).toBe(2)
		expect(flatMapCalls).toBe(1)
	end)

	it("should reject an f that does not return a lazy value", function()
		local calls = 0
		local result = Lazy.evaluated(2):FlatMap(function(value: number)
			calls += 1
			return value :: any
		end)

		expect(function()
			result:Get()
		end).toThrow("Bad f result")
		expect(result:IsEvaluated()).toBe(false)
		expect(function()
			result:Get()
		end).toThrow("Bad f result")
		expect(calls).toBe(2)
	end)

	it("should error when f returns the lazy value being computed", function()
		local result: Lazy.Lazy<number>
		result = Lazy.evaluated(2):FlatMap(function(_value: number)
			return result
		end)

		expect(function()
			result:Get()
		end).toThrow("[Lazy.Get] - recursive evaluation")
		expect(result:IsEvaluated()).toBe(false)
	end)

	it("should error when another thread is computing the lazy value f makes", function()
		local testThread = coroutine.running()
		local calls = 0
		local inner = Lazy.new(function(): number
			yieldUnlessIn(testThread)

			return 10
		end)
		local thread = coroutine.create(function()
			return inner:Get()
		end)
		coroutine.resume(thread)
		local result = Lazy.evaluated(1):FlatMap(function(value: number)
			calls += 1
			return inner:Map(function(other: number)
				return value + other
			end)
		end)

		expect(function()
			result:Get()
		end).toThrow("[Lazy.Get] - concurrent evaluation")
		expect(result:IsEvaluated()).toBe(false)

		coroutine.resume(thread)

		expect(result:Get()).toBe(11)
		expect(calls).toBe(2)
	end)

	it("should pass f the value and nothing else", function()
		local count
		local result = Lazy.evaluated(2):FlatMap(function(...: number)
			count = select("#", ...)
			return Lazy.evaluated((...))
		end)

		expect(result:Get()).toBe(2)
		expect(count).toBe(1)
	end)

	it("should use only the first value f returns", function()
		local result = Lazy.evaluated(2):FlatMap((function(value: number)
			return Lazy.evaluated(value + 1), Lazy.evaluated("extra")
		end) :: any)

		expect(select("#", result:Get())).toBe(1)
		expect(result:Get()).toBe(3)
	end)

	it("should compute every result of a chain once, from its start", function()
		local order = {}
		local base = Lazy.new(function()
			table.insert(order, "thunk")
			return 1
		end)
		local first = base:FlatMap(function(value: number)
			table.insert(order, "first")
			return Lazy.evaluated(value + 1)
		end)
		local second = first:FlatMap(function(value: number)
			table.insert(order, "second")
			return Lazy.evaluated(value * 10)
		end)

		expect(second:Get()).toBe(20)
		expect(order).toEqual({ "thunk", "first", "second" })
		expect(first:IsEvaluated()).toBe(true)
		expect(first:Get()).toBe(2)
		expect(second:Get()).toBe(20)
		expect(order).toEqual({ "thunk", "first", "second" })
	end)

	it("should compute a chain of 30,000 results without overflowing the stack", function()
		local one = Lazy.evaluated(1)
		local total = Lazy.evaluated(0)
		for _ = 1, 30000 do
			total = total:FlatMap(function(sum: number)
				return one:Map(function(value: number)
					return sum + value
				end)
			end)
		end

		expect(total:Get()).toBe(30000)
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number)
			return Lazy.evaluated(value + 1)
		end
		local function g(value: number)
			return Lazy.evaluated(value * 10)
		end
		local lazy = Lazy.evaluated(3)
		local nested = lazy:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)

		expect(Lazy.evaluated(3):FlatMap(f):Get()).toBe(f(3):Get())
		expect(lazy:FlatMap(Lazy.evaluated):Get()).toBe(lazy:Get())
		expect(lazy:FlatMap(f):FlatMap(g):Get()).toBe(nested:Get())
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Lazy.evaluated(2):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Lazy.evaluated(2):FlatMap(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Lazy equality", function()
	it("should compare by identity", function()
		local lazy = Lazy.evaluated(1)

		expect(lazy == lazy).toBe(true)
		expect(lazy == Lazy.evaluated(1)).toBe(false)
	end)

	it("should not compute the values", function()
		local calls = 0
		local function thunk(): number
			calls += 1
			return 1
		end
		local first = Lazy.new(thunk)
		local second = Lazy.new(thunk)

		expect(first == second).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should not equal another lazy value that holds the same value", function()
		local lazy = Lazy.evaluated(1)
		local mapped = lazy:Map(function(value: number)
			return value
		end)
		mapped:Get()

		expect(mapped == lazy).toBe(false)
		expect(mapped ~= lazy).toBe(true)
		expect((lazy :: any) == 1).toBe(false)
	end)
end)

describe("Lazy as a collection", function()
	it("should have none of the members that make a value iterable", function()
		local class: any = Lazy

		expect(class.ToArray).toBeNil()
		expect(class.Size).toBeNil()
		expect(class.To).toBeNil()
		expect(class.__iter).toBeNil()
		expect(class.__len).toBeNil()
	end)

	it("should run a generic for over its private fields, never over its value", function()
		local calls = 0
		local pending = Lazy.new(function()
			calls += 1
			return 5
		end)
		local computed = Lazy.new(function()
			return 5
		end)
		computed:Get()

		for _, lazy in ipairs({ pending, computed, Lazy.evaluated(5) }) do
			local visited = 0
			for key in lazy :: any do
				visited += 1
				expect(type(key)).toBe("string")
				expect(string.sub(key, 1, 1)).toBe("_")
			end
			expect(visited).toBeGreaterThan(0)
		end
		expect(calls).toBe(0)
		expect(pending:IsEvaluated()).toBe(false)
	end)

	it("should have a length of 0", function()
		expect(#(Lazy.new(function()
			return { 1, 2, 3 }
		end) :: any)).toBe(0)
		expect(#(Lazy.evaluated({ 1, 2, 3 }) :: any)).toBe(0)
		expect(#(Lazy.evaluated(nil) :: any)).toBe(0)
	end)
end)

describe("Lazy as a generator of a for comprehension", function()
	it("should stay lazy in the calls that a comprehension makes", function()
		local calls = 0
		local function counted(value: number): () -> number
			return function()
				calls += 1
				return value
			end
		end
		local width = Lazy.new(counted(4))
		local height = Lazy.new(counted(3))
		local area = width:FlatMap(function(w: number)
			return height:Map(function(h: number)
				return w * h
			end)
		end)

		expect(Lazy.isLazy(area)).toBe(true)
		expect(calls).toBe(0)
		expect(area:Get()).toBe(12)
		expect(calls).toBe(2)
	end)

	it("should have no WithFilter and no ForEach, so that it cannot be guarded or run for its effects", function()
		local class: any = Lazy

		expect(class.WithFilter).toBeNil()
		expect(class.Filter).toBeNil()
		expect(class.ForEach).toBeNil()
	end)
end)

describe("tostring(lazy)", function()
	it("should show that the value is not computed", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return 3
		end)

		expect(tostring(lazy)).toBe("Lazy(<not computed>)")
		expect(calls).toBe(0)
		expect(lazy:IsEvaluated()).toBe(false)
	end)

	it("should show a result of Map and FlatMap as not computed, without computing anything", function()
		local calls = 0
		local lazy = Lazy.new(function()
			calls += 1
			return 3
		end)
		local mapped = lazy:Map(double)
		local flatMapped = lazy:FlatMap(function(value: number)
			return Lazy.evaluated(value)
		end)

		expect(tostring(mapped)).toBe("Lazy(<not computed>)")
		expect(tostring(flatMapped)).toBe("Lazy(<not computed>)")
		expect(calls).toBe(0)

		mapped:Get()

		expect(tostring(mapped)).toBe("Lazy(6)")
		expect(tostring(lazy)).toBe("Lazy(3)")
		expect(tostring(flatMapped)).toBe("Lazy(<not computed>)")
		expect(calls).toBe(1)
	end)

	it("should show the value once it is computed", function()
		local lazy = Lazy.new(function()
			return 3
		end)
		lazy:Get()

		expect(tostring(lazy)).toBe("Lazy(3)")
		expect(tostring(Lazy.evaluated("a"))).toBe("Lazy(a)")
		expect(tostring(Lazy.evaluated(nil))).toBe("Lazy(nil)")
		expect(tostring(Lazy.evaluated(false))).toBe("Lazy(false)")
	end)

	it("should show a tuple in parentheses", function()
		expect(tostring(Lazy.evaluated(Tuple.new(1, "a")))).toBe("Lazy((1, a))")
	end)

	it("should show a tuple inside a tuple in its own parentheses", function()
		expect(tostring(Lazy.evaluated(Tuple.new(1, Tuple.new(2, 3))))).toBe("Lazy((1, (2, 3)))")
		expect(tostring(Lazy.evaluated(Tuple.new()))).toBe("Lazy(())")
	end)

	it("should show a tuple that holds nil", function()
		expect(tostring(Lazy.evaluated(Tuple.new(nil)))).toBe("Lazy((nil))")
		expect(tostring(Lazy.evaluated(Tuple.new(nil, Tuple.new(1, nil))))).toBe("Lazy((nil, (1, nil)))")
	end)

	it("should show nested lazy values", function()
		local inner = Lazy.new(function()
			return 3
		end)
		local outer = Lazy.evaluated(inner)

		expect(tostring(outer)).toBe("Lazy(Lazy(<not computed>))")
		inner:Get()
		expect(tostring(outer)).toBe("Lazy(Lazy(3))")
	end)

	it("should show that the value is not computed while the thunk is running and after it errored", function()
		local during
		local calls = 0
		local lazy: Lazy.Lazy<number>
		lazy = Lazy.new(function(): number
			calls += 1
			during = tostring(lazy)
			if calls == 1 then
				error("boom")
			end

			return 3
		end)

		pcall(function()
			return lazy:Get()
		end)

		expect(during).toBe("Lazy(<not computed>)")
		expect(tostring(lazy)).toBe("Lazy(<not computed>)")
		expect(lazy:Get()).toBe(3)
		expect(tostring(lazy)).toBe("Lazy(3)")
	end)
end)
