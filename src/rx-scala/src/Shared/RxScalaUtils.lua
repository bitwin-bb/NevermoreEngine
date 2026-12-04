--!strict
--[=[
	Functions that connect [Option], [Either], [Try] and the collections of the scala package with
	[Rx] observables. The `from` functions make an observable of one of them. The other functions
	are operators for [Observable.Pipe]: they turn the values of an observable into options, tries
	or eithers and back, keep the values that a [PartialFunction] is defined at, and collect the
	values into a collection. [RxScalaUtils.monad] wraps an observable so that it can be a
	generator of a [For] comprehension.

	Built on Nevermore's [Rx] and [Observable].

	```lua
	local scores = Rx.of(Option.some(10), Option.none(), Option.some(25))

	scores:Pipe({
		RxScalaUtils.flattenOption(),
		RxScalaUtils.to(List),
	}):Subscribe(print)
	--> List(10, 25)
	```

	As with the operators of [Rx], the observables made here are cold: they subscribe to nothing
	and emit nothing until they are subscribed to, they do it again for every subscription, and
	unsubscribing from one unsubscribes from its source. A failure of the source fails it, and its
	completion completes it, unless the operator says otherwise.

	```lua
	local results = Rx.of(Try.success(12), Try.failure("timed out"), Try.success(30))

	results:Pipe({ RxScalaUtils.flattenTry() }):Subscribe(print, function(err)
		print("failed:", err)
	end)
	--> 12
	--> failed: timed out
	```

	:::info
	An emission of an observable can hold several values, and [Rx.map] passes on all of them. The
	operators here read only the first value of each emission, except [RxScalaUtils.to] with
	[HashMap], which reads two, a key and a value, or one [Tuple] of the two. The other way round,
	[RxScalaUtils.fromIterable] emits each entry of a [HashMap] as two values.
	:::

	:::info
	Scala's standard library has no observable, so these functions are not ports of Scala
	functions. They carry the names of the Scala methods that do the same to a collection, such as
	`headOption`, `collect` and `to`.
	:::

	:::tip
	[RxScalaUtils.to] keeps every value and [RxScalaUtils.lastOption] the last one until the source
	completes. Use them on observables that complete. [RxScalaUtils.fromIterable] copies an array
	or a collection once, when it is made, and emits that copy to every subscription.
	:::

	:::warning
	[RxScalaUtils.fromIterable] emits every element before `Subscribe` returns, as [Rx.of] does. No
	operator can unsubscribe from it in between, not even [Rx.take], because an operator only gets
	the subscription when `Subscribe` returns. So subscribing to an infinite [LazyList] never
	returns: take a finite part of it first, with `Take`.
	:::

	@class RxScalaUtils
]=]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local HashMap = require("HashMap")
local LazyList = require("LazyList")
local Match = require("Match")
local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local Subscription = require("Subscription")
local Try = require("Try")
local Tuple = require("Tuple")

-- Operators are typed loosely on purpose. In strict mode the old type solver rejects a transformer
-- typed with Observable in the list given to Observable.Pipe, even Rx.map, so a precise type would
-- make every Pipe call that uses one of these operators a type error.
type Operator = (source: any) -> any

-- What a partial function gives collect back for a value that it is not defined at
local NOT_DEFINED = table.freeze({})

local function notDefined(_value: any): any
	return NOT_DEFINED
end

--[[
	Asks the check of a class, such as Option.isOption, whether a value is one of its instances,
	without raising. The check looks the methods of the class up on a table of another class
	(DuckTypeUtils), which raises for an object whose class errors on a missing member, as the
	class of Nevermore's Signal does. Such an object is not an instance.
]]
local function isInstanceOf(isClass: (value: any) -> boolean, value: any): boolean
	if type(value) ~= "table" then
		return false
	end

	local ok, result = pcall(isClass, value)

	return ok and result
end

