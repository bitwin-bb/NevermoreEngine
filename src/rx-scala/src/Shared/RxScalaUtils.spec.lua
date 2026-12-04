--!strict
--[[
	@class RxScalaUtils.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local LazyList = require("LazyList")
local List = require("List")
local Match = require("Match")
local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local Pattern = require("Pattern")
local Range = require("Range")
local Rx = require("Rx")
local RxScalaUtils = require("RxScalaUtils")
local Try = require("Try")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

type Recording = {
	values: { any },
	seconds: { any },
	sizes: { number },
	events: { string },
	count: number,
	completions: number,
	failures: number,
	errors: { any },
	subscription: any,
}

type Source = {
	observable: any,
	subscribes: number,
	cleanups: number,
	subscriptions: { any },
	fire: (...any) -> (),
	fail: (...any) -> (),
	complete: () -> (),
}

local function record(observable: any): Recording
	local recording: Recording = {
		values = {},
		seconds = {},
		sizes = {},
		events = {},
		count = 0,
		completions = 0,
		failures = 0,
		errors = {},
		subscription = nil,
	}

	recording.subscription = observable:Subscribe(function(...)
		recording.count += 1
		recording.values[recording.count] = (...)
		recording.seconds[recording.count] = (select(2, ...))
		recording.sizes[recording.count] = select("#", ...)
		table.insert(recording.events, "fire")
	end, function(...)
		recording.failures += 1
		recording.errors[recording.failures] = (...)
		table.insert(recording.events, "fail")
	end, function()
		recording.completions += 1
		table.insert(recording.events, "complete")
	end)

	return recording
end

local function shown(recording: Recording): { string }
	local result = table.create(recording.count)
	for index = 1, recording.count do
		result[index] = tostring(recording.values[index])
	end

	return result
end

local function newSource(): Source
	local source: Source = nil :: any

	local function each(callback: (sub: any) -> ())
		for _, sub in ipairs(table.clone(source.subscriptions)) do
			callback(sub)
		end
	end

	source = {
		observable = Observable.new(function(sub)
			source.subscribes += 1
			table.insert(source.subscriptions, sub)

			return function()
				source.cleanups += 1
			end
		end),
		subscribes = 0,
		cleanups = 0,
		subscriptions = {},
		fire = function(...)
			local args = table.pack(...)
			each(function(sub: any)
				if sub:IsPending() then
					sub:Fire(table.unpack(args, 1, args.n))
				end
			end)
		end,
		fail = function(...)
			local args = table.pack(...)
			each(function(sub: any)
				sub:Fail(table.unpack(args, 1, args.n))
			end)
		end,
		complete = function()
			each(function(sub: any)
				sub:Complete()
			end)
		end,
	}

	return source
end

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

local function completing(...): (any, () -> number)
	local args = table.pack(...)
	local cleanups = 0

	local observable = Observable.new(function(sub)
		for index = 1, args.n do
			sub:Fire(args[index])
		end
		sub:Complete()

		return function()
			cleanups += 1
		end
	end)

	return observable, function()
		return cleanups
	end
end

local function itBehavesAsAnOperator(makeOperator: () -> any, input: any)
	it("should subscribe to nothing before it is subscribed to, and to the source for every subscription", function()
		local source = newSource()
		local observable = source.observable:Pipe({ makeOperator() })

		expect(source.subscribes).toBe(0)

		local first = record(observable)
		local second = record(observable)

		expect(source.subscribes).toBe(2)

		first.subscription:Destroy()
		second.subscription:Destroy()
	end)

	it("should unsubscribe from the source when unsubscribed", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ makeOperator() }))

		recording.subscription:Destroy()

		expect(source.cleanups).toBe(1)
		expect(source.subscriptions[1]:IsPending()).toBe(false)
	end)

	it("should complete once for a source that completes while it is subscribed to, and clean it up", function()
		local observable, cleanups = completing(input)
		local recording = record(observable:Pipe({ makeOperator() }))

		expect(recording.completions).toBe(1)
		expect(recording.failures).toBe(0)
		expect(cleanups()).toBe(1)
	end)

	it("should reject a source that is not an observable", function()
		expect(function()
			makeOperator()(5)
		end).toThrow("Bad observable")
		expect(function()
			makeOperator()(nil)
		end).toThrow("Bad observable")
	end)
end

local function itStopsWhenUnsubscribedInItsHandler(makeOperator: () -> any, input: any)
	it("should stop when the subscriber unsubscribes inside its own handler", function()
		local source = newSource()
		local seen = 0
		local subscription: any
		subscription = source.observable:Pipe({ makeOperator() }):Subscribe(function()
			seen += 1
			subscription:Destroy()
		end)

		source.fire(input)
		source.fire(input)

		expect(seen).toBe(1)
		expect(source.cleanups).toBe(1)
	end)
end

local function itPassesOnCompletionAndFailure(makeOperator: () -> any)
	it("should pass on the completion of the source once, and nothing after it", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ makeOperator() }))

		source.complete()
		source.complete()

		expect(recording.events).toEqual({ "complete" })
	end)

	it("should pass on the failure of the source once, and nothing after it", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ makeOperator() }))

		source.fail("boom")
		source.fail("again")
		source.complete()

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "boom" })
	end)
end

local function itPassesOnEveryValueOfAFailure(makeOperator: () -> any)
	it("should pass on every value of a failure of the source", function()
		local source = newSource()
		local received: { any } = {}
		local count = 0
		source.observable:Pipe({ makeOperator() }):Subscribe(nil, function(...)
			count = select("#", ...)
			received = { ... }
		end)

		source.fail("boom", 404, nil)

		expect(count).toBe(3)
		expect(received).toEqual({ "boom", 404 } :: { any })
	end)
end

describe("RxScalaUtils.fromOption(option)", function()
	it("should emit the value of a Some and complete", function()
		local recording = record(RxScalaUtils.fromOption(Option.some(5)))

		expect(recording.values).toEqual({ 5 })
		expect(recording.sizes).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should complete without a value for None", function()
		local recording = record(RxScalaUtils.fromOption(Option.none()))

		expect(recording.events).toEqual({ "complete" })
	end)

	it("should emit nil for a Some that holds nil", function()
		local recording = record(RxScalaUtils.fromOption(Option.some(nil)))

		expect(recording.count).toBe(1)
		expect(recording.values[1]).toBeNil()
		expect(recording.completions).toBe(1)
	end)

	it("should emit false for a Some that holds false", function()
		local recording = record(RxScalaUtils.fromOption(Option.some(false)))

		expect(recording.values).toEqual({ false })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit again for every subscription", function()
		local observable = RxScalaUtils.fromOption(Option.some("a"))

		expect(record(observable).values).toEqual({ "a" })
		expect(record(observable).values).toEqual({ "a" })
	end)

	it("should reject what is not an option", function()
		expect(function()
			RxScalaUtils.fromOption(5 :: any)
		end).toThrow("Bad option")
		expect(function()
			RxScalaUtils.fromOption(nil :: any)
		end).toThrow("Bad option")
		expect(function()
			RxScalaUtils.fromOption(Try.success(5) :: any)
		end).toThrow("Bad option")
	end)
end)

