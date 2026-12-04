--!strict
--[=[
	An [Observable] that can be a generator of a [For] comprehension. A comprehension reads its
	generators through four methods, `FlatMap`, `Map`, `WithFilter` and `ForEach`, which an
	observable does not have. This class wraps an observable and gives it those methods, built on
	[Rx]. Use it to write observables that each depend on the values of the ones before them, such
	as the character of a player and then the tool that character holds, as one flat comprehension
	in place of nested `Rx.switchMap` calls. [RxScalaUtils.monad] makes one too.

	Built on Nevermore's [Rx] and [Observable].

	```lua
	local weapons = ObservableMonad.new(Rx.of("Pistol", "Rifle"))

	local function observeAmmo(weapon: string)
		return ObservableMonad.new(Rx.of(if weapon == "Pistol" then 12 else 30))
	end

	local labels = For.new()
		:Bind(weapons)
		:Bind(observeAmmo)
		:Yield(function(weapon: string, ammo: number)
			return string.format("%s: %d", weapon, ammo)
		end)

	labels:Subscribe(print)
	--> Pistol: 12
	--> Rifle: 30
	```

	The comprehension above is `weapons:FlatMap(...)` around `observeAmmo(weapon):Map(...)`, which
	is `Rx.switchMap` around `Rx.map`. Every step returns a new monad and subscribes to nothing:
	the observables are subscribed to when the result is, once for every subscription, as they are
	in [Rx].

	Every generator of a comprehension has to be a monad, so a function given to [For.Bind] wraps
	the observable it makes, as `observeAmmo` does. A plain [Observable] lacks the methods that a
	comprehension calls, so the comprehension raises a `[For] - ... does not support ...` error
	when the first value arrives. Only the function given to [ObservableMonad.FlatMap] may return
	either.

	How the observables that a generator makes for each value are combined is chosen by the
	`flatten` function given to [ObservableMonad.new]. By default it is [Rx.switchMap], which
	follows only the observable made for the newest value and unsubscribes from the one before.
	[Rx.flatMap] follows all of them. Every monad made from another one combines its observables the
	same way.

	:::info
	The monad runs [Rx.switchMap], whether it is the default or given, with a switch of its own that
	follows the same rules and differs in two cases. It completes when the observable completes
	without a value, so a comprehension over an observable that emits nothing, or whose guard lets
	no value through, completes as one over an empty [List] gives `List()`. And when the function
	makes the observable emit again, it follows the newest value, as [ObservableMonad.ForEach] does.
	:::

	```lua
	-- Prints the name of every child added to the newest character of the player
	local subscription = For.new()
		:Bind(ObservableMonad.new(Rx.fromSignal(player.CharacterAdded)))
		:Bind(function(character: Model)
			return ObservableMonad.new(Rx.fromSignal(character.ChildAdded))
		end)
		:ForEach(function(_character, child: Instance)
			print(child.Name)
		end)

	-- Unsubscribes from the character and from its children
	subscription:Destroy()
	```

	:::warning
	In a comprehension without `yield`, every generator before a monad has to be a monad too, or
	the subscriptions of the monad are never cleaned up: the `ForEach` of an [Option] or a
	collection drops what its function returns. Convert such a generator with
	`ObservableMonad.new(RxScalaUtils.fromOption(option))` or
	`ObservableMonad.new(RxScalaUtils.fromIterable(list))`, or use [For.Yield].
	:::

	:::warning
	A monad is not an [Observable]. Give `monad:Observe()` to [Rx]: [Rx.combineLatest] takes a
	monad for a constant value and emits the monad itself, and [Rx.merge] and the function given
	to [Rx.switchMap] or [Rx.flatMap] reject it.
	:::

	:::info
	A monad passes on one value at a time, as a comprehension expects: only the first value of an
	emission that holds several becomes a binding, and the others are dropped. The functions given
	to [ObservableMonad.Map], [ObservableMonad.FlatMap], [ObservableMonad.Filter] and
	[ObservableMonad.ForEach] receive the first value of each emission, and the observables that
	`Map` and `Filter` make emit one value. [ObservableMonad.Subscribe] and
	[ObservableMonad.Observe] give the emissions of the observable as they are.
	:::

	To keep every value of such an emission, pack the values into a [Tuple] with [Rx.map] before
	wrapping the observable, and unpack the tuple in the function. The casts to `any` are the ones
	Nevermore uses around [Observable.Pipe], whose types strict mode cannot follow.

	```lua
	-- Stands in for UserInputService.InputBegan, which fires an input and whether the game used it
	local inputBegan = Signal.new()

	local packed = Rx.fromSignal(inputBegan):Pipe({
		Rx.map(function(input, gameProcessed)
			return Tuple.new(input, gameProcessed)
		end) :: any,
	}) :: any

	local pressed: { string } = {}
	local subscription = ObservableMonad.new(packed):ForEach(function(event: Tuple.Tuple<string, boolean>)
		local input, gameProcessed = event:Unpack()
		if not gameProcessed then
			table.insert(pressed, input)
		end
	end)

	inputBegan:Fire("Space", false)
	inputBegan:Fire("E", true)
	print(table.concat(pressed, ", ")) --> Space

	subscription:Destroy()
	```

	:::info
	Scala's standard library has no observable, so this class is not a port of a Scala class. It is
	what lets a [For] comprehension, which is a port of Scala's, run over observables, as Scala
	libraries of streams do with their own types.
	:::

	:::tip
	Each step costs what the [Rx] operator it is made of costs: a subscription for every value
	that `FlatMap` gets, and a function call for every value that `Map` and `Filter` get.
	:::

	:::warning
	As in [Rx], an error raised by a function given to a monad is not caught. It reaches whatever
	emitted the value that the function was called with.
	:::

	@class ObservableMonad
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Maid = require("Maid")
local MaidTaskUtils = require("MaidTaskUtils")
local Observable = require("Observable")
local Rx = require("Rx")
local Subscription = require("Subscription")

local ObservableMonad = {}
ObservableMonad.ClassName = "ObservableMonad"
ObservableMonad.__index = ObservableMonad

--[=[
	A function that combines the observables that a function makes for every value into one
	observable: [Rx.switchMap], [Rx.flatMap], or one of your own that works the same way.

	@type Flatten (project: (value: any) -> Observable<any>) -> (source: Observable<any>) -> Observable<any>
	@within ObservableMonad
]=]
export type Flatten = (project: (value: any) -> Observable.Observable<any>) -> Observable.Transformer<(any), (any)>

export type ObservableMonad<T> = typeof(setmetatable(
	{} :: {
		_observable: Observable.Observable<...any>,
		_flatten: Flatten,
		-- Never assigned: only carries the element type, so a monad of strings is not a monad of numbers
		_element: T?,
	},
	{} :: typeof({ __index = ObservableMonad })
))

type Owner = {
	open: boolean,
	isAlive: () -> boolean,
}

local SWITCH_MAP: Flatten = Rx.switchMap :: any

-- The ForEach whose f runs on each thread. A ForEach called while it runs, as the ForEach of the
-- next generator of a comprehension is, belongs to it until f returns its subscription.
local runningOwners: { [thread]: Owner } = setmetatable({}, { __mode = "k" }) :: any

--[[
	Rx.switchMap as the monad runs it. Unlike Rx.switchMap it completes when the source completes
	before any value, and it takes the index of a value before calling project, so a value that
	project makes the source emit replaces the one project was called for.
]]
local function switchMap(project: (value: any) -> Observable.Observable<any>): (source: any) -> any
	return function(source: any): any
		return Observable.new(function(sub)
			local newest = 0
			local inner: any = nil
			local innerPending = false
			local sourceComplete = false

			local function checkComplete()
				if sourceComplete and not innerPending then
					sub:Complete()
				end
			end

			local outerSubscription = source:Subscribe(function(value: any)
				newest += 1
				local index = newest
				innerPending = true

				local previous = inner
				inner = nil
				if previous then
					previous:Destroy()
				end
				if not sub:IsPending() or index ~= newest then
					return
				end

				local observable = project(value)
				if not sub:IsPending() or index ~= newest then
					return
				end

				local subscription = observable:Subscribe(function(...)
					if index == newest then
						sub:Fire(...)
					end
				end, function(...)
					if index == newest then
						sub:Fail(...)
					end
				end, function()
					if index == newest then
						innerPending = false
						checkComplete()
					end
				end)

				if not sub:IsPending() or index ~= newest then
					subscription:Destroy()
				elseif innerPending then
					inner = subscription
				end
			end, function(...)
				sub:Fail(...)
			end, function()
				sourceComplete = true
				checkComplete()
			end)

			return function()
				newest += 1

				local current = inner
				inner = nil
				if current then
					current:Destroy()
				end

				outerSubscription:Destroy()
			end
		end)
	end
end

local function construct<T>(observable: Observable.Observable<...any>, flatten: Flatten): ObservableMonad<T>
	return table.freeze(setmetatable({
		_observable = observable,
		_flatten = flatten,
	}, ObservableMonad)) :: any
end

--[=[
	Wraps an observable in a monad. Subscribes to nothing.

	```lua
	local scores = ObservableMonad.new(Rx.of(10, 20))

	scores:Subscribe(print)
	--> 10
	--> 20
	```

	`flatten` is how [ObservableMonad.FlatMap] combines the observables that its function makes:
	[Rx.switchMap] when it is not given, which follows only the observable made for the newest
	value, or [Rx.flatMap], which follows every one of them. Below, [Rx.switchMap] misses the hit
	of the sword, because the observable made for the bow replaced the one made for the sword.

	```lua
	local swordHits = Signal.new()
	local bowHits = Signal.new()

	local function observeHits(weapon: string)
		return Rx.fromSignal(if weapon == "Sword" then swordHits else bowHits)
	end

	local function hitsSeen(flatten: ObservableMonad.Flatten?): string
		local seen: { string } = {}
		local subscription = ObservableMonad.new(Rx.of("Sword", "Bow"), flatten)
			:FlatMap(observeHits)
			:Subscribe(function(damage: number)
				table.insert(seen, tostring(damage))
			end)

		swordHits:Fire(10)
		bowHits:Fire(5)
		subscription:Destroy()

		return table.concat(seen, ", ")
	end

	print(hitsSeen(nil)) --> 5
	print(hitsSeen(Rx.flatMap)) --> 10, 5
	```

	@param observable Observable<T>
	@param flatten Flatten? -- [Rx.switchMap] when not given
	@return ObservableMonad<T>
]=]
function ObservableMonad.new<T>(observable: Observable.Observable<...any>, flatten: Flatten?): ObservableMonad<T>
	assert(Observable.isObservable(observable), "Bad observable")
	assert(flatten == nil or type(flatten) == "function", "Bad flatten")

	if flatten then
		return construct(observable, flatten)
	end

	return construct(observable, SWITCH_MAP)
end

--[=[
	Returns whether a value is an observable monad.

	```lua
	print(ObservableMonad.isObservableMonad(ObservableMonad.new(Rx.of(1)))) --> true
	print(ObservableMonad.isObservableMonad(Rx.of(1))) --> false
	```

	@param value any
	@return boolean
]=]
function ObservableMonad.isObservableMonad(value: any): boolean
	return DuckTypeUtils.isImplementation(ObservableMonad, value)
end

--[=[
	Returns a monad whose observable emits the result of `f` for the first value of every emission
	of this one. Completion and failure are passed on. This is [Rx.map].

	```lua
	local doubled = ObservableMonad.new(Rx.of(1, 2, 3)):Map(function(value: number)
		return value * 2
	end)

	doubled:Subscribe(print)
	--> 2
	--> 4
	--> 6
	```

	Only the first value that `f` returns is emitted.

	@param f (value: T) -> U
	@return ObservableMonad<U>
]=]
function ObservableMonad.Map<T, U>(self: ObservableMonad<T>, f: (value: T) -> U): ObservableMonad<U>
	assert(type(f) == "function", "Bad f")

	local source = self._observable

	local mapped = Observable.new(function(sub)
		return source:Subscribe(function(value: T)
			sub:Fire((f(value)))
		end, sub:GetFailComplete())
	end)

	return construct(mapped :: any, self._flatten)
end

--[=[
	Returns a monad whose observable emits the values of the observables that `f` makes, one for
	the first value of every emission of this one. `f` returns an [ObservableMonad] or an
	[Observable]. The observables are combined with the `flatten` of this monad, [Rx.switchMap] by
	default, which unsubscribes from the observable made for a value when the next value arrives.

	```lua
	local ammo = ObservableMonad.new(Rx.of("Pistol", "Rifle")):FlatMap(function(weapon: string)
		return Rx.of(weapon .. " ammo")
	end)

	ammo:Subscribe(print)
	--> Pistol ammo
	--> Rifle ammo
	```

	`f` is called when a value arrives, and errors with `Bad f result` when it returns anything
	other than an observable or a monad. The error reaches whatever emitted the value.

	The result completes once this observable and the observables that are followed have
	completed, also when this observable completes without a value. With [Rx.switchMap], the
	observable made for a value is unsubscribed from before `f` is called for the next value, and a
	value that `f` makes this observable emit replaces the one that `f` was called for: the
	observable made for the older value is not subscribed to.

	```lua
	local empty = ObservableMonad.new(Rx.of()):FlatMap(function(value: number)
		return Rx.of(value)
	end)

	empty:Subscribe(nil, nil, function()
		print("done")
	end) --> done
	```

	@param f (value: T) -> ObservableMonad<U> | Observable<U>
	@return ObservableMonad<U>
]=]
function ObservableMonad.FlatMap<T, U>(
	self: ObservableMonad<T>,
	f: (value: T) -> ObservableMonad<U> | Observable.Observable<...any>
): ObservableMonad<U>
	assert(type(f) == "function", "Bad f")

	local flatten = self._flatten

	local function project(value: any): Observable.Observable<any>
		local result: any = f(value)
		if ObservableMonad.isObservableMonad(result) then
			return result._observable
		end

		assert(Observable.isObservable(result), "Bad f result")

		return result
	end

	local transformer: any
	if rawequal(flatten, SWITCH_MAP) then
		transformer = switchMap(project)
	else
		transformer = flatten(project)
	end
	assert(type(transformer) == "function", "Bad flatten result")

	local flattened = transformer(self._observable)
	assert(Observable.isObservable(flattened), "Bad flatten result")

	return construct(flattened, flatten)
end

--[=[
	The same as [ObservableMonad.Filter]. This is what a guard in a [For] comprehension calls.

	@param predicate (value: T) -> boolean
	@return ObservableMonad<T>
]=]
function ObservableMonad.WithFilter<T>(self: ObservableMonad<T>, predicate: (value: T) -> boolean): ObservableMonad<T>
	return ObservableMonad.Filter(self, predicate)
end

--[=[
	Returns a monad whose observable emits the first value of every emission of this one that
	passes the predicate. Any result other than `false` and `nil` passes. This is [Rx.where].

	```lua
	local even = ObservableMonad.new(Rx.of(1, 2, 3, 4)):Filter(function(value: number)
		return value % 2 == 0
	end)

	even:Subscribe(print)
	--> 2
	--> 4
	```

	@param predicate (value: T) -> boolean
	@return ObservableMonad<T>
]=]
function ObservableMonad.Filter<T>(self: ObservableMonad<T>, predicate: (value: T) -> boolean): ObservableMonad<T>
	assert(type(predicate) == "function", "Bad predicate")

	local source = self._observable

	local filtered = Observable.new(function(sub)
		return source:Subscribe(function(value: T)
			if predicate(value) then
				sub:Fire(value)
			end
		end, sub:GetFailComplete())
	end)

	return construct(filtered :: any, self._flatten)
end

--[=[
	Subscribes, calls `f` with the first value of every emission, and returns the subscription,
	which the caller has to clean up. This is what a [For] comprehension without `yield` calls.

	```lua
	local subscription = ObservableMonad.new(Rx.of("a", "b")):ForEach(function(letter: string)
		print(letter)
	end)
	--> a
	--> b

	subscription:Destroy()
	```

	The subscription owns what `f` returns. When the first result of `f` is something a [Maid] can
	clean up, such as a subscription or a function, it is cleaned up when the subscription is.
	Anything else is ignored, also an object that raises when its missing `Destroy` is read. With [Rx.switchMap], the default, it is also cleaned up when the next value arrives, before `f`
	is called again, and when it was made for a value that is no longer the newest one. If
	cleaning it up makes the observable emit a newer value, `f` is not called for the value that
	arrived, as [Rx.switchMap] does not subscribe to what it made for such a value. With any other
	`flatten` it is kept until the subscription is cleaned up. A failure of the observable cleans
	up the subscription and what it owns; its completion does not. Once the subscription is being
	cleaned up, `f` is not called again, with any `flatten`.

	This is what makes a comprehension without `yield` over more than one monad free of leaks: the
	function given to the `ForEach` of a generator returns the subscription that the `ForEach` of
	the next generator made, and cleaning up the outer subscription cleans that up too. A `ForEach`
	called while the `f` of another one runs belongs to that other subscription until `f` returns:
	when the body of a comprehension cleans up the subscription, the body is not called again, also
	for the values that the next generator is still emitting while it is subscribed to.

	```lua
	local subscription = For.new()
		:Bind(ObservableMonad.new(Rx.of(1, 2)))
		:Bind(function(x: number)
			return ObservableMonad.new(Rx.of(x * 10))
		end)
		:ForEach(function(x: number, y: number)
			print(x + y)
		end)
	--> 11
	--> 22

	subscription:Destroy()
	```

	:::warning
	Every generator before a monad in such a comprehension has to be a monad too. The `ForEach` of
	an [Option] or a collection drops what its function returns, so the subscriptions of the monads
	after it are never cleaned up, and with a collection first [For.ForEach] returns nothing to
	clean up. Convert the option or the collection with [RxScalaUtils.fromOption] or
	[RxScalaUtils.fromIterable] and [ObservableMonad.new], or use [For.Yield].
	:::

	:::warning
	Return nothing from `f` unless the subscription should own the result: an [Instance] that `f`
	returns is destroyed, and a connection disconnected, when it is cleaned up.
	:::

	:::warning
	With a `flatten` other than [Rx.switchMap], every result of `f` is kept until the subscription
	is cleaned up, so the subscription grows with every value of an observable that does not end.
	Keep the default for such an observable, or have `f` return nothing.
	:::

	:::info
	A failure of the observable ends the subscription without a report, as Scala's `foreach` does
	nothing for a failed `Future` or `Try`. To see failures, use [For.Yield] and subscribe to the
	result with a fail callback.
	:::

	@param f (value: T) -> ...any
	@return Subscription<T>
]=]
function ObservableMonad.ForEach<T>(self: ObservableMonad<T>, f: (value: T) -> ...any): Subscription.Subscription<...any>
	assert(type(f) == "function", "Bad f")

	local source = self._observable
	local switching = rawequal(self._flatten, SWITCH_MAP)
	local owner: Owner? = runningOwners[coroutine.running()]

	local owning = Observable.new(function(sub)
		local maid = Maid.new()
		local newest = 0

		local function isAlive(): boolean
			if not sub:IsPending() then
				return false
			elseif owner and owner.open then
				return owner.isAlive()
			end

			return true
		end

		maid:GiveTask(source:Subscribe(function(value: T)
			newest += 1
			local index = newest
			if switching then
				-- As Rx.switchMap does, what the last value made goes before the next one is made. If
				-- cleaning it up brought a newer value, this one is skipped.
				maid._current = nil
				if index ~= newest then
					return
				end
			end

			if not isAlive() then
				return
			end

			local thread = coroutine.running()
			local previous = runningOwners[thread]
			local running: Owner = { open = true, isAlive = isAlive }
			runningOwners[thread] = running
			local ok, made = pcall(f, value)
			running.open = false
			runningOwners[thread] = previous
			if not ok then
				error(made, 0)
			end

			-- A strict class raises when its missing Destroy is read: it is not a task either
			local checked, isTask = pcall(MaidTaskUtils.isValidTask, made)
			if not (checked and isTask) then
				return
			end

			if not isAlive() or (switching and index ~= newest) then
				-- The subscription ended while f ran, or a newer value arrived meanwhile
				MaidTaskUtils.doTask(made)
			elseif switching then
				maid._current = made
			else
				maid:GiveTask(made)
			end
		end, function(...)
			sub:Fail(...)
		end))

		return maid
	end)

	return owning:Subscribe() :: any
end

--[=[
	Returns the observable of the monad, to use with the operators of [Rx] through
	[Observable.Pipe] or to give to code that takes an [Observable]. The monad that
	[ObservableMonad.new] makes returns the very observable it was given.

	```lua
	local scores = Rx.of(10, 20)

	print(rawequal(ObservableMonad.new(scores):Observe(), scores)) --> true
	```

	:::warning
	A monad is not an [Observable], and neither is what [For.Yield] makes from monads. Give
	`monad:Observe()` to [Rx]: [Rx.combineLatest] takes the monad itself for a constant value and
	emits it.
	:::

	@return Observable<T>
]=]
function ObservableMonad.Observe<T>(self: ObservableMonad<T>): Observable.Observable<...any>
	return self._observable
end

--[=[
	Subscribes to the observable of the monad. This is [Observable.Subscribe] on
	[ObservableMonad.Observe], and every value of each emission is passed to `fireCallback`.

	```lua
	local subscription = ObservableMonad.new(Rx.of(1)):Subscribe(print, nil, function()
		print("done")
	end)
	--> 1
	--> done

	subscription:Destroy()
	```

	@param fireCallback ((...any) -> ())?
	@param failCallback ((...any) -> ())?
	@param completeCallback (() -> ())?
	@return Subscription<T>
]=]
function ObservableMonad.Subscribe<T>(
	self: ObservableMonad<T>,
	fireCallback: Subscription.FireCallback<...any>?,
	failCallback: Subscription.FailCallback?,
	completeCallback: Subscription.CompleteCallback?
): Subscription.Subscription<...any>
	return self._observable:Subscribe(fireCallback, failCallback, completeCallback)
end

return ObservableMonad