--[[
	Emits the elements of a lazy list in order, each computed just before it is emitted, and then
	completes. An error raised while an element is computed fails the subscription. An error
	raised by the subscriber is not caught, and stops the reading.
]]
local function emitLazily(list: any, sub: Subscription.Subscription<...any>): ()
	local rest = list

	-- Nothing can end the subscription while Subscribe runs today, because operators only get it
	-- when Subscribe returns. Should something end it, no further element is computed.
	while sub:IsPending() do
		local computed, nonEmpty = pcall(rest.NonEmpty, rest)
		if not computed then
			sub:Fail(nonEmpty)
			return
		elseif not nonEmpty then
			sub:Complete()
			return
		end

		local element = rest:Head()
		rest = rest:Tail()
		sub:Fire(element)
	end
end

local RxScalaUtils = {}

--[=[
	Returns an observable that emits the value of a `Some` and completes, or that completes at
	once for `None`.

	```lua
	RxScalaUtils.fromOption(Option.some(5)):Subscribe(print) --> 5
	RxScalaUtils.fromOption(Option.none()):Subscribe(print, nil, function()
		print("done")
	end) --> done
	```

	@param option Option<T>
	@return Observable<T>
]=]
function RxScalaUtils.fromOption<T>(option: Option.Option<T>): Observable.Observable<T>
	assert(Option.isOption(option), "Bad option")

	return Observable.new(function(sub)
		if option:IsDefined() then
			sub:Fire(option:Get())
		end
		sub:Complete()

		return nil
	end) :: any
end

--[=[
	Returns an observable that emits the value of a `Right` and completes, or that fails with the
	value of a `Left`.

	```lua
	RxScalaUtils.fromEither(Either.right(5)):Subscribe(print) --> 5
	RxScalaUtils.fromEither(Either.left("not found")):Subscribe(nil, print) --> not found
	```

	@param either Either<L, R>
	@return Observable<R>
]=]
function RxScalaUtils.fromEither<L, R>(either: Either.Either<L, R>): Observable.Observable<R>
	assert(Either.isEither(either), "Bad either")

	return Observable.new(function(sub)
		if either:IsRight() then
			sub:Fire(either:Merge())
			sub:Complete()
		else
			sub:Fail(either:Merge())
		end

		return nil
	end) :: any
end

--[=[
	Returns an observable that emits the value of a `Success` and completes, or that fails with
	the error of a `Failure`.

	```lua
	RxScalaUtils.fromTry(Try.success(5)):Subscribe(print) --> 5
	RxScalaUtils.fromTry(Try.failure("out of stock")):Subscribe(nil, print) --> out of stock
	```

	@param try Try<T>
	@return Observable<T>
]=]
function RxScalaUtils.fromTry<T>(try: Try.Try<T>): Observable.Observable<T>
	assert(Try.isTry(try), "Bad try")

	return Observable.new(function(sub)
		if try:IsSuccess() then
			sub:Fire(try:Get())
			sub:Complete()
		else
			sub:Fail(try:Failed():Get())
		end

		return nil
	end) :: any
end