describe("RxScalaUtils.fromEither(either)", function()
	it("should emit the value of a Right and complete", function()
		local recording = record(RxScalaUtils.fromEither(Either.right(5)))

		expect(recording.values).toEqual({ 5 })
		expect(recording.sizes).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should fail with the value of a Left as it is", function()
		local reason = { code = 404 }
		local recording = record(RxScalaUtils.fromEither(Either.left(reason)))

		expect(recording.events).toEqual({ "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
	end)

	it("should emit nil and false held by a Right, and fail with nil held by a Left", function()
		local rightNil = record(RxScalaUtils.fromEither(Either.right(nil)))
		local rightFalse = record(RxScalaUtils.fromEither(Either.right(false)))
		local leftNil = record(RxScalaUtils.fromEither(Either.left(nil)))

		expect(rightNil.count).toBe(1)
		expect(rightNil.values[1]).toBeNil()
		expect(rightNil.events).toEqual({ "fire", "complete" })
		expect(rightFalse.values).toEqual({ false })
		expect(leftNil.events).toEqual({ "fail" })
		expect(leftNil.errors[1]).toBeNil()
	end)

	it("should emit again for every subscription", function()
		local observable = RxScalaUtils.fromEither(Either.right("a"))

		expect(record(observable).values).toEqual({ "a" })
		expect(record(observable).values).toEqual({ "a" })
	end)

	it("should reject what is not an either", function()
		expect(function()
			RxScalaUtils.fromEither(5 :: any)
		end).toThrow("Bad either")
		expect(function()
			RxScalaUtils.fromEither(nil :: any)
		end).toThrow("Bad either")
		expect(function()
			RxScalaUtils.fromEither(Option.some(5) :: any)
		end).toThrow("Bad either")
	end)
end)

describe("RxScalaUtils.fromTry(try)", function()
	it("should emit the value of a Success and complete", function()
		local recording = record(RxScalaUtils.fromTry(Try.success(5)))

		expect(recording.values).toEqual({ 5 })
		expect(recording.sizes).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should fail with the error of a Failure as it is", function()
		local reason = { code = 500 }
		local recording = record(RxScalaUtils.fromTry(Try.failure(reason)))

		expect(recording.events).toEqual({ "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
		expect(record(RxScalaUtils.fromTry(Try.failure("out of stock"))).errors).toEqual({ "out of stock" })
	end)

	it("should emit nil and false held by a Success, and fail with nil held by a Failure", function()
		local successNil = record(RxScalaUtils.fromTry(Try.success(nil)))
		local successFalse = record(RxScalaUtils.fromTry(Try.success(false)))
		local failureNil = record(RxScalaUtils.fromTry(Try.failure(nil)))

		expect(successNil.count).toBe(1)
		expect(successNil.values[1]).toBeNil()
		expect(successNil.events).toEqual({ "fire", "complete" })
		expect(successFalse.values).toEqual({ false })
		expect(failureNil.events).toEqual({ "fail" })
		expect(failureNil.errors[1]).toBeNil()
	end)

	it("should emit again for every subscription", function()
		local observable = RxScalaUtils.fromTry(Try.success("a"))

		expect(record(observable).values).toEqual({ "a" })
		expect(record(observable).values).toEqual({ "a" })
	end)

	it("should reject what is not a try", function()
		expect(function()
			RxScalaUtils.fromTry(5 :: any)
		end).toThrow("Bad try")
		expect(function()
			RxScalaUtils.fromTry(nil :: any)
		end).toThrow("Bad try")
		expect(function()
			RxScalaUtils.fromTry(Either.right(5) :: any)
		end).toThrow("Bad try")
	end)
end)

describe("RxScalaUtils.fromIterable(source)", function()
	it("should emit the elements of an array in order, one value each, and complete", function()
		local recording = record(RxScalaUtils.fromIterable({ "a", "b", "c" }))

		expect(recording.values).toEqual({ "a", "b", "c" })
		expect(recording.sizes).toEqual({ 1, 1, 1 })
		expect(recording.events).toEqual({ "fire", "fire", "fire", "complete" })
	end)

	it("should emit the elements of every collection", function()
		expect(record(RxScalaUtils.fromIterable(List.of(1, 2))).values).toEqual({ 1, 2 })
		expect(record(RxScalaUtils.fromIterable(IArray.of(1, 2))).values).toEqual({ 1, 2 })
		expect(record(RxScalaUtils.fromIterable(HashSet.of(2, 1, 2))).values).toEqual({ 2, 1 })
		expect(record(RxScalaUtils.fromIterable(Range.inclusive(1, 3))).values).toEqual({ 1, 2, 3 })
		expect(record(RxScalaUtils.fromIterable(Option.some(4))).values).toEqual({ 4 })
		expect(record(RxScalaUtils.fromIterable(LazyList.of(5, 6))).values).toEqual({ 5, 6 })
	end)

	it("should complete without a value for an empty iterable", function()
		local empties: { any } = { {}, List.empty(), Option.none(), HashMap.empty(), LazyList.empty() }
		for _, empty in ipairs(empties) do
			expect(record(RxScalaUtils.fromIterable(empty)).events).toEqual({ "complete" })
		end
	end)

	it("should emit the key and the value of every entry of a HashMap", function()
		local recording = record(RxScalaUtils.fromIterable(HashMap.of("a", 1, "b", 2)))

		expect(recording.values).toEqual({ "a", "b" })
		expect(recording.seconds).toEqual({ 1, 2 })
		expect(recording.sizes).toEqual({ 2, 2 })
		expect(recording.completions).toBe(1)
	end)

	it(
		"should give the keys of a HashMap to an operator that reads one value, and its entries to to(HashMap)",
		function()
			local map = HashMap.of("a", 1, "b", 2)
			local keys = record(RxScalaUtils.fromIterable(map):Pipe({ RxScalaUtils.to(List) })).values[1]
			local entries = record(RxScalaUtils.fromIterable(map:To(List)):Pipe({ RxScalaUtils.to(List) })).values[1]
			local copy = record(RxScalaUtils.fromIterable(map):Pipe({ RxScalaUtils.to(HashMap) })).values[1]

			expect(keys:ToArray()).toEqual({ "a", "b" })
			expect(entries:Size()).toBe(2)
			expect(entries:Head() == Tuple.new("a", 1)).toBe(true)
			expect(entries:Last() == Tuple.new("b", 2)).toBe(true)
			expect((copy :: any) == map).toBe(true)
		end
	)

	it("should emit the elements of an array as they were when it was made", function()
		local names = { "Ana", "Bo" }
		local observable = RxScalaUtils.fromIterable(names)
		names[1] = "Cy"
		names[3] = "Di"

		expect(record(observable).values).toEqual({ "Ana", "Bo" })
	end)

	it("should emit again for every subscription", function()
		local fromArray = RxScalaUtils.fromIterable({ 1, 2 })
		local fromLazyList = RxScalaUtils.fromIterable(LazyList.of(3, 4))

		expect(record(fromArray).values).toEqual({ 1, 2 })
		expect(record(fromArray).values).toEqual({ 1, 2 })
		expect(record(fromLazyList).values).toEqual({ 3, 4 })
		expect(record(fromLazyList).values).toEqual({ 3, 4 })
	end)

	it("should raise the error of a source that is not iterable when it is made", function()
		local sources: { any } = { 5, "text", { name = "a" }, Tuple.new(1, 2), Either.right(1) }
		for _, source in ipairs(sources) do
			expect(function()
				RxScalaUtils.fromIterable(source)
			end).toThrow("expected an array or a collection")
		end
		expect(function()
			RxScalaUtils.fromIterable(nil)
		end).toThrow("expected an array or a collection")
	end)

	it("should raise an error for an array with a hole when it is made", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			RxScalaUtils.fromIterable(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should raise an error for a Some that holds nil when it is made", function()
		expect(function()
			RxScalaUtils.fromIterable(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should emit elements that are false", function()
		local fromArray = record(RxScalaUtils.fromIterable({ false, true }))
		local fromLazyList = record(RxScalaUtils.fromIterable(LazyList.of(false, true)))
		local fromHashMap = record(RxScalaUtils.fromIterable(HashMap.of(false, false)))

		expect(fromArray.values).toEqual({ false, true })
		expect(fromLazyList.values).toEqual({ false, true })
		expect(fromLazyList.sizes).toEqual({ 1, 1 })
		expect(fromLazyList.completions).toBe(1)
		expect(fromHashMap.values).toEqual({ false })
		expect(fromHashMap.seconds).toEqual({ false })
		expect(fromHashMap.sizes).toEqual({ 2 })
	end)

	it("should emit 30,000 elements of an array and of a LazyList without recursion", function()
		local array = table.create(30000)
		for index = 1, 30000 do
			array[index] = index
		end

		local fromArray = record(RxScalaUtils.fromIterable(array))
		local fromLazyList = record(RxScalaUtils.fromIterable(LazyList.from(1):Take(30000)))

		expect(fromArray.count).toBe(30000)
		expect(fromArray.values[30000]).toBe(30000)
		expect(fromArray.completions).toBe(1)
		expect(fromLazyList.count).toBe(30000)
		expect(fromLazyList.values[30000]).toBe(30000)
		expect(fromLazyList.completions).toBe(1)
	end)

	it("should read a LazyList made of 2,000 stacked operations", function()
		local list: any = LazyList.from(1)
		for _ = 1, 2000 do
			list = list:Map(function(value: number)
				return value + 1
			end)
		end

		local recording = record(RxScalaUtils.fromIterable(list:Take(3)))

		expect(recording.values).toEqual({ 2001, 2002, 2003 })
		expect(recording.events).toEqual({ "fire", "fire", "fire", "complete" })
	end)

	it(
		"should compute each element of a LazyList just before it is emitted, and nothing before it is subscribed to",
		function()
			local log: { string } = {}
			local made = 0
			local list = LazyList.continually(function()
				made += 1
				table.insert(log, "compute " .. made)
				return made
			end):Take(3)
			local observable = RxScalaUtils.fromIterable(list)

			expect(made).toBe(0)

			observable:Subscribe(
				function(value: number)
					table.insert(log, "emit " .. value)
				end,
				nil,
				function()
					table.insert(log, "complete")
				end
			)

			expect(log).toEqual({ "compute 1", "emit 1", "compute 2", "emit 2", "compute 3", "emit 3", "complete" })
		end
	)

	it("should not compute an element of a LazyList again for the next subscription", function()
		local made = 0
		local list = LazyList.continually(function()
			made += 1
			return made
		end):Take(3)
		local observable = RxScalaUtils.fromIterable(list)

		expect(record(observable).values).toEqual({ 1, 2, 3 })
		expect(record(observable).values).toEqual({ 1, 2, 3 })
		expect(made).toBe(3)
	end)

	it("should stop reading an infinite LazyList when the subscriber raises an error", function()
		local made = 0
		local naturals = LazyList.continually(function()
			made += 1
			return made
		end)
		local seen: { number } = {}

		expect(function()
			RxScalaUtils.fromIterable(naturals):Subscribe(function(value: number)
				table.insert(seen, value)
				if value == 3 then
					error("enough")
				end
			end)
		end).toThrow("enough")
		expect(seen).toEqual({ 1, 2, 3 })
		expect(made).toBe(3)
	end)

	it("should stop reading an infinite LazyList at an element that raises an error, and fail", function()
		local made = 0
		local naturals = LazyList.continually(function()
			made += 1
			if made == 4 then
				error("broken")
			end

			return made
		end)

		local recording = record(RxScalaUtils.fromIterable(naturals))

		expect(recording.values).toEqual({ 1, 2, 3 })
		expect(recording.events).toEqual({ "fire", "fire", "fire", "fail" })
		expect(recording.errors[1]).toContain("broken")
		expect(made).toBe(4)
	end)

	it(
		"should fail after the elements before an element of a LazyList that raises an error, and compute it again for the next subscription",
		function()
			local attempts = 0
			local list = LazyList.cons(1, function()
				attempts += 1
				if attempts == 1 then
					error("not ready")
				end

				return LazyList.of(2)
			end)
			local observable = RxScalaUtils.fromIterable(list)

			local first = record(observable)

			expect(first.values).toEqual({ 1 })
			expect(first.events).toEqual({ "fire", "fail" })
			expect(first.errors[1]).toContain("not ready")

			local second = record(observable)

			expect(second.values).toEqual({ 1, 2 })
			expect(second.events).toEqual({ "fire", "fire", "complete" })
			expect(attempts).toBe(2)
		end
	)
end)

describe("RxScalaUtils.toOption()", function()
	it("should wrap every value in an option, nil in None", function()
		local recording = record(Rx.of(1, nil, false, "a"):Pipe({ RxScalaUtils.toOption() }))

		expect(shown(recording)).toEqual({ "Some(1)", "None", "Some(false)", "Some(a)" })
		expect(recording.completions).toBe(1)
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toOption() }))

		source.fire(1, 2)

		expect(shown(recording)).toEqual({ "Some(1)" })
		expect(recording.sizes).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	itPassesOnCompletionAndFailure(RxScalaUtils.toOption)
	itPassesOnEveryValueOfAFailure(RxScalaUtils.toOption)
	itBehavesAsAnOperator(RxScalaUtils.toOption, 1)
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.toOption, 1)
end)

describe("RxScalaUtils.flattenOption()", function()
	it("should emit the value of every Some and skip every None", function()
		local recording =
			record(Rx.of(Option.some(1), Option.none(), Option.some(3)):Pipe({ RxScalaUtils.flattenOption() }))

		expect(recording.values).toEqual({ 1, 3 })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.completions).toBe(1)
	end)

	it("should emit nil for a Some that holds nil", function()
		local recording = record(Rx.of(Option.some(nil)):Pipe({ RxScalaUtils.flattenOption() }))

		expect(recording.count).toBe(1)
		expect(recording.values[1]).toBeNil()
	end)

	it("should emit false for a Some that holds false", function()
		local recording = record(Rx.of(Option.some(false)):Pipe({ RxScalaUtils.flattenOption() }))

		expect(recording.values).toEqual({ false })
		expect(recording.completions).toBe(1)
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenOption() }))

		source.fire(Option.some(1), Option.some(2))

		expect(recording.values).toEqual({ 1 })
		expect(recording.sizes).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should fail for an emission that is not an option, and emit nothing after it", function()
		local recording = record(Rx.of(Option.some(1), 5, Option.some(3)):Pipe({ RxScalaUtils.flattenOption() }))

		expect(recording.values).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenOption] - expected an Option" })
	end)

	it("should fail for an object whose class errors on a missing member, without raising into the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenOption() }))

		expect(function()
			source.fire(newStrictObject())
		end).never.toThrow()
		source.fire(Option.some(1))

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenOption] - expected an Option" })
		expect(source.cleanups).toBe(1)
	end)

	it("should unsubscribe from the source when an emission is not an option", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenOption() }))

		source.fire(nil)

		expect(recording.failures).toBe(1)
		expect(source.cleanups).toBe(1)
	end)

	itPassesOnCompletionAndFailure(RxScalaUtils.flattenOption)
	itPassesOnEveryValueOfAFailure(RxScalaUtils.flattenOption)
	itBehavesAsAnOperator(RxScalaUtils.flattenOption, Option.some(1))
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.flattenOption, Option.some(1))
end)

