--!strict
--[[
	@class ObservableMonad.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local For = require("For")
local Jest = require("Jest")
local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local Option = require("Option")
local Rx = require("Rx")
local RxScalaUtils = require("RxScalaUtils")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

type Recording = {
	values: { any },
	sizes: { number },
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
		sizes = {},
		count = 0,
		completions = 0,
		failures = 0,
		errors = {},
		subscription = nil,
	}

	recording.subscription = observable:Subscribe(function(...)
		recording.count += 1
		recording.values[recording.count] = (...)
		recording.sizes[recording.count] = select("#", ...)
	end, function(...)
		recording.failures += 1
		recording.errors[recording.failures] = (...)
	end, function()
		recording.completions += 1
	end)

	return recording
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

local function failingAfter(...): (any, () -> number)
	local args = table.pack(...)
	local cleanups = 0

	local observable = Observable.new(function(sub)
		for index = 1, args.n do
			sub:Fire(args[index])
		end
		sub:Fail("boom")

		return function()
			cleanups += 1
		end
	end)

	return observable, function()
		return cleanups
	end
end

local function double(value: number): number
	return value * 2
end

local function isEven(value: number): boolean
	return value % 2 == 0
end

describe("ObservableMonad.new(observable, flatten)", function()
	it("should wrap the observable without subscribing to it", function()
		local source = newSource()
		local monad = ObservableMonad.new(source.observable)

		expect(ObservableMonad.isObservableMonad(monad)).toBe(true)
		expect(source.subscribes).toBe(0)
	end)

	it("should emit what the observable emits", function()
		local recording = record(ObservableMonad.new(Rx.of(1, 2, 3)))

		expect(recording.values).toEqual({ 1, 2, 3 })
		expect(recording.completions).toBe(1)
		expect(recording.failures).toBe(0)
	end)

	it("should combine with Rx.switchMap when no flatten is given", function()
		local outer = newSource()
		local inners: { Source } = {}
		local monad = ObservableMonad.new(outer.observable):FlatMap(function(_key: string)
			local inner = newSource()
			inners[#inners + 1] = inner
			return inner.observable
		end)
		local recording = record(monad)

		outer.fire("a")
		inners[1].fire(1)
		outer.fire("b")
		inners[1].fire(2)
		inners[2].fire(3)

		expect(recording.values).toEqual({ 1, 3 })
		expect(inners[1].cleanups).toBe(1)
		expect(inners[2].cleanups).toBe(0)

		recording.subscription:Destroy()
	end)

	it("should combine with the flatten it is given", function()
		local outer = newSource()
		local inners: { Source } = {}
		local monad = ObservableMonad.new(outer.observable, Rx.flatMap):FlatMap(function(_key: string)
			local inner = newSource()
			inners[#inners + 1] = inner
			return inner.observable
		end)
		local recording = record(monad)

		outer.fire("a")
		inners[1].fire(1)
		outer.fire("b")
		inners[1].fire(2)
		inners[2].fire(3)

		expect(recording.values).toEqual({ 1, 2, 3 })
		expect(inners[1].cleanups).toBe(0)

		recording.subscription:Destroy()

		expect(inners[1].cleanups).toBe(1)
		expect(inners[2].cleanups).toBe(1)
	end)

	it("should be immutable", function()
		local monad: any = ObservableMonad.new(Rx.of(1))

		expect(table.isfrozen(monad)).toBe(true)
		expect(function()
			monad._observable = Rx.of(2)
		end).toThrow()
	end)

	it("should hold only its observable and its flatten", function()
		local monad: any = ObservableMonad.new(Rx.of(1))
		local keys: { string } = {}
		for key in pairs(monad) do
			table.insert(keys, key)
		end
		table.sort(keys)

		expect(keys).toEqual({ "_flatten", "_observable" })
	end)

	it("should keep its element type through typed steps", function()
		local function lengthsOf(
			names: ObservableMonad.ObservableMonad<string>
		): ObservableMonad.ObservableMonad<number>
			return names
				:Filter(function(name: string)
					return #name > 1
				end)
				:Map(function(name: string)
					return #name
				end)
		end

		local names: ObservableMonad.ObservableMonad<string> = ObservableMonad.new(Rx.of("a", "bc", "def"))
		local recording = record(lengthsOf(names))

		expect(recording.values).toEqual({ 2, 3 })
		expect(recording.completions).toBe(1)
	end)

	it("should reject an observable that is not an observable", function()
		expect(function()
			ObservableMonad.new(5 :: any)
		end).toThrow("Bad observable")
		expect(function()
			ObservableMonad.new(nil :: any)
		end).toThrow("Bad observable")
		expect(function()
			ObservableMonad.new({} :: any)
		end).toThrow("Bad observable")
		expect(function()
			ObservableMonad.new(ObservableMonad.new(Rx.of(1)) :: any)
		end).toThrow("Bad observable")
	end)

	it("should reject a flatten that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1), 5 :: any)
		end).toThrow("Bad flatten")
		expect(function()
			ObservableMonad.new(Rx.of(1), false :: any)
		end).toThrow("Bad flatten")
		expect(function()
			ObservableMonad.new(Rx.of(1), {} :: any)
		end).toThrow("Bad flatten")
	end)
end)

describe("ObservableMonad.isObservableMonad(value)", function()
	it("should accept observable monads", function()
		expect(ObservableMonad.isObservableMonad(ObservableMonad.new(Rx.of(1)))).toBe(true)
		expect(ObservableMonad.isObservableMonad(ObservableMonad.new(Rx.of(1)):Map(double))).toBe(true)
	end)

	it("should reject other values", function()
		expect(ObservableMonad.isObservableMonad(Rx.of(1))).toBe(false)
		expect(ObservableMonad.isObservableMonad(nil)).toBe(false)
		expect(ObservableMonad.isObservableMonad(1)).toBe(false)
		expect(ObservableMonad.isObservableMonad({})).toBe(false)
		expect(ObservableMonad.isObservableMonad({ _observable = Rx.of(1) })).toBe(false)
	end)
end)

describe("ObservableMonad:Map(f)", function()
	it("should emit the result of f for every value", function()
		local recording = record(ObservableMonad.new(Rx.of(1, 2, 3)):Map(double))

		expect(recording.values).toEqual({ 2, 4, 6 })
		expect(recording.completions).toBe(1)
	end)

	it("should not subscribe or call f before it is subscribed to", function()
		local source = newSource()
		local calls = 0
		local mapped = ObservableMonad.new(source.observable):Map(function(value: number)
			calls += 1
			return value
		end)

		expect(source.subscribes).toBe(0)
		expect(calls).toBe(0)

		local recording = record(mapped)
		source.fire(1)

		expect(source.subscribes).toBe(1)
		expect(calls).toBe(1)

		recording.subscription:Destroy()
	end)

	it("should subscribe again for every subscription, sharing nothing between them", function()
		local source = newSource()
		local calls = 0
		local mapped = ObservableMonad.new(source.observable):Map(function(value: number)
			calls += 1
			return value * 10
		end)

		local first = record(mapped)
		local second = record(mapped)
		source.subscriptions[1]:Fire(1)
		source.subscriptions[2]:Fire(2)

		expect(source.subscribes).toBe(2)
		expect(calls).toBe(2)
		expect(first.values).toEqual({ 10 })
		expect(second.values).toEqual({ 20 })

		first.subscription:Destroy()
		second.subscription:Destroy()
	end)

	it("should pass only the first value of each emission to f", function()
		local source = newSource()
		local received: { number } = {}
		local recording = record(ObservableMonad.new(source.observable):Map(function(...)
			table.insert(received, select("#", ...))
			return (...)
		end))

		source.fire(1, "extra", "more")

		expect(received).toEqual({ 1 })
		expect(recording.values).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should emit exactly one value, the first result of f", function()
		local function both(value: number)
			return value * 2, "extra"
		end
		local function nothing() end

		local withBoth = record(ObservableMonad.new(Rx.of(1)):Map(both :: any))
		local withNothing = record(ObservableMonad.new(Rx.of(1)):Map(nothing :: any))

		expect(withBoth.values).toEqual({ 2 })
		expect(withBoth.sizes).toEqual({ 1 })
		expect(withNothing.count).toBe(1)
		expect(withNothing.values[1]).toBeNil()
		expect(withNothing.sizes).toEqual({ 1 })
	end)

	it("should emit a nil result", function()
		local recording = record(ObservableMonad.new(Rx.of(1)):Map(function(_value: number)
			return nil
		end))

		expect(recording.count).toBe(1)
		expect(recording.values[1]).toBeNil()
	end)

	it("should pass on completion and failure exactly once, and nothing after them", function()
		local source = newSource()
		local completed = record(ObservableMonad.new(source.observable):Map(double))
		source.fire(1)
		source.complete()
		source.fire(2)
		source.complete()

		expect(completed.values).toEqual({ 2 })
		expect(completed.completions).toBe(1)
		expect(completed.failures).toBe(0)

		local failing = newSource()
		local failed = record(ObservableMonad.new(failing.observable):Map(double))
		failing.fail("boom", "extra")
		failing.fire(3)
		failing.fail("again")

		expect(failed.count).toBe(0)
		expect(failed.failures).toBe(1)
		expect(failed.errors).toEqual({ "boom" })
		expect(failed.completions).toBe(0)
	end)

	it("should clean up the subscription to the source when unsubscribed", function()
		local source = newSource()
		local recording = record(ObservableMonad.new(source.observable):Map(double))

		recording.subscription:Destroy()

		expect(source.cleanups).toBe(1)
		expect(source.subscriptions[1]:IsPending()).toBe(false)
	end)

	it("should stop when the subscriber unsubscribes inside its own handler", function()
		local source = newSource()
		local seen: { number } = {}
		local subscription: any
		subscription = ObservableMonad.new(source.observable):Map(double):Subscribe(function(value: number)
			table.insert(seen, value)
			subscription:Destroy()
		end)

		source.fire(1)
		source.fire(2)

		expect(seen).toEqual({ 2 })
		expect(source.cleanups).toBe(1)
	end)

	it("should clean up a source that completes while it is subscribed to", function()
		local observable, cleanups = completing(1, 2)
		local recording = record(ObservableMonad.new(observable):Map(double))

		expect(recording.values).toEqual({ 2, 4 })
		expect(recording.completions).toBe(1)
		expect(cleanups()).toBe(1)
	end)

	it("should clean up a source that fails while it is subscribed to", function()
		local observable, cleanups = failingAfter(1)
		local recording = record(ObservableMonad.new(observable):Map(double))

		expect(recording.values).toEqual({ 2 })
		expect(recording.errors).toEqual({ "boom" })
		expect(recording.completions).toBe(0)
		expect(cleanups()).toBe(1)
	end)

	it("should satisfy the functor laws", function()
		local function identity(value: number): number
			return value
		end
		local function addOne(value: number): number
			return value + 1
		end
		local monad = ObservableMonad.new(Rx.of(1, 2, 3))

		expect(record(monad:Map(identity)).values).toEqual(record(monad).values)
		expect(record(monad:Map(double):Map(addOne)).values).toEqual(record(monad:Map(function(value: number)
			return addOne(double(value))
		end)).values)
	end)

	it("should keep the flatten of the monad", function()
		local calls = 0
		local function counting(project: any): any
			calls += 1
			return Rx.flatMap(project)
		end

		local recording = record(ObservableMonad.new(Rx.of(1), counting):Map(double):FlatMap(function(value: number)
			return Rx.of(value)
		end))

		expect(calls).toBe(1)
		expect(recording.values).toEqual({ 2 })
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1)):Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("ObservableMonad:FlatMap(f)", function()
	it("should emit the values of the observables and monads that f returns", function()
		local fromObservables = record(ObservableMonad.new(Rx.of(1, 2)):FlatMap(function(value: number)
			return Rx.of(value, value * 10)
		end))
		local fromMonads = record(ObservableMonad.new(Rx.of(1, 2)):FlatMap(function(value: number)
			return ObservableMonad.new(Rx.of(value)):Map(double)
		end))

		expect(fromObservables.values).toEqual({ 1, 10, 2, 20 })
		expect(fromObservables.completions).toBe(1)
		expect(fromMonads.values).toEqual({ 2, 4 })
		expect(fromMonads.completions).toBe(1)
	end)

	it("should not subscribe or call f before it is subscribed to", function()
		local source = newSource()
		local calls = 0
		local flattened = ObservableMonad.new(source.observable):FlatMap(function(value: number)
			calls += 1
			return Rx.of(value)
		end)

		expect(source.subscribes).toBe(0)
		expect(calls).toBe(0)

		local first = record(flattened)
		local second = record(flattened)
		source.fire(1)

		expect(source.subscribes).toBe(2)
		expect(calls).toBe(2)
		expect(first.values).toEqual({ 1 })
		expect(second.values).toEqual({ 1 })

		first.subscription:Destroy()
		second.subscription:Destroy()
	end)

	it("should pass only the first value of each emission to f", function()
		local source = newSource()
		local received: { number } = {}
		local recording = record(ObservableMonad.new(source.observable):FlatMap(function(...)
			table.insert(received, select("#", ...))
			return Rx.of((...))
		end))

		source.fire("a", "extra")

		expect(received).toEqual({ 1 })
		expect(recording.values).toEqual({ "a" })

		recording.subscription:Destroy()
	end)

	it("should use only the first result of f", function()
		local made = Rx.of(5)
		local function both()
			return made, "extra"
		end
		local function second()
			return nil, made
		end

		expect(record(ObservableMonad.new(Rx.of(1)):FlatMap(both :: any)).values).toEqual({ 5 })
		expect(function()
			record(ObservableMonad.new(Rx.of(1)):FlatMap(second :: any))
		end).toThrow("Bad f result")
	end)

	it("should unsubscribe from the last inner observable when the next value arrives", function()
		local outer = newSource()
		local inners: { Source } = {}
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function(_value: number)
			local inner = newSource()
			inners[#inners + 1] = inner
			return inner.observable
		end))

		outer.fire(1)
		inners[1].fire("a")
		outer.fire(2)
		inners[1].fire("b")
		inners[2].fire("c")

		expect(recording.values).toEqual({ "a", "c" })
		expect(inners[1].cleanups).toBe(1)
		expect(inners[2].cleanups).toBe(0)

		recording.subscription:Destroy()

		expect(outer.cleanups).toBe(1)
		expect(inners[2].cleanups).toBe(1)
	end)

	it("should clean up the outer and the inner subscription when unsubscribed", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local outer = newSource()
			local inner = newSource()
			local recording = record(ObservableMonad.new(outer.observable, flatten):FlatMap(function()
				return inner.observable
			end))

			outer.fire(1)
			recording.subscription:Destroy()

			expect(outer.cleanups).toBe(1)
			expect(inner.cleanups).toBe(1)
			expect(inner.subscriptions[1]:IsPending()).toBe(false)
		end
	end)

	it("should complete once the outer and the last inner observable have completed", function()
		local outer = newSource()
		local inner = newSource()
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function()
			return inner.observable
		end))

		outer.fire(1)
		outer.complete()

		expect(recording.completions).toBe(0)

		inner.fire("a")
		inner.complete()

		expect(recording.values).toEqual({ "a" })
		expect(recording.completions).toBe(1)
		expect(recording.failures).toBe(0)
	end)

	it("should complete once and clean up the observables that complete while they are subscribed to", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local outer, outerCleanups = completing(1, 2)
			local innerCleanups: { () -> number } = {}
			local recording = record(ObservableMonad.new(outer, flatten):FlatMap(function(value: number)
				local inner, cleanups = completing(value * 10, value * 100)
				table.insert(innerCleanups, cleanups)
				return inner
			end))

			expect(recording.values).toEqual({ 10, 100, 20, 200 })
			expect(recording.completions).toBe(1)
			expect(recording.failures).toBe(0)
			expect(outerCleanups()).toBe(1)
			expect(#innerCleanups).toBe(2)
			expect(innerCleanups[1]()).toBe(1)
			expect(innerCleanups[2]()).toBe(1)
		end
	end)

	it("should complete once when the source completes without a value", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local calls = 0
			local recording = record(ObservableMonad.new(Rx.of(), flatten):FlatMap(function()
				calls += 1
				return Rx.of(1)
			end))

			expect(calls).toBe(0)
			expect(recording.count).toBe(0)
			expect(recording.completions).toBe(1)
			expect(recording.failures).toBe(0)
		end
	end)

	it("should complete when the source completes after the last inner observable has completed", function()
		local outer = newSource()
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function(value: number)
			return Rx.of(value * 10)
		end))

		outer.fire(1)
		outer.fire(2)

		expect(recording.values).toEqual({ 10, 20 })
		expect(recording.completions).toBe(0)

		outer.complete()

		expect(recording.completions).toBe(1)
		expect(outer.cleanups).toBe(1)
	end)

	it("should not complete while f runs, when the source completes from inside f", function()
		local outer = newSource()
		local inner = newSource()
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function()
			outer.complete()
			return inner.observable
		end))

		outer.fire(1)

		expect(recording.completions).toBe(0)
		expect(inner.subscribes).toBe(1)

		inner.fire("a")
		inner.complete()

		expect(recording.values).toEqual({ "a" })
		expect(recording.completions).toBe(1)
	end)

	it("should follow the observable made for the newest value when f makes the source emit again", function()
		local outer = newSource()
		local inners: { [string]: Source } = {}
		local function innerFor(value: string): Source
			if not inners[value] then
				inners[value] = newSource()
			end
			return inners[value]
		end
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function(value: string)
			if value == "X" then
				outer.fire("Y")
			end
			return innerFor(value).observable
		end))

		outer.fire("X")
		innerFor("X").fire("from X")
		innerFor("Y").fire("from Y")

		expect(recording.values).toEqual({ "from Y" })
		expect(innerFor("X").subscribes).toBe(0)
		expect(innerFor("Y").subscribes).toBe(1)

		recording.subscription:Destroy()

		expect(innerFor("Y").cleanups).toBe(1)
	end)

	it("should unsubscribe from the last inner observable before f is called for the next value", function()
		local outer = newSource()
		local inners: { Source } = {}
		local cleanupsSeen: { number } = {}
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function()
			if inners[1] then
				table.insert(cleanupsSeen, inners[1].cleanups)
			end
			local inner = newSource()
			inners[#inners + 1] = inner
			return inner.observable
		end))

		outer.fire(1)
		outer.fire(2)

		expect(cleanupsSeen).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should fail once when an inner observable fails, and emit nothing after", function()
		local outer = newSource()
		local inner = newSource()
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function()
			return inner.observable
		end))

		outer.fire(1)
		inner.fail("boom")
		outer.fire(2)
		inner.fire("late")

		expect(recording.count).toBe(0)
		expect(recording.failures).toBe(1)
		expect(recording.errors).toEqual({ "boom" })
		expect(recording.completions).toBe(0)
		expect(outer.cleanups).toBe(1)
	end)

	it("should fail once when the outer observable fails", function()
		local outer = newSource()
		local inner = newSource()
		local recording = record(ObservableMonad.new(outer.observable):FlatMap(function()
			return inner.observable
		end))

		outer.fire(1)
		outer.fail("boom")
		outer.fail("again")
		inner.fire("late")

		expect(recording.count).toBe(0)
		expect(recording.failures).toBe(1)
		expect(recording.errors).toEqual({ "boom" })
		expect(inner.cleanups).toBe(1)
	end)

	it("should stop when the subscriber unsubscribes inside its own handler", function()
		local outer = newSource()
		local inner = newSource()
		local seen: { any } = {}
		local subscription: any
		subscription = ObservableMonad.new(outer.observable)
			:FlatMap(function()
				return inner.observable
			end)
			:Subscribe(function(value: any)
				table.insert(seen, value)
				subscription:Destroy()
			end)

		outer.fire(1)
		inner.fire("a")
		inner.fire("b")
		outer.fire(2)

		expect(seen).toEqual({ "a" })
		expect(outer.cleanups).toBe(1)
		expect(inner.cleanups).toBe(1)
	end)

	it("should raise Bad f result to the emitter when f returns something other than an observable", function()
		local source = newSource()
		local recording = record(ObservableMonad.new(source.observable):FlatMap(function(value: any)
			return value
		end))

		expect(function()
			source.fire(5)
		end).toThrow("Bad f result")
		expect(function()
			source.fire({})
		end).toThrow("Bad f result")
		expect(function()
			source.fire(nil)
		end).toThrow("Bad f result")

		recording.subscription:Destroy()
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number)
			return ObservableMonad.new(Rx.of(value, value + 1))
		end
		local function g(value: number)
			return ObservableMonad.new(Rx.of(value * 10))
		end
		local monad = ObservableMonad.new(Rx.of(1, 2))

		expect(record(ObservableMonad.new(Rx.of(3)):FlatMap(f)).values).toEqual(record(f(3)).values)
		expect(record(monad:FlatMap(function(value: number)
			return ObservableMonad.new(Rx.of(value))
		end)).values).toEqual(record(monad).values)
		expect(record(monad:FlatMap(f):FlatMap(g)).values).toEqual(record(monad:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)).values)
		expect(record(monad:FlatMap(f):FlatMap(g)).values).toEqual({ 10, 20, 20, 30 })
	end)

	it("should combine with a flatten of its own, which every monad made from it keeps", function()
		local calls = 0
		local function counting(project: any): any
			calls += 1
			return Rx.flatMap(project)
		end

		local recording = record(ObservableMonad.new(Rx.of(1, 2), counting)
			:FlatMap(function(value: number)
				return Rx.of(value)
			end)
			:Map(double)
			:FlatMap(function(value: number)
				return Rx.of(value + 1)
			end))

		expect(calls).toBe(2)
		expect(recording.values).toEqual({ 3, 5 })
	end)

	it("should reject a flatten that does not make an observable", function()
		local notTransformer = ObservableMonad.new(Rx.of(1), function(_project: any): any
			return 5
		end)
		local notObservable = ObservableMonad.new(Rx.of(1), function(_project: any): any
			return function(_source: any): any
				return 5
			end
		end)

		expect(function()
			notTransformer:FlatMap(function()
				return Rx.of(1)
			end)
		end).toThrow("Bad flatten result")
		expect(function()
			notObservable:FlatMap(function()
				return Rx.of(1)
			end)
		end).toThrow("Bad flatten result")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1)):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("ObservableMonad:Filter(predicate)", function()
	it("should keep the values that pass the predicate", function()
		local recording = record(ObservableMonad.new(Rx.of(1, 2, 3, 4)):Filter(isEven))

		expect(recording.values).toEqual({ 2, 4 })
		expect(recording.completions).toBe(1)
	end)

	it("should keep a value for any result other than false and nil", function()
		local results: { any } = { 0, "", false, nil, true }
		local index = 0
		local recording = record(ObservableMonad.new(Rx.of("a", "b", "c", "d", "e")):Filter(function()
			index += 1
			return results[index]
		end))

		expect(recording.values).toEqual({ "a", "b", "e" })
	end)

	it("should pass and emit only the first value of each emission", function()
		local source = newSource()
		local received: { number } = {}
		local recording = record(ObservableMonad.new(source.observable):Filter(function(...)
			table.insert(received, select("#", ...))
			return true
		end))

		source.fire(1, "extra")

		expect(received).toEqual({ 1 })
		expect(recording.values).toEqual({ 1 })
		expect(recording.sizes).toEqual({ 1 })

		recording.subscription:Destroy()
	end)

	it("should not subscribe or call the predicate before it is subscribed to", function()
		local source = newSource()
		local calls = 0
		local filtered = ObservableMonad.new(source.observable):Filter(function()
			calls += 1
			return true
		end)

		expect(source.subscribes).toBe(0)
		expect(calls).toBe(0)

		local recording = record(filtered)
		source.fire(1)

		expect(calls).toBe(1)

		recording.subscription:Destroy()
	end)

	it("should subscribe again for every subscription, sharing nothing between them", function()
		local source = newSource()
		local filtered = ObservableMonad.new(source.observable):Filter(isEven)

		local first = record(filtered)
		local second = record(filtered)
		source.subscriptions[1]:Fire(2)
		source.subscriptions[2]:Fire(3)
		source.subscriptions[2]:Fire(4)

		expect(source.subscribes).toBe(2)
		expect(first.values).toEqual({ 2 })
		expect(second.values).toEqual({ 4 })

		first.subscription:Destroy()
		second.subscription:Destroy()

		expect(source.cleanups).toBe(2)
	end)

	it("should clean up a source that completes while it is subscribed to", function()
		local observable, cleanups = completing(1, 2, 3, 4)
		local recording = record(ObservableMonad.new(observable):Filter(isEven))

		expect(recording.values).toEqual({ 2, 4 })
		expect(recording.completions).toBe(1)
		expect(cleanups()).toBe(1)
	end)

	it("should pass on completion and failure exactly once", function()
		local completed = record(ObservableMonad.new(Rx.of(1, 2)):Filter(isEven))
		local failing = newSource()
		local failed = record(ObservableMonad.new(failing.observable):Filter(isEven))
		failing.fail("boom")
		failing.fail("again")

		expect(completed.completions).toBe(1)
		expect(failed.failures).toBe(1)
		expect(failed.errors).toEqual({ "boom" })
	end)

	it("should clean up the subscription to the source when unsubscribed", function()
		local source = newSource()
		local recording = record(ObservableMonad.new(source.observable):Filter(isEven))

		recording.subscription:Destroy()

		expect(source.cleanups).toBe(1)
	end)

	it("should stop when the subscriber unsubscribes inside its own handler", function()
		local source = newSource()
		local seen: { number } = {}
		local subscription: any
		subscription = ObservableMonad.new(source.observable):Filter(isEven):Subscribe(function(value: number)
			table.insert(seen, value)
			subscription:Destroy()
		end)

		source.fire(1)
		source.fire(2)
		source.fire(4)

		expect(seen).toEqual({ 2 })
		expect(source.cleanups).toBe(1)
	end)

	it("should keep the flatten of the monad", function()
		local calls = 0
		local function counting(project: any): any
			calls += 1
			return Rx.flatMap(project)
		end

		local recording =
			record(ObservableMonad.new(Rx.of(1, 2), counting):Filter(isEven):FlatMap(function(value: number)
				return Rx.of(value * 10)
			end))

		expect(calls).toBe(1)
		expect(recording.values).toEqual({ 20 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1)):Filter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("ObservableMonad:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		local recording = record(ObservableMonad.new(Rx.of(1, 2, 3, 4)):WithFilter(isEven))

		expect(recording.values).toEqual({ 2, 4 })
		expect(recording.completions).toBe(1)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1)):WithFilter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("ObservableMonad:ForEach(f)", function()
	it("should subscribe and call f with the first value of every emission", function()
		local source = newSource()
		local seen: { any } = {}
		local sizes: { number } = {}
		local subscription = ObservableMonad.new(source.observable):ForEach(function(...)
			table.insert(seen, (...))
			table.insert(sizes, select("#", ...))
		end)

		expect(source.subscribes).toBe(1)

		source.fire("a", "extra")
		source.fire("b")

		expect(seen).toEqual({ "a", "b" })
		expect(sizes).toEqual({ 1, 1 })
		expect(subscription:IsPending()).toBe(true)

		subscription:Destroy()
	end)

	it("should subscribe again for every call", function()
		local source = newSource()
		local monad = ObservableMonad.new(source.observable)
		local first = monad:ForEach(function() end)
		local second = monad:ForEach(function() end)

		expect(source.subscribes).toBe(2)

		first:Destroy()
		second:Destroy()

		expect(source.cleanups).toBe(2)
	end)

	it("should read a source that emits and completes while it is subscribed to", function()
		local observable, cleanups = completing(1, 2)
		local seen: { number } = {}
		local subscription = ObservableMonad.new(observable):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 1, 2 })
		expect(cleanups()).toBe(1)

		subscription:Destroy()
	end)

	it("should clean up the subscription to the source when the subscription is cleaned up", function()
		local source = newSource()
		local subscription = ObservableMonad.new(source.observable):ForEach(function() end)

		subscription:Destroy()

		expect(source.cleanups).toBe(1)
		expect(source.subscriptions[1]:IsPending()).toBe(false)
	end)

	it("should clean up what f returns when the subscription is cleaned up", function()
		local source = newSource()
		local inner = newSource()
		local cleaned = 0
		local subscription = ObservableMonad.new(source.observable):ForEach(function(value: string)
			if value == "function" then
				return function()
					cleaned += 1
				end
			end

			return inner.observable:Subscribe()
		end)

		source.fire("function")

		expect(cleaned).toBe(0)

		subscription:Destroy()

		expect(cleaned).toBe(1)

		local subscribing = ObservableMonad.new(source.observable, Rx.flatMap):ForEach(function()
			return inner.observable:Subscribe()
		end)
		source.fire("subscription")
		subscribing:Destroy()

		expect(inner.cleanups).toBe(1)
		expect(inner.subscriptions[1]:IsPending()).toBe(false)
	end)

	it("should clean up what f returned for a value when the next value arrives, before f is called again", function()
		local source = newSource()
		local log: { string } = {}
		local subscription = ObservableMonad.new(source.observable):ForEach(function(value: string)
			table.insert(log, "make " .. value)
			return function()
				table.insert(log, "clean " .. value)
			end
		end)

		source.fire("a")
		source.fire("b")

		expect(log).toEqual({ "make a", "clean a", "make b" })

		subscription:Destroy()

		expect(log).toEqual({ "make a", "clean a", "make b", "clean b" })
	end)

	it("should clean up what f returned for a value when the next value arrives with Rx.switchMap given", function()
		local source = newSource()
		local cleaned: { string } = {}
		local subscription = ObservableMonad.new(source.observable, Rx.switchMap):ForEach(function(value: string)
			return function()
				table.insert(cleaned, value)
			end
		end)

		source.fire("a")
		source.fire("b")

		expect(cleaned).toEqual({ "a" })

		subscription:Destroy()

		expect(cleaned).toEqual({ "a", "b" })
	end)

	it("should not call f when cleaning up what the value before made cleaned up the subscription", function()
		local source = newSource()
		local seen: { number } = {}
		local subscription: any
		subscription = ObservableMonad.new(source.observable):ForEach(function(value: number)
			table.insert(seen, value)
			return function()
				subscription:Destroy()
			end
		end)

		source.fire(1)
		source.fire(2)

		expect(seen).toEqual({ 1 })
		expect(source.cleanups).toBe(1)
		expect(subscription:IsPending()).toBe(false)
	end)

	it("should skip a value when cleaning up what the value before made brings a newer value", function()
		local source = newSource()
		local log: { string } = {}
		local subscription = ObservableMonad.new(source.observable):ForEach(function(value: number)
			table.insert(log, "make " .. value)
			return function()
				table.insert(log, "clean " .. value)
				if value == 1 then
					source.fire(3)
				end
			end
		end)

		source.fire(1)
		source.fire(2)

		expect(log).toEqual({ "make 1", "clean 1", "make 3" })

		subscription:Destroy()

		expect(log).toEqual({ "make 1", "clean 1", "make 3", "clean 3" })
	end)

	it("should keep everything f returns until the subscription is cleaned up with another flatten", function()
		local source = newSource()
		local cleaned = 0
		local subscription = ObservableMonad.new(source.observable, Rx.flatMap):ForEach(function()
			return function()
				cleaned += 1
			end
		end)

		source.fire("a")
		source.fire("b")
		source.fire("c")

		expect(cleaned).toBe(0)

		subscription:Destroy()

		expect(cleaned).toBe(3)
	end)

	it("should ignore what is not something to clean up", function()
		local source = newSource()
		local results: { any } = { 5, "text", {}, true, false }
		local index = 0
		local subscription = ObservableMonad.new(source.observable):ForEach(function()
			index += 1
			return results[index]
		end)

		for _ = 1, 6 do
			source.fire(1)
		end

		expect(index).toBe(6)
		expect(function()
			subscription:Destroy()
		end).never.toThrow()
	end)

	it("should ignore a value that raises when its Destroy is read", function()
		local strict = setmetatable({}, {
			__index = function(_, key)
				error(string.format("Attempt to get StrictClass::%s (not a valid member)", tostring(key)))
			end,
		})

		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local source = newSource()
			local calls = 0
			local subscription = ObservableMonad.new(source.observable, flatten):ForEach(function()
				calls += 1
				return strict
			end)

			expect(function()
				source.fire(1)
				source.fire(2)
			end).never.toThrow()
			expect(calls).toBe(2)
			expect(function()
				subscription:Destroy()
			end).never.toThrow()
			expect(source.cleanups).toBe(1)
		end
	end)

	it("should own only the first result of f", function()
		local source = newSource()
		local cleaned: { string } = {}
		local function cleanup(name: string)
			return function()
				table.insert(cleaned, name)
			end
		end
		local subscription = ObservableMonad.new(source.observable, Rx.flatMap):ForEach(function(value: string)
			if value == "first" then
				return cleanup("first"), cleanup("extra")
			end

			return nil, cleanup("second")
		end)

		source.fire("first")
		source.fire("second")
		subscription:Destroy()

		expect(cleaned).toEqual({ "first" })
	end)

	it("should clean up what f returns at once when f cleaned up the subscription", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local source = newSource()
			local cleaned = 0
			local subscription: any
			subscription = ObservableMonad.new(source.observable, flatten):ForEach(function()
				subscription:Destroy()
				return function()
					cleaned += 1
				end
			end)

			source.fire(1)

			expect(cleaned).toBe(1)
			expect(source.cleanups).toBe(1)
		end
	end)

	it("should clean up at once what f made for a value that a newer value replaced while f ran", function()
		local source = newSource()
		local cleaned: { number } = {}
		local subscription = ObservableMonad.new(source.observable):ForEach(function(value: number)
			if value == 1 then
				source.fire(2)
			end

			return function()
				table.insert(cleaned, value)
			end
		end)

		source.fire(1)

		expect(cleaned).toEqual({ 1 })

		subscription:Destroy()

		expect(cleaned).toEqual({ 1, 2 })
	end)

	it("should keep what f returned for every value with another flatten, when a value arrives while f runs", function()
		local source = newSource()
		local cleaned = 0
		local subscription = ObservableMonad.new(source.observable, Rx.flatMap):ForEach(function(value: number)
			if value == 1 then
				source.fire(2)
			end

			return function()
				cleaned += 1
			end
		end)

		source.fire(1)

		expect(cleaned).toBe(0)

		subscription:Destroy()

		expect(cleaned).toBe(2)
	end)

	it("should not call f once the subscription is being cleaned up, with any flatten", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local source = newSource()
			local log: { string } = {}
			local synchronous = Observable.new(function(sub)
				sub:Fire("first")
				return source.observable:Subscribe(function(value: string)
					sub:Fire(value)
				end)
			end)
			local subscription = ObservableMonad.new(synchronous, flatten):ForEach(function(value: string)
				table.insert(log, "f " .. value)
				return function()
					table.insert(log, "clean " .. value)
					if value == "first" then
						source.fire("during destroy")
					end
				end
			end)

			table.insert(log, "destroy")
			subscription:Destroy()

			expect(log).toEqual({ "f first", "destroy", "clean first" })
			expect(source.cleanups).toBe(1)
		end
	end)

	it("should keep what f returned when the source completes", function()
		local source = newSource()
		local cleaned = 0
		local subscription = ObservableMonad.new(source.observable):ForEach(function()
			return function()
				cleaned += 1
			end
		end)

		source.fire(1)
		source.complete()

		expect(cleaned).toBe(0)
		expect(subscription:IsPending()).toBe(true)

		subscription:Destroy()

		expect(cleaned).toBe(1)
	end)

	it("should clean up the subscription and what f returned when the source fails", function()
		local source = newSource()
		local cleaned = 0
		local subscription = ObservableMonad.new(source.observable):ForEach(function()
			return function()
				cleaned += 1
			end
		end)

		source.fire(1)
		source.fail("boom")

		expect(cleaned).toBe(1)
		expect(source.cleanups).toBe(1)
		expect(subscription:IsPending()).toBe(false)
	end)

	it("should clean up at once what f returns when the source fails while f runs", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local source = newSource()
			local cleaned = 0
			local subscription = ObservableMonad.new(source.observable, flatten):ForEach(function()
				source.fail("boom")
				return function()
					cleaned += 1
				end
			end)

			source.fire(1)

			expect(cleaned).toBe(1)
			expect(source.cleanups).toBe(1)
			expect(subscription:IsPending()).toBe(false)
		end
	end)

	it("should clean up what f returned when the source fails while it is subscribed to", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local observable, cleanups = failingAfter(1, 2)
			local cleaned: { number } = {}
			local subscription = ObservableMonad.new(observable, flatten):ForEach(function(value: number)
				return function()
					table.insert(cleaned, value)
				end
			end)

			table.sort(cleaned)
			expect(cleaned).toEqual({ 1, 2 })
			expect(cleanups()).toBe(1)
			expect(subscription:IsPending()).toBe(false)
		end
	end)

	it("should let an error of f reach the emitter", function()
		local source = newSource()
		local subscription = ObservableMonad.new(source.observable):ForEach(function()
			error("boom")
		end)

		expect(function()
			source.fire(1)
		end).toThrow("boom")

		subscription:Destroy()
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			ObservableMonad.new(Rx.of(1)):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("ObservableMonad:Observe()", function()
	it("should return the observable the monad was made with", function()
		local observable = Rx.of(1)

		expect(rawequal(ObservableMonad.new(observable):Observe(), observable)).toBe(true)
	end)

	it("should return an observable of what a step emits", function()
		local observable = ObservableMonad.new(Rx.of(1, 2)):Map(double):Observe()

		expect(Observable.isObservable(observable)).toBe(true)
		expect(record(observable).values).toEqual({ 2, 4 })
	end)
end)

describe("ObservableMonad:Subscribe(fireCallback, failCallback, completeCallback)", function()
	it("should pass every value of each emission, the failure and the completion", function()
		local source = newSource()
		local recording = record(ObservableMonad.new(source.observable))

		source.fire("a", "b")
		source.complete()

		expect(recording.values).toEqual({ "a" })
		expect(recording.sizes).toEqual({ 2 })
		expect(recording.completions).toBe(1)

		local failing = newSource()
		local failed = record(ObservableMonad.new(failing.observable))
		failing.fail("boom")

		expect(failed.errors).toEqual({ "boom" })
	end)

	it("should return a subscription that cleans up the source", function()
		local source = newSource()
		local subscription = ObservableMonad.new(source.observable):Subscribe()

		subscription:Destroy()

		expect(source.cleanups).toBe(1)
	end)
end)

describe("ObservableMonad in a For comprehension", function()
	local function emitted(build: (outer: any, inner: (x: number) -> any) -> any): { any }
		local outer = newSource()
		local inners: { [number]: Source } = {}
		local recording = record(build(outer.observable, function(x: number)
			local inner = newSource()
			inners[x] = inner
			return inner.observable
		end))

		outer.fire(1)
		inners[1].fire(10)
		inners[1].fire(11)
		inners[1].fire(12)
		outer.fire(2)
		inners[1].fire(14)
		inners[2].fire(20)
		inners[2].fire(21)
		inners[2].fire(22)
		inners[1].fire(16)
		recording.subscription:Destroy()

		expect(outer.cleanups).toBe(1)
		for _, inner in pairs(inners) do
			expect(inner.cleanups).toBe(1)
		end

		return recording.values
	end

	local function comprehension(flatten: any)
		return function(outer: any, inner: (x: number) -> any): any
			return For.new()
				:Bind(ObservableMonad.new(outer, flatten))
				:Bind(function(x: number)
					return ObservableMonad.new(inner(x), flatten)
				end)
				:If(function(_x: number, y: number)
					return y % 2 == 0
				end)
				:Let(function(x: number, y: number)
					return x * 100 + y
				end)
				:Yield(function(x: number, y: number, total: number)
					return string.format("%d+%d=%d", x, y, total)
				end)
		end
	end

	local function handWritten(flatten: any)
		return function(outer: any, inner: (x: number) -> any): any
			return outer:Pipe({
				flatten(function(x: number)
					return inner(x):Pipe({
						Rx.where(function(y: number)
							return y % 2 == 0
						end) :: any,
						Rx.map(function(y: number)
							return string.format("%d+%d=%d", x, y, x * 100 + y)
						end) :: any,
					})
				end),
			})
		end
	end

	it("should emit what the hand written pipe emits, with Rx.switchMap by default", function()
		local expected = emitted(handWritten(Rx.switchMap))

		expect(emitted(comprehension(nil))).toEqual(expected)
		expect(expected).toEqual({ "1+10=110", "1+12=112", "2+20=220", "2+22=222" })
	end)

	it("should emit what the hand written pipe emits, with Rx.flatMap when it is given", function()
		local expected = emitted(handWritten(Rx.flatMap))

		expect(emitted(comprehension(Rx.flatMap))).toEqual(expected)
		expect(expected).toEqual({
			"1+10=110",
			"1+12=112",
			"1+14=114",
			"2+20=220",
			"2+22=222",
			"1+16=116",
		})
	end)

	it("should subscribe to nothing until the result is subscribed to", function()
		local outer = newSource()
		local result = For.new()
			:Bind(ObservableMonad.new(outer.observable))
			:Bind(function(x: number)
				return ObservableMonad.new(Rx.of(x))
			end)
			:Yield(function(x: number, y: number)
				return x + y
			end)

		expect(ObservableMonad.isObservableMonad(result)).toBe(true)
		expect(outer.subscribes).toBe(0)

		local recording = record(result)
		outer.fire(2)

		expect(recording.values).toEqual({ 4 })

		recording.subscription:Destroy()
	end)

	it(
		"should leave no subscription behind when the subscription of a comprehension without yield is cleaned up",
		function()
			local outer = newSource()
			local inner = newSource()
			local seen: { string } = {}
			local subscription = For.new()
				:Bind(ObservableMonad.new(outer.observable))
				:Bind(function()
					return ObservableMonad.new(inner.observable)
				end)
				:ForEach(function(x: string, y: string)
					table.insert(seen, x .. y)
				end)

			outer.fire("a")
			inner.fire("1")
			outer.fire("b")
			inner.fire("2")

			expect(seen).toEqual({ "a1", "b2" })
			expect(inner.subscribes).toBe(2)
			expect(inner.cleanups).toBe(1)

			subscription:Destroy()

			expect(outer.cleanups).toBe(1)
			expect(inner.cleanups).toBe(2)
			for _, sub in ipairs(inner.subscriptions) do
				expect(sub:IsPending()).toBe(false)
			end
		end
	)

	it("should keep every inner subscription until cleaned up without yield, with Rx.flatMap", function()
		local outer = newSource()
		local inner = newSource()
		local seen: { string } = {}
		local subscription = For.new()
			:Bind(ObservableMonad.new(outer.observable, Rx.flatMap))
			:Bind(function()
				return ObservableMonad.new(inner.observable, Rx.flatMap)
			end)
			:ForEach(function(x: string, y: string)
				table.insert(seen, x .. y)
			end)

		outer.fire("a")
		outer.fire("b")
		inner.fire("1")

		expect(seen).toEqual({ "a1", "b1" })
		expect(inner.cleanups).toBe(0)

		subscription:Destroy()

		expect(inner.cleanups).toBe(2)
	end)

	it("should follow and clean up every level of a comprehension without yield over three monads", function()
		local first = newSource()
		local second = newSource()
		local third = newSource()
		local seen: { string } = {}
		local subscription = For.new()
			:Bind(ObservableMonad.new(first.observable))
			:Bind(function()
				return ObservableMonad.new(second.observable)
			end)
			:Bind(function()
				return ObservableMonad.new(third.observable)
			end)
			:ForEach(function(x: string, y: string, z: string)
				table.insert(seen, x .. y .. z)
			end)

		first.fire("a")
		second.fire("b")
		third.fire("c")
		first.fire("x")

		expect(second.cleanups).toBe(1)
		expect(third.cleanups).toBe(1)

		second.fire("y")
		third.fire("z")

		expect(seen).toEqual({ "abc", "xyz" })

		subscription:Destroy()

		expect(first.cleanups).toBe(1)
		expect(second.cleanups).toBe(2)
		expect(third.cleanups).toBe(2)
		for _, sub in ipairs(third.subscriptions) do
			expect(sub:IsPending()).toBe(false)
		end
	end)

	it("should leave no subscription behind when the body cleans up the subscription without yield", function()
		local outer = newSource()
		local inner = newSource()
		local seen: { string } = {}
		local subscription: any
		subscription = For.new()
			:Bind(ObservableMonad.new(outer.observable))
			:Bind(function()
				return ObservableMonad.new(inner.observable)
			end)
			:ForEach(function(x: string, y: string)
				table.insert(seen, x .. y)
				subscription:Destroy()
			end)

		outer.fire("a")
		inner.fire("1")
		inner.fire("2")
		outer.fire("b")

		expect(seen).toEqual({ "a1" })
		expect(outer.cleanups).toBe(1)
		expect(inner.subscribes).toBe(1)
		expect(inner.cleanups).toBe(1)
	end)

	it(
		"should leave no subscription behind when the body cleans up the subscription while the inner one is made",
		function()
			for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
				local outer = newSource()
				local innerSubscribes = 0
				local innerCleanups = 0
				local inner = Observable.new(function(sub)
					innerSubscribes += 1
					sub:Fire("1")
					sub:Fire("2")

					return function()
						innerCleanups += 1
					end
				end)
				local seen: { string } = {}
				local subscription: any
				subscription = For.new()
					:Bind(ObservableMonad.new(outer.observable, flatten))
					:Bind(function()
						return ObservableMonad.new(inner, flatten)
					end)
					:ForEach(function(x: string, y: string)
						table.insert(seen, x .. y)
						subscription:Destroy()
					end)

				outer.fire("a")
				outer.fire("b")

				expect(seen).toEqual({ "a1" })
				expect(outer.cleanups).toBe(1)
				expect(innerSubscribes).toBe(1)
				expect(innerCleanups).toBe(1)
			end
		end
	)

	it("should call the body no more once it cleans up the subscription, over three generators", function()
		for _, flatten in ipairs({ Rx.switchMap, Rx.flatMap } :: { any }) do
			local outer = newSource()
			local seen: { string } = {}
			local subscription: any
			subscription = For.new()
				:Bind(ObservableMonad.new(outer.observable, flatten))
				:Bind(function()
					return ObservableMonad.new(Rx.of("a", "b"), flatten)
				end)
				:Bind(function()
					return ObservableMonad.new(Rx.of("1", "2"), flatten)
				end)
				:ForEach(function(x: string, y: string, z: string)
					table.insert(seen, x .. y .. z)
					subscription:Destroy()
				end)

			outer.fire("o")
			outer.fire("p")

			expect(seen).toEqual({ "oa1" })
			expect(outer.cleanups).toBe(1)
			expect(subscription:IsPending()).toBe(false)
		end
	end)

	it("should go on calling, once f has returned, a subscription that f made and did not return", function()
		local outer = newSource()
		local other = newSource()
		local seen: { string } = {}
		local kept: any
		local subscription: any
		subscription = ObservableMonad.new(outer.observable):ForEach(function()
			kept = ObservableMonad.new(other.observable):ForEach(function(value: string)
				table.insert(seen, value)
				return nil
			end)
			subscription:Destroy()
			other.fire("while made")
			return nil
		end)

		outer.fire(1)
		other.fire("after")

		expect(seen).toEqual({ "after" })
		expect(kept:IsPending()).toBe(true)

		kept:Destroy()
	end)

	it("should keep working after f raised an error", function()
		local outer = newSource()
		local other = newSource()
		local failing = ObservableMonad.new(outer.observable):ForEach(function()
			error("boom")
		end)

		expect(function()
			outer.fire(1)
		end).toThrow("boom")

		failing:Destroy()

		local seen: { string } = {}
		local subscription = ObservableMonad.new(other.observable):ForEach(function(value: string)
			table.insert(seen, value)
			return nil
		end)
		other.fire("a")

		expect(seen).toEqual({ "a" })

		subscription:Destroy()
	end)

	it("should clean up an option generator converted to a monad, between two monads", function()
		local characters = newSource()
		local health = newSource()
		local seen: { string } = {}
		local subscription = For.new()
			:Bind(ObservableMonad.new(characters.observable))
			:Bind(function(character: string)
				return ObservableMonad.new(RxScalaUtils.fromOption(Option.some(character .. "Humanoid")))
			end)
			:Bind(function()
				return ObservableMonad.new(health.observable)
			end)
			:ForEach(function(_character: string, humanoid: string, value: number)
				table.insert(seen, humanoid .. " " .. value)
				return nil
			end)

		characters.fire("A")
		characters.fire("B")
		health.fire(100)
		characters.fire("C")

		expect(seen).toEqual({ "BHumanoid 100" })
		expect(health.subscribes).toBe(3)
		expect(health.cleanups).toBe(2)

		subscription:Destroy()

		expect(health.cleanups).toBe(3)
		for _, sub in ipairs(health.subscriptions) do
			expect(sub:IsPending()).toBe(false)
		end
	end)

	it("should complete a comprehension with yield whose generators emit nothing", function()
		local fromNone = record(For.new()
			:Bind(ObservableMonad.new(RxScalaUtils.fromOption(Option.none())))
			:Bind(function(x: number)
				return ObservableMonad.new(Rx.of(x))
			end)
			:Yield(function(x: number, y: number)
				return x + y
			end))
		local guarded = record(For.new()
			:Bind(ObservableMonad.new(Rx.of(1, 2, 3)))
			:If(function(x: number)
				return x > 5
			end)
			:Bind(function(x: number)
				return ObservableMonad.new(Rx.of(x * 10))
			end)
			:Yield(function(x: number, y: number)
				return x + y
			end))

		expect(fromNone.count).toBe(0)
		expect(fromNone.completions).toBe(1)
		expect(guarded.count).toBe(0)
		expect(guarded.completions).toBe(1)
	end)

	it("should bind only the first value of each emission, and emit only the first result of the yield", function()
		local source = newSource()
		local received: { number } = {}
		local recording = record(For.new()
			:Bind(ObservableMonad.new(source.observable))
			:Let(function(x: string)
				return x .. "!"
			end)
			:Yield(function(...)
				table.insert(received, select("#", ...))
				return string.format("%s %s", ...), "extra"
			end))

		source.fire("a", "extra")
		source.fire("b", "more", "values")
		source.complete()

		expect(received).toEqual({ 2, 2 })
		expect(recording.values).toEqual({ "a a!", "b b!" })
		expect(recording.sizes).toEqual({ 1, 1 })
		expect(recording.completions).toBe(1)
	end)

	it("should keep every value of an emission that Rx.map packed into a Tuple before the monad", function()
		local source = newSource()
		local packed = source.observable:Pipe({
			Rx.map(function(...)
				return Tuple.new(...)
			end) :: any,
		})
		local seen: { string } = {}
		local subscription = For.new()
			:Bind(ObservableMonad.new(packed))
			:ForEach(function(event: Tuple.Tuple<string, boolean>)
				local input, gameProcessed = event:Unpack()
				table.insert(seen, string.format("%s %s", input, tostring(gameProcessed)))
				return nil
			end)

		source.fire("Space", false)
		source.fire("E", true)

		expect(seen).toEqual({ "Space false", "E true" })

		subscription:Destroy()

		expect(source.cleanups).toBe(1)
	end)
end)