--[=[
	Returns an observable that emits the elements of an iterable in order and then completes. A
	[HashMap] emits the key and the value of each entry, as two values.

	```lua
	RxScalaUtils.fromIterable(List.of(1, 2, 3)):Subscribe(print)
	--> 1
	--> 2
	--> 3

	RxScalaUtils.fromIterable(HashMap.of("Sword", 1, "Potion", 3)):Subscribe(print)
	--> Sword 1
	--> Potion 3
	```

	An operator that reads one value of each emission, such as `RxScalaUtils.to(List)`, therefore
	sees only the keys of a map. To keep the entries, emit the [Tuple]s of `map:To(List)`, or
	collect the map with `RxScalaUtils.to(HashMap)`, which reads both values.

	```lua
	local stock = HashMap.of("Sword", 1, "Potion", 3)

	RxScalaUtils.fromIterable(stock):Pipe({ RxScalaUtils.to(List) }):Subscribe(print)
	--> List(Sword, Potion)
	RxScalaUtils.fromIterable(stock:To(List)):Pipe({ RxScalaUtils.to(List) }):Subscribe(print)
	--> List((Sword, 1), (Potion, 3))
	RxScalaUtils.fromIterable(stock):Pipe({ RxScalaUtils.to(HashMap) }):Subscribe(print)
	--> HashMap(Sword -> 1, Potion -> 3)
	```

	A [LazyList] is read while it is emitted: each element is computed just before it is emitted,
	unless an earlier subscription computed it already. An error raised while an element is
	computed fails the observable, after the elements before it, and the next subscription tries
	to compute that element again.

	```lua
	local computed = 0
	local squares = LazyList.from(1):Map(function(value: number)
		computed += 1
		return value * value
	end)

	RxScalaUtils.fromIterable(squares:Take(3)):Subscribe(print)
	--> 1
	--> 4
	--> 9
	print(computed) --> 3
	```

	Any other iterable is read when the observable is made, so changing an array afterwards does
	not change what the observable emits. Errors when the source is not iterable, and when an array
	has a hole (see [ScalaArrayOps.isIterable]).

	```lua
	local names = { "Ana", "Bo" }
	local observable = RxScalaUtils.fromIterable(names)
	names[1] = "Cy"

	observable:Subscribe(print)
	--> Ana
	--> Bo

	RxScalaUtils.fromIterable(5) --> error: expected an array or a collection, got number
	```

	:::warning
	Every element is emitted before `Subscribe` returns, so subscribing to an infinite [LazyList]
	never returns, even through [Rx.take]. Only an error stops it: one that the subscriber raises,
	or one raised while an element is computed. Take a finite part first:
	`RxScalaUtils.fromIterable(list:Take(10))`.
	:::

	@param source IterableOnce<T>
	@return Observable<T>
]=]
function RxScalaUtils.fromIterable(source: any): Observable.Observable<...any>
	if getmetatable(source) == LazyList then
		return Observable.new(function(sub)
			emitLazily(source, sub)

			return nil
		end) :: any
	end

	local elements = ScalaArrayOps.copyOf(source)
	local count = #elements
	local readsEntries = getmetatable(source) == HashMap

	return Observable.new(function(sub)
		for index = 1, count do
			local element = elements[index]
			if readsEntries then
				sub:Fire(element[1], element[2])
			else
				sub:Fire(element)
			end
		end
		sub:Complete()

		return nil
	end) :: any
end

--[=[
	Returns an operator that wraps the first value of every emission in an option, with
	[Option.of]: `nil` becomes `None` and any other value a `Some`.

	```lua
	Rx.of(1, nil, 3):Pipe({ RxScalaUtils.toOption() }):Subscribe(print)
	--> Some(1)
	--> None
	--> Some(3)
	```

	@return (source: Observable<T>) -> Observable<Option<T>>
]=]
function RxScalaUtils.toOption(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(value)
				sub:Fire(Option.of(value))
			end, sub:GetFailComplete())
		end)
	end
end

--[=[
	Returns an operator for an observable of options, which emits the value of every `Some` and
	skips every `None`.

	```lua
	Rx.of(Option.some(1), Option.none(), Option.some(3)):Pipe({ RxScalaUtils.flattenOption() }):Subscribe(print)
	--> 1
	--> 3
	```

	An emission that is not an option fails the observable with
	`[RxScalaUtils.flattenOption] - expected an Option`.

	```lua
	Rx.of(5):Pipe({ RxScalaUtils.flattenOption() }):Subscribe(nil, print)
	--> [RxScalaUtils.flattenOption] - expected an Option
	```

	@return (source: Observable<Option<T>>) -> Observable<T>
]=]
function RxScalaUtils.flattenOption(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(option)
				if not isInstanceOf(Option.isOption, option) then
					sub:Fail("[RxScalaUtils.flattenOption] - expected an Option")
				elseif option:IsDefined() then
					sub:Fire(option:Get())
				end
			end, sub:GetFailComplete())
		end)
	end
end