describe("RxScalaUtils.headOption()", function()
	it("should emit the first value in a Some, complete at once and unsubscribe from the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.headOption() }))

		source.fire(1)

		expect(shown(recording)).toEqual({ "Some(1)" })
		expect(recording.events).toEqual({ "fire", "complete" })
		expect(source.cleanups).toBe(1)
	end)

	it("should emit only the first value of a source that emits several while it is subscribed to", function()
		local recording = record(Rx.of(1, 2, 3):Pipe({ RxScalaUtils.headOption() }))

		expect(shown(recording)).toEqual({ "Some(1)" })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit None when the source completes without a value", function()
		local recording = record(Rx.of():Pipe({ RxScalaUtils.headOption() }))

		expect(shown(recording)).toEqual({ "None" })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit a Some that holds nil for a first value that is nil, and complete at once", function()
		local recording = record(Rx.of(nil, 2):Pipe({ RxScalaUtils.headOption() }))

		expect(shown(recording)).toEqual({ "Some(nil)" })
		expect(recording.values[1]:IsDefined()).toBe(true)
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit a Some for an emission without values, and unsubscribe from the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.headOption() }))

		source.fire()

		expect(shown(recording)).toEqual({ "Some(nil)" })
		expect(recording.values[1]:IsDefined()).toBe(true)
		expect(recording.events).toEqual({ "fire", "complete" })
		expect(source.cleanups).toBe(1)
	end)

	it("should emit a Some that holds false for a first value that is false", function()
		local recording = record(Rx.of(false, true):Pipe({ RxScalaUtils.headOption() }))

		expect(shown(recording)).toEqual({ "Some(false)" })
	end)

	it("should read only the first value of the first emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.headOption() }))

		source.fire(1, 2)

		expect(shown(recording)).toEqual({ "Some(1)" })
		expect(recording.sizes).toEqual({ 1 })
	end)

	it("should fail when the source fails before the first value", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.headOption() }))

		source.fail("boom")
		source.fail("again")

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "boom" })
	end)

	it("should end with the head when the source emits, completes or fails while the head is handled", function()
		local reactions: { (source: Source) -> () } = {
			function(source: Source)
				source.fire(2)
			end,
			function(source: Source)
				source.complete()
			end,
			function(source: Source)
				source.fail("late")
			end,
		}

		for _, react in ipairs(reactions) do
			local source = newSource()
			local events: { string } = {}
			source.observable:Pipe({ RxScalaUtils.headOption() }):Subscribe(function(option: any)
				table.insert(events, tostring(option))
				react(source)
			end, function()
				table.insert(events, "fail")
			end, function()
				table.insert(events, "complete")
			end)

			source.fire(1)

			expect(events).toEqual({ "Some(1)", "complete" })
		end
	end)

	it("should keep the head of each subscription apart", function()
		local source = newSource()
		local observable = source.observable:Pipe({ RxScalaUtils.headOption() })
		local first = record(observable)
		local second = record(observable)

		source.subscriptions[1]:Fire("a")

		expect(shown(first)).toEqual({ "Some(a)" })
		expect(second.count).toBe(0)

		source.subscriptions[2]:Fire("b")

		expect(shown(second)).toEqual({ "Some(b)" })
	end)

	itPassesOnEveryValueOfAFailure(RxScalaUtils.headOption)
	itBehavesAsAnOperator(RxScalaUtils.headOption, 1)
