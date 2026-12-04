--!strict
--[[
	@class LazyList.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local Jest = require("Jest")
local LazyList = require("LazyList")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

type LazyList<T> = LazyList.LazyList<T>

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

local function add(a: number, b: number): number
	return a + b
end

local function subtract(a: number, b: number): number
	return a - b
end

local function countedNaturals(): (LazyList<number>, { computed: number })
	local counter = { computed = 0 }
	local list = LazyList.from(1):Map(function(n: number)
		counter.computed += 1
		return n
	end)

	return list, counter
end

local function countedOf(...: any): (LazyList<any>, { computed: number })
	local counter = { computed = 0 }
	local list = LazyList.of(...):Map(function(value: any)
		counter.computed += 1
		return value
	end)

	return list, counter
end

local function halvingEvens(): (PartialFunction.PartialFunction<number, number>, { asked: number })
	local counter = { asked = 0 }
	local partialFunction = PartialFunction.new(function(value: number)
		counter.asked += 1
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	return partialFunction, counter
end

local function yieldUnlessIn(testThread: thread): ()
	if coroutine.running() ~= testThread then
		coroutine.yield()
	end
end

local function waitingOf(...: any): LazyList<any>
	return LazyList.of(...):Map(function(value: any)
		coroutine.yield()
		return value
	end)
end

local function makeOnes(): LazyList<number>
	local ones: LazyList<number>
	ones = LazyList.cons(1, function()
		return ones
	end)

	return ones
end

local function makeAlternating(): LazyList<string>
	local alternating: LazyList<string>
	alternating = LazyList.cons("a", function()
		return LazyList.cons("b", function()
			return alternating
		end)
	end)

	return alternating
end

local function failingOnceAt(position: number): (LazyList<number>, { reason: string }, { number })
	local thrown = { reason = "boom" }
	local asked = {}
	local failed = false
	local list = LazyList.of(1, 2, 3):Map(function(n: number)
		table.insert(asked, n)
		if n == position and not failed then
			failed = true
			error(thrown)
		end

		return n
	end)

	return list, thrown, asked
end

describe("LazyList.empty()", function()
	it("should hold nothing", function()
		local list = LazyList.empty()

		expect(list:IsEmpty()).toBe(true)
		expect(list:Size()).toBe(0)
		expect(list:ToArray()).toEqual({})
		expect(tostring(list)).toBe("LazyList()")
	end)

	it("should always return the same object", function()
		expect(rawequal(LazyList.empty(), LazyList.empty())).toBe(true)
		expect(rawequal(LazyList.of(), LazyList.empty())).toBe(true)
	end)

	it("should be what a lazy method returns for a list that is known to be empty", function()
		local empty = LazyList.empty()
		local partialFunction = halvingEvens()
		local results: { any } = {
			empty:Map(double),
			empty:FlatMap(function(n: number)
				return { n }
			end),
			empty:Flatten(),
			empty:Filter(isEven),
			empty:FilterNot(isEven),
			empty:WithFilter(isEven),
			empty:Collect(partialFunction),
			empty:Take(5),
			empty:Take(math.huge),
			empty:TakeWhile(isEven),
			empty:Drop(5),
			empty:DropWhile(isEven),
			empty:Slice(1, 5),
			empty:Zip({ 1 }),
			empty:ZipWithIndex(),
			empty:ZipAll({}, 0, 0),
			empty:PrependedAll({}),
			empty:AppendedAll({}),
			empty:Concat({}),
			empty:Distinct(),
			empty:DistinctBy(double),
			empty:TapEach(function(_n: number)
				return nil
			end),
		}

		for _, result in ipairs(results) do
			expect(rawequal(result, empty)).toBe(true)
		end
	end)
end)

describe("LazyList.cons(head, tail)", function()
	it("should know its head without running the tail function", function()
		local calls = 0
		local list = LazyList.cons(1, function()
			calls += 1
			return LazyList.of(2, 3)
		end)

		expect(list:Head()).toBe(1)
		expect(calls).toBe(0)
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
	end)

	it("should run the tail function once, when the tail is first read", function()
		local calls = 0
		local list = LazyList.cons(1, function()
			calls += 1
			return LazyList.of(2, 3)
		end)

		list:Tail()
		expect(calls).toBe(0)

		expect(list:Apply(2)).toBe(2)
		expect(calls).toBe(1)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(calls).toBe(1)
	end)

	it("should drop the thunk of the tail once the tail is computed", function()
		local list = LazyList.cons(1, function()
			return LazyList.of(2)
		end)
		local tail: any = list:Tail()

		expect(tail._thunk).never.toBeNil()
		expect(list:Apply(2)).toBe(2)
		expect(tail._thunk).toBeNil()
	end)

	it("should define the Fibonacci numbers with Zip and Map", function()
		local fibs: LazyList<number>
		fibs = LazyList.cons(0, function()
			return LazyList.cons(1, function()
				return fibs:Zip(fibs:Tail()):Map(function(pair: any)
					return pair[1] + pair[2]
				end)
			end)
		end)

		expect(fibs:Take(10):ToArray()).toEqual({ 0, 1, 1, 2, 3, 5, 8, 13, 21, 34 })
		expect(fibs:Apply(50)).toBe(7778742049)
	end)

	it("should find the first 500 primes with the sieve of Eratosthenes", function()
		local function sieve(numbers: LazyList<number>): LazyList<number>
			local prime = numbers:Head()

			return LazyList.cons(prime, function()
				return sieve(numbers:Tail():Filter(function(n: number)
					return n % prime ~= 0
				end))
			end)
		end

		local primes = sieve(LazyList.from(2))

		expect(primes:Take(10):ToArray()).toEqual({ 2, 3, 5, 7, 11, 13, 17, 19, 23, 29 })
		expect(primes:Apply(500)).toBe(3571)
	end)

	it("should make a list that repeats itself when the tail function returns the list", function()
		local calls = 0
		local ones: LazyList<number>
		ones = LazyList.cons(1, function()
			calls += 1
			return ones
		end)

		expect(ones:Take(5):ToArray()).toEqual({ 1, 1, 1, 1, 1 })
		expect(calls).toBe(1)
		expect(rawequal(ones:Tail():Tail(), ones:Tail())).toBe(true)
	end)

	it("should error for a nil head", function()
		expect(function()
			LazyList.cons(nil :: any, function()
				return LazyList.empty()
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should check the tail function at once", function()
		expect(function()
			LazyList.cons(1, LazyList.of(2) :: any)
		end).toThrow("Bad tail")
	end)

	it("should error when the tail function returns something that is not a lazy list", function()
		local calls = 0
		local list = LazyList.cons(1, function()
			calls += 1
			return { 2 } :: any
		end)

		expect(function()
			list:Tail():Head()
		end).toThrow("Bad tail result")
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
		expect(function()
			list:Tail():Head()
		end).toThrow("Bad tail result")
		expect(calls).toBe(2)
	end)

	it("should not run the tail function again when the list it returned errors as it is computed", function()
		local thrown = { reason = "boom" }
		local calls = 0
		local failed = false
		local list = LazyList.cons(1, function()
			calls += 1
			return LazyList.of(2, 3):Map(function(n: number)
				if not failed then
					failed = true
					error(thrown)
				end

				return n
			end)
		end)

		local ok, caught = pcall(function()
			return list:Apply(2)
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
		expect(list:Apply(2)).toBe(2)
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(calls).toBe(1)
	end)

	it("should run the tail function again after it errors", function()
		local calls = 0
		local list = LazyList.cons(1, function()
			calls += 1
			if calls == 1 then
				error("not yet")
			end

			return LazyList.of(2)
		end)

		expect(function()
			list:Apply(2)
		end).toThrow("not yet")
		expect(list:Apply(2)).toBe(2)
		expect(calls).toBe(2)
	end)

	it("should keep the state that is there first when a thunk that yielded returns", function()
		local testThread = coroutine.running()
		local calls = 0
		local list = LazyList.continually(function()
			calls += 1
			local call = calls
			yieldUnlessIn(testThread)

			return call
		end)

		local reader = coroutine.create(function()
			return list:Head()
		end)

		expect(coroutine.resume(reader)).toBe(true)
		expect(coroutine.status(reader)).toBe("suspended")
		expect(list:Head()).toBe(2)

		local ok, head = coroutine.resume(reader)
		expect(ok).toBe(true)
		expect(head).toBe(2)
		expect(list:Head()).toBe(2)
		expect(calls).toBe(2)
	end)
end)

describe("LazyList.of(...)", function()
	it("should hold the values in order", function()
		expect(LazyList.of(1, 2, 3):ToArray()).toEqual({ 1, 2, 3 })
		expect(LazyList.of("a"):ToArray()).toEqual({ "a" })
	end)

	it("should hold false", function()
		local list = LazyList.of(false, true)

		expect(list:ToArray()).toEqual({ false, true })
		expect(list:Head()).toBe(false)
		expect(list:Size()).toBe(2)
	end)

	it("should be empty without values", function()
		expect(LazyList.of():IsEmpty()).toBe(true)
	end)

	it("should not count as computed before it is read", function()
		local list = LazyList.of(1, 2, 3)

		expect(tostring(list)).toBe("LazyList(<not computed>)")
	end)

	it("should error for nil at any position", function()
		expect(function()
			LazyList.of(nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			LazyList.of(1, nil :: any, 3)
		end).toThrow("nil cannot be an element")
		expect(function()
			LazyList.of(1, nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList.from(source, step)", function()
	it("should count up from a number", function()
		expect(LazyList.from(1):Take(4):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(LazyList.from(-2):Take(3):ToArray()).toEqual({ -2, -1, 0 })
	end)

	it("should count by the step, which may be 0 or negative", function()
		expect(LazyList.from(10, -2.5):Take(4):ToArray()).toEqual({ 10, 7.5, 5, 2.5 })
		expect(LazyList.from(3, 0):Take(3):ToArray()).toEqual({ 3, 3, 3 })
		expect(LazyList.from(0, 5):Apply(4)).toBe(15)
	end)

	it("should compute every number by multiplication", function()
		expect(LazyList.from(0, 0.1):Apply(11)).toBe(1)
	end)

	it("should start with the number itself for an infinite step", function()
		expect(LazyList.from(1, math.huge):Take(2):ToArray()).toEqual({ 1, math.huge })
		expect(LazyList.from(math.huge):Head()).toBe(math.huge)
	end)

	it("should compute nothing before it is read", function()
		expect(tostring(LazyList.from(1))).toBe("LazyList(<not computed>)")
		expect(tostring(LazyList.from({ 1, 2 }))).toBe("LazyList(<not computed>)")
	end)

	it("should return a lazy list as it is, without computing it", function()
		local list, counter = countedNaturals()

		expect(rawequal(LazyList.from(list), list)).toBe(true)
		expect(counter.computed).toBe(0)
	end)

	it("should copy an array when it is called", function()
		local names = { "Ana", "Bo" }
		local list = LazyList.from(names)
		names[1] = "Cy"
		names[3] = "Di"

		expect(list:ToArray()).toEqual({ "Ana", "Bo" })
	end)

	it("should read any other iterable", function()
		expect(LazyList.from(Option.some(5)):ToArray()).toEqual({ 5 })
		expect(LazyList.from(Option.none()):ToArray()).toEqual({})
		expect(LazyList.from(HashSet.of(1, 2)):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.from({}):IsEmpty()).toBe(true)
	end)

	it("should error for a NaN source or step", function()
		expect(function()
			LazyList.from(0 / 0)
		end).toThrow("Bad source")
		expect(function()
			LazyList.from(1, 0 / 0)
		end).toThrow("Bad step")
		expect(function()
			LazyList.from(1, "2" :: any)
		end).toThrow("Bad step")
	end)

	it("should error for a step given with an iterable", function()
		expect(function()
			LazyList.from({ 1 }, 1)
		end).toThrow("Bad step")
	end)

	it("should error for a source that is not iterable", function()
		expect(function()
			LazyList.from("abc" :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			LazyList.from(nil :: any)
		end).toThrow("expected an array or a collection")
	end)

	it("should error for an array with a hole", function()
		expect(function()
			LazyList.from({ 1, nil :: any, 3 })
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList.iterate(start, f)", function()
	it("should apply f to the element before, without an end", function()
		local list = LazyList.iterate(1, double)

		expect(list:Take(6):ToArray()).toEqual({ 1, 2, 4, 8, 16, 32 })
	end)

	it("should call f once for every element after the first, when it is read", function()
		local calls = 0
		local list = LazyList.iterate(1, function(n: number)
			calls += 1
			return n + 1
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(1)
		expect(calls).toBe(0)
		expect(list:Apply(4)).toBe(4)
		expect(calls).toBe(3)
		expect(list:Apply(4)).toBe(4)
		expect(calls).toBe(3)
	end)

	it("should check its arguments at once", function()
		expect(function()
			LazyList.iterate(1, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			LazyList.iterate(nil :: any, double)
		end).toThrow("nil cannot be an element")
	end)

	it("should error when an element is read for which f returns nil", function()
		local list = LazyList.iterate(1, function(n: number): any
			return if n < 2 then n + 1 else nil
		end)

		expect(list:Apply(2)).toBe(2)
		expect(function()
			list:Apply(3)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList.continually(thunk)", function()
	it("should call the thunk once for every element, when it is read", function()
		local made = 0
		local list = LazyList.continually(function()
			made += 1
			return made * 10
		end)

		expect(made).toBe(0)
		expect(list:Take(3):ToArray()).toEqual({ 10, 20, 30 })
		expect(made).toBe(3)
		expect(list:Take(3):ToArray()).toEqual({ 10, 20, 30 })
		expect(made).toBe(3)
	end)

	it("should check the thunk at once", function()
		expect(function()
			LazyList.continually(5 :: any)
		end).toThrow("Bad thunk")
	end)

	it("should error when an element is read for which the thunk returns nil", function()
		local list = LazyList.continually(function(): any
			return nil
		end)

		expect(function()
			list:Head()
		end).toThrow("nil cannot be an element")
	end)

	it("should raise the error of the thunk unchanged, and run it again on the next read", function()
		local thrown = { reason = "boom" }
		local calls = 0
		local list = LazyList.continually(function()
			calls += 1
			if calls == 1 then
				error(thrown)
			end

			return calls
		end)

		local ok, caught = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:Head()).toBe(2)
	end)
end)

describe("LazyList.fill(count, element)", function()
	it("should hold the element count times", function()
		expect(LazyList.fill(3, "x"):ToArray()).toEqual({ "x", "x", "x" })
		expect(LazyList.fill(1, false):ToArray()).toEqual({ false })
	end)

	it("should round the count down", function()
		expect(LazyList.fill(2.9, "x"):Size()).toBe(2)
	end)

	it("should hold the same value at every position", function()
		local element = {}
		local list = LazyList.fill(2, element)

		expect(rawequal(list:Apply(1), element)).toBe(true)
		expect(rawequal(list:Apply(2), element)).toBe(true)
	end)

	it("should be empty for a count below 1", function()
		expect(LazyList.fill(0, "x"):IsEmpty()).toBe(true)
		expect(LazyList.fill(0.5, "x"):IsEmpty()).toBe(true)
		expect(LazyList.fill(-1, "x"):IsEmpty()).toBe(true)
		expect(LazyList.fill(-math.huge, "x"):IsEmpty()).toBe(true)
	end)

	it("should compute nothing before it is read", function()
		expect(tostring(LazyList.fill(2, "x"))).toBe("LazyList(<not computed>)")
	end)

	it("should error for a count that is NaN, infinite or not a number", function()
		expect(function()
			LazyList.fill(0 / 0, "x")
		end).toThrow("Bad count")
		expect(function()
			LazyList.fill(math.huge, "x")
		end).toThrow("Bad count")
		expect(function()
			LazyList.fill("2" :: any, "x")
		end).toThrow("Bad count")
	end)

	it("should error for a nil element, also for a count of 0", function()
		expect(function()
			LazyList.fill(2, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			LazyList.fill(0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList.tabulate(count, f)", function()
	it("should hold what f returns for every position", function()
		local list = LazyList.tabulate(5, function(index: number)
			return index * index
		end)

		expect(list:ToArray()).toEqual({ 1, 4, 9, 16, 25 })
	end)

	it("should call f in order of position, once for each element, when it is read", function()
		local positions = {}
		local list = LazyList.tabulate(4, function(index: number)
			table.insert(positions, index)
			return index
		end)

		expect(positions).toEqual({})
		expect(list:Apply(2)).toBe(2)
		expect(positions).toEqual({ 1, 2 })
		expect(list:ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(positions).toEqual({ 1, 2, 3, 4 })
	end)

	it("should round the count down, and be empty for a count below 1", function()
		expect(LazyList.tabulate(2.9, double):ToArray()).toEqual({ 2, 4 })
		expect(LazyList.tabulate(0, double):IsEmpty()).toBe(true)
		expect(LazyList.tabulate(-3, double):IsEmpty()).toBe(true)
	end)

	it("should check its arguments at once", function()
		expect(function()
			LazyList.tabulate(0 / 0, double)
		end).toThrow("Bad count")
		expect(function()
			LazyList.tabulate(math.huge, double)
		end).toThrow("Bad count")
		expect(function()
			LazyList.tabulate(2, 5 :: any)
		end).toThrow("Bad f")
	end)

	it("should error when an element is read for which f returns nil", function()
		local list = LazyList.tabulate(2, function(index: number): any
			return if index == 1 then 1 else nil
		end)

		expect(list:Head()).toBe(1)
		expect(function()
			list:Apply(2)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList.range(start, stop, step)", function()
	it("should count up to stop, without stop", function()
		expect(LazyList.range(1, 5):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(LazyList.range(0, 10, 5):ToArray()).toEqual({ 0, 5 })
		expect(LazyList.range(0, 11, 5):ToArray()).toEqual({ 0, 5, 10 })
	end)

	it("should count down with a negative step", function()
		expect(LazyList.range(10, 0, -3):ToArray()).toEqual({ 10, 7, 4, 1 })
		expect(LazyList.range(3, 1, -1):ToArray()).toEqual({ 3, 2 })
	end)

	it("should be empty when start is not before stop", function()
		expect(LazyList.range(5, 1):IsEmpty()).toBe(true)
		expect(LazyList.range(1, 1):IsEmpty()).toBe(true)
		expect(LazyList.range(1, 5, -1):IsEmpty()).toBe(true)
	end)

	it("should compute every number by multiplication", function()
		local tenths = LazyList.range(0, 1, 0.1)

		expect(tenths:Size()).toBe(10)
		expect(LazyList.range(0, 2, 0.1):Apply(11)).toBe(1)
	end)

	it("should compute nothing before it is read", function()
		expect(tostring(LazyList.range(1, 5))).toBe("LazyList(<not computed>)")
	end)

	it("should error for a value that is not a finite number, and for a step of 0", function()
		expect(function()
			LazyList.range(0 / 0, 5)
		end).toThrow("Bad start")
		expect(function()
			LazyList.range(-math.huge, 5)
		end).toThrow("Bad start")
		expect(function()
			LazyList.range(1, math.huge)
		end).toThrow("Bad stop")
		expect(function()
			LazyList.range(1, 0 / 0)
		end).toThrow("Bad stop")
		expect(function()
			LazyList.range(1, 5, 0)
		end).toThrow("Bad step")
		expect(function()
			LazyList.range(1, 5, math.huge)
		end).toThrow("Bad step")
		expect(function()
			LazyList.range(1, 5, 0 / 0)
		end).toThrow("Bad step")
	end)
end)

describe("LazyList.unfold(initial, f)", function()
	local function countdown(n: number): (number?, number?)
		if n == 0 then
			return nil, nil
		end

		return n, n - 1
	end

	it("should build the list from the state", function()
		expect(LazyList.unfold(3, countdown):ToArray()).toEqual({ 3, 2, 1 })
		expect(LazyList.unfold(0, countdown):IsEmpty()).toBe(true)
	end)

	it("should start with a nil state", function()
		local initial: number? = nil
		local list = LazyList.unfold(initial, function(state: number?): (number?, number?)
			if state == nil then
				return 1, 1
			elseif state < 3 then
				return state + 1, state + 1
			end

			return nil, nil
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should call f once for each element when it is read, and once more for the end", function()
		local calls = 0
		local list = LazyList.unfold(3, function(n: number)
			calls += 1
			return countdown(n)
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(3)
		expect(calls).toBe(1)
		expect(list:Size()).toBe(3)
		expect(calls).toBe(4)
		expect(list:Size()).toBe(3)
		expect(calls).toBe(4)
	end)

	it("should go on without an end for an f that never returns nil", function()
		local list = LazyList.unfold(1, function(n: number)
			return n, n * 3
		end)

		expect(list:Take(4):ToArray()).toEqual({ 1, 3, 9, 27 })
	end)

	it("should check f at once", function()
		expect(function()
			LazyList.unfold(1, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList.concat(...)", function()
	it("should hold the elements of every argument, in order", function()
		local list = LazyList.concat({ 1, 2 }, LazyList.of(3), Option.some(4), HashSet.of(5))

		expect(list:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should be empty without arguments", function()
		expect(LazyList.concat():IsEmpty()).toBe(true)
		expect(LazyList.concat({}, {}):IsEmpty()).toBe(true)
	end)

	it("should return the empty list when no argument is known to hold an element", function()
		local empty = LazyList.empty()

		expect(rawequal(LazyList.concat(), empty)).toBe(true)
		expect(rawequal(LazyList.concat({}), empty)).toBe(true)
		expect(rawequal(LazyList.concat({}, empty, Option.none(), LazyList.of(1):Drop(1):Force()), empty)).toBe(true)
	end)

	it("should skip any number of empty arguments", function()
		local list = LazyList.concat({}, LazyList.empty(), {}, Option.none(), { 1 }, {}, { 2 })

		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should skip lazy lists that turn out to be empty when they are read, the last one too", function()
		local function nothing(): LazyList<number>
			return LazyList.of(1, 3):Filter(isEven)
		end

		local list = LazyList.concat(nothing(), { 1 }, nothing(), nothing(), { 2 }, nothing())

		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(tostring(list)).toBe("LazyList(1, 2)")
		expect(LazyList.concat(nothing(), nothing()):IsEmpty()).toBe(true)
	end)

	it("should read lazy lists lazily, and not further than the result is read", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.concat({ 0 }, naturals)

		expect(counter.computed).toBe(0)
		expect(list:Take(3):ToArray()).toEqual({ 0, 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should read other iterables when it is called", function()
		local array = { 1, 2 }
		local list = LazyList.concat(array, { 3 })
		array[1] = 99

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(function()
			LazyList.concat({ 1 }, 5 :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			LazyList.concat({ 1 }, nil :: any)
		end).toThrow("expected an array or a collection")
	end)

	it("should compute nothing before it is read", function()
		expect(tostring(LazyList.concat({ 1 }, { 2 }))).toBe("LazyList(<not computed>)")
	end)

	it("should raise the error of a list it goes on to unchanged, and go on with that list on the next read", function()
		local failing, thrown, asked = failingOnceAt(1)
		local list = LazyList.concat({ 0 }, {}, failing, { 4 })

		local ok, caught = pcall(function()
			return list:ToArray()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(0, <not computed>)")
		expect(list:ToArray()).toEqual({ 0, 1, 2, 3, 4 })
		expect(asked).toEqual({ 1, 1, 2, 3 })
	end)
end)

describe("LazyList.isLazyList(value)", function()
	it("should be true for a lazy list", function()
		expect(LazyList.isLazyList(LazyList.of(1))).toBe(true)
		expect(LazyList.isLazyList(LazyList.empty())).toBe(true)
		expect(LazyList.isLazyList(LazyList.from(1))).toBe(true)
	end)

	it("should be false for anything else", function()
		expect(LazyList.isLazyList({ 1 })).toBe(false)
		expect(LazyList.isLazyList(Option.some(1))).toBe(false)
		expect(LazyList.isLazyList(nil)).toBe(false)
		expect(LazyList.isLazyList(5)).toBe(false)
	end)
end)

describe("LazyList:Map(f)", function()
	it("should apply f to every element", function()
		expect(LazyList.of(1, 2, 3):Map(double):ToArray()).toEqual({ 2, 4, 6 })
	end)

	it("should call f once for each element, when it is first read", function()
		local calls = 0
		local list = LazyList.of(1, 2, 3):Map(function(n: number)
			calls += 1
			return n * 10
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(10)
		expect(calls).toBe(1)
		expect(list:Apply(3)).toBe(30)
		expect(calls).toBe(3)
		expect(list:ToArray()).toEqual({ 10, 20, 30 })
		expect(calls).toBe(3)
	end)

	it("should compute nothing of the list before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Map(double)

		expect(counter.computed).toBe(0)
		expect(list:Take(3):ToArray()).toEqual({ 2, 4, 6 })
		expect(counter.computed).toBe(3)
	end)

	it("should keep only the first result of f", function()
		local list = LazyList.of(1, 2):Map(function(n: number): ...any
			return n, "extra"
		end)

		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should check f at once", function()
		expect(function()
			LazyList.of(1):Map(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should error when an element is read for which f returns nil, and run f again on the next read", function()
		local calls = 0
		local list = LazyList.of(1, 2):Map(function(n: number): any
			calls += 1
			return if calls == 1 then nil else n
		end)

		expect(function()
			list:Head()
		end).toThrow("nil cannot be an element")
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:Head()).toBe(1)
		expect(calls).toBe(2)
	end)

	it("should drop the thunk of a cell once it is computed", function()
		local list: any = LazyList.of(1, 2):Map(double)

		expect(list._thunk).never.toBeNil()
		expect(list:Head()).toBe(2)
		expect(list._thunk).toBeNil()
	end)

	it("should read 2,000 Maps stacked on top of each other", function()
		local list = LazyList.from(1)
		for _ = 1, 2000 do
			list = list:Map(function(n: number)
				return n + 1
			end)
		end

		expect(list:Head()).toBe(2001)
		expect(list:Take(3):ToArray()).toEqual({ 2001, 2002, 2003 })
	end)

	it("should raise a stack overflow error for an element that needs itself", function()
		local list: LazyList<number>
		list = LazyList.of(1):Map(function(_n: number)
			return list:Head()
		end)

		local ok, message = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(tostring(message)).toContain("stack overflow")
	end)
end)

describe("LazyList:FlatMap(f)", function()
	it("should hold the elements of what f returns, one after the other", function()
		local list = LazyList.of(1, 2):FlatMap(function(n: number)
			return { n, n * 10 }
		end)

		expect(list:ToArray()).toEqual({ 1, 10, 2, 20 })
	end)

	it("should take any iterable from f", function()
		local list = LazyList.of(1, 2, 3):FlatMap(function(n: number): any
			if n == 1 then
				return Option.some(n)
			elseif n == 2 then
				return LazyList.of(n, n)
			end

			return HashSet.of(n)
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 2, 3 })
	end)

	it("should call f once for each element of the list, when it is needed", function()
		local calls = 0
		local list = LazyList.from(1):FlatMap(function(n: number)
			calls += 1
			return { n, -n }
		end)

		expect(calls).toBe(0)
		expect(list:Take(3):ToArray()).toEqual({ 1, -1, 2 })
		expect(calls).toBe(2)
		expect(list:Take(3):ToArray()).toEqual({ 1, -1, 2 })
		expect(calls).toBe(2)
	end)

	it("should read a lazy list that f returns lazily", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of(1):FlatMap(function(_n: number)
			return naturals
		end)

		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should copy an array that f returns when f is called", function()
		local inner = { 1, 2 }
		local list = LazyList.of(1):FlatMap(function(_n: number)
			return inner
		end)

		expect(list:Head()).toBe(1)
		inner[2] = 99
		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should skip 30,000 empty collections", function()
		local list = LazyList.from(1):FlatMap(function(n: number): any
			if n <= 30000 then
				return if n % 2 == 0 then {} else LazyList.empty()
			end

			return { n }
		end)

		expect(list:Head()).toBe(30001)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:FlatMap(function(n: number)
			return { n }
		end)

		expect(counter.computed).toBe(0)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
	end)

	it("should check f at once", function()
		expect(function()
			LazyList.of(1):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should error when it reads something that is not iterable from f", function()
		local list = LazyList.of(1):FlatMap(function(n: number): any
			return n
		end)

		expect(function()
			list:Head()
		end).toThrow("expected an array or a collection")
	end)

	it("should raise the error of f unchanged, and go on from that element on the next read", function()
		local thrown = { reason = "boom" }
		local asked = {}
		local failed = false
		local list = LazyList.of(1, 2, 3):FlatMap(function(n: number)
			table.insert(asked, n)
			if n == 2 and not failed then
				failed = true
				error(thrown)
			end

			return if n == 3 then { n } else {}
		end)

		local ok, caught = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:Head()).toBe(3)
		expect(asked).toEqual({ 1, 2, 2, 3 })
	end)

	it("should not call f again when the lazy list it returned errors as it is computed", function()
		local thrown = { reason = "boom" }
		local calls = 0
		local failed = false
		local list = LazyList.of(1):FlatMap(function(n: number)
			calls += 1
			return LazyList.of(n, n + 1):Map(function(value: number)
				if value == n + 1 and not failed then
					failed = true
					error(thrown)
				end

				return value
			end)
		end)

		expect(list:Head()).toBe(1)

		local ok, caught = pcall(function()
			return list:Apply(2)
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(calls).toBe(1)
	end)

	it("should go on with the lazy list that f returned when its first element errors", function()
		local thrown = { reason = "boom" }
		local calls = 0
		local failed = false
		local list = LazyList.of(1, 2):FlatMap(function(n: number)
			calls += 1
			return LazyList.of(n):Map(function(value: number)
				if not failed then
					failed = true
					error(thrown)
				end

				return value
			end)
		end)

		local ok, caught = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(calls).toBe(2)
	end)
end)

describe("LazyList:Flatten()", function()
	it("should hold the elements of the elements, one after the other", function()
		local list = LazyList.of({ 1, 2 } :: any, {}, LazyList.of(3), Option.some(4))

		expect(list:Flatten():ToArray()).toEqual({ 1, 2, 3, 4 })
	end)

	it("should read lazy lists among the elements lazily", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of(naturals):Flatten()

		expect(counter.computed).toBe(0)
		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should work on an infinite list", function()
		local list = LazyList.from(1):Map(function(n: number)
			return LazyList.fill(n, n)
		end)

		expect(list:Flatten():Take(6):ToArray()).toEqual({ 1, 2, 2, 3, 3, 3 })
	end)

	it("should skip 30,000 empty elements", function()
		local list = LazyList.tabulate(30001, function(index: number): any
			return if index <= 30000 then {} else { index }
		end)

		expect(list:Flatten():ToArray()).toEqual({ 30001 })
	end)

	it("should compute nothing before it is read", function()
		local list, counter = countedOf({ 1 }, { 2 })

		expect(tostring(list:Flatten())).toBe("LazyList(<not computed>)")
		expect(counter.computed).toBe(0)
	end)

	it("should error when it reads an element that is not iterable", function()
		local list = LazyList.of({ 1 } :: any, 2):Flatten()

		expect(list:Head()).toBe(1)
		expect(function()
			list:Apply(2)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:Filter(predicate)", function()
	it("should keep the elements that pass", function()
		expect(LazyList.of(1, 2, 3, 4, 5, 6):Filter(isEven):ToArray()).toEqual({ 2, 4, 6 })
	end)

	it("should count any result other than false and nil as passing", function()
		local list = LazyList.of(1, 2, 3):Filter(function(n: number): any
			return if n == 2 then nil else n
		end)

		expect(list:ToArray()).toEqual({ 1, 3 })
	end)

	it("should call the predicate once for each element, when it is needed", function()
		local calls = 0
		local list = LazyList.from(1):Filter(function(n: number)
			calls += 1
			return n % 3 == 0
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(3)
		expect(calls).toBe(3)
		expect(list:Take(2):ToArray()).toEqual({ 3, 6 })
		expect(calls).toBe(6)
		expect(list:Take(2):ToArray()).toEqual({ 3, 6 })
		expect(calls).toBe(6)
	end)

	it("should skip 100,000 elements that fail", function()
		local list = LazyList.from(1):Filter(function(n: number)
			return n > 100000
		end)

		expect(list:Head()).toBe(100001)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Filter(isEven)

		expect(counter.computed).toBe(0)
		expect(list:Head()).toBe(2)
		expect(counter.computed).toBe(2)
	end)

	it("should check the predicate at once", function()
		expect(function()
			LazyList.of(1):Filter(5 :: any)
		end).toThrow("Bad predicate")
	end)

	it("should raise the error of the predicate unchanged, and go on from that element on the next read", function()
		local thrown = { reason = "boom" }
		local asked = {}
		local failed = false
		local list = LazyList.of(1, 2, 3, 4):Filter(function(n: number)
			table.insert(asked, n)
			if n == 3 and not failed then
				failed = true
				error(thrown)
			end

			return n > 2
		end)

		local ok, caught = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:ToArray()).toEqual({ 3, 4 })
		expect(asked).toEqual({ 1, 2, 3, 3, 4 })
	end)
end)

describe("LazyList:FilterNot(predicate)", function()
	it("should keep the elements that fail", function()
		expect(LazyList.of(1, 2, 3, 4, 5, 6):FilterNot(isEven):ToArray()).toEqual({ 1, 3, 5 })
	end)

	it("should skip 30,000 elements that pass", function()
		local list = LazyList.from(1):FilterNot(function(n: number)
			return n <= 30000
		end)

		expect(list:Head()).toBe(30001)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:FilterNot(isEven)

		expect(counter.computed).toBe(0)
		expect(list:Take(2):ToArray()).toEqual({ 1, 3 })
		expect(counter.computed).toBe(3)
	end)

	it("should check the predicate at once", function()
		expect(function()
			LazyList.of(1):FilterNot(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:WithFilter(predicate)", function()
	it("should keep the elements that pass, as Filter does", function()
		expect(LazyList.of(1, 2, 3, 4):WithFilter(isEven):ToArray()).toEqual({ 2, 4 })
		expect(LazyList.from(1):WithFilter(isEven):Take(2):ToArray()).toEqual({ 2, 4 })
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		naturals:WithFilter(isEven)

		expect(counter.computed).toBe(0)
	end)

	it("should check the predicate at once", function()
		expect(function()
			LazyList.of(1):WithFilter(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:Collect(partialFunction)", function()
	it("should hold the results for the elements the partial function is defined for", function()
		local partialFunction = halvingEvens()

		expect(LazyList.of(1, 2, 3, 4):Collect(partialFunction):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.from(1):Collect(partialFunction):Take(3):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should ask the partial function once for each element, when it is needed", function()
		local partialFunction, counter = halvingEvens()
		local list = LazyList.of(1, 2, 3, 4):Collect(partialFunction)

		expect(counter.asked).toBe(0)
		expect(list:Head()).toBe(1)
		expect(counter.asked).toBe(2)
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(counter.asked).toBe(4)
	end)

	it("should skip 30,000 elements it is not defined for", function()
		local partialFunction = PartialFunction.new(function(n: number)
			return n > 30000
		end, function(n: number)
			return -n
		end)

		expect(LazyList.from(1):Collect(partialFunction):Head()).toBe(-30001)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Collect((halvingEvens()))

		expect(counter.computed).toBe(0)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
	end)

	it("should check the partial function at once", function()
		expect(function()
			LazyList.of(1):Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)

	it("should error when an element is read for which the partial function returns nil", function()
		local partialFunction = PartialFunction.new(function(_n: number)
			return true
		end, function(_n: number): any
			return nil
		end)
		local list = LazyList.of(1):Collect(partialFunction)

		expect(function()
			list:Head()
		end).toThrow("nil cannot be an element")
	end)

	it(
		"should raise the error of the partial function unchanged, and go on from that element on the next read",
		function()
			local thrown = { reason = "boom" }
			local asked = {}
			local failed = false
			local partialFunction = PartialFunction.new(function(n: number)
				table.insert(asked, n)
				if n == 3 and not failed then
					failed = true
					error(thrown)
				end

				return n > 2
			end, function(n: number)
				return n * 10
			end)
			local list = LazyList.of(1, 2, 3, 4):Collect(partialFunction)

			local ok, caught = pcall(function()
				return list:Head()
			end)

			expect(ok).toBe(false)
			expect(rawequal(caught, thrown)).toBe(true)
			expect(tostring(list)).toBe("LazyList(<not computed>)")
			expect(list:ToArray()).toEqual({ 30, 40 })
			expect(asked).toEqual({ 1, 2, 3, 3, 4 })
		end
	)
end)

describe("LazyList:Take(n)", function()
	it("should hold the first n elements", function()
		expect(LazyList.of(1, 2, 3):Take(2):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.from(1):Take(3):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should hold every element when there are fewer than n", function()
		expect(LazyList.of(1, 2):Take(5):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.of(1, 2):Take(math.huge):ToArray()).toEqual({ 1, 2 })
	end)

	it("should be empty for a count of 0 or less, without computing anything", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Take(0):ToArray()).toEqual({})
		expect(naturals:Take(-1):ToArray()).toEqual({})
		expect(naturals:Take(-math.huge):ToArray()).toEqual({})
		expect(counter.computed).toBe(0)
	end)

	it("should round the count down", function()
		expect(LazyList.from(1):Take(2.9):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.from(1):Take(0.5):ToArray()).toEqual({})
	end)

	it("should read the list as far as the nth element and no further", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Take(3)

		expect(counter.computed).toBe(0)
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(counter.computed).toBe(3)
		expect(list:Size()).toBe(3)
		expect(counter.computed).toBe(3)
	end)

	it("should check n at once", function()
		expect(function()
			LazyList.of(1):Take(0 / 0)
		end).toThrow("Bad n")
		expect(function()
			LazyList.of(1):Take("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("LazyList:TakeWhile(predicate)", function()
	it("should hold the elements up to the first that fails", function()
		local function small(n: number): boolean
			return n < 3
		end

		expect(LazyList.of(1, 2, 3, 1):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
		expect(LazyList.of(5, 1):TakeWhile(small):ToArray()).toEqual({})
		expect(LazyList.of(1, 2):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
	end)

	it("should end an infinite list", function()
		local list = LazyList.from(1):TakeWhile(function(n: number)
			return n * n < 30
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should call the predicate once for each element it reads", function()
		local calls = 0
		local list = LazyList.from(1):TakeWhile(function(n: number)
			calls += 1
			return n < 4
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(1)
		expect(calls).toBe(1)
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(calls).toBe(4)
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(calls).toBe(4)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		naturals:TakeWhile(isEven)

		expect(counter.computed).toBe(0)
	end)

	it("should check the predicate at once", function()
		expect(function()
			LazyList.of(1):TakeWhile(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:Drop(n)", function()
	it("should leave out the first n elements", function()
		expect(LazyList.of(1, 2, 3):Drop(1):ToArray()).toEqual({ 2, 3 })
		expect(LazyList.of(1, 2, 3):Drop(3):ToArray()).toEqual({})
		expect(LazyList.of(1, 2):Drop(5):ToArray()).toEqual({})
		expect(LazyList.of(1, 2):Drop(math.huge):ToArray()).toEqual({})
	end)

	it("should round the count down", function()
		expect(LazyList.of(1, 2, 3):Drop(1.9):ToArray()).toEqual({ 2, 3 })
	end)

	it("should drop nothing for a count below 1, sharing what is computed", function()
		local naturals, counter = countedNaturals()

		for _, n in ipairs({ 0, -1, 0.5, -math.huge }) do
			expect(naturals:Drop(n):Take(2):ToArray()).toEqual({ 1, 2 })
		end

		expect(counter.computed).toBe(2)
	end)

	it("should drop 100,000 elements", function()
		expect(LazyList.from(1):Drop(100000):Head()).toBe(100001)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Drop(5)

		expect(counter.computed).toBe(0)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:Head()).toBe(6)
		expect(counter.computed).toBe(6)
	end)

	it("should check n at once", function()
		expect(function()
			LazyList.of(1):Drop(0 / 0)
		end).toThrow("Bad n")
		expect(function()
			LazyList.of(1):Drop(nil :: any)
		end).toThrow("Bad n")
	end)
end)

describe("LazyList:DropWhile(predicate)", function()
	it("should leave out the elements up to the first that fails", function()
		local function small(n: number): boolean
			return n < 3
		end

		expect(LazyList.of(1, 2, 3, 1):DropWhile(small):ToArray()).toEqual({ 3, 1 })
		expect(LazyList.of(1, 2):DropWhile(small):ToArray()).toEqual({})
		expect(LazyList.of(3, 1):DropWhile(small):ToArray()).toEqual({ 3, 1 })
	end)

	it("should drop 30,000 elements", function()
		local list = LazyList.from(1):DropWhile(function(n: number)
			return n <= 30000
		end)

		expect(list:Head()).toBe(30001)
	end)

	it("should call the predicate once for each element up to the first that fails", function()
		local calls = 0
		local list = LazyList.of(1, 2, 3, 4):DropWhile(function(n: number)
			calls += 1
			return n < 3
		end)

		expect(calls).toBe(0)
		expect(list:ToArray()).toEqual({ 3, 4 })
		expect(calls).toBe(3)
		expect(list:ToArray()).toEqual({ 3, 4 })
		expect(calls).toBe(3)
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		naturals:DropWhile(isEven)

		expect(counter.computed).toBe(0)
	end)

	it("should check the predicate at once", function()
		expect(function()
			LazyList.of(1):DropWhile(5 :: any)
		end).toThrow("Bad predicate")
	end)

	it("should raise the error of the predicate unchanged, and go on from that element on the next read", function()
		local thrown = { reason = "boom" }
		local asked = {}
		local failed = false
		local list = LazyList.of(1, 2, 3, 4):DropWhile(function(n: number)
			table.insert(asked, n)
			if n == 2 and not failed then
				failed = true
				error(thrown)
			end

			return n < 3
		end)

		local ok, caught = pcall(function()
			return list:Head()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:ToArray()).toEqual({ 3, 4 })
		expect(asked).toEqual({ 1, 2, 2, 3 })
	end)
end)

describe("LazyList:Slice(from, to)", function()
	it("should hold the elements from position from to position to", function()
		expect(LazyList.from(1):Slice(3, 5):ToArray()).toEqual({ 3, 4, 5 })
		expect(LazyList.of("a", "b", "c"):Slice(2, 2):ToArray()).toEqual({ "b" })
		expect(LazyList.of("a", "b", "c"):Slice(1, 3):ToArray()).toEqual({ "a", "b", "c" })
	end)

	it("should stop at the ends", function()
		local list = LazyList.of("a", "b", "c")

		expect(list:Slice(0, 99):ToArray()).toEqual({ "a", "b", "c" })
		expect(list:Slice(-math.huge, math.huge):ToArray()).toEqual({ "a", "b", "c" })
		expect(list:Slice(2, math.huge):ToArray()).toEqual({ "b", "c" })
		expect(list:Slice(4, 5):ToArray()).toEqual({})
	end)

	it("should be empty when from is greater than to", function()
		expect(LazyList.from(1):Slice(3, 2):ToArray()).toEqual({})
		expect(LazyList.from(1):Slice(1, 0):ToArray()).toEqual({})
		expect(LazyList.from(1):Slice(math.huge, math.huge):ToArray()).toEqual({})
	end)

	it("should round its positions down", function()
		expect(LazyList.from(1):Slice(2.5, 3.9):ToArray()).toEqual({ 2, 3 })
	end)

	it("should go on without an end for an infinite list and an infinite to", function()
		expect(LazyList.from(1):Slice(3, math.huge):Take(2):ToArray()).toEqual({ 3, 4 })
	end)

	it("should read the list as far as position to and no further", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Slice(2, 3)

		expect(counter.computed).toBe(0)
		expect(list:ToArray()).toEqual({ 2, 3 })
		expect(counter.computed).toBe(3)
	end)

	it("should check its positions at once", function()
		expect(function()
			LazyList.of(1):Slice(0 / 0, 1)
		end).toThrow("Bad from")
		expect(function()
			LazyList.of(1):Slice(1, 0 / 0)
		end).toThrow("Bad to")
		expect(function()
			LazyList.of(1):Slice(1, "2" :: any)
		end).toThrow("Bad to")
	end)
end)

describe("LazyList:Zip(other)", function()
	it("should pair the elements by position, up to the end of the shorter", function()
		expect(LazyList.of(1, 2, 3):Zip({ "a", "b" }):MkString(", ")).toBe("(1, a), (2, b)")
		expect(LazyList.of(1):Zip({ "a", "b" }):MkString(", ")).toBe("(1, a)")
	end)

	it("should hold tuples", function()
		local pair: any = LazyList.of(1):Zip({ "a" }):Head()

		expect(Tuple.isTuple(pair)).toBe(true)
		expect(pair[1]).toBe(1)
		expect(pair[2]).toBe("a")
	end)

	it("should end with a finite list", function()
		expect(LazyList.from(1):Zip({ "a", "b" }):Size()).toBe(2)
	end)

	it("should pair two infinite lists", function()
		expect(LazyList.from(1):Zip(LazyList.from(10)):Take(2):MkString(", ")).toBe("(1, 10), (2, 11)")
	end)

	it("should not read a lazy list past the end of this list", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of("a", "b"):Zip(naturals)

		expect(counter.computed).toBe(0)
		expect(list:Size()).toBe(2)
		expect(counter.computed).toBe(2)
	end)

	it("should not read this list past the end of an array", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Zip({ "a" }):Size()).toBe(1)
		expect(counter.computed).toBe(1)
	end)

	it("should read other iterables when it is called", function()
		local array = { "a", "b" }
		local list = LazyList.from(1):Zip(array)
		array[1] = "z"

		expect(list:MkString(", ")).toBe("(1, a), (2, b)")
		expect(function()
			LazyList.from(1):Zip(5 :: any)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:ZipWithIndex()", function()
	it("should pair every element with its position, which starts at 1", function()
		expect(LazyList.of("a", "b"):ZipWithIndex():MkString(", ")).toBe("(a, 1), (b, 2)")
	end)

	it("should work on an infinite list", function()
		expect(LazyList.from(10):ZipWithIndex():Slice(3, 4):MkString(", ")).toBe("(12, 3), (13, 4)")
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		naturals:ZipWithIndex()

		expect(counter.computed).toBe(0)
	end)
end)

describe("LazyList:ZipAll(other, thisElement, thatElement)", function()
	it("should pair the elements up to the end of the longer, with stand-ins", function()
		expect(LazyList.of(1, 2, 3):ZipAll({ "a" }, 0, "-"):MkString(", ")).toBe("(1, a), (2, -), (3, -)")
		expect(LazyList.of(1):ZipAll({ "a", "b" }, 0, "-"):MkString(", ")).toBe("(1, a), (0, b)")
		expect(LazyList.of(1):ZipAll({ "a" }, 0, "-"):MkString(", ")).toBe("(1, a)")
	end)

	it("should work with an infinite list on either side", function()
		local list = LazyList.from(1):ZipAll({ "a" }, 0, "-")
		local other = LazyList.of("a"):ZipAll(LazyList.from(1), "-", 0)

		expect(list:Take(3):MkString(", ")).toBe("(1, a), (2, -), (3, -)")
		expect(other:Take(2):MkString(", ")).toBe("(a, 1), (-, 2)")
	end)

	it("should read a lazy list lazily", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of(1):ZipAll(naturals, 0, 0)

		expect(counter.computed).toBe(0)
		expect(list:Take(2):MkString(", ")).toBe("(1, 1), (0, 2)")
		expect(counter.computed).toBe(2)
	end)

	it("should error for a nil stand-in at once, also when it is not needed", function()
		expect(function()
			LazyList.of(1):ZipAll({ 1 }, nil :: any, 0)
		end).toThrow("nil cannot be an element")
		expect(function()
			LazyList.of(1):ZipAll({ 1 }, 0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should check the stand-ins before other, as List and IArray do", function()
		expect(function()
			LazyList.of(1):ZipAll(5 :: any, nil :: any, 0)
		end).toThrow("nil cannot be an element")
		expect(function()
			LazyList.of(1):ZipAll(5 :: any, 0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should read other iterables when it is called", function()
		local array = { "a" }
		local list = LazyList.of(1, 2):ZipAll(array, 0, "-")
		array[2] = "b"

		expect(list:MkString(", ")).toBe("(1, a), (2, -)")
		expect(function()
			LazyList.of(1):ZipAll(5 :: any, 0, 0)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:Prepended(element)", function()
	it("should put the element in front", function()
		expect(LazyList.of(2, 3):Prepended(1):ToArray()).toEqual({ 1, 2, 3 })
		expect(LazyList.empty():Prepended(1):ToArray()).toEqual({ 1 })
	end)

	it("should share the cells of the list and compute nothing", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Prepended(0)

		expect(tostring(list)).toBe("LazyList(0, <not computed>)")
		expect(counter.computed).toBe(0)
		expect(list:Apply(3)).toBe(2)
		expect(tostring(naturals)).toBe("LazyList(1, 2, <not computed>)")
		expect(naturals:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should error for a nil element", function()
		expect(function()
			LazyList.of(1):Prepended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList:PrependedAll(source)", function()
	it("should put the elements of the source in front", function()
		expect(LazyList.of(3, 4):PrependedAll({ 1, 2 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(LazyList.of(3):PrependedAll({}):ToArray()).toEqual({ 3 })
		expect(LazyList.empty():PrependedAll({ 1 }):ToArray()).toEqual({ 1 })
	end)

	it("should work on an infinite list", function()
		expect(LazyList.from(1):PrependedAll({ -1, 0 }):Take(3):ToArray()).toEqual({ -1, 0, 1 })
	end)

	it("should read a lazy list lazily", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of(0):PrependedAll(naturals)

		expect(counter.computed).toBe(0)
		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should read other iterables when it is called", function()
		local array = { 1 }
		local list = LazyList.of(2):PrependedAll(array)
		array[1] = 99

		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(function()
			LazyList.of(1):PrependedAll(5 :: any)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:Appended(element)", function()
	it("should put the element at the end", function()
		expect(LazyList.of(1, 2):Appended(3):ToArray()).toEqual({ 1, 2, 3 })
		expect(LazyList.empty():Appended(1):ToArray()).toEqual({ 1 })
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Appended(0)

		expect(tostring(list)).toBe("LazyList(<not computed>)")
		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should error for a nil element at once", function()
		expect(function()
			LazyList.of(1):Appended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList:AppendedAll(source)", function()
	it("should put the elements of the source at the end", function()
		expect(LazyList.of(1, 2):AppendedAll({ 3, 4 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(LazyList.of(1):AppendedAll({}):ToArray()).toEqual({ 1 })
		expect(LazyList.empty():AppendedAll(Option.some(1)):ToArray()).toEqual({ 1 })
	end)

	it("should read a lazy list lazily, once this list has ended", function()
		local naturals, counter = countedNaturals()
		local list = LazyList.of(0):AppendedAll(naturals)

		expect(list:Take(1):ToArray()).toEqual({ 0 })
		expect(counter.computed).toBe(0)
		expect(list:Take(3):ToArray()).toEqual({ 0, 1, 2 })
		expect(counter.computed).toBe(2)
	end)

	it("should read other iterables when it is called", function()
		local array = { 2 }
		local list = LazyList.of(1):AppendedAll(array)
		array[1] = 99

		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(function()
			LazyList.of(1):AppendedAll(5 :: any)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:Concat(source)", function()
	it("should put the elements of the source at the end", function()
		expect(LazyList.of(1):Concat({ 2, 3 }):ToArray()).toEqual({ 1, 2, 3 })
		expect(LazyList.of(1):Concat(LazyList.from(10)):Take(3):ToArray()).toEqual({ 1, 10, 11 })
		expect(LazyList.from(1):Concat({ 0 }):Take(2):ToArray()).toEqual({ 1, 2 })
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Concat(naturals)

		expect(counter.computed).toBe(0)
		expect(tostring(list)).toBe("LazyList(<not computed>)")
	end)

	it("should error for a source that is not iterable", function()
		expect(function()
			LazyList.of(1):Concat(5 :: any)
		end).toThrow("expected an array or a collection")
	end)

	it("should raise the error of the source unchanged, and go on with the source on the next read", function()
		local failing, thrown, asked = failingOnceAt(1)
		local list = LazyList.of(0):Concat(failing)

		local ok, caught = pcall(function()
			return list:ToArray()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(0, <not computed>)")
		expect(list:ToArray()).toEqual({ 0, 1, 2, 3 })
		expect(asked).toEqual({ 1, 1, 2, 3 })
	end)
end)

describe("LazyList:ScanLeft(zero, f)", function()
	it("should hold every intermediate result, starting with zero", function()
		expect(LazyList.of(1, 2, 3):ScanLeft(0, add):ToArray()).toEqual({ 0, 1, 3, 6 })
		expect(LazyList.of(1, 2, 3):ScanLeft(10, subtract):ToArray()).toEqual({ 10, 9, 7, 4 })
		expect(LazyList.empty():ScanLeft(0, add):ToArray()).toEqual({ 0 })
	end)

	it("should work on an infinite list", function()
		expect(LazyList.from(1):ScanLeft(0, add):Take(5):ToArray()).toEqual({ 0, 1, 3, 6, 10 })
	end)

	it("should call f once for each element after the first, when it is read", function()
		local calls = 0
		local list = LazyList.from(1):ScanLeft(0, function(total: number, n: number)
			calls += 1
			return total + n
		end)

		expect(calls).toBe(0)
		expect(list:Head()).toBe(0)
		expect(calls).toBe(0)
		expect(list:Apply(3)).toBe(3)
		expect(calls).toBe(2)
		expect(list:Apply(3)).toBe(3)
		expect(calls).toBe(2)
	end)

	it("should keep only the first result of f", function()
		local list = LazyList.of(1, 2):ScanLeft(0, function(total: number, n: number): ...any
			return total + n, "extra"
		end)

		expect(list:ToArray()).toEqual({ 0, 1, 3 })
	end)

	it("should check its arguments at once", function()
		expect(function()
			LazyList.of(1):ScanLeft(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			LazyList.of(1):ScanLeft(nil :: any, add)
		end).toThrow("nil cannot be an element")
	end)

	it("should error when an element is read for which f returns nil", function()
		local list = LazyList.of(1):ScanLeft(0, function(_total: number, _n: number): any
			return nil
		end)

		expect(list:Head()).toBe(0)
		expect(function()
			list:Apply(2)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("LazyList:Distinct()", function()
	it("should keep the first of several equal elements", function()
		expect(LazyList.of(1, 2, 1, 3, 2):Distinct():ToArray()).toEqual({ 1, 2, 3 })
		expect(LazyList.of(false, true, false):Distinct():ToArray()).toEqual({ false, true })
	end)

	it("should keep every NaN", function()
		local list = LazyList.of(0 / 0, 0 / 0, 1, 1):Distinct()

		expect(list:Size()).toBe(3)
		expect(list:Head()).toBeNan()
		expect(list:Apply(2)).toBeNan()
		expect(list:Apply(3)).toBe(1)
	end)

	it("should keep the first of several equal value objects", function()
		local first = Tuple.new(1, 2)
		local list = LazyList.of(first, Tuple.new(3, 4), Tuple.new(1, 2)):Distinct()

		expect(list:Size()).toBe(2)
		expect(rawequal(list:Head(), first)).toBe(true)
		expect(list:Apply(2) == Tuple.new(3, 4)).toBe(true)
	end)

	it("should compare a value object once with each different one it passed", function()
		local comparisons = 0
		local pointMetatable = {
			__eq = function(a: any, b: any): boolean
				if not rawequal(a, b) then
					comparisons += 1
				end

				return a.value == b.value
			end,
		}
		local function point(value: number): any
			return setmetatable({ value = value }, pointMetatable)
		end

		local list = LazyList.of(point(1), point(2), point(3), point(1)):Distinct()

		expect(list:Size()).toBe(3)
		expect(comparisons).toBe(4)
	end)

	it("should work on an infinite list", function()
		local list = LazyList.from(1):Map(function(n: number)
			return n % 3
		end)

		expect(list:Distinct():Take(3):ToArray()).toEqual({ 1, 2, 0 })
	end)

	it("should skip long runs of duplicates", function()
		local list = LazyList.fill(30000, 1):Concat({ 2 }):Distinct()

		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should remember what it passed for each result separately", function()
		local list = LazyList.of(1, 1, 2)
		local first = list:Distinct()
		local second = list:Distinct()

		expect(first:ToArray()).toEqual({ 1, 2 })
		expect(second:ToArray()).toEqual({ 1, 2 })
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		local list = naturals:Distinct()

		expect(counter.computed).toBe(0)
		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(counter.computed).toBe(2)
	end)
end)

describe("LazyList:DistinctBy(f)", function()
	it("should keep the first of several elements that give the same result", function()
		local words = LazyList.of("apple", "avocado", "banana", "blueberry", "cherry")
		local list = words:DistinctBy(function(word: string)
			return string.sub(word, 1, 1)
		end)

		expect(list:ToArray()).toEqual({ "apple", "banana", "cherry" })
	end)

	it("should compare results that are value objects by value, once with each different one it passed", function()
		local comparisons = 0
		local keyMetatable = {
			__eq = function(a: any, b: any): boolean
				if not rawequal(a, b) then
					comparisons += 1
				end

				return a.value == b.value
			end,
		}
		local list = LazyList.of(1, 2, 3, 4):DistinctBy(function(n: number): any
			return setmetatable({ value = n % 3 }, keyMetatable)
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(comparisons).toBe(4)
	end)

	it("should compare a nil result like any other", function()
		local list = LazyList.of(1, 2, 3, 4, 1):DistinctBy(function(n: number): any
			return if n > 2 then nil else n
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should keep every element whose result is NaN", function()
		local list = LazyList.of(1, 2, 3):DistinctBy(function(_n: number)
			return 0 / 0
		end)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should call f once for each element it reads", function()
		local calls = 0
		local list = LazyList.of(1, 2, 3, 4):DistinctBy(function(n: number)
			calls += 1
			return n % 2
		end)

		expect(calls).toBe(0)
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(calls).toBe(4)
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(calls).toBe(4)
	end)

	it("should pass the same elements when f yields and another thread reads meanwhile", function()
		local testThread = coroutine.running()
		local yielded = false
		local list = LazyList.of(1, 2):DistinctBy(function(n: number)
			if not yielded and coroutine.running() ~= testThread then
				yielded = true
				yieldUnlessIn(testThread)
			end

			return n
		end)

		local reader = coroutine.create(function()
			return list:Head()
		end)

		expect(coroutine.resume(reader)).toBe(true)
		expect(list:Head()).toBe(1)

		local ok, head = coroutine.resume(reader)
		expect(ok).toBe(true)
		expect(head).toBe(1)
		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should check f at once", function()
		expect(function()
			LazyList.of(1):DistinctBy(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should raise the error of f unchanged, and go on from that element on the next read", function()
		local thrown = { reason = "boom" }
		local asked = {}
		local failed = false
		local list = LazyList.of(1, 1, 2, 3):DistinctBy(function(n: number)
			table.insert(asked, n)
			if n == 2 and not failed then
				failed = true
				error(thrown)
			end

			return n
		end)

		local ok, caught = pcall(function()
			return list:ToArray()
		end)

		expect(ok).toBe(false)
		expect(rawequal(caught, thrown)).toBe(true)
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(asked).toEqual({ 1, 1, 2, 2, 3 })
	end)
end)

describe("LazyList:TapEach(f)", function()
	it("should call f with each element when it is first read", function()
		local seen = {}
		local list = LazyList.of(1, 2, 3):TapEach(function(n: number)
			table.insert(seen, n)
		end)

		expect(seen).toEqual({})
		expect(list:Head()).toBe(1)
		expect(seen).toEqual({ 1 })
		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(seen).toEqual({ 1, 2 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should compute nothing before it is read", function()
		local naturals, counter = countedNaturals()
		naturals:TapEach(function(_n: number)
			return nil
		end)

		expect(counter.computed).toBe(0)
	end)

	it("should check f at once", function()
		expect(function()
			LazyList.of(1):TapEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList:Tail()", function()
	it("should leave out the first element", function()
		expect(LazyList.of(1, 2, 3):Tail():ToArray()).toEqual({ 2, 3 })
		expect(LazyList.of(1):Tail():IsEmpty()).toBe(true)
	end)

	it("should compute the first element and nothing after it", function()
		local naturals, counter = countedNaturals()
		local tail = naturals:Tail()

		expect(counter.computed).toBe(1)
		expect(tostring(tail)).toBe("LazyList(<not computed>)")
	end)

	it("should return the same object every time", function()
		local list = LazyList.from(1)

		expect(rawequal(list:Tail(), list:Tail())).toBe(true)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Tail()
		end).toThrow("[LazyList.Tail] - tail of empty LazyList")
		expect(function()
			LazyList.of(1):Filter(isEven):Tail()
		end).toThrow("[LazyList.Tail] - tail of empty LazyList")
	end)
end)

describe("LazyList:IsEmpty()", function()
	it("should be true only for the empty list", function()
		expect(LazyList.empty():IsEmpty()).toBe(true)
		expect(LazyList.of(1):IsEmpty()).toBe(false)
		expect(LazyList.of(false):IsEmpty()).toBe(false)
		expect(LazyList.of(1, 3):Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should compute the first element and nothing after it", function()
		local naturals, counter = countedNaturals()

		expect(naturals:IsEmpty()).toBe(false)
		expect(counter.computed).toBe(1)
	end)
end)

describe("LazyList:NonEmpty()", function()
	it("should be true when the list has an element", function()
		expect(LazyList.of(1):NonEmpty()).toBe(true)
		expect(LazyList.of(false):NonEmpty()).toBe(true)
		expect(LazyList.empty():NonEmpty()).toBe(false)
	end)

	it("should compute the first element and nothing after it", function()
		local naturals, counter = countedNaturals()

		expect(naturals:NonEmpty()).toBe(true)
		expect(counter.computed).toBe(1)
	end)
end)

describe("LazyList:Head()", function()
	it("should return the first element", function()
		expect(LazyList.from(7):Head()).toBe(7)
		expect(LazyList.of(false, true):Head()).toBe(false)
	end)

	it("should compute the first element and nothing after it", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Head()).toBe(1)
		expect(counter.computed).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Head()
		end).toThrow("[LazyList.Head] - head of empty LazyList")
	end)
end)

describe("LazyList:HeadOption()", function()
	it("should return the first element in a Some, or None", function()
		expect(tostring(LazyList.of(1, 2):HeadOption())).toBe("Some(1)")
		expect(tostring(LazyList.of(false):HeadOption())).toBe("Some(false)")
		expect(LazyList.empty():HeadOption():IsEmpty()).toBe(true)
	end)

	it("should compute the first element and nothing after it", function()
		local naturals, counter = countedNaturals()

		expect(tostring(naturals:HeadOption())).toBe("Some(1)")
		expect(counter.computed).toBe(1)
	end)
end)

describe("LazyList:Apply(index)", function()
	it("should return the element at a position", function()
		local squares = LazyList.from(1):Map(function(n: number)
			return n * n
		end)

		expect(squares:Apply(1)).toBe(1)
		expect(squares:Apply(4)).toBe(16)
		expect(LazyList.of("a", "b"):Apply(2)).toBe("b")
	end)

	it("should compute the elements up to the position and no further", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Apply(3)).toBe(3)
		expect(counter.computed).toBe(3)
	end)

	it("should reach position 100,000", function()
		expect(LazyList.from(1):Apply(100000)).toBe(100000)
	end)

	it("should error for a number that is not the position of an element", function()
		local list = LazyList.of("a", "b")

		expect(function()
			list:Apply(3)
		end).toThrow("[LazyList.Apply] - index out of bounds: 3")
		expect(function()
			list:Apply(0)
		end).toThrow("[LazyList.Apply] - index out of bounds: 0")
		expect(function()
			list:Apply(-1)
		end).toThrow("[LazyList.Apply] - index out of bounds: -1")
		expect(function()
			list:Apply(1.5)
		end).toThrow("[LazyList.Apply] - index out of bounds: 1.5")
		expect(function()
			list:Apply(0 / 0)
		end).toThrow("[LazyList.Apply] - index out of bounds")
		expect(function()
			LazyList.from(1):Apply(math.huge)
		end).toThrow("[LazyList.Apply] - index out of bounds: inf")
	end)

	it("should error for an index that is not a number", function()
		expect(function()
			LazyList.of(1):Apply("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("LazyList:Lift(index)", function()
	it("should return the element at a position in a Some, or None", function()
		local list = LazyList.of("a", "b")

		expect(tostring(list:Lift(2))).toBe("Some(b)")
		expect(list:Lift(3):IsEmpty()).toBe(true)
		expect(list:Lift(0):IsEmpty()).toBe(true)
		expect(list:Lift(1.5):IsEmpty()).toBe(true)
		expect(list:Lift(0 / 0):IsEmpty()).toBe(true)
		expect(LazyList.from(1):Lift(math.huge):IsEmpty()).toBe(true)
	end)

	it("should compute the elements up to the position and no further", function()
		local naturals, counter = countedNaturals()

		expect(tostring(naturals:Lift(2))).toBe("Some(2)")
		expect(counter.computed).toBe(2)
	end)

	it("should error for an index that is not a number", function()
		expect(function()
			LazyList.of(1):Lift("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("LazyList:IsDefinedAt(index)", function()
	it("should be true when there is an element at the position", function()
		local list = LazyList.of("a", "b")

		expect(list:IsDefinedAt(1)).toBe(true)
		expect(list:IsDefinedAt(2)).toBe(true)
		expect(list:IsDefinedAt(3)).toBe(false)
		expect(list:IsDefinedAt(0)).toBe(false)
		expect(list:IsDefinedAt(1.5)).toBe(false)
		expect(list:IsDefinedAt(0 / 0)).toBe(false)
		expect(LazyList.from(1):IsDefinedAt(math.huge)).toBe(false)
	end)

	it("should compute the elements up to the position and no further", function()
		local naturals, counter = countedNaturals()

		expect(naturals:IsDefinedAt(4)).toBe(true)
		expect(counter.computed).toBe(4)
	end)

	it("should error for an index that is not a number", function()
		expect(function()
			LazyList.of(1):IsDefinedAt("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("LazyList:Find(predicate)", function()
	it("should return the first element that passes in a Some, or None", function()
		expect(tostring(LazyList.of(1, 2, 3, 4):Find(isEven))).toBe("Some(2)")
		expect(LazyList.of(1, 3):Find(isEven):IsEmpty()).toBe(true)
		expect(tostring(LazyList.of(true, false):Find(function(value: boolean)
			return not value
		end))).toBe("Some(false)")
	end)

	it("should compute the elements up to the one found", function()
		local naturals, counter = countedNaturals()

		expect(tostring(naturals:Find(function(n: number)
			return n * n > 50
		end))).toBe("Some(8)")
		expect(counter.computed).toBe(8)
	end)

	it("should check the predicate", function()
		expect(function()
			LazyList.of(1):Find(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:Exists(predicate)", function()
	it("should be true when an element passes", function()
		expect(LazyList.of(1, 2):Exists(isEven)).toBe(true)
		expect(LazyList.of(1, 3):Exists(isEven)).toBe(false)
		expect(LazyList.empty():Exists(isEven)).toBe(false)
	end)

	it("should compute the elements up to the first that passes", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Exists(function(n: number)
			return n > 10
		end)).toBe(true)
		expect(counter.computed).toBe(11)
	end)

	it("should check the predicate", function()
		expect(function()
			LazyList.of(1):Exists(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:ForAll(predicate)", function()
	it("should be true when every element passes", function()
		expect(LazyList.of(2, 4, 6):ForAll(isEven)).toBe(true)
		expect(LazyList.of(2, 3):ForAll(isEven)).toBe(false)
		expect(LazyList.empty():ForAll(isEven)).toBe(true)
	end)

	it("should compute the elements up to the first that fails", function()
		local naturals, counter = countedNaturals()

		expect(naturals:ForAll(function(n: number)
			return n < 5
		end)).toBe(false)
		expect(counter.computed).toBe(5)
	end)

	it("should check the predicate", function()
		expect(function()
			LazyList.of(1):ForAll(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:Contains(element)", function()
	it("should be true when an element equals the value", function()
		expect(LazyList.of(1, 2):Contains(2)).toBe(true)
		expect(LazyList.of(1, 2):Contains(3)).toBe(false)
		expect(LazyList.of(false):Contains(false)).toBe(true)
		expect(LazyList.of(0 / 0):Contains(0 / 0)).toBe(false)
	end)

	it("should compute the elements up to the one found", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Contains(42)).toBe(true)
		expect(counter.computed).toBe(42)
	end)

	it("should be false for nil without computing anything", function()
		local naturals, counter = countedNaturals()

		expect(naturals:Contains(nil :: any)).toBe(false)
		expect(counter.computed).toBe(0)
	end)
end)

describe("LazyList:IndexOf(element, from)", function()
	it("should return the position of the first element that equals the value", function()
		local letters = LazyList.of("a", "b", "a")

		expect(letters:IndexOf("a")).toBe(1)
		expect(letters:IndexOf("b")).toBe(2)
		expect(letters:IndexOf("c")).toBeNil()
	end)

	it("should start the search at from", function()
		local letters = LazyList.of("a", "b", "a")

		expect(letters:IndexOf("a", 2)).toBe(3)
		expect(letters:IndexOf("a", 3)).toBe(3)
		expect(letters:IndexOf("a", 4)).toBeNil()
		expect(letters:IndexOf("a", 0)).toBe(1)
		expect(letters:IndexOf("a", -math.huge)).toBe(1)
		expect(letters:IndexOf("a", 1.9)).toBe(1)
		expect(letters:IndexOf("a", 2.5)).toBe(3)
	end)

	it("should compute the elements up to the one found", function()
		local naturals, counter = countedNaturals()

		expect(naturals:IndexOf(5)).toBe(5)
		expect(counter.computed).toBe(5)
	end)

	it("should find nothing for nil or an infinite from, without computing anything", function()
		local naturals, counter = countedNaturals()

		expect(naturals:IndexOf(nil :: any)).toBeNil()
		expect(naturals:IndexOf(1, math.huge)).toBeNil()
		expect(counter.computed).toBe(0)
	end)

	it("should check from", function()
		expect(function()
			LazyList.of(1):IndexOf(1, 0 / 0)
		end).toThrow("Bad from")
	end)
end)

describe("LazyList:IndexWhere(predicate, from)", function()
	it("should return the position of the first element that passes", function()
		expect(LazyList.from(1):IndexWhere(function(n: number)
			return n * n > 50
		end)).toBe(8)
		expect(LazyList.of(1, 3):IndexWhere(isEven)).toBeNil()
	end)

	it("should start the search at from, without asking about the elements before it", function()
		local calls = 0
		local list = LazyList.of(2, 4, 5, 6)
		local function counted(n: number): boolean
			calls += 1
			return isEven(n)
		end

		expect(list:IndexWhere(counted, 3)).toBe(4)
		expect(calls).toBe(2)
		expect(list:IndexWhere(isEven, 0)).toBe(1)
		expect(list:IndexWhere(isEven, 1.5)).toBe(1)
		expect(list:IndexWhere(isEven, 5)).toBeNil()
	end)

	it("should find nothing for an infinite from, without computing anything", function()
		local naturals, counter = countedNaturals()

		expect(naturals:IndexWhere(isEven, math.huge)).toBeNil()
		expect(counter.computed).toBe(0)
	end)

	it("should check its arguments", function()
		expect(function()
			LazyList.of(1):IndexWhere(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			LazyList.of(1):IndexWhere(isEven, 0 / 0)
		end).toThrow("Bad from")
	end)
end)

describe("LazyList:SameElements(other)", function()
	it("should be true when other holds equal elements in the same order", function()
		expect(LazyList.of(1, 2, 3):SameElements({ 1, 2, 3 })).toBe(true)
		expect(LazyList.of(1, 2, 3):SameElements(LazyList.of(1, 2, 3))).toBe(true)
		expect(LazyList.empty():SameElements({})).toBe(true)
	end)

	it("should be false for other elements or another length", function()
		expect(LazyList.of(1, 2, 3):SameElements({ 1, 2, 4 })).toBe(false)
		expect(LazyList.of(1, 2):SameElements({ 1, 2, 3 })).toBe(false)
		expect(LazyList.of(1, 2, 3):SameElements({ 1, 2 })).toBe(false)
		expect(LazyList.of(0 / 0):SameElements({ 0 / 0 })).toBe(false)
	end)

	it("should stop at the first difference", function()
		expect(LazyList.from(1):SameElements({ 1, 2, 4 })).toBe(false)
		expect(LazyList.from(1):SameElements(LazyList.from(2))).toBe(false)

		local naturals, counter = countedNaturals()
		expect(naturals:SameElements({ 1, 5 })).toBe(false)
		expect(counter.computed).toBe(2)
	end)

	it("should read a lazy list lazily", function()
		local naturals, counter = countedNaturals()

		expect(LazyList.of(1, 2):SameElements(naturals)).toBe(false)
		expect(counter.computed).toBe(3)
	end)

	it("should stop where both lists reach the same list", function()
		local list = LazyList.from(1)

		expect(list:SameElements(list)).toBe(true)
		expect(list:Prepended(0):SameElements(list:Prepended(0))).toBe(true)
	end)

	it("should stop at a list that took over the state of another, also when it holds NaN", function()
		local rest = LazyList.of(0 / 0)
		local consed = LazyList.cons(1, function()
			return rest
		end)

		expect(consed:Tail():SameElements(rest)).toBe(true)
		expect(rest:SameElements(consed:Tail())).toBe(true)
	end)

	it("should error for an other that is not iterable", function()
		expect(function()
			LazyList.of(1):SameElements(5 :: any)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:StartsWith(other, offset)", function()
	it("should be true when the list begins with the elements of other", function()
		expect(LazyList.from(1):StartsWith({ 1, 2, 3 })).toBe(true)
		expect(LazyList.from(1):StartsWith({ 1, 3 })).toBe(false)
		expect(LazyList.of(1, 2):StartsWith({ 1, 2 })).toBe(true)
		expect(LazyList.of(1, 2):StartsWith({ 1, 2, 3 })).toBe(false)
	end)

	it("should start comparing at offset", function()
		local list = LazyList.from(1)

		expect(list:StartsWith({ 5, 6 }, 5)).toBe(true)
		expect(list:StartsWith({ 5, 6 }, 4)).toBe(false)
		expect(list:StartsWith({ 1, 2 }, 0)).toBe(true)
		expect(list:StartsWith({ 1, 2 }, -math.huge)).toBe(true)
		expect(list:StartsWith({ 2, 3 }, 2.9)).toBe(true)
		expect(LazyList.of(1, 2):StartsWith({ 2 }, 3)).toBe(false)
		expect(list:StartsWith({ 1 }, math.huge)).toBe(false)
	end)

	it("should be true for an empty other at any offset", function()
		expect(LazyList.of(1):StartsWith({})).toBe(true)
		expect(LazyList.of(1):StartsWith({}, 10)).toBe(true)
		expect(LazyList.empty():StartsWith(LazyList.empty(), math.huge)).toBe(true)
	end)

	it("should compute the list only as far as the comparison needs", function()
		local naturals, counter = countedNaturals()

		expect(naturals:StartsWith({ 1, 2 })).toBe(true)
		expect(counter.computed).toBe(2)
		expect(naturals:StartsWith({ 4, 6 }, 4)).toBe(false)
		expect(counter.computed).toBe(5)
	end)

	it("should read a lazy list lazily", function()
		local naturals, counter = countedNaturals()

		expect(LazyList.of(1, 5):StartsWith(naturals)).toBe(false)
		expect(counter.computed).toBe(2)
		expect(LazyList.from(1):StartsWith(naturals:Take(4))).toBe(true)
		expect(counter.computed).toBe(4)
	end)

	it("should check its arguments", function()
		expect(function()
			LazyList.of(1):StartsWith({ 1 }, 0 / 0)
		end).toThrow("Bad offset")
		expect(function()
			LazyList.of(1):StartsWith(5 :: any)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("LazyList:CollectFirst(partialFunction)", function()
	it("should return the result for the first element it is defined for in a Some, or None", function()
		local partialFunction = halvingEvens()

		expect(tostring(LazyList.from(7):CollectFirst(partialFunction))).toBe("Some(4)")
		expect(LazyList.of(1, 3):CollectFirst(partialFunction):IsEmpty()).toBe(true)
	end)

	it("should hold a nil result in a Some", function()
		local partialFunction = PartialFunction.new(function(_n: number)
			return true
		end, function(_n: number): any
			return nil
		end)
		local found = LazyList.of(1):CollectFirst(partialFunction)

		expect(found:IsDefined()).toBe(true)
		expect(found:Get()).toBeNil()
	end)

	it("should ask the partial function once for each element up to the one found", function()
		local partialFunction, counter = halvingEvens()
		local naturals, computed = countedNaturals()

		expect(tostring(naturals:Drop(2):CollectFirst(partialFunction))).toBe("Some(2)")
		expect(counter.asked).toBe(2)
		expect(computed.computed).toBe(4)
	end)

	it("should check the partial function", function()
		expect(function()
			LazyList.of(1):CollectFirst(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("LazyList:Force()", function()
	it("should compute every element and return the list itself", function()
		local list = LazyList.of(1, 2, 3)

		expect(rawequal(list:Force(), list)).toBe(true)
		expect(tostring(list)).toBe("LazyList(1, 2, 3)")
	end)

	it("should return for a list that repeats itself", function()
		local ones = makeOnes()

		expect(rawequal(ones:Force(), ones)).toBe(true)
		expect(tostring(ones)).toBe("LazyList(1, <cycle>)")

		local alternating = makeAlternating():Prepended("x")
		alternating:Force()
		expect(tostring(alternating)).toBe("LazyList(x, a, b, <cycle>)")
	end)

	it("should compute 30,000 elements", function()
		local list = LazyList.range(0, 30000):Map(double):Force()

		expect(list:KnownSize()).toBe(30000)
	end)

	it("should raise the error of an element and keep what is computed", function()
		local list = LazyList.of(1, 2):Map(function(n: number)
			if n == 2 then
				error("boom")
			end

			return n
		end)

		expect(function()
			list:Force()
		end).toThrow("boom")
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
	end)
end)

describe("LazyList:Size()", function()
	it("should count the elements", function()
		expect(LazyList.of(1, 2, 3):Size()).toBe(3)
		expect(LazyList.empty():Size()).toBe(0)
		expect(LazyList.of(1, 2, 3, 4):Filter(isEven):Size()).toBe(2)
	end)

	it("should compute the whole list", function()
		local list, counter = countedOf(1, 2, 3)

		expect(list:Size()).toBe(3)
		expect(counter.computed).toBe(3)
		expect(tostring(list)).toBe("LazyList(1, 2, 3)")
	end)

	it("should count 30,000 elements", function()
		expect(LazyList.range(0, 30000):Size()).toBe(30000)
	end)
end)

describe("LazyList:Length()", function()
	it("should count the elements, as Size does", function()
		expect(LazyList.of(1, 2, 3):Length()).toBe(3)
		expect(LazyList.empty():Length()).toBe(0)
	end)
end)

describe("LazyList:KnownSize()", function()
	it("should be nil while the list is not completely computed", function()
		local list = LazyList.of(1, 2, 3)

		expect(list:KnownSize()).toBeNil()
		list:Apply(2)
		expect(list:KnownSize()).toBeNil()
		list:Apply(3)
		expect(list:KnownSize()).toBe(3)
	end)

	it("should be the size once the list is computed", function()
		for size = 0, 5 do
			local list = LazyList.range(0, size):Map(double)

			expect(list:KnownSize()).toBe(if size == 0 then 0 else nil)
			list:Force()
			expect(list:KnownSize()).toBe(size)
		end

		expect(LazyList.empty():KnownSize()).toBe(0)
	end)

	it("should be nil for a list that repeats itself", function()
		local ones = makeOnes():Force()
		local alternating = makeAlternating():Force()

		expect(ones:KnownSize()).toBeNil()
		expect(alternating:KnownSize()).toBeNil()
	end)

	it("should compute nothing", function()
		local naturals, counter = countedNaturals()

		expect(naturals:KnownSize()).toBeNil()
		expect(counter.computed).toBe(0)
	end)
end)

describe("LazyList:Last()", function()
	it("should return the last element", function()
		expect(LazyList.of(1, 2, 3):Last()).toBe(3)
		expect(LazyList.of(1 :: any, false):Last()).toBe(false)
		expect(LazyList.of(1):Last()).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Last()
		end).toThrow("[LazyList.Last] - last of empty LazyList")
	end)
end)

describe("LazyList:LastOption()", function()
	it("should return the last element in a Some, or None", function()
		expect(tostring(LazyList.of(1, 2, 3):LastOption())).toBe("Some(3)")
		expect(tostring(LazyList.of(1 :: any, false):LastOption())).toBe("Some(false)")
		expect(LazyList.empty():LastOption():IsEmpty()).toBe(true)
	end)
end)

describe("LazyList:ForEach(f)", function()
	it("should call f with every element, in order", function()
		local seen = {}
		LazyList.of("a", "b", "c"):ForEach(function(letter: string)
			table.insert(seen, letter)
		end)

		expect(seen).toEqual({ "a", "b", "c" })
	end)

	it("should compute one element at a time", function()
		local log = {}
		local list = LazyList.of(1, 2):TapEach(function(n: number)
			table.insert(log, "computed " .. n)
		end)

		list:ForEach(function(n: number)
			table.insert(log, "visited " .. n)
		end)

		expect(log).toEqual({ "computed 1", "visited 1", "computed 2", "visited 2" })
	end)

	it("should let the functions that compute the elements yield", function()
		local list = waitingOf(1, 2)
		local seen = {}
		local reader = coroutine.create(function()
			list:ForEach(function(value: number)
				table.insert(seen, value)
			end)
		end)

		expect(coroutine.resume(reader)).toBe(true)
		expect(seen).toEqual({})
		expect(coroutine.resume(reader)).toBe(true)
		expect(seen).toEqual({ 1 })
		expect(coroutine.resume(reader)).toBe(true)
		expect(seen).toEqual({ 1, 2 })
		expect(coroutine.status(reader)).toBe("dead")
	end)

	it("should not call f for the empty list", function()
		local calls = 0
		LazyList.empty():ForEach(function(_value: any)
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should check f", function()
		expect(function()
			LazyList.of(1):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList:FoldLeft(zero, f)", function()
	it("should combine the elements from the first to the last", function()
		local list = LazyList.of("a", "b", "c")

		expect(list:FoldLeft("", function(text: string, letter: string)
			return text .. letter
		end)).toBe("abc")
		expect(LazyList.of(1, 2, 3):FoldLeft(0, subtract)).toBe(-6)
	end)

	it("should return zero for the empty list", function()
		expect(LazyList.empty():FoldLeft(5, add)).toBe(5)
		expect(LazyList.empty():FoldLeft(nil :: any, add)).toBeNil()
	end)

	it("should return exactly one value", function()
		local function twoResults(total: number, n: number): ...any
			return total + n, "extra"
		end

		expect(select("#", LazyList.of(1, 2):FoldLeft(0, twoResults))).toBe(1)
		expect(LazyList.of(1, 2):FoldLeft(0, twoResults)).toBe(3)
	end)

	it("should check f", function()
		expect(function()
			LazyList.of(1):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList:Fold(zero, f)", function()
	it("should combine the elements as FoldLeft does", function()
		expect(LazyList.range(1, 5):Fold(0, add)).toBe(10)
		expect(LazyList.of(1, 2, 3):Fold(0, subtract)).toBe(-6)
		expect(LazyList.empty():Fold(7, add)).toBe(7)
	end)
end)

describe("LazyList:Reduce(f)", function()
	it("should combine the elements from the first to the last, starting with the first", function()
		expect(LazyList.of(3, 9, 4):Reduce(math.max)).toBe(9)
		expect(LazyList.of(1, 2, 3):Reduce(subtract)).toBe(-4)
	end)

	it("should return the only element without calling f", function()
		local calls = 0

		expect(LazyList.of(5):Reduce(function(a: number, _b: number)
			calls += 1
			return a
		end)).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value", function()
		local function twoResults(a: number, b: number): ...any
			return a + b, "extra"
		end

		expect(select("#", LazyList.of(1, 2):Reduce(twoResults))).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Reduce(add)
		end).toThrow("[LazyList.Reduce] - empty collection")
	end)

	it("should check f", function()
		expect(function()
			LazyList.of(1):Reduce(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList:ReduceOption(f)", function()
	it("should return the result in a Some, or None", function()
		expect(tostring(LazyList.of(3, 9, 4):ReduceOption(math.max))).toBe("Some(9)")
		expect(tostring(LazyList.of(1, 2, 3):ReduceOption(subtract))).toBe("Some(-4)")
		expect(LazyList.empty():ReduceOption(add):IsEmpty()).toBe(true)
	end)

	it("should check f, also for the empty list", function()
		expect(function()
			LazyList.empty():ReduceOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("LazyList:Count(predicate)", function()
	it("should count the elements that pass", function()
		expect(LazyList.range(1, 11):Count(function(n: number)
			return n % 3 == 0
		end)).toBe(3)
		expect(LazyList.empty():Count(isEven)).toBe(0)
	end)

	it("should check the predicate", function()
		expect(function()
			LazyList.of(1):Count(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("LazyList:Sum()", function()
	it("should add the elements", function()
		expect(LazyList.from(1):Take(100):Sum()).toBe(5050)
		expect(LazyList.of(0.5, 0.25):Sum()).toBe(0.75)
	end)

	it("should be 0 for the empty list", function()
		expect(LazyList.empty():Sum()).toBe(0)
	end)

	it("should raise Luau's error for an element that cannot be added", function()
		expect(function()
			LazyList.of({} :: any):Sum()
		end).toThrow("attempt to perform arithmetic")
	end)
end)

describe("LazyList:Product()", function()
	it("should multiply the elements", function()
		expect(LazyList.range(1, 6):Product()).toBe(120)
		expect(LazyList.of(-2, 0.5):Product()).toBe(-1)
	end)

	it("should be 1 for the empty list", function()
		expect(LazyList.empty():Product()).toBe(1)
	end)
end)

describe("LazyList:Min(ordering)", function()
	it("should return the smallest element", function()
		expect(LazyList.of(3, 1, 2):Min()).toBe(1)
		expect(LazyList.of("pear", "fig", "apple"):Min()).toBe("apple")
	end)

	it("should compare by the ordering, and keep the first of several smallest", function()
		local byLength = Ordering.by(function(word: string)
			return #word
		end)

		expect(LazyList.of("pear", "fig", "apple"):Min(byLength)).toBe("fig")
		expect(LazyList.of("bb", "aa", "cc"):Min(byLength)).toBe("bb")
	end)

	it("should read a NaN comparison as a tie", function()
		local first = { value = math.huge }
		local second = { value = math.huge }
		local ordering = Ordering.new(function(a: { value: number }, b: { value: number })
			return a.value - b.value
		end)

		expect(rawequal(LazyList.of(first, second):Min(ordering), first)).toBe(true)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Min()
		end).toThrow("[LazyList.Min] - empty collection")
	end)

	it("should check the ordering", function()
		expect(function()
			LazyList.of(1):Min(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("LazyList:Max(ordering)", function()
	it("should return the largest element", function()
		expect(LazyList.of(3, 1, 2):Max()).toBe(3)
	end)

	it("should compare by the ordering, and keep the first of several largest", function()
		local byLength = Ordering.by(function(word: string)
			return #word
		end)

		expect(LazyList.of("pear", "fig", "apple"):Max(byLength)).toBe("apple")
		expect(LazyList.of("bb", "aa", "c"):Max(byLength)).toBe("bb")
	end)

	it("should read a NaN comparison as a tie", function()
		local first = { value = math.huge }
		local second = { value = math.huge }
		local ordering = Ordering.new(function(a: { value: number }, b: { value: number })
			return a.value - b.value
		end)

		expect(rawequal(LazyList.of(first, second):Max(ordering), first)).toBe(true)
	end)

	it("should error for the empty list", function()
		expect(function()
			LazyList.empty():Max()
		end).toThrow("[LazyList.Max] - empty collection")
	end)

	it("should check the ordering", function()
		expect(function()
			LazyList.of(1):Max(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("LazyList:MinOption(ordering)", function()
	it("should return the smallest element in a Some, or None", function()
		local byLength = Ordering.by(function(word: string)
			return #word
		end)

		expect(tostring(LazyList.of(3, 1, 2):MinOption())).toBe("Some(1)")
		expect(tostring(LazyList.of("bb", "aa", "c"):MinOption(byLength))).toBe("Some(c)")
		expect(LazyList.empty():MinOption():IsEmpty()).toBe(true)
	end)

	it("should check the ordering", function()
		expect(function()
			LazyList.of(1):MinOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("LazyList:MaxOption(ordering)", function()
	it("should return the largest element in a Some, or None", function()
		local byLength = Ordering.by(function(word: string)
			return #word
		end)

		expect(tostring(LazyList.of(3, 1, 2):MaxOption())).toBe("Some(3)")
		expect(tostring(LazyList.of("bb", "aa", "c"):MaxOption(byLength))).toBe("Some(bb)")
		expect(LazyList.empty():MaxOption():IsEmpty()).toBe(true)
	end)

	it("should check the ordering", function()
		expect(function()
			LazyList.of(1):MaxOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("LazyList:MkString(startOrSeparator, separator, finish)", function()
	it("should join the elements", function()
		local list = LazyList.of(1, 2, 3)

		expect(list:MkString()).toBe("123")
		expect(list:MkString(", ")).toBe("1, 2, 3")
		expect(list:MkString("[", ", ", "]")).toBe("[1, 2, 3]")
		expect(list:MkString("[", ", ")).toBe("[1, 2, 3")
		expect(list:MkString(nil, nil, "]")).toBe("123]")
		expect(LazyList.empty():MkString("[", ", ", "]")).toBe("[]")
	end)

	it("should show the elements as Scala does", function()
		local list = LazyList.of(Tuple.new(1, Tuple.new(2, 3)), Tuple.new("a", "b"))

		expect(list:MkString(", ")).toBe("(1, (2, 3)), (a, b)")
	end)

	it("should check its arguments", function()
		expect(function()
			LazyList.of(1):MkString(5 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			LazyList.of(1):MkString("[", 5 :: any)
		end).toThrow("Bad separator")
		expect(function()
			LazyList.of(1):MkString("[", ", ", 5 :: any)
		end).toThrow("Bad finish")
	end)
end)

describe("LazyList:Reverse()", function()
	it("should hold the elements in the opposite order, computed", function()
		local list = LazyList.of(1, 2, 3):Reverse()

		expect(tostring(list)).toBe("LazyList(3, 2, 1)")
		expect(list:ToArray()).toEqual({ 3, 2, 1 })
		expect(LazyList.empty():Reverse():IsEmpty()).toBe(true)
	end)

	it("should reverse 30,000 elements", function()
		local list = LazyList.range(0, 30000):Reverse()

		expect(list:Head()).toBe(29999)
		expect(list:Last()).toBe(0)
	end)
end)

describe("LazyList:ToArray()", function()
	it("should return the elements in a new array", function()
		local list = LazyList.of(1, 2, 3)
		local array = list:ToArray()

		expect(array).toEqual({ 1, 2, 3 })
		expect(rawequal(list:ToArray(), array)).toBe(false)

		array[1] = 99
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should return 30,000 elements", function()
		local array = LazyList.from(1):Take(30000):ToArray()

		expect(#array).toBe(30000)
		expect(array[30000]).toBe(30000)
	end)

	it("should let the functions that compute the elements yield", function()
		local list = waitingOf(1, 2)
		local reader = coroutine.create(function()
			return list:ToArray()
		end)

		expect(coroutine.resume(reader)).toBe(true)
		expect(coroutine.resume(reader)).toBe(true)

		local ok, array = coroutine.resume(reader)
		expect(ok).toBe(true)
		expect(array).toEqual({ 1, 2 })
	end)
end)

describe("LazyList:ToSet()", function()
	it("should return a HashSet of the elements", function()
		local set = LazyList.of(1, 2, 1):ToSet()

		expect(HashSet.isHashSet(set)).toBe(true)
		expect(set:ToArray()).toEqual({ 1, 2 })
	end)

	it("should raise the error of HashSet.from", function()
		expect(function()
			LazyList.of(0 / 0):ToSet()
		end).toThrow("NaN cannot be an element")
	end)
end)

describe("LazyList:ToMap()", function()
	it("should return a HashMap of the pairs, with the last value of a key", function()
		local map = LazyList.of(Tuple.new("a", 1), Tuple.new("b", 2), Tuple.new("a", 3)):ToMap()

		expect(HashMap.isHashMap(map)).toBe(true)
		expect(map:Size()).toBe(2)
		expect(map:Apply("a")).toBe(3)
		expect(map:Apply("b")).toBe(2)
		expect(LazyList.empty():ToMap():Size()).toBe(0)
	end)

	it("should error for an element that is not a tuple of two", function()
		expect(function()
			LazyList.of(5 :: any):ToMap()
		end).toThrow("[LazyList.ToMap] - expected a Tuple of 2, got 5")
		expect(function()
			LazyList.of(Tuple.new(1, 2, 3) :: any):ToMap()
		end).toThrow("[LazyList.ToMap] - expected a Tuple of 2, got (1, 2, 3)")
	end)
end)

describe("LazyList:To(factory)", function()
	it("should hand the list to the factory", function()
		local set = LazyList.of(1, 2, 2):To(HashSet)

		expect(HashSet.isHashSet(set)).toBe(true)
		expect(set:ToArray()).toEqual({ 1, 2 })
	end)

	it("should return the list itself for LazyList", function()
		local list = LazyList.from(1)

		expect(rawequal(list:To(LazyList), list)).toBe(true)
	end)

	it("should return exactly one value", function()
		local factory = {
			from = function(_source: any): ...any
				return 1, 2
			end,
		}

		expect(select("#", LazyList.of(1):To(factory))).toBe(1)
	end)

	it("should check the factory", function()
		expect(function()
			LazyList.of(1):To(5 :: any)
		end).toThrow("Bad factory")
		expect(function()
			LazyList.of(1):To({} :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("LazyList equality", function()
	it("should be true for lists with equal elements in the same order", function()
		expect((LazyList.of(1, 2, 3) :: any) == LazyList.from({ 1, 2, 3 })).toBe(true)
		expect((LazyList.empty() :: any) == LazyList.of(1):Filter(isEven)).toBe(true)
	end)

	it("should be false for other elements or another length", function()
		expect((LazyList.of(1, 2, 3) :: any) == LazyList.of(1, 2, 4)).toBe(false)
		expect((LazyList.of(1, 2) :: any) == LazyList.of(1, 2, 3)).toBe(false)
		expect((LazyList.of(1, 2, 3) :: any) == LazyList.of(1, 2)).toBe(false)
		expect((LazyList.of(0 / 0) :: any) == LazyList.of(0 / 0)).toBe(false)
	end)

	it("should raise when a function that computes an element yields", function()
		local list = waitingOf(1, 2)
		local reader = coroutine.create(function()
			return (list :: any) == LazyList.of(1, 2)
		end)

		local ok, message = coroutine.resume(reader)
		expect(ok).toBe(false)
		expect(message).toContain("attempt to yield across")
	end)

	it("should be true for a list and itself, without computing anything", function()
		local naturals, counter = countedNaturals()
		local withNaN = LazyList.of(0 / 0)

		expect(naturals == naturals).toBe(true)
		expect(withNaN == withNaN).toBe(true)
		expect(counter.computed).toBe(0)
	end)

	it("should stop at the first difference", function()
		expect((LazyList.from(1) :: any) == LazyList.from(2)).toBe(false)

		local naturals, counter = countedNaturals()
		expect((naturals :: any) == LazyList.of(1, 2, 4)).toBe(false)
		expect(counter.computed).toBe(3)
	end)

	it("should stop where both lists reach the same list", function()
		local tail = LazyList.from(1)

		expect((tail:Prepended(0) :: any) == tail:Prepended(0)).toBe(true)
	end)

	it("should stop at a list that took over the state of another, also when it holds NaN", function()
		local rest = LazyList.of(0 / 0)
		local consed = LazyList.cons(1, function()
			return rest
		end)
		expect((consed:Tail() :: any) == rest).toBe(true)

		local list = LazyList.of(1, 0 / 0, 3)
		expect((list:Drop(1) :: any) == list:Tail()).toBe(true)
		expect((list:Drop(1) :: any) == list:Drop(1)).toBe(true)
		expect((list:DropWhile(function(n: number)
			return n == 1
		end) :: any) == list:Tail()).toBe(true)

		local last = LazyList.of(0 / 0)
		expect((LazyList.of(1):Concat(last):Drop(1) :: any) == last).toBe(true)
	end)

	it("should be false for two lists built apart that hold NaN", function()
		local function tail(): LazyList<number>
			return LazyList.empty()
		end

		expect((LazyList.cons(0 / 0, tail) :: any) == LazyList.cons(0 / 0, tail)).toBe(false)
		expect((LazyList.of(1, 0 / 0):Drop(1) :: any) == LazyList.of(2, 0 / 0):Drop(1)).toBe(false)
	end)

	it("should be false for a value that is not a lazy list", function()
		local array = { 1 }

		expect((LazyList.of(1) :: any) == array).toBe(false)
		expect((LazyList.of(1) :: any) == Option.some(1)).toBe(false)
	end)

	it("should compare 30,000 elements", function()
		local list = LazyList.range(0, 30000)

		expect((list :: any) == LazyList.from(0):Take(30000)).toBe(true)
	end)

	it("should raise the error of a function that computes an element", function()
		local failing = LazyList.of(1):Map(function(n: number): number
			if n == 1 then
				error("boom")
			end

			return n
		end)

		expect(function()
			return (failing :: any) == LazyList.of(1)
		end).toThrow("boom")
	end)
end)

describe("tostring(lazyList)", function()
	it("should show that nothing is computed", function()
		expect(tostring(LazyList.of(1, 2, 3))).toBe("LazyList(<not computed>)")
	end)

	it("should show the empty list", function()
		expect(tostring(LazyList.empty())).toBe("LazyList()")

		local list = LazyList.of(1):Filter(isEven)
		list:IsEmpty()
		expect(tostring(list)).toBe("LazyList()")
	end)

	it("should show the elements computed so far", function()
		local list = LazyList.from(1)

		list:Apply(1)
		expect(tostring(list)).toBe("LazyList(1, <not computed>)")
		list:Apply(3)
		expect(tostring(list)).toBe("LazyList(1, 2, 3, <not computed>)")
		expect(tostring(LazyList.of(false, true):Force())).toBe("LazyList(false, true)")
	end)

	it("should show a list that is computed", function()
		expect(tostring(LazyList.of(1):Force())).toBe("LazyList(1)")
		expect(tostring(LazyList.of(1, 2, 3):Force())).toBe("LazyList(1, 2, 3)")
	end)

	it("should never compute an element", function()
		local naturals, counter = countedNaturals()

		expect(tostring(naturals)).toBe("LazyList(<not computed>)")
		naturals:Apply(2)
		expect(tostring(naturals)).toBe("LazyList(1, 2, <not computed>)")
		expect(counter.computed).toBe(2)
	end)

	it("should show the elements as Scala does", function()
		local list = LazyList.of(Tuple.new(1, Tuple.new(2, 3))):Force()

		expect(tostring(list)).toBe("LazyList((1, (2, 3)))")
	end)

	it("should show a list that repeats itself once round", function()
		local ones = makeOnes()
		expect(tostring(ones)).toBe("LazyList(1, <not computed>)")
		ones:Force()
		expect(tostring(ones)).toBe("LazyList(1, <cycle>)")

		local alternating = makeAlternating():Force()
		expect(tostring(alternating)).toBe("LazyList(a, b, <cycle>)")
	end)

	it("should show the elements before a part that repeats itself", function()
		local afterOne = makeOnes():Prepended(0):Force()
		expect(tostring(afterOne)).toBe("LazyList(0, 1, <cycle>)")

		local afterTwo = makeAlternating():Prepended("2"):Prepended("1"):Force()
		expect(tostring(afterTwo)).toBe("LazyList(1, 2, a, b, <cycle>)")

		local cycle: LazyList<string>
		cycle = LazyList.cons("a", function()
			return LazyList.cons("b", function()
				return LazyList.cons("c", function()
					return cycle
				end)
			end)
		end)
		local afterThree = cycle:PrependedAll({ "x", "y", "z" }):Force()
		expect(tostring(afterThree)).toBe("LazyList(x, y, z, a, b, c, <cycle>)")
	end)

	it("should show equal elements that follow each other without a cycle", function()
		expect(tostring(LazyList.of(1, 1, 1):Force())).toBe("LazyList(1, 1, 1)")

		local xs = LazyList.fill(5, "x")
		xs:Apply(3)
		expect(tostring(xs)).toBe("LazyList(x, x, x, <not computed>)")
	end)

	it("should not take two elements that are followed by the same list for a cycle", function()
		local loop: LazyList<string>
		loop = LazyList.cons("a", function()
			return loop:Prepended("y")
		end)
		local list = loop:Prepended("p"):Force()

		expect(tostring(list)).toBe("LazyList(p, a, y, <cycle>)")
		expect(list:KnownSize()).toBeNil()
	end)

	it("should show a cycle of NaN once round", function()
		local nans: LazyList<number>
		nans = LazyList.cons(0 / 0, function()
			return nans
		end)
		nans:Force()
		expect(tostring(nans)).toBe("LazyList(nan, <cycle>)")

		local alternating: LazyList<number>
		alternating = LazyList.cons(0 / 0, function()
			return LazyList.cons(2, function()
				return alternating
			end)
		end)
		alternating:Force()
		expect(tostring(alternating)).toBe("LazyList(nan, 2, <cycle>)")
	end)
end)

describe("iterating a lazy list", function()
	it("should give every position and element", function()
		local positions = {}
		local elements = {}
		for index, value in LazyList.of("a", "b", "c") do
			table.insert(positions, index)
			table.insert(elements, value)
		end

		expect(positions).toEqual({ 1, 2, 3 })
		expect(elements).toEqual({ "a", "b", "c" })
	end)

	it("should give false elements", function()
		local elements = {}
		for _, value in LazyList.of(false, true) do
			table.insert(elements, value)
		end

		expect(elements).toEqual({ false, true })
	end)

	it("should compute the elements as it goes, and stop at a break", function()
		local naturals, counter = countedNaturals()
		local seen = {}
		for index, value in naturals do
			if index > 3 then
				break
			end

			table.insert(seen, value)
		end

		expect(seen).toEqual({ 1, 2, 3 })
		expect(counter.computed).toBe(4)
	end)

	it("should go over 30,000 elements", function()
		local count = 0
		local last = 0
		for index, value in LazyList.range(0, 30000) do
			count += 1
			last = value + index
		end

		expect(count).toBe(30000)
		expect(last).toBe(29999 + 30000)
	end)

	it("should not loop for the empty list", function()
		local count = 0
		for _ in LazyList.empty() do
			count += 1
		end

		expect(count).toBe(0)
	end)

	it("should wait where the engine lets a loop yield, and raise where it does not", function()
		local waiting = setmetatable({}, {
			__iter = function()
				return function()
					coroutine.yield()
					return nil
				end
			end,
		}) :: any
		local loopsCanWait = coroutine.resume(coroutine.create(function()
			for _ in waiting do
				break
			end
		end))

		local list = waitingOf(1, 2)
		local seen = {}
		local reader = coroutine.create(function()
			for _, value in list do
				table.insert(seen, value)
			end
		end)

		local ok, message = coroutine.resume(reader)
		if not loopsCanWait then
			expect(ok).toBe(false)
			expect(message).toContain("attempt to yield across")
			expect(#seen).toBe(0)
			return
		end

		expect(ok).toBe(true)
		expect(#seen).toBe(0)
		while coroutine.status(reader) == "suspended" do
			expect((coroutine.resume(reader))).toBe(true)
		end
		expect(seen).toEqual({ 1, 2 })
	end)
end)

describe("#lazyList", function()
	it("should be the size", function()
		expect(#LazyList.of(1, 2, 3)).toBe(3)
		expect(#LazyList.empty()).toBe(0)
	end)

	it("should compute the whole list", function()
		local list, counter = countedOf("a", "b")

		expect(#list).toBe(2)
		expect(counter.computed).toBe(2)
	end)

	it("should raise when a function that computes an element yields", function()
		local list = waitingOf(1, 2)
		local reader = coroutine.create(function()
			return #list
		end)

		local ok, message = coroutine.resume(reader)
		expect(ok).toBe(false)
		expect(message).toContain("attempt to yield across")
	end)
end)

describe("LazyList when an element errors", function()
	local function isThree(n: number): boolean
		return n == 3
	end

	local function isBelowFive(n: number): boolean
		return n < 5
	end

	local function pair(n: number): { number }
		return { n, -n }
	end

	it(
		"should raise the error unchanged through every lazy method, and compute the element on the next read",
		function()
			local cases: { { any } } = {
				{
					"Map",
					function(list: LazyList<number>): any
						return list:Map(double)
					end,
					"2, 4, 6",
				},
				{
					"FlatMap",
					function(list: LazyList<number>): any
						return list:FlatMap(pair)
					end,
					"1, -1, 2, -2, 3, -3",
				},
				{
					"FlatMap of the list",
					function(list: LazyList<number>): any
						return LazyList.of(0):FlatMap(function(_n: number)
							return list
						end)
					end,
					"1, 2, 3",
				},
				{
					"Flatten",
					function(list: LazyList<number>): any
						return list:Map(pair):Flatten()
					end,
					"1, -1, 2, -2, 3, -3",
				},
				{
					"Filter",
					function(list: LazyList<number>): any
						return list:Filter(isThree)
					end,
					"3",
				},
				{
					"FilterNot",
					function(list: LazyList<number>): any
						return list:FilterNot(isEven)
					end,
					"1, 3",
				},
				{
					"WithFilter",
					function(list: LazyList<number>): any
						return list:WithFilter(isEven)
					end,
					"2",
				},
				{
					"Collect",
					function(list: LazyList<number>): any
						return list:Collect((halvingEvens()))
					end,
					"1",
				},
				{
					"Take",
					function(list: LazyList<number>): any
						return list:Take(3)
					end,
					"1, 2, 3",
				},
				{
					"TakeWhile",
					function(list: LazyList<number>): any
						return list:TakeWhile(isBelowFive)
					end,
					"1, 2, 3",
				},
				{
					"Drop",
					function(list: LazyList<number>): any
						return list:Drop(1)
					end,
					"2, 3",
				},
				{
					"DropWhile",
					function(list: LazyList<number>): any
						return list:DropWhile(function(n: number)
							return n < 2
						end)
					end,
					"2, 3",
				},
				{
					"Slice",
					function(list: LazyList<number>): any
						return list:Slice(2, 3)
					end,
					"2, 3",
				},
				{
					"Zip",
					function(list: LazyList<number>): any
						return list:Zip(LazyList.of("a", "b", "c"))
					end,
					"(1, a), (2, b), (3, c)",
				},
				{
					"Zip with the list",
					function(list: LazyList<number>): any
						return LazyList.of("a", "b", "c"):Zip(list)
					end,
					"(a, 1), (b, 2), (c, 3)",
				},
				{
					"ZipWithIndex",
					function(list: LazyList<number>): any
						return list:ZipWithIndex()
					end,
					"(1, 1), (2, 2), (3, 3)",
				},
				{
					"ZipAll",
					function(list: LazyList<number>): any
						return list:ZipAll(LazyList.of("a"), 0, "z")
					end,
					"(1, a), (2, z), (3, z)",
				},
				{
					"Prepended",
					function(list: LazyList<number>): any
						return list:Prepended(0)
					end,
					"0, 1, 2, 3",
				},
				{
					"PrependedAll",
					function(list: LazyList<number>): any
						return list:PrependedAll({ 0 })
					end,
					"0, 1, 2, 3",
				},
				{
					"PrependedAll of the list",
					function(list: LazyList<number>): any
						return LazyList.of(4):PrependedAll(list)
					end,
					"1, 2, 3, 4",
				},
				{
					"Appended",
					function(list: LazyList<number>): any
						return list:Appended(4)
					end,
					"1, 2, 3, 4",
				},
				{
					"AppendedAll",
					function(list: LazyList<number>): any
						return list:AppendedAll({ 4 })
					end,
					"1, 2, 3, 4",
				},
				{
					"Concat",
					function(list: LazyList<number>): any
						return LazyList.of(0):Concat(list)
					end,
					"0, 1, 2, 3",
				},
				{
					"concat",
					function(list: LazyList<number>): any
						return LazyList.concat({ 0 }, list, { 4 })
					end,
					"0, 1, 2, 3, 4",
				},
				{
					"ScanLeft",
					function(list: LazyList<number>): any
						return list:ScanLeft(0, add)
					end,
					"0, 1, 3, 6",
				},
				{
					"Distinct",
					function(list: LazyList<number>): any
						return list:Distinct()
					end,
					"1, 2, 3",
				},
				{
					"DistinctBy",
					function(list: LazyList<number>): any
						return list:DistinctBy(function(n: number)
							return n % 2
						end)
					end,
					"1, 2",
				},
				{
					"TapEach",
					function(list: LazyList<number>): any
						return list:TapEach(function(_n: number) end)
					end,
					"1, 2, 3",
				},
				{
					"Tail",
					function(list: LazyList<number>): any
						return list:Tail()
					end,
					"2, 3",
				},
			}

			for _, case in ipairs(cases) do
				local name, make, expected = case[1], case[2], case[3]
				local source, thrown, asked = failingOnceAt(2)
				local result = make(source)

				local ok, caught = pcall(function()
					return result:MkString(", ")
				end)

				expect({ name, ok, rawequal(caught, thrown) } :: { any }).toEqual({ name, false, true })
				expect({ name, tostring(source) } :: { any }).toEqual({ name, "LazyList(1, <not computed>)" })
				expect({ name, result:MkString(", ") } :: { any }).toEqual({ name, expected })
				expect({ name, asked } :: { any }).toEqual({ name, { 1, 2, 2, 3 } })
			end
		end
	)

	it(
		"should raise the error unchanged from every method that reads the list, and compute the element on the next read",
		function()
			local cases: { { any } } = {
				{
					"Force",
					function(list: LazyList<number>): any
						return tostring(list:Force())
					end,
					"LazyList(1, 2, 3)",
				},
				{
					"Size",
					function(list: LazyList<number>): any
						return list:Size()
					end,
					3,
				},
				{
					"Length",
					function(list: LazyList<number>): any
						return list:Length()
					end,
					3,
				},
				{
					"Last",
					function(list: LazyList<number>): any
						return list:Last()
					end,
					3,
				},
				{
					"LastOption",
					function(list: LazyList<number>): any
						return list:LastOption():Get()
					end,
					3,
				},
				{
					"ForEach",
					function(list: LazyList<number>): any
						local seen = {}
						list:ForEach(function(n: number)
							table.insert(seen, n)
						end)

						return seen
					end,
					{ 1, 2, 3 },
				},
				{
					"FoldLeft",
					function(list: LazyList<number>): any
						return list:FoldLeft(0, add)
					end,
					6,
				},
				{
					"Fold",
					function(list: LazyList<number>): any
						return list:Fold(0, add)
					end,
					6,
				},
				{
					"Reduce",
					function(list: LazyList<number>): any
						return list:Reduce(add)
					end,
					6,
				},
				{
					"ReduceOption",
					function(list: LazyList<number>): any
						return list:ReduceOption(add):Get()
					end,
					6,
				},
				{
					"Count",
					function(list: LazyList<number>): any
						return list:Count(isEven)
					end,
					1,
				},
				{
					"Sum",
					function(list: LazyList<number>): any
						return list:Sum()
					end,
					6,
				},
				{
					"Product",
					function(list: LazyList<number>): any
						return list:Product()
					end,
					6,
				},
				{
					"Min",
					function(list: LazyList<number>): any
						return list:Min()
					end,
					1,
				},
				{
					"Max",
					function(list: LazyList<number>): any
						return list:Max()
					end,
					3,
				},
				{
					"MinOption",
					function(list: LazyList<number>): any
						return list:MinOption():Get()
					end,
					1,
				},
				{
					"MaxOption",
					function(list: LazyList<number>): any
						return list:MaxOption():Get()
					end,
					3,
				},
				{
					"MkString",
					function(list: LazyList<number>): any
						return list:MkString(", ")
					end,
					"1, 2, 3",
				},
				{
					"Reverse",
					function(list: LazyList<number>): any
						return list:Reverse():ToArray()
					end,
					{ 3, 2, 1 },
				},
				{
					"ToArray",
					function(list: LazyList<number>): any
						return list:ToArray()
					end,
					{ 1, 2, 3 },
				},
				{
					"ToSet",
					function(list: LazyList<number>): any
						return list:ToSet():Size()
					end,
					3,
				},
				{
					"ToMap",
					function(list: LazyList<number>): any
						return list:ZipWithIndex():ToMap():Size()
					end,
					3,
				},
				{
					"To",
					function(list: LazyList<number>): any
						return list:To(HashSet):Size()
					end,
					3,
				},
				{
					"Apply",
					function(list: LazyList<number>): any
						return list:Apply(3)
					end,
					3,
				},
				{
					"Lift",
					function(list: LazyList<number>): any
						return list:Lift(3):Get()
					end,
					3,
				},
				{
					"IsDefinedAt",
					function(list: LazyList<number>): any
						return list:IsDefinedAt(3)
					end,
					true,
				},
				{
					"Find",
					function(list: LazyList<number>): any
						return list:Find(isThree):Get()
					end,
					3,
				},
				{
					"Exists",
					function(list: LazyList<number>): any
						return list:Exists(isThree)
					end,
					true,
				},
				{
					"ForAll",
					function(list: LazyList<number>): any
						return list:ForAll(isBelowFive)
					end,
					true,
				},
				{
					"Contains",
					function(list: LazyList<number>): any
						return list:Contains(3)
					end,
					true,
				},
				{
					"IndexOf",
					function(list: LazyList<number>): any
						return list:IndexOf(3)
					end,
					3,
				},
				{
					"IndexWhere",
					function(list: LazyList<number>): any
						return list:IndexWhere(isThree)
					end,
					3,
				},
				{
					"SameElements",
					function(list: LazyList<number>): any
						return list:SameElements({ 1, 2, 3 })
					end,
					true,
				},
				{
					"StartsWith",
					function(list: LazyList<number>): any
						return list:StartsWith({ 1, 2, 3 })
					end,
					true,
				},
				{
					"CollectFirst",
					function(list: LazyList<number>): any
						return list:CollectFirst(PartialFunction.new(isThree, double)):Get()
					end,
					6,
				},
				{
					"equality",
					function(list: LazyList<number>): any
						return (list :: any) == LazyList.of(1, 2, 3)
					end,
					true,
				},
				{
					"#",
					function(list: LazyList<number>): any
						return #list
					end,
					3,
				},
				{
					"generic for",
					function(list: LazyList<number>): any
						local seen = {}
						for _, n in list do
							table.insert(seen, n)
						end

						return seen
					end,
					{ 1, 2, 3 },
				},
			}

			for _, case in ipairs(cases) do
				local name, read, expected = case[1], case[2], case[3]
				local source, thrown, asked = failingOnceAt(2)

				local ok, caught = pcall(read, source)

				expect({ name, ok, rawequal(caught, thrown) } :: { any }).toEqual({ name, false, true })
				expect({ name, tostring(source) } :: { any }).toEqual({ name, "LazyList(1, <not computed>)" })
				expect({ name, read(source) } :: { any }).toEqual({ name, expected })
				expect({ name, asked } :: { any }).toEqual({ name, { 1, 2, 2, 3 } })
			end
		end
	)

	it("should raise the error unchanged from every method that reads the first element", function()
		local cases: { { any } } = {
			{
				"IsEmpty",
				function(list: LazyList<number>): any
					return list:IsEmpty()
				end,
				false,
			},
			{
				"NonEmpty",
				function(list: LazyList<number>): any
					return list:NonEmpty()
				end,
				true,
			},
			{
				"Head",
				function(list: LazyList<number>): any
					return list:Head()
				end,
				1,
			},
			{
				"HeadOption",
				function(list: LazyList<number>): any
					return list:HeadOption():Get()
				end,
				1,
			},
			{
				"Tail",
				function(list: LazyList<number>): any
					return tostring(list:Tail())
				end,
				"LazyList(<not computed>)",
			},
		}

		for _, case in ipairs(cases) do
			local name, read, expected = case[1], case[2], case[3]
			local source, thrown, asked = failingOnceAt(1)

			local ok, caught = pcall(read, source)

			expect({ name, ok, rawequal(caught, thrown) } :: { any }).toEqual({ name, false, true })
			expect({ name, tostring(source) } :: { any }).toEqual({ name, "LazyList(<not computed>)" })
			expect({ name, read(source) } :: { any }).toEqual({ name, expected })
			expect({ name, asked } :: { any }).toEqual({ name, { 1, 1 } })
		end
	end)

	it(
		"should raise the error of a function unchanged from every lazy method, and call it again for that element only on the next read",
		function()
			local cases: { { any } } = {
				{
					"Map",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:Map(function(n: number)
							check(n)
							return n * 2
						end)
					end,
					"2, 4, 6",
					{ 1, 2, 2, 3 },
				},
				{
					"FlatMap",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:FlatMap(function(n: number)
							check(n)
							return { n }
						end)
					end,
					"1, 2, 3",
					{ 1, 2, 2, 3 },
				},
				{
					"Filter",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:Filter(function(n: number)
							check(n)
							return isEven(n)
						end)
					end,
					"2",
					{ 1, 2, 2, 3 },
				},
				{
					"FilterNot",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:FilterNot(function(n: number)
							check(n)
							return isEven(n)
						end)
					end,
					"1, 3",
					{ 1, 2, 2, 3 },
				},
				{
					"WithFilter",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:WithFilter(function(n: number)
							check(n)
							return isEven(n)
						end)
					end,
					"2",
					{ 1, 2, 2, 3 },
				},
				{
					"Collect where it is defined",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:Collect(PartialFunction.new(function(n: number)
							check(n)
							return not isEven(n)
						end, double))
					end,
					"2, 6",
					{ 1, 2, 2, 3 },
				},
				{
					"Collect applied",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:Collect(PartialFunction.new(function(_n: number)
							return true
						end, function(n: number)
							check(n)
							return n * 10
						end))
					end,
					"10, 20, 30",
					{ 1, 2, 2, 3 },
				},
				{
					"TakeWhile",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:TakeWhile(function(n: number)
							check(n)
							return n < 5
						end)
					end,
					"1, 2, 3",
					{ 1, 2, 2, 3 },
				},
				{
					"DropWhile",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:DropWhile(function(n: number)
							check(n)
							return n < 2
						end)
					end,
					"2, 3",
					{ 1, 2, 2 },
				},
				{
					"ScanLeft",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:ScanLeft(0, function(total: number, n: number)
							check(n)
							return total + n
						end)
					end,
					"0, 1, 3, 6",
					{ 1, 2, 2, 3 },
				},
				{
					"DistinctBy",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:DistinctBy(function(n: number)
							check(n)
							return n % 2
						end)
					end,
					"1, 2",
					{ 1, 2, 2, 3 },
				},
				{
					"TapEach",
					function(list: LazyList<number>, check: (n: number) -> ()): any
						return list:TapEach(check)
					end,
					"1, 2, 3",
					{ 1, 2, 2, 3 },
				},
				{
					"iterate",
					function(_list: LazyList<number>, check: (n: number) -> ()): any
						return LazyList.iterate(1, function(n: number)
							check(n)
							return n + 1
						end):Take(3)
					end,
					"1, 2, 3",
					{ 1, 2, 2 },
				},
				{
					"tabulate",
					function(_list: LazyList<number>, check: (n: number) -> ()): any
						return LazyList.tabulate(3, function(index: number)
							check(index)
							return index * 10
						end)
					end,
					"10, 20, 30",
					{ 1, 2, 2, 3 },
				},
				{
					"unfold",
					function(_list: LazyList<number>, check: (n: number) -> ()): any
						return LazyList.unfold(1, function(n: number): (number?, number?)
							if n > 3 then
								return nil, nil
							end

							check(n)
							return n, n + 1
						end)
					end,
					"1, 2, 3",
					{ 1, 2, 2, 3 },
				},
			}

			for _, case in ipairs(cases) do
				local name, make, expected, calls = case[1], case[2], case[3], case[4]
				local thrown = { reason = "boom" }
				local asked = {}
				local failed = false
				local result = make(LazyList.of(1, 2, 3), function(n: number)
					table.insert(asked, n)
					if n == 2 and not failed then
						failed = true
						error(thrown)
					end
				end)

				local ok, caught = pcall(function()
					return result:MkString(", ")
				end)

				expect({ name, ok, rawequal(caught, thrown) } :: { any }).toEqual({ name, false, true })
				expect({ name, result:MkString(", ") } :: { any }).toEqual({ name, expected })
				expect({ name, asked } :: { any }).toEqual({ name, calls })
			end
		end
	)
end)

describe("an infinite LazyList", function()
	it("should give a lazy list from every lazy method, and compute nothing until it is read", function()
		local cases: { { any } } = {
			{
				"Map",
				function(list: LazyList<number>): any
					return list:Map(double)
				end,
				"2, 4, 6",
			},
			{
				"FlatMap",
				function(list: LazyList<number>): any
					return list:FlatMap(function(n: number)
						return { n, -n }
					end)
				end,
				"1, -1, 2",
			},
			{
				"Flatten",
				function(list: LazyList<number>): any
					return list:Map(function(n: number)
						return { n }
					end):Flatten()
				end,
				"1, 2, 3",
			},
			{
				"Filter",
				function(list: LazyList<number>): any
					return list:Filter(isEven)
				end,
				"2, 4, 6",
			},
			{
				"FilterNot",
				function(list: LazyList<number>): any
					return list:FilterNot(isEven)
				end,
				"1, 3, 5",
			},
			{
				"WithFilter",
				function(list: LazyList<number>): any
					return list:WithFilter(isEven)
				end,
				"2, 4, 6",
			},
			{
				"Collect",
				function(list: LazyList<number>): any
					return list:Collect((halvingEvens()))
				end,
				"1, 2, 3",
			},
			{
				"Take",
				function(list: LazyList<number>): any
					return list:Take(5)
				end,
				"1, 2, 3",
			},
			{
				"TakeWhile",
				function(list: LazyList<number>): any
					return list:TakeWhile(function(n: number)
						return n < 100
					end)
				end,
				"1, 2, 3",
			},
			{
				"Drop",
				function(list: LazyList<number>): any
					return list:Drop(10)
				end,
				"11, 12, 13",
			},
			{
				"DropWhile",
				function(list: LazyList<number>): any
					return list:DropWhile(function(n: number)
						return n < 10
					end)
				end,
				"10, 11, 12",
			},
			{
				"Slice",
				function(list: LazyList<number>): any
					return list:Slice(5, math.huge)
				end,
				"5, 6, 7",
			},
			{
				"Zip",
				function(list: LazyList<number>): any
					return list:Zip(LazyList.from(10))
				end,
				"(1, 10), (2, 11), (3, 12)",
			},
			{
				"ZipWithIndex",
				function(list: LazyList<number>): any
					return list:ZipWithIndex()
				end,
				"(1, 1), (2, 2), (3, 3)",
			},
			{
				"ZipAll",
				function(list: LazyList<number>): any
					return list:ZipAll(LazyList.of("a"), 0, "z")
				end,
				"(1, a), (2, z), (3, z)",
			},
			{
				"Prepended",
				function(list: LazyList<number>): any
					return list:Prepended(0)
				end,
				"0, 1, 2",
			},
			{
				"PrependedAll",
				function(list: LazyList<number>): any
					return list:PrependedAll({ -1, 0 })
				end,
				"-1, 0, 1",
			},
			{
				"Appended",
				function(list: LazyList<number>): any
					return list:Appended(0)
				end,
				"1, 2, 3",
			},
			{
				"AppendedAll",
				function(list: LazyList<number>): any
					return list:AppendedAll(LazyList.from(100))
				end,
				"1, 2, 3",
			},
			{
				"Concat",
				function(list: LazyList<number>): any
					return LazyList.of(0):Concat(list)
				end,
				"0, 1, 2",
			},
			{
				"concat",
				function(list: LazyList<number>): any
					return LazyList.concat(list, { 0 })
				end,
				"1, 2, 3",
			},
			{
				"ScanLeft",
				function(list: LazyList<number>): any
					return list:ScanLeft(0, add)
				end,
				"0, 1, 3",
			},
			{
				"Distinct",
				function(list: LazyList<number>): any
					return list:Distinct()
				end,
				"1, 2, 3",
			},
			{
				"DistinctBy",
				function(list: LazyList<number>): any
					return list:DistinctBy(double)
				end,
				"1, 2, 3",
			},
			{
				"TapEach",
				function(list: LazyList<number>): any
					return list:TapEach(function(_n: number) end)
				end,
				"1, 2, 3",
			},
		}

		for _, case in ipairs(cases) do
			local name, make, expected = case[1], case[2], case[3]
			local naturals, counter = countedNaturals()
			local result = make(naturals)

			expect({ name, counter.computed } :: { any }).toEqual({ name, 0 })
			expect({ name, result:Take(3):MkString(", ") } :: { any }).toEqual({ name, expected })
		end
	end)

	it(
		"should compute only what the elements read need, call each function once per element, and nothing more on the next read",
		function()
			local function counting(calls: { number }, f: (n: number) -> any): (n: number) -> any
				return function(n: number): any
					calls[1] += 1
					return f(n)
				end
			end

			local cases: { { any } } = {
				{
					"Map",
					function(list: LazyList<number>, calls: { number }): any
						return list:Map(counting(calls, double))
					end,
					"2, 4, 6",
					3,
					3,
				},
				{
					"FlatMap",
					function(list: LazyList<number>, calls: { number }): any
						return list:FlatMap(counting(calls, function(n: number)
							return { n, -n }
						end))
					end,
					"1, -1, 2",
					2,
					2,
				},
				{
					"Flatten",
					function(list: LazyList<number>, calls: { number }): any
						return list:Map(counting(calls, function(n: number)
							return { n }
						end)):Flatten()
					end,
					"1, 2, 3",
					3,
					3,
				},
				{
					"Filter",
					function(list: LazyList<number>, calls: { number }): any
						return list:Filter(counting(calls, isEven))
					end,
					"2, 4, 6",
					6,
					6,
				},
				{
					"FilterNot",
					function(list: LazyList<number>, calls: { number }): any
						return list:FilterNot(counting(calls, isEven))
					end,
					"1, 3, 5",
					5,
					5,
				},
				{
					"WithFilter",
					function(list: LazyList<number>, calls: { number }): any
						return list:WithFilter(counting(calls, isEven))
					end,
					"2, 4, 6",
					6,
					6,
				},
				{
					"Collect",
					function(list: LazyList<number>, calls: { number }): any
						return list:Collect(PartialFunction.new(counting(calls, isEven), function(n: number)
							return n / 2
						end))
					end,
					"1, 2, 3",
					6,
					6,
				},
				{
					"Take",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Take(5)
					end,
					"1, 2, 3",
					3,
					0,
				},
				{
					"TakeWhile",
					function(list: LazyList<number>, calls: { number }): any
						return list:TakeWhile(counting(calls, function(n: number)
							return n < 100
						end))
					end,
					"1, 2, 3",
					3,
					3,
				},
				{
					"Drop",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Drop(10)
					end,
					"11, 12, 13",
					13,
					0,
				},
				{
					"DropWhile",
					function(list: LazyList<number>, calls: { number }): any
						return list:DropWhile(counting(calls, function(n: number)
							return n < 10
						end))
					end,
					"10, 11, 12",
					12,
					10,
				},
				{
					"Slice",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Slice(5, 9)
					end,
					"5, 6, 7",
					7,
					0,
				},
				{
					"Zip",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Zip(LazyList.from(10))
					end,
					"(1, 10), (2, 11), (3, 12)",
					3,
					0,
				},
				{
					"ZipWithIndex",
					function(list: LazyList<number>, _calls: { number }): any
						return list:ZipWithIndex()
					end,
					"(1, 1), (2, 2), (3, 3)",
					3,
					0,
				},
				{
					"ZipAll",
					function(list: LazyList<number>, _calls: { number }): any
						return list:ZipAll(LazyList.of("a"), 0, "z")
					end,
					"(1, a), (2, z), (3, z)",
					3,
					0,
				},
				{
					"Prepended",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Prepended(0)
					end,
					"0, 1, 2",
					2,
					0,
				},
				{
					"PrependedAll",
					function(list: LazyList<number>, _calls: { number }): any
						return list:PrependedAll({ -1, 0 })
					end,
					"-1, 0, 1",
					1,
					0,
				},
				{
					"Appended",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Appended(0)
					end,
					"1, 2, 3",
					3,
					0,
				},
				{
					"AppendedAll",
					function(list: LazyList<number>, _calls: { number }): any
						return list:AppendedAll(LazyList.from(100))
					end,
					"1, 2, 3",
					3,
					0,
				},
				{
					"Concat",
					function(list: LazyList<number>, _calls: { number }): any
						return LazyList.of(0):Concat(list)
					end,
					"0, 1, 2",
					2,
					0,
				},
				{
					"concat",
					function(list: LazyList<number>, _calls: { number }): any
						return LazyList.concat({ -1 }, {}, LazyList.of(0), list)
					end,
					"-1, 0, 1",
					1,
					0,
				},
				{
					"ScanLeft",
					function(list: LazyList<number>, calls: { number }): any
						return list:ScanLeft(0, function(total: number, n: number)
							calls[1] += 1
							return total + n
						end)
					end,
					"0, 1, 3",
					2,
					2,
				},
				{
					"Distinct",
					function(list: LazyList<number>, _calls: { number }): any
						return list:Distinct()
					end,
					"1, 2, 3",
					3,
					0,
				},
				{
					"DistinctBy",
					function(list: LazyList<number>, calls: { number }): any
						return list:DistinctBy(counting(calls, double))
					end,
					"1, 2, 3",
					3,
					3,
				},
				{
					"TapEach",
					function(list: LazyList<number>, calls: { number }): any
						return list:TapEach(counting(calls, double))
					end,
					"1, 2, 3",
					3,
					3,
				},
			}

			for _, case in ipairs(cases) do
				local name, make, expected, computed, called = case[1], case[2], case[3], case[4], case[5]
				local naturals, counter = countedNaturals()
				local calls = { 0 }
				local result = make(naturals, calls)

				expect({ name, counter.computed, calls[1] } :: { any }).toEqual({ name, 0, 0 })
				expect({ name, result:Take(3):MkString(", ") } :: { any }).toEqual({ name, expected })
				expect({ name, counter.computed, calls[1] } :: { any }).toEqual({ name, computed, called })
				expect({ name, result:Take(3):MkString(", ") } :: { any }).toEqual({ name, expected })
				expect({ name, counter.computed, calls[1] } :: { any }).toEqual({ name, computed, called })
			end
		end
	)

	it("should return from every method that reads only part of the list", function()
		local cases: { { any } } = {
			{
				"IsEmpty",
				function(list: LazyList<number>): any
					return list:IsEmpty()
				end,
				false,
			},
			{
				"NonEmpty",
				function(list: LazyList<number>): any
					return list:NonEmpty()
				end,
				true,
			},
			{
				"Head",
				function(list: LazyList<number>): any
					return list:Head()
				end,
				1,
			},
			{
				"HeadOption",
				function(list: LazyList<number>): any
					return list:HeadOption():Get()
				end,
				1,
			},
			{
				"Tail",
				function(list: LazyList<number>): any
					return list:Tail():Head()
				end,
				2,
			},
			{
				"Apply",
				function(list: LazyList<number>): any
					return list:Apply(5)
				end,
				5,
			},
			{
				"Lift",
				function(list: LazyList<number>): any
					return list:Lift(5):Get()
				end,
				5,
			},
			{
				"IsDefinedAt",
				function(list: LazyList<number>): any
					return list:IsDefinedAt(5)
				end,
				true,
			},
			{
				"Find",
				function(list: LazyList<number>): any
					return list:Find(function(n: number)
						return n > 4
					end):Get()
				end,
				5,
			},
			{
				"Exists",
				function(list: LazyList<number>): any
					return list:Exists(function(n: number)
						return n > 4
					end)
				end,
				true,
			},
			{
				"ForAll",
				function(list: LazyList<number>): any
					return list:ForAll(function(n: number)
						return n < 5
					end)
				end,
				false,
			},
			{
				"Contains",
				function(list: LazyList<number>): any
					return list:Contains(5)
				end,
				true,
			},
			{
				"IndexOf",
				function(list: LazyList<number>): any
					return list:IndexOf(5, 3)
				end,
				5,
			},
			{
				"IndexWhere",
				function(list: LazyList<number>): any
					return list:IndexWhere(function(n: number)
						return n > 4
					end)
				end,
				5,
			},
			{
				"SameElements",
				function(list: LazyList<number>): any
					return list:SameElements(LazyList.of(1, 2, 4))
				end,
				false,
			},
			{
				"SameElements with a shorter array",
				function(list: LazyList<number>): any
					return list:SameElements({ 1, 2 })
				end,
				false,
			},
			{
				"StartsWith",
				function(list: LazyList<number>): any
					return list:StartsWith({ 1, 2 })
				end,
				true,
			},
			{
				"CollectFirst",
				function(list: LazyList<number>): any
					return list:CollectFirst((halvingEvens())):Get()
				end,
				1,
			},
			{
				"KnownSize",
				function(list: LazyList<number>): any
					return list:KnownSize() == nil
				end,
				true,
			},
			{
				"equality",
				function(list: LazyList<number>): any
					return (list :: any) == LazyList.of(1, 2)
				end,
				false,
			},
			{
				"tostring",
				function(list: LazyList<number>): any
					return tostring(list)
				end,
				"LazyList(<not computed>)",
			},
			{
				"generic for",
				function(list: LazyList<number>): any
					local seen = {}
					for index, n in list do
						if index > 3 then
							break
						end

						table.insert(seen, n)
					end

					return seen
				end,
				{ 1, 2, 3 },
			},
		}

		for _, case in ipairs(cases) do
			local name, read, expected = case[1], case[2], case[3]

			expect({ name, read(LazyList.from(1)) } :: { any }).toEqual({ name, expected })
		end
	end)
end)

describe("LazyList compared with ScalaArrayOps", function()
	it("should agree with the array operations on random arrays", function()
		local seed = 20261203
		local function random(): number
			seed = seed * 16807 % 2147483647
			return seed
		end

		local positions = { -math.huge, -1, 0, 0.5, 1, 1.5, 2, 3, 4.7, 7, math.huge }
		local function position(): number
			return positions[random() % #positions + 1]
		end

		local function randomArray(): { number }
			local size = random() % 8
			local array = table.create(size)
			for index = 1, size do
				array[index] = random() % 5
			end

			return array
		end

		local function identity(value: number): number
			return value
		end

		local function always(_value: number): boolean
			return true
		end

		local function small(value: number): boolean
			return value < 3
		end

		local function expand(value: number): { number }
			return if value == 0 then {} else { value, -value }
		end

		local function parity(value: number): number
			return value % 2
		end

		local function compare(a: number, b: number): number
			return a - b
		end

		local halve = PartialFunction.new(isEven, function(value: number)
			return value / 2
		end)

		local mismatches: { string } = {}
		local function check(round: number, operation: string, agrees: boolean)
			if not agrees then
				table.insert(mismatches, string.format("%s in round %d", operation, round))
			end
		end

		local function same(list: LazyList<any>, array: { any }): boolean
			return ScalaArrayOps.equals(list:ToArray(), array)
		end

		local function shown(list: LazyList<any>, array: { any }): boolean
			return list:MkString(", ") == ScalaArrayOps.mkString(array, ", ")
		end

		local function makeList(kind: number, a: { number }): LazyList<number>
			if kind == 0 then
				return LazyList.from(a)
			elseif kind == 1 then
				return LazyList.of(table.unpack(a)):Map(identity)
			end

			return LazyList.concat(a):Filter(always)
		end

		for round = 1, 200 do
			local a = randomArray()
			local b = randomArray()
			local probe = random() % 5
			local n = position()
			local from = position()
			local to = position()
			local list = makeList(round % 3, a)
			local other = LazyList.of(table.unpack(b))
			local prefix = ScalaArrayOps.slice(a, from, to)
			local found = list:Find(small)
			local expectedFound = ScalaArrayOps.find(a, small)
			local collected = list:CollectFirst(halve)
			local isCollected, expectedCollected = ScalaArrayOps.collectFirst(a, halve)
			local lifted = list:Lift(from)
			local expectedLifted = if from >= 1 and from % 1 == 0 then a[from] else nil

			check(round, "Map", same(list:Map(double), ScalaArrayOps.map(a, double)))
			check(round, "FlatMap", same(list:FlatMap(expand), ScalaArrayOps.flatMap(a, expand)))
			check(
				round,
				"Flatten",
				same(list:Map(expand):Flatten(), ScalaArrayOps.flatten(ScalaArrayOps.map(a, expand)))
			)
			check(round, "Filter", same(list:Filter(small), ScalaArrayOps.filter(a, small)))
			check(round, "FilterNot", same(list:FilterNot(small), ScalaArrayOps.filterNot(a, small)))
			check(round, "WithFilter", same(list:WithFilter(small), ScalaArrayOps.filter(a, small)))
			check(round, "Collect", same(list:Collect(halve), ScalaArrayOps.collect(a, halve)))
			check(round, "Take", same(list:Take(n), ScalaArrayOps.take(a, n)))
			check(round, "TakeWhile", same(list:TakeWhile(small), ScalaArrayOps.takeWhile(a, small)))
			check(round, "Drop", same(list:Drop(n), ScalaArrayOps.drop(a, n)))
			check(round, "DropWhile", same(list:DropWhile(small), ScalaArrayOps.dropWhile(a, small)))
			check(round, "Slice", same(list:Slice(from, to), ScalaArrayOps.slice(a, from, to)))
			check(round, "Zip", shown(list:Zip(other), ScalaArrayOps.zip(a, b)))
			check(round, "Zip array", shown(list:Zip(b), ScalaArrayOps.zip(a, b)))
			check(round, "ZipAll", shown(list:ZipAll(other, -1, -2), ScalaArrayOps.zipAll(a, b, -1, -2)))
			check(round, "ZipWithIndex", shown(list:ZipWithIndex(), ScalaArrayOps.zipWithIndex(a)))
			check(round, "Prepended", same(list:Prepended(probe), ScalaArrayOps.prepended(a, probe)))
			check(round, "Appended", same(list:Appended(probe), ScalaArrayOps.appended(a, probe)))
			check(round, "PrependedAll", same(list:PrependedAll(other), ScalaArrayOps.concat(b, a)))
			check(round, "AppendedAll", same(list:AppendedAll(b), ScalaArrayOps.concat(a, b)))
			check(round, "Concat", same(list:Concat(other), ScalaArrayOps.concat(a, b)))
			check(
				round,
				"concat",
				same(LazyList.concat(a, other, list), ScalaArrayOps.concat(ScalaArrayOps.concat(a, b), a))
			)
			check(round, "ScanLeft", same(list:ScanLeft(0, add), ScalaArrayOps.scanLeft(a, 0, add)))
			check(round, "Distinct", same(list:Distinct(), ScalaArrayOps.distinct(a)))
			check(round, "DistinctBy", same(list:DistinctBy(parity), ScalaArrayOps.distinctBy(a, parity)))
			check(round, "Reverse", same(list:Reverse(), ScalaArrayOps.reverse(a)))
			check(round, "Contains", list:Contains(probe) == ScalaArrayOps.contains(a, probe))
			check(round, "Exists", list:Exists(small) == ScalaArrayOps.exists(a, small))
			check(round, "ForAll", list:ForAll(small) == ScalaArrayOps.forAll(a, small))
			check(round, "Count", list:Count(small) == ScalaArrayOps.count(a, small))
			check(round, "Find", if found:IsDefined() then found:Get() == expectedFound else expectedFound == nil)
			check(
				round,
				"CollectFirst",
				collected:IsDefined() == isCollected and (not isCollected or collected:Get() == expectedCollected)
			)
			check(round, "Lift", if lifted:IsDefined() then lifted:Get() == expectedLifted else expectedLifted == nil)
			check(round, "IsDefinedAt", list:IsDefinedAt(from) == (expectedLifted ~= nil))
			check(round, "IndexOf", list:IndexOf(probe) == ScalaArrayOps.indexOf(a, probe))
			check(round, "IndexOf from", list:IndexOf(probe, from) == ScalaArrayOps.indexOf(a, probe, from))
			check(round, "IndexWhere", list:IndexWhere(small, from) == ScalaArrayOps.indexWhere(a, small, from))
			check(round, "StartsWith", list:StartsWith(other, n) == ScalaArrayOps.startsWith(a, b, n))
			check(round, "StartsWith slice", list:StartsWith(prefix, from) == ScalaArrayOps.startsWith(a, prefix, from))
			check(round, "SameElements", list:SameElements(other) == ScalaArrayOps.equals(a, b))
			check(round, "equality", ((list :: any) == LazyList.from(b)) == ScalaArrayOps.equals(a, b))
			check(round, "FoldLeft", list:FoldLeft(1, subtract) == ScalaArrayOps.foldLeft(a, 1, subtract))
			check(round, "Sum", list:Sum() == ScalaArrayOps.sum(a))
			check(round, "Product", list:Product() == ScalaArrayOps.product(a))
			check(round, "Size", list:Size() == #a and list:KnownSize() == #a)
			check(round, "MkString", list:MkString("[", ",", "]") == ScalaArrayOps.mkString(a, ",", "[", "]"))

			if #a > 0 then
				check(round, "Head", list:Head() == a[1])
				check(round, "Last", list:Last() == a[#a])
				check(round, "Reduce", list:Reduce(subtract) == ScalaArrayOps.reduceLeft(a, subtract))
				check(round, "Min", list:Min() == ScalaArrayOps.min(a, compare))
				check(round, "Max", list:Max() == ScalaArrayOps.max(a, compare))
			end
		end

		expect(mismatches).toEqual({})
	end)
end)

describe("LazyList in a For comprehension", function()
	it("should run over an infinite list lazily, to be cut with Take afterwards", function()
		local tested = 0
		local triples = For.new()
			:Bind(LazyList.from(1))
			:Bind(function(c: number)
				return LazyList.range(1, c)
			end)
			:Bind(function(c: number, a: number)
				return LazyList.range(a, c)
			end)
			:If(function(c: number, a: number, b: number)
				tested += 1
				return a * a + b * b == c * c
			end)
			:Yield(function(c: number, a: number, b: number)
				return Tuple.new(a, b, c)
			end)

		expect(LazyList.isLazyList(triples)).toBe(true)
		expect(tested).toBe(0)
		expect(triples:Take(3):MkString(", ")).toBe("(3, 4, 5), (6, 8, 10), (5, 12, 13)")
		expect(tested).toBe(336)
		expect(triples:Take(3):MkString(", ")).toBe("(3, 4, 5), (6, 8, 10), (5, 12, 13)")
		expect(tested).toBe(336)
	end)

	it("should bind a definition", function()
		local odd = For.new()
			:Bind(LazyList.from(1))
			:Let(function(n: number)
				return n * n
			end)
			:If(function(_n: number, square: number)
				return square % 2 == 1
			end)
			:Yield(function(n: number, square: number)
				return Tuple.new(n, square)
			end)

		expect(odd:Take(3):MkString(", ")).toBe("(1, 1), (3, 9), (5, 25)")
	end)

	it("should take another monad as a later generator", function()
		local halves = For.new()
			:Bind(LazyList.from(1))
			:Bind(function(n: number): any
				return if n % 2 == 0 then Option.some(n / 2) else Option.none()
			end)
			:Yield(function(_n: number, half: number)
				return half
			end)

		expect(halves:Take(3):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should run ForEach for every combination", function()
		local seen = {}
		For.new():Bind(LazyList.of(1, 2)):Bind(LazyList.of("a", "b")):ForEach(function(n: number, letter: string)
			table.insert(seen, n .. letter)
		end)

		expect(seen).toEqual({ "1a", "1b", "2a", "2b" })
	end)
end)