--[=[
	Returns an operator that emits the first value of the source in a `Some` and completes as soon
	as it arrives, unsubscribing from the source. It emits `None` when the source completes without
	a value.

	```lua
	Rx.of(1, 2, 3):Pipe({ RxScalaUtils.headOption() }):Subscribe(print) --> Some(1)
	Rx.of():Pipe({ RxScalaUtils.headOption() }):Subscribe(print) --> None
	```

	A first value that is `nil` is still a value, so it gives a `Some` that holds `nil`, as Scala
	gives `Some(null)`. Only an empty source gives `None`.

	```lua
	Rx.of(nil, 2):Pipe({ RxScalaUtils.headOption() }):Subscribe(function(option)
		print(option:IsDefined(), option:OrNil())
	end) --> true nil
	```

	A failure of the source before the first value fails the observable.

	@return (source: Observable<T>) -> Observable<Option<T>>
]=]
function RxScalaUtils.headOption(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			-- Set before the head is emitted: what the source does while the subscriber handles the
			-- head, such as emitting again or completing, comes after the end
			local done = false

			return source:Subscribe(function(value)
				if done then
					return
				end
				done = true

				sub:Fire(Option.some(value))
				sub:Complete()
			end, function(...)
				if not done then
					sub:Fail(...)
				end
			end, function()
				if not done then
					sub:Fire(Option.none())
					sub:Complete()
				end
			end)
		end)
	end
end

--[=[
	Returns an operator that emits the last value of the source in a `Some` when the source
	completes, or `None` when it completes without a value.

	```lua
	Rx.of(1, 2, 3):Pipe({ RxScalaUtils.lastOption() }):Subscribe(print) --> Some(3)
	Rx.of():Pipe({ RxScalaUtils.lastOption() }):Subscribe(print) --> None
	```

	A last value that is `nil` is still a value, so it gives a `Some` that holds `nil`, as Scala
	gives `Some(null)`. Only an empty source gives `None`.

	A failure of the source fails the observable, and nothing is emitted.

	@return (source: Observable<T>) -> Observable<Option<T>>
]=]
function RxScalaUtils.lastOption(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			local hasLast = false
			local last: any = nil

			return source:Subscribe(function(value)
				hasLast = true
				last = value
			end, function(...)
				sub:Fail(...)
			end, function()
				if hasLast then
					sub:Fire(Option.some(last))
				else
					sub:Fire(Option.none())
				end
				sub:Complete()
			end)
		end)
	end
end

--[=[
	Returns an operator that emits every value of the source as a `Success`. A failure of the
	source is emitted as a `Failure` holding its first argument, and the observable then completes:
	it never fails itself.

	```lua
	Rx.of(1, 2):Pipe({ RxScalaUtils.toTry() }):Subscribe(print)
	--> Success(1)
	--> Success(2)

	Rx.failed("timed out"):Pipe({ RxScalaUtils.toTry() }):Subscribe(print, nil, function()
		print("done")
	end)
	--> Failure(timed out)
	--> done
	```

	@return (source: Observable<T>) -> Observable<Try<T>>
]=]
function RxScalaUtils.toTry(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(value)
				sub:Fire(Try.success(value))
			end, function(err)
				sub:Fire(Try.failure(err))
				sub:Complete()
			end, function()
				sub:Complete()
			end)
		end)
	end
end

--[=[
	Returns an operator for an observable of tries, which emits the value of every `Success`, and
	fails with the error of the first `Failure`. This undoes [RxScalaUtils.toTry].

	```lua
	Rx.of(Try.success(1), Try.failure("boom"), Try.success(3)):Pipe({ RxScalaUtils.flattenTry() }):Subscribe(print, print)
	--> 1
	--> boom
	```

	An emission that is not a try fails the observable with
	`[RxScalaUtils.flattenTry] - expected a Try`.

	@return (source: Observable<Try<T>>) -> Observable<T>
]=]
function RxScalaUtils.flattenTry(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(try)
				if not isInstanceOf(Try.isTry, try) then
					sub:Fail("[RxScalaUtils.flattenTry] - expected a Try")
				elseif try:IsSuccess() then
					sub:Fire(try:Get())
				else
					sub:Fail(try:Failed():Get())
				end
			end, sub:GetFailComplete())
		end)
	end
end