end)

describe("RxScalaUtils.lastOption()", function()
	it("should emit the last value in a Some when the source completes", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.lastOption() }))

		source.fire(1)
		source.fire(2)

		expect(recording.count).toBe(0)

		source.complete()

		expect(shown(recording)).toEqual({ "Some(2)" })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit None when the source completes without a value", function()
		local recording = record(Rx.of():Pipe({ RxScalaUtils.lastOption() }))

		expect(shown(recording)).toEqual({ "None" })
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit a Some that holds nil for a last value that is nil", function()
		local recording = record(Rx.of(1, nil):Pipe({ RxScalaUtils.lastOption() }))

		expect(shown(recording)).toEqual({ "Some(nil)" })
		expect(recording.values[1]:IsDefined()).toBe(true)
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should emit the last value after a nil, and a Some that holds false for a last value that is false", function()
		expect(shown(record(Rx.of(nil, 2):Pipe({ RxScalaUtils.lastOption() })))).toEqual({ "Some(2)" })
		expect(shown(record(Rx.of(1, false):Pipe({ RxScalaUtils.lastOption() })))).toEqual({ "Some(false)" })
	end)

	it("should emit None for a subscription without a value, whatever an earlier subscription got", function()
		local source = newSource()
		local observable = source.observable:Pipe({ RxScalaUtils.lastOption() })
		local first = record(observable)

		source.fire(nil)
		source.complete()

		local second = record(observable)
		source.subscriptions[2]:Complete()

		expect(shown(first)).toEqual({ "Some(nil)" })
		expect(shown(second)).toEqual({ "None" })
		expect(second.events).toEqual({ "fire", "complete" })
	end)

	it("should read only the first value of each emission", function()
		local recording = record(Rx.of(1, 2):Pipe({ RxScalaUtils.lastOption() }))
		local source = newSource()
		local multiple = record(source.observable:Pipe({ RxScalaUtils.lastOption() }))

		source.fire("a", "b")
		source.complete()

		expect(shown(recording)).toEqual({ "Some(2)" })
		expect(shown(multiple)).toEqual({ "Some(a)" })
		expect(multiple.sizes).toEqual({ 1 })
	end)

	it("should fail without a value when the source fails", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.lastOption() }))

		source.fire(1)
		source.fail("boom")
		source.complete()

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "boom" })
	end)

	it("should keep the last value of each subscription apart", function()
		local source = newSource()
		local observable = source.observable:Pipe({ RxScalaUtils.lastOption() })
		local first = record(observable)
		local second = record(observable)

		source.subscriptions[1]:Fire("a")
		source.subscriptions[2]:Fire("b")
		source.complete()

		expect(shown(first)).toEqual({ "Some(a)" })
		expect(shown(second)).toEqual({ "Some(b)" })
	end)

	itPassesOnEveryValueOfAFailure(RxScalaUtils.lastOption)
	itBehavesAsAnOperator(RxScalaUtils.lastOption, 1)