--[=[
	Returns an operator that emits every value of the source as a `Right`. A failure of the source
	is emitted as a `Left` holding its first argument, and the observable then completes: it never
	fails itself.

	```lua
	Rx.of(1):Pipe({ RxScalaUtils.toEither() }):Subscribe(print) --> Right(1)
	Rx.failed("timed out"):Pipe({ RxScalaUtils.toEither() }):Subscribe(print) --> Left(timed out)
	```

	@return (source: Observable<T>) -> Observable<Either<any, T>>
]=]
function RxScalaUtils.toEither(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(value)
				sub:Fire(Either.right(value))
			end, function(err)
				sub:Fire(Either.left(err))
				sub:Complete()
			end, function()
				sub:Complete()
			end)
		end)
	end
end

--[=[
	Returns an operator for an observable of eithers, which emits the value of every `Right`, and
	fails with the value of the first `Left`. This undoes [RxScalaUtils.toEither].

	```lua
	Rx.of(Either.right(1), Either.left("boom"), Either.right(3)):Pipe({ RxScalaUtils.flattenEither() }):Subscribe(print, print)
	--> 1
	--> boom
	```

	An emission that is not an either fails the observable with
	`[RxScalaUtils.flattenEither] - expected an Either`.

	@return (source: Observable<Either<L, R>>) -> Observable<R>
]=]
function RxScalaUtils.flattenEither(): Operator
	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(either)
				if not isInstanceOf(Either.isEither, either) then
					sub:Fail("[RxScalaUtils.flattenEither] - expected an Either")
				elseif either:IsRight() then
					sub:Fire(either:Merge())
				else
					sub:Fail(either:Merge())
				end
			end, sub:GetFailComplete())
		end)
	end
end