end)

describe("RxScalaUtils.toTry()", function()
	it("should emit every value as a Success", function()
		local recording = record(Rx.of(1, nil, 2):Pipe({ RxScalaUtils.toTry() }))

		expect(shown(recording)).toEqual({ "Success(1)", "Success(nil)", "Success(2)" })
		expect(recording.completions).toBe(1)
	end)

	it(
		"should emit a failure of the source as a Failure of its first argument, then complete without failing",
		function()
			local source = newSource()
			local recording = record(source.observable:Pipe({ RxScalaUtils.toTry() }))

			source.fire(1)
			source.fail("boom", "extra")
			source.fail("again")

			expect(shown(recording)).toEqual({ "Success(1)", "Failure(boom)" })
			expect(recording.events).toEqual({ "fire", "fire", "complete" })
		end
	)

	it("should keep the error as it is", function()
		local reason = { code = 500 }
		local recording = record(Rx.failed(reason):Pipe({ RxScalaUtils.toTry() }))

		expect(rawequal(recording.values[1]:Failed():Get(), reason)).toBe(true)
	end)

	it("should emit a Failure that holds nil for a failure without a value", function()
		local recording = record(Rx.failed():Pipe({ RxScalaUtils.toTry() }))

		expect(shown(recording)).toEqual({ "Failure(nil)" })
		expect(recording.values[1]:IsFailure()).toBe(true)
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toTry() }))

		source.fire(1, 2)

		expect(shown(recording)).toEqual({ "Success(1)" })
		expect(recording.sizes).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should pass on the completion of the source once", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toTry() }))

		source.complete()
		source.complete()

		expect(recording.events).toEqual({ "complete" })
	end)

	itBehavesAsAnOperator(RxScalaUtils.toTry, 1)
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.toTry, 1)
end)

describe("RxScalaUtils.flattenTry()", function()
	it("should emit the value of every Success", function()
		local recording = record(Rx.of(Try.success(1), Try.success(2)):Pipe({ RxScalaUtils.flattenTry() }))

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.completions).toBe(1)
	end)

	it("should fail with the error of the first Failure as it is, and emit nothing after it", function()
		local reason = { code = 500 }
		local recording =
			record(Rx.of(Try.success(1), Try.failure(reason), Try.success(3)):Pipe({ RxScalaUtils.flattenTry() }))

		expect(recording.values).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
	end)

	it("should fail for an emission that is not a try", function()
		local recording = record(Rx.of(Option.some(1)):Pipe({ RxScalaUtils.flattenTry() }))

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenTry] - expected a Try" })
	end)

	it("should fail for an object whose class errors on a missing member, without raising into the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenTry() }))

		expect(function()
			source.fire(newStrictObject())
		end).never.toThrow()
		source.fire(Try.success(1))

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenTry] - expected a Try" })
		expect(source.cleanups).toBe(1)
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenTry() }))

		source.fire(Try.success(1), Try.failure("ignored"))
		source.fire(Try.success(2), "not a try")

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.failures).toBe(0)

		recording.subscription:Destroy()
	end)

	it("should emit nil and false held by a Success", function()
		local recording = record(Rx.of(Try.success(nil), Try.success(false)):Pipe({ RxScalaUtils.flattenTry() }))

		expect(recording.count).toBe(2)
		expect(recording.values[1]).toBeNil()
		expect(recording.values[2]).toBe(false)
		expect(recording.completions).toBe(1)
	end)

	it("should unsubscribe from the source when it fails", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenTry() }))

		source.fire(Try.failure("boom"))

		expect(recording.errors).toEqual({ "boom" })
		expect(source.cleanups).toBe(1)
	end)

	it("should undo toTry", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toTry(), RxScalaUtils.flattenTry() }))

		source.fire(1)
		source.fire(2)
		source.fail("boom")

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.events).toEqual({ "fire", "fire", "fail" })
		expect(recording.errors).toEqual({ "boom" })
		expect(record(Rx.of(1, 2):Pipe({ RxScalaUtils.toTry(), RxScalaUtils.flattenTry() })).events).toEqual({
			"fire",
			"fire",
			"complete",
		})
	end)

	it("should undo toTry for a failure that holds a table", function()
		local reason = { code = 500 }
		local recording = record(Rx.failed(reason):Pipe({ RxScalaUtils.toTry(), RxScalaUtils.flattenTry() }))

		expect(recording.events).toEqual({ "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
	end)

	itPassesOnCompletionAndFailure(RxScalaUtils.flattenTry)
	itPassesOnEveryValueOfAFailure(RxScalaUtils.flattenTry)
	itBehavesAsAnOperator(RxScalaUtils.flattenTry, Try.success(1))
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.flattenTry, Try.success(1))
end)

describe("RxScalaUtils.toEither()", function()
	it("should emit every value as a Right", function()
		local recording = record(Rx.of(1, 2):Pipe({ RxScalaUtils.toEither() }))

		expect(shown(recording)).toEqual({ "Right(1)", "Right(2)" })
		expect(recording.completions).toBe(1)
	end)

	it("should emit a failure of the source as a Left of its first argument, then complete without failing", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toEither() }))

		source.fire(1)
		source.fail("boom", "extra")
		source.fail("again")

		expect(shown(recording)).toEqual({ "Right(1)", "Left(boom)" })
		expect(recording.events).toEqual({ "fire", "fire", "complete" })
	end)

	it("should keep the error as it is", function()
		local reason = { code = 500 }
		local recording = record(Rx.failed(reason):Pipe({ RxScalaUtils.toEither() }))

		expect(rawequal(recording.values[1]:Merge(), reason)).toBe(true)
	end)

	it("should emit a Left that holds nil for a failure without a value", function()
		local recording = record(Rx.failed():Pipe({ RxScalaUtils.toEither() }))

		expect(shown(recording)).toEqual({ "Left(nil)" })
		expect(recording.values[1]:IsLeft()).toBe(true)
		expect(recording.events).toEqual({ "fire", "complete" })
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toEither() }))

		source.fire(1, 2)

		expect(shown(recording)).toEqual({ "Right(1)" })
		expect(recording.sizes).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should pass on the completion of the source once", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toEither() }))

		source.complete()
		source.complete()

		expect(recording.events).toEqual({ "complete" })
	end)

	itBehavesAsAnOperator(RxScalaUtils.toEither, 1)
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.toEither, 1)
end)

describe("RxScalaUtils.flattenEither()", function()
	it("should emit the value of every Right", function()
		local recording = record(Rx.of(Either.right(1), Either.right(2)):Pipe({ RxScalaUtils.flattenEither() }))

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.completions).toBe(1)
	end)

	it("should fail with the value of the first Left as it is, and emit nothing after it", function()
		local reason = { code = 404 }
		local recording =
			record(Rx.of(Either.right(1), Either.left(reason), Either.right(3)):Pipe({ RxScalaUtils.flattenEither() }))

		expect(recording.values).toEqual({ 1 })
		expect(recording.events).toEqual({ "fire", "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
	end)

	it("should fail for an emission that is not an either", function()
		local recording = record(Rx.of(Try.success(1)):Pipe({ RxScalaUtils.flattenEither() }))

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenEither] - expected an Either" })
	end)

	it("should fail for an object whose class errors on a missing member, without raising into the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenEither() }))

		expect(function()
			source.fire(newStrictObject())
		end).never.toThrow()
		source.fire(Either.right(1))

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.flattenEither] - expected an Either" })
		expect(source.cleanups).toBe(1)
	end)

	it("should read only the first value of each emission", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenEither() }))

		source.fire(Either.right(1), Either.left("ignored"))
		source.fire(Either.right(2), "not an either")

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.failures).toBe(0)

		recording.subscription:Destroy()
	end)

	it("should emit nil and false held by a Right", function()
		local recording = record(Rx.of(Either.right(nil), Either.right(false)):Pipe({ RxScalaUtils.flattenEither() }))

		expect(recording.count).toBe(2)
		expect(recording.values[1]).toBeNil()
		expect(recording.values[2]).toBe(false)
		expect(recording.completions).toBe(1)
	end)

	it("should unsubscribe from the source when it fails", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.flattenEither() }))

		source.fire(Either.left("boom"))

		expect(recording.errors).toEqual({ "boom" })
		expect(source.cleanups).toBe(1)
	end)

	it("should undo toEither", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.toEither(), RxScalaUtils.flattenEither() }))

		source.fire(1)
		source.fire(2)
		source.fail("boom")

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.events).toEqual({ "fire", "fire", "fail" })
		expect(recording.errors).toEqual({ "boom" })
		expect(record(Rx.of(1, 2):Pipe({ RxScalaUtils.toEither(), RxScalaUtils.flattenEither() })).events).toEqual({
			"fire",
			"fire",
			"complete",
		})
	end)

	it("should undo toEither for a failure that holds a table", function()
		local reason = { code = 404 }
		local recording = record(Rx.failed(reason):Pipe({ RxScalaUtils.toEither(), RxScalaUtils.flattenEither() }))

		expect(recording.events).toEqual({ "fail" })
		expect(rawequal(recording.errors[1], reason)).toBe(true)
	end)

	itPassesOnCompletionAndFailure(RxScalaUtils.flattenEither)
	itPassesOnEveryValueOfAFailure(RxScalaUtils.flattenEither)
	itBehavesAsAnOperator(RxScalaUtils.flattenEither, Either.right(1))
	itStopsWhenUnsubscribedInItsHandler(RxScalaUtils.flattenEither, Either.right(1))
end)

describe("RxScalaUtils.collect(partialFunction)", function()
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	local function collectHalf(): any
		return RxScalaUtils.collect(half)
	end

	it("should emit the result for every value the partial function is defined at, and skip the others", function()
		local recording = record(Rx.of(1, 2, 3, 4):Pipe({ RxScalaUtils.collect(half) }))

		expect(recording.values).toEqual({ 1, 2 })
		expect(recording.completions).toBe(1)
	end)

	it("should emit a result that is nil", function()
		local nothing = PartialFunction.fromFunction(function(_value: any): any
			return nil
		end)
		local recording = record(Rx.of(1, 2):Pipe({ RxScalaUtils.collect(nothing) }))

		expect(recording.count).toBe(2)
		expect(recording.values[1]).toBeNil()
		expect(recording.values[2]).toBeNil()
	end)

	it("should emit a result that is false", function()
		local negate = PartialFunction.fromFunction(function(value: boolean): boolean
			return not value
		end)
		local recording = record(Rx.of(true):Pipe({ RxScalaUtils.collect(negate) }))

		expect(recording.values).toEqual({ false })
		expect(recording.completions).toBe(1)
	end)

	it("should ask the partial function once for every value, and apply it once where it is defined", function()
		local asked = 0
		local applied = 0
		local counting = PartialFunction.new(function(value: number)
			asked += 1
			return value > 1
		end, function(value: number)
			applied += 1
			return value * 10
		end)
		local recording = record(Rx.of(1, 2, 3):Pipe({ RxScalaUtils.collect(counting) }))

		expect(recording.values).toEqual({ 20, 30 })
		expect(asked).toBe(3)
		expect(applied).toBe(2)
	end)

	it("should emit only the first result and give the partial function only the first value", function()
		local received: { number } = {}
		local both = PartialFunction.new(
			function(...)
				table.insert(received, select("#", ...))
				return true
			end,
			function(value: any)
				return value, "extra"
			end :: any
		)
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.collect(both) }))

		source.fire("a", "b")

		expect(recording.values).toEqual({ "a" })
		expect(recording.sizes).toEqual({ 1 })
		expect(received).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should let an error of the partial function reach the emitter", function()
		local failing = PartialFunction.fromFunction(function(_value: any)
			error("boom")
		end)
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.collect(failing) }))

		expect(function()
			source.fire(1)
		end).toThrow("boom")

		recording.subscription:Destroy()
	end)

	it("should reject what is not a partial function", function()
		expect(function()
			RxScalaUtils.collect(5 :: any)
		end).toThrow("Bad partialFunction")
		expect(function()
			RxScalaUtils.collect(function() end :: any)
		end).toThrow("Bad partialFunction")
	end)

	itPassesOnCompletionAndFailure(collectHalf)
	itPassesOnEveryValueOfAFailure(collectHalf)
	itBehavesAsAnOperator(collectHalf, 2)
	itStopsWhenUnsubscribedInItsHandler(collectHalf, 2)