--[=[
	Returns an operator that emits the result of the partial function for every value that it is
	defined at, and skips the others. This is Scala's `collect`.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	Rx.of(1, 2, 3, 4):Pipe({ RxScalaUtils.collect(half) }):Subscribe(print)
	--> 1
	--> 2
	```

	Only the first result of the partial function is emitted. An error that it raises is not
	caught: it reaches whatever emitted the value.

	@param partialFunction PartialFunction<T, U>
	@return (source: Observable<T>) -> Observable<U>
]=]
function RxScalaUtils.collect<T, U>(partialFunction: PartialFunction.PartialFunction<T, U>): Operator
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			return source:Subscribe(function(value)
				local result = partialFunction:ApplyOrElse(value, notDefined)
				if not rawequal(result, NOT_DEFINED) then
					sub:Fire(result)
				end
			end, sub:GetFailComplete())
		end)
	end
end

--[=[
	Returns an operator that collects every value of the source and, when the source completes,
	emits them as one collection made with `factory.from` and completes. Pass a collection class,
	such as [List], [IArray] or [HashSet]. This is Scala's `to`.

	```lua
	Rx.of(3, 1, 2):Pipe({ RxScalaUtils.to(List) }):Subscribe(print) --> List(3, 1, 2)
	Rx.of(1, 1, 2):Pipe({ RxScalaUtils.to(HashSet) }):Subscribe(print) --> HashSet(1, 2)
	```

	With [HashMap] every emission is read as a key and a value: its first two values, or, when it
	holds one value that is a [Tuple] of 2, the two values of the tuple, as [HashMap.from] reads its
	entries. Any other factory collects a tuple as one element.

	```lua
	local scores = Observable.new(function(sub)
		sub:Fire("Ana", 12)
		sub:Fire("Bo", 30)
		sub:Complete()

		return nil
	end)

	scores:Pipe({ RxScalaUtils.to(HashMap) }):Subscribe(print) --> HashMap(Ana -> 12, Bo -> 30)

	local entries = List.of(Tuple.new("Ana", 12), Tuple.new("Bo", 30))

	RxScalaUtils.fromIterable(entries):Pipe({ RxScalaUtils.to(HashMap) }):Subscribe(print)
	--> HashMap(Ana -> 12, Bo -> 30)
	```

	A collection never holds `nil`, so a `nil` value fails the observable at once with
	`[RxScalaUtils.to] - nil cannot be an element`, or `nil cannot be a key` and `nil cannot be a
	value` for a [HashMap]. One value that is not a [Tuple] of 2 has no value to go with it, so it
	fails a [HashMap] with `nil cannot be a value`. An error raised by `factory.from` fails the
	observable too.

	```lua
	Rx.of(1, nil, 3):Pipe({ RxScalaUtils.to(List) }):Subscribe(nil, print)
	--> [RxScalaUtils.to] - nil cannot be an element
	Rx.of("Ana"):Pipe({ RxScalaUtils.to(HashMap) }):Subscribe(nil, print)
	--> [RxScalaUtils.to] - nil cannot be a value
	```

	Errors with `Bad factory` when `factory` has no `from` function.

	@param factory { from: (source: { T }) -> C } -- A collection class, such as [List]
	@return (source: Observable<T>) -> Observable<C>
]=]
function RxScalaUtils.to<C>(factory: { from: (source: any) -> C }): Operator
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	local from = factory.from
	local readsEntries = rawequal(factory, HashMap)

	return function(source)
		assert(Observable.isObservable(source), "Bad observable")

		return Observable.new(function(sub)
			local elements: { any } = {}
			local count = 0

			return source:Subscribe(function(...)
				local element: any
				if readsEntries then
					local key, value = ...
					if select("#", ...) == 1 and Tuple.isTuple(key) and key.n == 2 then
						key, value = key[1], key[2]
					end

					if key == nil then
						sub:Fail("[RxScalaUtils.to] - nil cannot be a key")
						return
					elseif value == nil then
						sub:Fail("[RxScalaUtils.to] - nil cannot be a value")
						return
					end

					element = Tuple.new(key, value)
				else
					element = (...)
					if element == nil then
						sub:Fail("[RxScalaUtils.to] - nil cannot be an element")
						return
					end
				end

				count += 1
				elements[count] = element
			end, function(...)
				sub:Fail(...)
			end, function()
				-- A nil value failed the subscription already
				if not sub:IsPending() then
					return
				end

				local made, result = pcall(from, elements)
				if not made then
					-- What from raised, which can be any value, not a C
					local reason: any = result
					sub:Fail(reason)
					return
				end

				sub:Fire(result)
				sub:Complete()
			end)
		end)
	end
end

--[=[
	Returns an operator that emits, for every value that one of the cases applies to, what the
	handler of the first such case returns, and skips the other values. This is
	`RxScalaUtils.collect(Match.cases(cases))`, Scala's `collect { case ... }`.

	```lua
	local commands = Rx.of("/help", "hello", "/kick Bob")

	commands:Pipe({
		RxScalaUtils.matching({
			Match.case(Pattern.stringMatch("^/kick (%a+)$", Pattern.var()), function(name: string)
				return "kick " .. name
			end),
			Match.case("/help", function()
				return "help"
			end),
		}),
	}):Subscribe(print)
	--> help
	--> kick Bob
	```

	Errors as [Match.cases] does for cases that are not an array of cases.

	@param cases { MatchCase }
	@return (source: Observable<T>) -> Observable<U>
]=]
function RxScalaUtils.matching(cases: { Match.MatchCase }): Operator
	return RxScalaUtils.collect(Match.cases(cases))
end

--[=[
	Wraps an observable in an [ObservableMonad], so that it can be a generator of a [For]
	comprehension. This is [ObservableMonad.new].

	```lua
	local doubled = RxScalaUtils.monad(Rx.of(1, 2)):Map(function(value: number)
		return value * 2
	end)

	doubled:Subscribe(print)
	--> 2
	--> 4
	```

	@param observable Observable<T>
	@param flatten Flatten? -- How [ObservableMonad.FlatMap] combines observables. [Rx.switchMap] when not given
	@return ObservableMonad<T>
]=]
function RxScalaUtils.monad<T>(
	observable: Observable.Observable<...any>,
	flatten: ObservableMonad.Flatten?
): ObservableMonad.ObservableMonad<T>
	return ObservableMonad.new(observable, flatten)
end

return RxScalaUtils