end)

describe("RxScalaUtils.to(factory)", function()
	local function toList(): any
		return RxScalaUtils.to(List)
	end

	it("should emit the values as one collection when the source completes, and complete", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.to(List) }))

		source.fire(1)
		source.fire(2)
		source.fire(3)

		expect(recording.count).toBe(0)

		source.complete()

		expect(recording.events).toEqual({ "fire", "complete" })
		expect(List.isList(recording.values[1])).toBe(true)
		expect(recording.values[1]:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should collect the first value of each emission into the collection of the factory", function()
		local toSet = record(Rx.of(2, 1, 2):Pipe({ RxScalaUtils.to(HashSet) })).values[1]
		local toArray = record(Rx.of(2, 1, 2):Pipe({ RxScalaUtils.to(IArray) })).values[1]
		local source = newSource()
		local multiple = record(source.observable:Pipe({ RxScalaUtils.to(List) }))

		source.fire(1, "extra")
		source.complete()

		expect(HashSet.isHashSet(toSet)).toBe(true)
		expect(toSet:ToArray()).toEqual({ 2, 1 })
		expect(IArray.isIArray(toArray)).toBe(true)
		expect(toArray:ToArray()).toEqual({ 2, 1, 2 })
		expect(multiple.values[1]:ToArray()).toEqual({ 1 })
	end)

	it("should collect the key and the value of each emission for a HashMap", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))

		source.fire("a", 1)
		source.fire("b", 2, "extra")
		source.fire("a", 3)
		source.complete()

		expect(HashMap.isHashMap(recording.values[1])).toBe(true)
		expect((recording.values[1] :: any) == HashMap.of("a", 3, "b", 2)).toBe(true)
	end)

	it("should read an emission of one Tuple of 2 as a key and a value for a HashMap", function()
		local entries = List.of(Tuple.new("a", 1), Tuple.new("b", 2))
		local fromList = record(RxScalaUtils.fromIterable(entries):Pipe({ RxScalaUtils.to(HashMap) }))
		local source = newSource()
		local mixed = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))
		local entry = Tuple.new("c", 3)

		source.fire(Tuple.new("a", 1))
		source.fire("b", 2)
		source.fire(entry)
		entry[2] = 30
		source.complete()

		expect(fromList.events).toEqual({ "fire", "complete" })
		expect((fromList.values[1] :: any) == HashMap.of("a", 1, "b", 2)).toBe(true)
		expect((mixed.values[1] :: any) == HashMap.of("a", 1, "b", 2, "c", 3)).toBe(true)
	end)

	it("should read a Tuple of 2 with another value as a key for a HashMap", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))
		local key = Tuple.new("a", 1)

		source.fire(key, "first")
		source.complete()

		expect(recording.values[1]:Get(Tuple.new("a", 1)):Get()).toBe("first")
		expect(recording.values[1]:Size()).toBe(1)
	end)

	it("should fail for one value of a HashMap that is not a Tuple of 2, or a Tuple with a nil key or value", function()
		local function errorsOf(value: any): { any }
			local source = newSource()
			local recording = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))
			source.fire(value)
			source.complete()

			return recording.errors
		end

		expect(errorsOf(Tuple.new("a", 1, 2))).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
		expect(errorsOf(Tuple.new("a"))).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
		expect(errorsOf({ "a", 1 } :: { any })).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
		expect(errorsOf(Tuple.new(nil, 1))).toEqual({ "[RxScalaUtils.to] - nil cannot be a key" })
		expect(errorsOf(Tuple.new("a", nil))).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
		expect(errorsOf(newStrictObject())).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
	end)

	it("should collect a Tuple of 2 as one element for any factory other than HashMap", function()
		local entry = Tuple.new("a", 1)
		local recording = record(Rx.of(entry):Pipe({ RxScalaUtils.to(List) }))

		expect(rawequal(recording.values[1]:Head(), entry)).toBe(true)
	end)

	it("should emit an empty collection for a source that completes without a value", function()
		local recording = record(Rx.of():Pipe({ RxScalaUtils.to(List) }))

		expect(recording.events).toEqual({ "fire", "complete" })
		expect(recording.values[1]:IsEmpty()).toBe(true)
	end)

	it("should fail at once for a nil value, and unsubscribe from the source", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.to(List) }))

		source.fire(1)
		source.fire(nil, 2)

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "[RxScalaUtils.to] - nil cannot be an element" })
		expect(source.cleanups).toBe(1)
	end)

	it("should fail at once for a nil key or a nil value of a HashMap", function()
		local nilKey = record(Rx.of(nil):Pipe({ RxScalaUtils.to(HashMap) }))
		local source = newSource()
		local nilValue = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))
		local missingValue = record(Rx.of("a"):Pipe({ RxScalaUtils.to(HashMap) }))

		source.fire("a", nil, 3)

		expect(nilKey.events).toEqual({ "fail" })
		expect(nilKey.errors).toEqual({ "[RxScalaUtils.to] - nil cannot be a key" })
		expect(nilValue.errors).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
		expect(missingValue.errors).toEqual({ "[RxScalaUtils.to] - nil cannot be a value" })
	end)

	it("should not make a collection once a nil value failed it", function()
		local calls = 0
		local factory = {
			from = function(values: { any }): any
				calls += 1
				return values
			end,
		}
		local observable = completing(1, nil, 2)
		local recording = record(observable:Pipe({ RxScalaUtils.to(factory) }))

		expect(recording.events).toEqual({ "fail" })
		expect(calls).toBe(0)
	end)

	it("should fail with the error that the factory raises", function()
		local nanElement = record(Rx.of(1, 0 / 0):Pipe({ RxScalaUtils.to(HashSet) }))
		local source = newSource()
		local nanKey = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))
		local reason = { code = 500 }
		local failing = record(Rx.of(1):Pipe({
			RxScalaUtils.to({
				from = function(_values: { any })
					error(reason)
				end,
			}),
		}))

		source.fire(0 / 0, 1)
		source.complete()

		expect(nanElement.events).toEqual({ "fail" })
		expect(nanElement.errors[1]).toContain("NaN cannot be an element")
		expect(nanKey.events).toEqual({ "fail" })
		expect(nanKey.errors[1]).toContain("NaN cannot be a key")
		expect(rawequal(failing.errors[1], reason)).toBe(true)
	end)

	it("should call the factory once for every subscription, when its source completes", function()
		local calls = 0
		local factory = {
			from = function(values: { any }): any
				calls += 1
				return #values
			end,
		}
		local source = newSource()
		local observable = source.observable:Pipe({ RxScalaUtils.to(factory) })
		local first = record(observable)
		local second = record(observable)

		source.subscriptions[1]:Fire("a")
		source.subscriptions[1]:Fire("b")

		expect(calls).toBe(0)

		source.complete()

		expect(calls).toBe(2)
		expect(first.values).toEqual({ 2 })
		expect(second.values).toEqual({ 0 })
	end)

	it("should collect false as an element, and as a key and a value of a HashMap", function()
		local list = record(Rx.of(false, true):Pipe({ RxScalaUtils.to(List) })).values[1]
		local source = newSource()
		local map = record(source.observable:Pipe({ RxScalaUtils.to(HashMap) }))

		source.fire(false, false)
		source.complete()

		expect(list:ToArray()).toEqual({ false, true })
		expect((map.values[1] :: any) == HashMap.of(false, false)).toBe(true)
	end)

	it("should collect 30,000 values", function()
		local array = table.create(30000)
		for index = 1, 30000 do
			array[index] = index
		end

		local recording = record(RxScalaUtils.fromIterable(array):Pipe({ RxScalaUtils.to(IArray) }))

		expect(recording.values[1]:Size()).toBe(30000)
		expect(recording.values[1]:Last()).toBe(30000)
	end)

	it("should give the factory a new array of the values", function()
		local received: { any } = {}
		local factory = {
			from = function(values: { any }): any
				received = values
				return "made"
			end,
		}
		local recording = record(Rx.of("a", "b"):Pipe({ RxScalaUtils.to(factory) }))

		expect(recording.values).toEqual({ "made" })
		expect(received).toEqual({ "a", "b" })
	end)

	it("should pass on a failure of the source without a value", function()
		local source = newSource()
		local recording = record(source.observable:Pipe({ RxScalaUtils.to(List) }))

		source.fire(1)
		source.fail("boom")
		source.complete()

		expect(recording.events).toEqual({ "fail" })
		expect(recording.errors).toEqual({ "boom" })
	end)

	it("should keep the values of each subscription apart", function()
		local source = newSource()
		local observable = source.observable:Pipe({ RxScalaUtils.to(List) })
		local first = record(observable)
		local second = record(observable)

		source.subscriptions[1]:Fire("a")
		source.subscriptions[2]:Fire("b")
		source.subscriptions[2]:Fire("c")
		source.complete()

		expect(first.values[1]:ToArray()).toEqual({ "a" })
		expect(second.values[1]:ToArray()).toEqual({ "b", "c" })
	end)

	it("should reject a factory without a from function", function()
		local factories: { any } = { 5, "List", {}, { from = 5 } }
		for _, factory in ipairs(factories) do
			expect(function()
				RxScalaUtils.to(factory)
			end).toThrow("Bad factory")
		end
		expect(function()
			RxScalaUtils.to(nil :: any)
		end).toThrow("Bad factory")
	end)

	itPassesOnEveryValueOfAFailure(toList)
	itBehavesAsAnOperator(toList, 1)
end)

describe("RxScalaUtils.matching(cases)", function()
	local function command(): any
		return RxScalaUtils.matching({
			Match.case(Pattern.stringMatch("^/kick (%a+)$", Pattern.var()), function(name: string)
				return "kick " .. name
			end),
			Match.case("/help", function()
				return "help"
			end),
		})
	end

	it("should emit what the handler of the first case that applies returns, and skip the other values", function()
		local recording = record(Rx.of("/help", "hello", "/kick Bob"):Pipe({ command() }))

		expect(recording.values).toEqual({ "help", "kick Bob" })
		expect(recording.completions).toBe(1)
	end)

	it("should evaluate the patterns once for every value", function()
		local evaluations = 0
		local counted = Pattern.isA(function(value: any): boolean
			evaluations += 1
			return value ~= 2
		end)
		local recording = record(Rx.of(1, 2, 3):Pipe({
			RxScalaUtils.matching({
				Match.case(counted, function(value: number)
					return value * 10
				end),
			}),
		}))

		expect(recording.values).toEqual({ 10, 30 })
		expect(evaluations).toBe(3)
	end)

	it("should emit only the first result of the handler", function()
		local both = function(value: any): any
			return value, "extra"
		end
		local recording = record(Rx.of("a"):Pipe({
			RxScalaUtils.matching({
				Match.case(Pattern.var(), both :: any),
			}),
		}))

		expect(recording.values).toEqual({ "a" })
		expect(recording.sizes).toEqual({ 1 })
	end)

	it("should emit nothing for an empty list of cases, and complete", function()
		local recording = record(Rx.of(1, 2):Pipe({ RxScalaUtils.matching({}) }))

		expect(recording.events).toEqual({ "complete" })
	end)

	it("should reject cases that are not an array of cases", function()
		expect(function()
			RxScalaUtils.matching(5 :: any)
		end).toThrow("Bad cases")
		expect(function()
			RxScalaUtils.matching({ 5 } :: any)
		end).toThrow("Bad cases")
	end)

	itPassesOnCompletionAndFailure(command)
	itPassesOnEveryValueOfAFailure(command)
	itBehavesAsAnOperator(command, "/help")
	itStopsWhenUnsubscribedInItsHandler(command, "/help")
end)

describe("RxScalaUtils.monad(observable, flatten)", function()
	it("should wrap the observable in an ObservableMonad without subscribing to it", function()
		local source = newSource()
		local monad = RxScalaUtils.monad(source.observable)

		expect(ObservableMonad.isObservableMonad(monad)).toBe(true)
		expect(rawequal(monad:Observe(), source.observable)).toBe(true)
		expect(source.subscribes).toBe(0)
	end)

	it("should combine with Rx.switchMap by default, and with the flatten it is given", function()
		local function run(flatten: any): { any }
			local outer = newSource()
			local inners: { Source } = {}
			local recording = record(RxScalaUtils.monad(outer.observable, flatten):FlatMap(function()
				local inner = newSource()
				inners[#inners + 1] = inner
				return inner.observable
			end))

			outer.fire(1)
			outer.fire(2)
			inners[1].fire("a")
			inners[2].fire("b")
			recording.subscription:Destroy()

			return recording.values
		end

		expect(run(nil)).toEqual({ "b" })
		expect(run(Rx.flatMap)).toEqual({ "a", "b" })
	end)

	it("should make a generator of a For comprehension", function()
		local recording = record(For.new()
			:Bind(RxScalaUtils.monad(Rx.of(1, 2)))
			:Bind(function(x: number)
				return RxScalaUtils.monad(Rx.of(x * 10))
			end)
			:Yield(function(x: number, y: number)
				return x + y
			end))

		expect(recording.values).toEqual({ 11, 22 })
		expect(recording.completions).toBe(1)
	end)

	it("should reject what ObservableMonad.new rejects", function()
		expect(function()
			RxScalaUtils.monad(5 :: any)
		end).toThrow("Bad observable")
		expect(function()
			RxScalaUtils.monad(Rx.of(1), 5 :: any)
		end).toThrow("Bad flatten")
	end)
end)
