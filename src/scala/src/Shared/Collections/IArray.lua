--!strict
--[=[
	An immutable array: a sequence that can be read at any position in constant time and that
	never changes. Use it for data that is read far more often than it is changed, such as a loot
	table, the waypoints of a path or the rows of a leaderboard, and to hand an array to code that
	must not be able to change it.

	https://www.scala-lang.org/api/current/scala/IArray$.html

	```lua
	local scores = IArray.of(120, 75, 300, 75, 210)

	local podium = scores:Distinct():Sorted(Ordering.natural():Reverse()):Take(3)

	print(podium) --> IArray(300, 210, 120)
	print(podium:Apply(1), podium:Last()) --> 300 120
	print(scores) --> IArray(120, 75, 300, 75, 210)
	```

	IArrays are immutable. A method that adds, removes or changes elements leaves the IArray it was
	called on unchanged and returns another one. IArrays compare by value: two IArrays are `==`
	when they hold equal elements in the same order. An IArray is also always equal to itself, even
	when it holds NaN.

	The pairs that [IArray.Zip], [IArray.ZipWithIndex] and similar methods return are Nevermore
	[Tuple]s, which can be written to. Treat them as read-only, as Scala's tuples are: writing to
	one changes every IArray that holds it.

	A generic `for` loop yields the position and the element, and `#iarray` is the number of
	elements.

	```lua
	for index, name in IArray.of("Ash", "Bo") do
		print(index, name)
	end
	--> 1 Ash
	--> 2 Bo
	```

	:::info
	Positions are 1-based: `Apply(1)` is the first element, [IArray.ZipWithIndex] starts at 1, and
	[IArray.Slice] includes both of its ends, as `string.sub` does. A search that finds nothing,
	such as [IArray.IndexOf], returns `nil` where Scala returns `-1`. Methods that return two
	collections in Scala, such as [IArray.Partition] and [IArray.SplitAt], return two values.
	:::

	:::info
	In Scala an `IArray` is an `Array` that the compiler does not let you change: it compares by
	identity and prints as something like `[I@1b6d3586`. Here an IArray is an object that holds a
	frozen Luau array, compares by value and prints its elements. Scala's operators are methods:
	`iarray(i)` is [IArray.Apply], `:+` is [IArray.Appended], `+:` is [IArray.Prepended], `++` is
	[IArray.Concat] and `++:` is [IArray.PrependedAll].
	:::

	:::info
	An IArray cannot hold `nil`. A method that is given an element, such as [IArray.Appended], or
	that makes elements with a callback, such as [IArray.Map], errors when an element is `nil`.
	Elements are compared with `==`, so a value object such as a [Tuple], an [Option] or another
	IArray is found by its contents. NaN is not equal to anything, itself included.
	:::

	:::info
	[IArray.Grouped], [IArray.Sliding], [IArray.Tails] and [IArray.Inits] return an IArray of
	IArrays where Scala returns an iterator, and [IArray.WithFilter] returns an IArray at once where
	Scala returns a view. [IArray.GroupBy] returns a [HashMap] of IArrays. Convert to another
	collection with [IArray.To], as in `iarray:To(HashSet)`, and from one with [IArray.from].
	:::

	:::tip
	[IArray.Apply], [IArray.Head], [IArray.Last] and [IArray.Size] take constant time. Every method
	that returns a changed IArray, [IArray.Appended], [IArray.Updated] and [IArray.Tail] included,
	copies the elements, so it takes at least time proportional to the size. Build a large IArray in
	one go with [IArray.from], [IArray.tabulate], [IArray.Map] or [IArray.concat] rather than by
	calling [IArray.Appended] in a loop. Most methods take time proportional to the size of what
	they read and return. The exceptions are [IArray.Sorted], [IArray.SortBy] and
	[IArray.SortWith], which make in the order of `n log n` comparisons, and the methods of the
	warning below.
	:::

	:::warning
	[IArray.Distinct], [IArray.DistinctBy], [IArray.Diff], [IArray.Intersect], [IArray.GroupBy],
	[IArray.GroupMap], [IArray.GroupMapReduce], [IArray.ToSet] and [IArray.ToMap] remember the
	elements or keys they have seen. An element or key that a different object can be equal to (a
	[Tuple], an [Option], an instance of a case class, a collection, or a Roblox datatype such as a
	`Color3` or a `Vector2`) is found by comparing it with the other such values one by one, so
	these methods take time proportional to the square of the number of different such values:
	removing the duplicates of a few thousand tuples takes seconds. Numbers, strings, booleans,
	`Vector3`s and instances are found at once, so when a value object can be described by a string
	or a number, compare by that instead, with [IArray.DistinctBy] or the key of [IArray.GroupBy].
	:::

	:::warning
	An IArray is frozen, and so is the array inside it, but the elements themselves are not: an
	IArray of tables holds those very tables, and a change made to one of them is seen through the
	IArray. [IArray.from] and [IArray.of] copy what they are given, and [IArray.ToArray] returns a
	new array every time, so an array never ends up shared between an IArray and its caller.
	:::

	@class IArray
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Either = require("Either")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaKeyIndex = require("ScalaKeyIndex")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local IArray = {}
IArray.ClassName = "IArray"
IArray.__index = IArray

export type IArray<T> = typeof(setmetatable(
	{} :: {
		_array: { T },
		_size: number,
	},
	{} :: typeof({
		__index = IArray,
		__iter = (nil :: any) :: (self: any) -> () -> (number?, any),
	})
))

local EMPTY: IArray<any> = table.freeze(setmetatable({
	_array = table.freeze({}),
	_size = 0,
}, IArray)) :: any

--[[
	Wraps an array that nothing else holds, which has no holes and is not frozen yet. The array is
	frozen and becomes the array of the IArray, so it must not be changed afterwards.
]]
local function wrap<T>(array: { T }): IArray<T>
	local size = #array
	if size == 0 then
		return EMPTY
	end

	return table.freeze(setmetatable({
		_array = table.freeze(array),
		_size = size,
	}, IArray)) :: any
end

-- Wraps every array of an array of arrays, and then the outer one
local function wrapEach<T>(arrays: { { T } }): IArray<IArray<T>>
	local count = #arrays
	local wrapped = table.create(count)
	for index = 1, count do
		wrapped[index] = wrap(arrays[index])
	end

	return wrap(wrapped)
end

-- Returns the elements of an iterable. The array may belong to the caller or to an IArray, so it
-- must not be changed or kept.
local function elementsOf(source: any): { any }
	if getmetatable(source) == IArray then
		return source._array
	end

	return ScalaArrayOps.toArray(source)
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

-- A count that a collection is built from: any number but NaN and math.huge
local function isCount(value: any): boolean
	return isNumber(value) and value < math.huge
end

local function isFinite(value: any): boolean
	return isNumber(value) and value > -math.huge and value < math.huge
end

local function isPositiveInteger(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

-- Whether a number is the position of an element. NaN, infinities and fractions are not.
local function isPosition(index: number, size: number): boolean
	return index >= 1 and index <= size and index % 1 == 0
end

local function comparing<T>(ordering: Ordering.Ordering<T>?): (a: T, b: T) -> number
	local resolved: Ordering.Ordering<T> = ordering or Ordering.natural() :: any

	return function(a: T, b: T): number
		return resolved:Compare(a, b)
	end
end

local function checkKey(key: any, method: string): ()
	if key == nil then
		error(string.format("[IArray.%s] - nil cannot be a key", method))
	end

	-- NaN is not equal to itself, and neither is a Tuple that holds it
	if key ~= key then
		error(string.format("[IArray.%s] - NaN cannot be a key", method))
	end
end

-- Builds the map of GroupBy and GroupMap from the keys in the order they were first seen and the
-- groups in the same order. The groups become the arrays of the IArrays.
local function groupsToMap(keys: { any }, groups: { { any } }): HashMap.HashMap<any, any>
	local count = #keys
	local entries = table.create(count)
	for index = 1, count do
		entries[index] = Tuple.new(keys[index], wrap(groups[index]))
	end

	return HashMap.from(entries)
end

--[=[
	Constructs an IArray of the values given, in order.

	```lua
	print(IArray.of(1, 2, 3)) --> IArray(1, 2, 3)
	print(IArray.of()) --> IArray()
	```

	Errors when a value is `nil`.

	@param ... T -- The elements
	@return IArray<T>
]=]
function IArray.of<T>(...: T): IArray<T>
	local count = select("#", ...)
	local elements = { ... }
	for index = 1, count do
		if elements[index] == nil then
			error("[IArray.of] - nil cannot be an element")
		end
	end

	return wrap(elements)
end

--[=[
	Returns the IArray that holds nothing. Every call returns the same object.

	```lua
	print(IArray.empty()) --> IArray()
	print(IArray.empty():IsEmpty()) --> true
	```

	@return IArray<T>
]=]
function IArray.empty<T>(): IArray<T>
	return EMPTY
end

--[=[
	Constructs an IArray of the elements of any iterable: a plain array, or any collection of this
	package or an [Option] (see [ScalaArrayOps.isIterable]). An IArray is returned as it is.

	```lua
	print(IArray.from({ "a", "b" })) --> IArray(a, b)
	print(IArray.from(HashSet.of(1, 2))) --> IArray(1, 2)
	print(IArray.from(Option.some(5))) --> IArray(5)
	```

	The elements are copied, so changing the array afterwards does not change the IArray. Errors
	when the source is not iterable, and when a plain array has a hole.

	@param source IterableOnce<T>
	@return IArray<T>
]=]
function IArray.from<T>(source: any): IArray<T>
	if getmetatable(source) == IArray then
		return source
	end

	return wrap(ScalaArrayOps.copyOf(source))
end

--[=[
	Constructs an IArray that holds `element` `count` times. A fraction is rounded down, and a count
	below 1 gives the empty IArray.

	```lua
	print(IArray.fill(3, "x")) --> IArray(x, x, x)
	print(IArray.fill(0, "x")) --> IArray()
	```

	Errors when `count` is NaN or `math.huge`, and when `element` is `nil`, also when the count is
	0.

	:::info
	Scala's `fill` takes the element by name, and computes it again for every position. Here the
	element is a value, and every position holds that same value. Use [IArray.tabulate] to compute a
	value for each position.
	:::

	@param count number
	@param element T
	@return IArray<T>
]=]
function IArray.fill<T>(count: number, element: T): IArray<T>
	assert(isCount(count), "Bad count")

	if element == nil then
		error("[IArray.fill] - nil cannot be an element")
	end

	local size = math.floor(count)
	if size < 1 then
		return EMPTY
	end

	return wrap(table.create(size, element))
end

--[=[
	Constructs an IArray of `count` elements, the result of `f` for each position from 1 to
	`count`. `f` is called once for each position, in order. A fraction is rounded down, and a
	count below 1 gives the empty IArray.

	```lua
	print(IArray.tabulate(4, function(index: number)
		return index * index
	end)) --> IArray(1, 4, 9, 16)
	```

	Errors when `count` is NaN or `math.huge`, and when `f` returns `nil`.

	@param count number
	@param f (index: number) -> T
	@return IArray<T>
]=]
function IArray.tabulate<T>(count: number, f: (index: number) -> T): IArray<T>
	assert(isCount(count), "Bad count")
	assert(type(f) == "function", "Bad f")

	local size = math.floor(count)
	if size < 1 then
		return EMPTY
	end

	local result = table.create(size)
	for index = 1, size do
		local element = f(index)
		if element == nil then
			error("[IArray.tabulate] - nil cannot be an element")
		end

		result[index] = element
	end

	return wrap(result)
end

--[=[
	Constructs an IArray of the numbers from `start` up to `stop`, `step` apart. `stop` itself is
	left out. The step defaults to 1 and may be negative, to count down. This is Scala's
	`IArray.range`.

	```lua
	print(IArray.range(1, 5)) --> IArray(1, 2, 3, 4)
	print(IArray.range(10, 0, -3)) --> IArray(10, 7, 4, 1)
	print(IArray.range(0, 1, 0.25)) --> IArray(0, 0.25, 0.5, 0.75)
	print(IArray.range(5, 1)) --> IArray()
	```

	Element `i`, counting from 0, is `start + i * step`, computed by multiplying so that a fraction
	does not drift. Elements are made for as long as they are below `stop`, or above it when the
	step is negative. Errors when a number is NaN or infinite, and when the step is 0.

	@param start number -- The first element
	@param stop number -- The bound, which is not included
	@param step number? -- The difference between two elements. Defaults to 1
	@return IArray<number>
]=]
function IArray.range(start: number, stop: number, step: number?): IArray<number>
	assert(isFinite(start), "Bad start")
	assert(isFinite(stop), "Bad stop")
	assert(step == nil or (isFinite(step) and step ~= 0), "Bad step")

	local increment: number = step or 1
	local result = {}
	local count = 0
	while true do
		local element = start + count * increment
		if (increment > 0 and element >= stop) or (increment < 0 and element <= stop) then
			break
		end

		count += 1
		result[count] = element
	end

	return wrap(result)
end

--[=[
	Constructs an IArray of `length` elements that starts with `start`, in which every following
	element is the result of `f` for the one before it. `f` is called `length - 1` times, and
	never when `length` is below 2. A fraction is rounded down, and a length below 1 gives the
	empty IArray.

	```lua
	print(IArray.iterate(1, 5, function(value: number)
		return value * 2
	end)) --> IArray(1, 2, 4, 8, 16)
	```

	Errors when `length` is NaN or `math.huge`, and when `start` or a result of `f` is `nil`.

	@param start T -- The first element
	@param length number -- The number of elements
	@param f (value: T) -> T -- Makes the next element from the one before it
	@return IArray<T>
]=]
function IArray.iterate<T>(start: T, length: number, f: (value: T) -> T): IArray<T>
	assert(isCount(length), "Bad length")
	assert(type(f) == "function", "Bad f")

	if start == nil then
		error("[IArray.iterate] - nil cannot be an element")
	end

	local size = math.floor(length)
	if size < 1 then
		return EMPTY
	end

	local result = table.create(size)
	local current = start
	result[1] = current
	for index = 2, size do
		current = f(current)
		if current == nil then
			error("[IArray.iterate] - nil cannot be an element")
		end

		result[index] = current
	end

	return wrap(result)
end

--[=[
	Constructs an IArray by calling `f` with a state until it returns `nil`. `f` returns the next
	element and the next state; the first call receives `initial`. This is Scala's `unfold`, with
	`nil` in the place of `None`.

	```lua
	local countdown = IArray.unfold(3, function(remaining: number)
		if remaining == 0 then
			return nil, nil
		end

		return remaining, remaining - 1
	end)

	print(countdown) --> IArray(3, 2, 1)
	```

	The state may be any value, `nil` included. It does not return when `f` never returns `nil`.

	@param initial S -- The state that the first call receives
	@param f (state: S) -> (T?, S?) -- Returns the next element, or nil to stop, and the next state
	@return IArray<T>
]=]
function IArray.unfold<T, S>(initial: S, f: (state: S) -> (T?, S?)): IArray<T>
	assert(type(f) == "function", "Bad f")

	local result = {}
	local count = 0
	local state: any = initial
	while true do
		local element, nextState = f(state)
		if element == nil then
			break
		end

		count += 1
		result[count] = element
		state = nextState
	end

	return wrap(result)
end

--[=[
	Constructs an IArray of the elements of every iterable given, one after the other.

	```lua
	print(IArray.concat({ 1, 2 }, IArray.of(3), HashSet.of(4, 5))) --> IArray(1, 2, 3, 4, 5)
	print(IArray.concat()) --> IArray()
	```

	Errors when an argument is not iterable, `nil` included, and when a plain array has a hole.

	@param ... IterableOnce<T> -- The iterables to join
	@return IArray<T>
]=]
function IArray.concat<T>(...: any): IArray<T>
	local count = select("#", ...)
	local sources = { ... }
	local parts = table.create(count)
	local total = 0
	for position = 1, count do
		local elements = elementsOf(sources[position])
		parts[position] = elements
		total += #elements
	end

	local result = table.create(total)
	local offset = 0
	for position = 1, count do
		local elements = parts[position]
		local size = #elements
		table.move(elements, 1, size, offset + 1, result)
		offset += size
	end

	return wrap(result)
end

--[=[
	Returns whether a value is an IArray.

	```lua
	print(IArray.isIArray(IArray.of(1))) --> true
	print(IArray.isIArray({ 1 })) --> false
	```

	@param value any
	@return boolean
]=]
function IArray.isIArray(value: any): boolean
	return DuckTypeUtils.isImplementation(IArray, value)
end

--[=[
	Returns the element at a position. Takes constant time. This is Scala's `iarray(index)`.

	```lua
	local letters = IArray.of("a", "b", "c")

	print(letters:Apply(1)) --> a
	print(letters:Apply(3)) --> c
	letters:Apply(4) --> error: [IArray.Apply] - index out of bounds: 4
	```

	Errors when there is no element at that position: below 1, above the size, a fraction, NaN or
	infinite. Use [IArray.Lift] when the position may be out of bounds.

	@param index number -- The position, from 1
	@return T
]=]
function IArray.Apply<T>(self: IArray<T>, index: number): T
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, self._size) then
		error(string.format("[IArray.Apply] - index out of bounds: %s", tostring(index)))
	end

	return self._array[index]
end

--[=[
	Returns a `Some` holding the element at a position, or `None` when there is no element there.
	Never errors for a number.

	```lua
	local letters = IArray.of("a", "b")

	print(letters:Lift(2)) --> Some(b)
	print(letters:Lift(5)) --> None
	```

	@param index number -- The position, from 1
	@return Option<T>
]=]
function IArray.Lift<T>(self: IArray<T>, index: number): Option.Option<T>
	assert(type(index) == "number", "Bad index")

	if isPosition(index, self._size) then
		return Option.some(self._array[index])
	end

	return Option.none()
end

--[=[
	Returns true when there is an element at a position.

	```lua
	local letters = IArray.of("a", "b")

	print(letters:IsDefinedAt(2), letters:IsDefinedAt(3), letters:IsDefinedAt(0)) --> true false false
	```

	@param index number -- The position, from 1
	@return boolean
]=]
function IArray.IsDefinedAt<T>(self: IArray<T>, index: number): boolean
	assert(type(index) == "number", "Bad index")

	return isPosition(index, self._size)
end

--[=[
	Returns the first element. Errors when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):Head()) --> 1
	IArray.empty():Head() --> error: [IArray.Head] - head of empty IArray
	```

	@return T
]=]
function IArray.Head<T>(self: IArray<T>): T
	if self._size == 0 then
		error("[IArray.Head] - head of empty IArray")
	end

	return self._array[1]
end

--[=[
	Returns a `Some` holding the first element, or `None` when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):HeadOption()) --> Some(1)
	print(IArray.empty():HeadOption()) --> None
	```

	@return Option<T>
]=]
function IArray.HeadOption<T>(self: IArray<T>): Option.Option<T>
	if self._size == 0 then
		return Option.none()
	end

	return Option.some(self._array[1])
end

--[=[
	Returns the last element. Takes constant time. Errors when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):Last()) --> 3
	IArray.empty():Last() --> error: [IArray.Last] - last of empty IArray
	```

	@return T
]=]
function IArray.Last<T>(self: IArray<T>): T
	local size = self._size
	if size == 0 then
		error("[IArray.Last] - last of empty IArray")
	end

	return self._array[size]
end

--[=[
	Returns a `Some` holding the last element, or `None` when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):LastOption()) --> Some(3)
	print(IArray.empty():LastOption()) --> None
	```

	@return Option<T>
]=]
function IArray.LastOption<T>(self: IArray<T>): Option.Option<T>
	local size = self._size
	if size == 0 then
		return Option.none()
	end

	return Option.some(self._array[size])
end

--[=[
	Returns an IArray of every element but the first. This copies the other elements. Errors when
	the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):Tail()) --> IArray(2, 3)
	IArray.empty():Tail() --> error: [IArray.Tail] - tail of empty IArray
	```

	@return IArray<T>
]=]
function IArray.Tail<T>(self: IArray<T>): IArray<T>
	if self._size == 0 then
		error("[IArray.Tail] - tail of empty IArray")
	end

	return wrap(ScalaArrayOps.drop(self._array, 1))
end

--[=[
	Returns an IArray of every element but the last. Errors when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):Init()) --> IArray(1, 2)
	IArray.empty():Init() --> error: [IArray.Init] - init of empty IArray
	```

	@return IArray<T>
]=]
function IArray.Init<T>(self: IArray<T>): IArray<T>
	if self._size == 0 then
		error("[IArray.Init] - init of empty IArray")
	end

	return wrap(ScalaArrayOps.dropRight(self._array, 1))
end

--[=[
	Returns the number of elements. Takes constant time. `#iarray` is the same.

	```lua
	print(IArray.of("a", "b"):Size()) --> 2
	```

	@return number
]=]
function IArray.Size<T>(self: IArray<T>): number
	return self._size
end

--[=[
	Returns the number of elements. This is the same as [IArray.Size].

	```lua
	print(IArray.of("a", "b"):Length()) --> 2
	```

	@return number
]=]
function IArray.Length<T>(self: IArray<T>): number
	return self._size
end

--[=[
	Returns true when the IArray holds no elements.

	```lua
	print(IArray.empty():IsEmpty(), IArray.of(1):IsEmpty()) --> true false
	```

	@return boolean
]=]
function IArray.IsEmpty<T>(self: IArray<T>): boolean
	return self._size == 0
end

--[=[
	Returns true when the IArray holds at least one element.

	```lua
	print(IArray.of(1):NonEmpty(), IArray.empty():NonEmpty()) --> true false
	```

	@return boolean
]=]
function IArray.NonEmpty<T>(self: IArray<T>): boolean
	return self._size > 0
end

--[=[
	Returns an IArray with the element added in front. This is Scala's `+:`.

	```lua
	print(IArray.of(2, 3):Prepended(1)) --> IArray(1, 2, 3)
	```

	Errors when the element is `nil`.

	@param element T
	@return IArray<T>
]=]
function IArray.Prepended<T>(self: IArray<T>, element: T): IArray<T>
	if element == nil then
		error("[IArray.Prepended] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.prepended(self._array, element))
end

--[=[
	Returns an IArray with the element added at the end. This is Scala's `:+`.

	```lua
	print(IArray.of(1, 2):Appended(3)) --> IArray(1, 2, 3)
	```

	Errors when the element is `nil`.

	@param element T
	@return IArray<T>
]=]
function IArray.Appended<T>(self: IArray<T>, element: T): IArray<T>
	if element == nil then
		error("[IArray.Appended] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.appended(self._array, element))
end

--[=[
	Returns an IArray of the elements of an iterable followed by the elements of this one. This is
	Scala's `++:`.

	```lua
	print(IArray.of(3, 4):PrependedAll({ 1, 2 })) --> IArray(1, 2, 3, 4)
	```

	Errors when the source is not iterable, and when a plain array has a hole.

	@param source IterableOnce<T>
	@return IArray<T>
]=]
function IArray.PrependedAll<T>(self: IArray<T>, source: any): IArray<T>
	return wrap(ScalaArrayOps.concat(elementsOf(source), self._array))
end

--[=[
	Returns an IArray of the elements of this one followed by the elements of an iterable.

	```lua
	print(IArray.of(1, 2):AppendedAll(IArray.of(3, 4))) --> IArray(1, 2, 3, 4)
	```

	Errors when the source is not iterable, and when a plain array has a hole.

	@param source IterableOnce<T>
	@return IArray<T>
]=]
function IArray.AppendedAll<T>(self: IArray<T>, source: any): IArray<T>
	return wrap(ScalaArrayOps.concat(self._array, elementsOf(source)))
end

--[=[
	Returns an IArray of the elements of this one followed by the elements of an iterable. This is
	the same as [IArray.AppendedAll], and is Scala's `++`.

	```lua
	print(IArray.of(1, 2):Concat({ 3 })) --> IArray(1, 2, 3)
	```

	@param source IterableOnce<T>
	@return IArray<T>
]=]
function IArray.Concat<T>(self: IArray<T>, source: any): IArray<T>
	return IArray.AppendedAll(self, source)
end

--[=[
	Returns an IArray in which the element at a position is replaced.

	```lua
	print(IArray.of("a", "b", "c"):Updated(2, "x")) --> IArray(a, x, c)
	IArray.of("a"):Updated(2, "x") --> error: [IArray.Updated] - index out of bounds: 2
	```

	Errors when there is no element at that position, and when the element is `nil`.

	@param index number -- The position, from 1
	@param element T
	@return IArray<T>
]=]
function IArray.Updated<T>(self: IArray<T>, index: number, element: T): IArray<T>
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, self._size) then
		error(string.format("[IArray.Updated] - index out of bounds: %s", tostring(index)))
	end

	if element == nil then
		error("[IArray.Updated] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.updated(self._array, index, element))
end

--[=[
	Returns an IArray in which `replaced` elements, starting at position `from`, are replaced by the
	elements of `other`. The two do not have to be the same length, so this can also insert (replace
	nothing) and remove (replace with nothing).

	```lua
	local numbers = IArray.of(1, 2, 3, 4, 5)

	print(numbers:Patch(2, { 9, 9 }, 3)) --> IArray(1, 9, 9, 5)
	print(numbers:Patch(2, { 0 }, 0)) --> IArray(1, 0, 2, 3, 4, 5)
	print(numbers:Patch(2, {}, 1)) --> IArray(1, 3, 4, 5)
	```

	A `from` before the start is the start, and one past the end appends. A `replaced` below zero
	replaces nothing, and one that reaches past the end replaces what there is. Fractions are
	rounded down.

	:::info
	Scala's `patch(from, other, replaced)` counts `from` from 0. `patch(1, other, 2)` in Scala is
	`Patch(2, other, 2)` here.
	:::

	@param from number -- The position of the first element to replace
	@param other IterableOnce<T> -- The elements to put in their place
	@param replaced number -- How many elements to replace
	@return IArray<T>
]=]
function IArray.Patch<T>(self: IArray<T>, from: number, other: any, replaced: number): IArray<T>
	assert(isNumber(from), "Bad from")
	assert(isNumber(replaced), "Bad replaced")

	return wrap(ScalaArrayOps.patch(self._array, from, elementsOf(other), replaced))
end

--[=[
	Returns an IArray that is at least `length` long, by appending `element` as often as needed. An
	IArray that is already long enough is returned with the same elements.

	```lua
	print(IArray.of(1, 2):PadTo(4, 0)) --> IArray(1, 2, 0, 0)
	print(IArray.of(1, 2):PadTo(1, 0)) --> IArray(1, 2)
	```

	Errors when `length` is NaN or `math.huge`, and when `element` is `nil`, also when it is not
	needed.

	@param length number
	@param element T
	@return IArray<T>
]=]
function IArray.PadTo<T>(self: IArray<T>, length: number, element: T): IArray<T>
	assert(isCount(length), "Bad length")

	if element == nil then
		error("[IArray.PadTo] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.padTo(self._array, length, element))
end

--[=[
	Returns an IArray of the result of `f` for every element.

	```lua
	print(IArray.of(1, 2, 3):Map(function(value: number)
		return value * 10
	end)) --> IArray(10, 20, 30)
	```

	Errors when `f` returns `nil`.

	@param f (value: T) -> U
	@return IArray<U>
]=]
function IArray.Map<T, U>(self: IArray<T>, f: (value: T) -> U): IArray<U>
	assert(type(f) == "function", "Bad f")

	return wrap(ScalaArrayOps.map(self._array, f))
end

--[=[
	Applies `f` to every element and joins the iterables it returns into one IArray. `f` returns any
	iterable: a plain array, another collection, an [Option].

	```lua
	print(IArray.of(1, 2):FlatMap(function(value: number)
		return { value, value * 10 }
	end)) --> IArray(1, 10, 2, 20)

	print(IArray.of(1, 2, 3):FlatMap(function(value: number)
		return Option.when(value ~= 2, function()
			return value
		end)
	end)) --> IArray(1, 3)
	```

	Errors when `f` returns something that is not iterable, and when it returns a plain array with a
	hole.

	@param f (value: T) -> IterableOnce<U>
	@return IArray<U>
]=]
function IArray.FlatMap<T>(self: IArray<T>, f: (value: T) -> any): IArray<any>
	assert(type(f) == "function", "Bad f")

	return wrap(ScalaArrayOps.flatMap(self._array, f))
end

--[=[
	Joins an IArray of iterables into one IArray. The elements may be plain arrays, other
	collections or [Option]s.

	```lua
	print(IArray.of(IArray.of(1, 2), IArray.empty(), IArray.of(3)):Flatten()) --> IArray(1, 2, 3)
	print(IArray.of(Option.some(1), Option.none(), Option.some(3)):Flatten()) --> IArray(1, 3)
	```

	Errors when an element is not iterable, and when it is a plain array with a hole.

	@return IArray<T>
]=]
function IArray.Flatten(self: IArray<any>): IArray<any>
	return wrap(ScalaArrayOps.flatten(self._array))
end

--[=[
	Filters and maps in one pass: returns an IArray of the results of the partial function for the
	elements it is defined for, and leaves the other elements out.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(IArray.of(1, 2, 3, 4):Collect(half)) --> IArray(1, 2)
	```

	Errors when the partial function returns `nil`.

	@param partialFunction PartialFunction<T, U>
	@return IArray<U>
]=]
function IArray.Collect<T, U>(self: IArray<T>, partialFunction: PartialFunction.PartialFunction<T, U>): IArray<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return wrap(ScalaArrayOps.collect(self._array, partialFunction))
end

--[=[
	Returns an IArray of the elements that pass the predicate, in order.

	```lua
	print(IArray.of(1, 2, 3, 4):Filter(function(value: number)
		return value % 2 == 0
	end)) --> IArray(2, 4)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T>
]=]
function IArray.Filter<T>(self: IArray<T>, predicate: (value: T) -> boolean): IArray<T>
	assert(type(predicate) == "function", "Bad predicate")

	return wrap(ScalaArrayOps.filter(self._array, predicate))
end

--[=[
	Returns an IArray of the elements that fail the predicate, in order.

	```lua
	print(IArray.of(1, 2, 3, 4):FilterNot(function(value: number)
		return value % 2 == 0
	end)) --> IArray(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T>
]=]
function IArray.FilterNot<T>(self: IArray<T>, predicate: (value: T) -> boolean): IArray<T>
	assert(type(predicate) == "function", "Bad predicate")

	return wrap(ScalaArrayOps.filterNot(self._array, predicate))
end

--[=[
	The same as [IArray.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	`withFilter` returns a view that filters when it is read, and this returns an IArray at once.

	```lua
	print(IArray.of(1, 2, 3, 4):WithFilter(function(value: number)
		return value > 2
	end)) --> IArray(3, 4)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T>
]=]
function IArray.WithFilter<T>(self: IArray<T>, predicate: (value: T) -> boolean): IArray<T>
	return IArray.Filter(self, predicate)
end

--[=[
	Returns an IArray of the elements in the opposite order.

	```lua
	print(IArray.of(1, 2, 3):Reverse()) --> IArray(3, 2, 1)
	```

	@return IArray<T>
]=]
function IArray.Reverse<T>(self: IArray<T>): IArray<T>
	return wrap(ScalaArrayOps.reverse(self._array))
end

--[=[
	Returns an IArray without duplicates. Of several equal elements the first is kept, so the order
	is preserved. NaN is not equal to itself, so every NaN is kept.

	```lua
	print(IArray.of(1, 2, 1, 3, 2):Distinct()) --> IArray(1, 2, 3)
	```

	An element that a different object can be equal to, such as a [Tuple] or a `Color3`, is compared
	with the other such elements one by one, so this takes time proportional to the square of the
	number of different such elements (see [IArray]).

	@return IArray<T>
]=]
function IArray.Distinct<T>(self: IArray<T>): IArray<T>
	return wrap(ScalaArrayOps.distinct(self._array))
end

--[=[
	Returns an IArray in which no two elements give the same result for `f`. Of several such
	elements the first is kept. `f` is called once for each element.

	```lua
	print(IArray.of("apple", "avocado", "banana"):DistinctBy(function(word: string)
		return string.sub(word, 1, 1)
	end)) --> IArray(apple, banana)
	```

	A result of `f` that a different object can be equal to, such as a [Tuple] or a `Color3`, is
	compared with the other such results one by one, so this takes time proportional to the square
	of the number of different such results (see [IArray]).

	@param f (value: T) -> K -- Returns what to compare the element by
	@return IArray<T>
]=]
function IArray.DistinctBy<T, K>(self: IArray<T>, f: (value: T) -> K): IArray<T>
	assert(type(f) == "function", "Bad f")

	return wrap(ScalaArrayOps.distinctBy(self._array, f))
end

--[=[
	Returns an IArray of the elements in order, according to `ordering`, or to [Ordering.natural]
	when none is given. The sort is stable: elements that the ordering finds equivalent keep their
	order.

	```lua
	print(IArray.of(3, 1, 2):Sorted()) --> IArray(1, 2, 3)
	print(IArray.of(3, 1, 2):Sorted(Ordering.natural():Reverse())) --> IArray(3, 2, 1)
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return IArray<T>
]=]
function IArray.Sorted<T>(self: IArray<T>, ordering: Ordering.Ordering<T>?): IArray<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	return wrap(ScalaArrayOps.sorted(self._array, comparing(ordering)))
end

--[=[
	Returns an IArray of the elements in the order of the key that `f` gives each of them. The keys
	are compared with `ordering`, or with [Ordering.natural] when none is given. The sort is stable,
	and `f` is called once for each element.

	```lua
	print(IArray.of("pear", "fig", "apple"):SortBy(function(word: string)
		return #word
	end)) --> IArray(fig, pear, apple)
	```

	@param f (value: T) -> U -- Returns the key to sort the element by
	@param ordering Ordering<U>? -- How to order the keys. Defaults to [Ordering.natural]
	@return IArray<T>
]=]
function IArray.SortBy<T, U>(self: IArray<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): IArray<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local array = self._array
	local size = self._size
	local compare = comparing(ordering)

	-- The keys are computed once each, and the positions are sorted by them, so that a key may be
	-- nil without leaving a hole in an array that is sorted.
	local keys: { any } = table.create(size)
	local positions = table.create(size)
	for index = 1, size do
		keys[index] = f(array[index])
		positions[index] = index
	end

	local order = ScalaArrayOps.sorted(positions, function(a: number, b: number): number
		return compare(keys[a], keys[b])
	end)

	local result = table.create(size)
	for index = 1, size do
		result[index] = array[order[index]]
	end

	return wrap(result)
end

--[=[
	Returns an IArray of the elements sorted with a function that tells whether `a` goes before
	`b`, the kind of function `table.sort` takes. This is
	`Sorted(Ordering.fromLessThan(lessThan))`, so the sort is stable.

	```lua
	print(IArray.of(1, 3, 2):SortWith(function(a: number, b: number)
		return a > b
	end)) --> IArray(3, 2, 1)
	```

	@param lessThan (a: T, b: T) -> boolean
	@return IArray<T>
]=]
function IArray.SortWith<T>(self: IArray<T>, lessThan: (a: T, b: T) -> boolean): IArray<T>
	assert(type(lessThan) == "function", "Bad lessThan")

	return IArray.Sorted(self, Ordering.fromLessThan(lessThan))
end

--[=[
	Pairs the elements of this IArray and of an iterable by position. Returns an IArray of [Tuple]s
	that is as long as the shorter of the two.

	```lua
	print(IArray.of(1, 2, 3):Zip({ "a", "b" })) --> IArray((1, a), (2, b))
	```

	Errors when `other` is not iterable, and when a plain array has a hole.

	@param other IterableOnce<U>
	@return IArray<Tuple<T, U>>
]=]
function IArray.Zip<T, U>(self: IArray<T>, other: any): IArray<Tuple.Tuple<T, U>>
	return wrap(ScalaArrayOps.zip(self._array, elementsOf(other)))
end

--[=[
	Pairs the elements of this IArray and of an iterable by position, like [IArray.Zip], but goes on
	to the end of the longer one. `thisElement` stands in for the elements this IArray lacks, and
	`thatElement` for those `other` lacks.

	```lua
	print(IArray.of(1, 2, 3):ZipAll({ "a" }, 0, "-")) --> IArray((1, a), (2, -), (3, -))
	print(IArray.of(1):ZipAll({ "a", "b" }, 0, "-")) --> IArray((1, a), (0, b))
	```

	Errors when `thisElement` or `thatElement` is `nil`, also when it is not needed, when `other` is
	not iterable, and when a plain array has a hole.

	@param other IterableOnce<U>
	@param thisElement T -- Used where this IArray is shorter
	@param thatElement U -- Used where `other` is shorter
	@return IArray<Tuple<T, U>>
]=]
function IArray.ZipAll<T, U>(self: IArray<T>, other: any, thisElement: T, thatElement: U): IArray<Tuple.Tuple<T, U>>
	if thisElement == nil or thatElement == nil then
		error("[IArray.ZipAll] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.zipAll(self._array, elementsOf(other), thisElement, thatElement))
end

--[=[
	Pairs every element with its position. Returns an IArray of [Tuple]s of the element and its
	position, which starts at 1.

	```lua
	print(IArray.of("a", "b"):ZipWithIndex()) --> IArray((a, 1), (b, 2))
	```

	@return IArray<Tuple<T, number>>
]=]
function IArray.ZipWithIndex<T>(self: IArray<T>): IArray<Tuple.Tuple<T, number>>
	return wrap(ScalaArrayOps.zipWithIndex(self._array))
end

--[=[
	Splits an IArray of [Tuple]s of two into an IArray of the first values and an IArray of the
	second values. This undoes [IArray.Zip].

	```lua
	local numbers, letters = IArray.of(Tuple.new(1, "a"), Tuple.new(2, "b")):Unzip()

	print(numbers, letters) --> IArray(1, 2) IArray(a, b)
	```

	Errors when an element is not a tuple of two, and when a tuple holds `nil`.

	@return IArray<A>
	@return IArray<B>
]=]
function IArray.Unzip<A, B>(self: IArray<Tuple.Tuple<A, B>>): (IArray<A>, IArray<B>)
	-- Each element is checked in turn, shape then nil, so the first bad element decides the error,
	-- as it does in List.Unzip and ScalaArrayOps.unzip
	local array = self._array
	for index = 1, self._size do
		local pair: any = array[index]
		if not Tuple.isTuple(pair) or pair.n ~= 2 then
			error(string.format("[IArray.Unzip] - expected a Tuple of 2, got %s", ScalaRunTime.stringOf(pair)))
		end

		if pair[1] == nil or pair[2] == nil then
			error("[IArray.Unzip] - nil cannot be an element")
		end
	end

	local firsts, seconds = ScalaArrayOps.unzip(array)

	return wrap(firsts), wrap(seconds)
end

--[=[
	Returns an IArray of the first `n` elements: all of them when there are fewer, and none when `n`
	is 0 or less. A fraction is rounded down.

	```lua
	print(IArray.of(1, 2, 3):Take(2)) --> IArray(1, 2)
	print(IArray.of(1, 2, 3):Take(10)) --> IArray(1, 2, 3)
	```

	@param n number
	@return IArray<T>
]=]
function IArray.Take<T>(self: IArray<T>, n: number): IArray<T>
	assert(isNumber(n), "Bad n")

	return wrap(ScalaArrayOps.take(self._array, n))
end

--[=[
	Returns an IArray of the last `n` elements: all of them when there are fewer, and none when `n`
	is 0 or less. A fraction is rounded down.

	```lua
	print(IArray.of(1, 2, 3):TakeRight(2)) --> IArray(2, 3)
	```

	@param n number
	@return IArray<T>
]=]
function IArray.TakeRight<T>(self: IArray<T>, n: number): IArray<T>
	assert(isNumber(n), "Bad n")

	return wrap(ScalaArrayOps.takeRight(self._array, n))
end

--[=[
	Returns an IArray of the elements from the start up to the first one that fails the predicate.

	```lua
	print(IArray.of(1, 2, 5, 1):TakeWhile(function(value: number)
		return value < 3
	end)) --> IArray(1, 2)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T>
]=]
function IArray.TakeWhile<T>(self: IArray<T>, predicate: (value: T) -> boolean): IArray<T>
	assert(type(predicate) == "function", "Bad predicate")

	return wrap(ScalaArrayOps.takeWhile(self._array, predicate))
end

--[=[
	Returns an IArray without the first `n` elements: empty when there are no more than `n`, and
	every element when `n` is 0 or less. A fraction is rounded down.

	```lua
	print(IArray.of(1, 2, 3):Drop(2)) --> IArray(3)
	```

	@param n number
	@return IArray<T>
]=]
function IArray.Drop<T>(self: IArray<T>, n: number): IArray<T>
	assert(isNumber(n), "Bad n")

	return wrap(ScalaArrayOps.drop(self._array, n))
end

--[=[
	Returns an IArray without the last `n` elements: empty when there are no more than `n`, and
	every element when `n` is 0 or less. A fraction is rounded down.

	```lua
	print(IArray.of(1, 2, 3):DropRight(2)) --> IArray(1)
	```

	@param n number
	@return IArray<T>
]=]
function IArray.DropRight<T>(self: IArray<T>, n: number): IArray<T>
	assert(isNumber(n), "Bad n")

	return wrap(ScalaArrayOps.dropRight(self._array, n))
end

--[=[
	Returns an IArray of the elements from the first one that fails the predicate to the end.

	```lua
	print(IArray.of(1, 2, 5, 1):DropWhile(function(value: number)
		return value < 3
	end)) --> IArray(5, 1)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T>
]=]
function IArray.DropWhile<T>(self: IArray<T>, predicate: (value: T) -> boolean): IArray<T>
	assert(type(predicate) == "function", "Bad predicate")

	return wrap(ScalaArrayOps.dropWhile(self._array, predicate))
end

--[=[
	Returns an IArray of the elements from position `from` to position `to`, both included, as
	`string.sub` does for the characters of a string. A range that reaches past either end stops
	there, and the result is empty when `from` is greater than `to`. Fractions are rounded down.

	```lua
	local letters = IArray.of("a", "b", "c", "d")

	print(letters:Slice(2, 3)) --> IArray(b, c)
	print(letters:Slice(0, 99)) --> IArray(a, b, c, d)
	print(letters:Slice(3, 2)) --> IArray()
	```

	:::info
	Scala's `slice(from, until)` counts from 0 and leaves out `until`. `slice(1, 3)` in Scala is
	`Slice(2, 3)` here.
	:::

	@param from number -- The position of the first element to include
	@param to number -- The position of the last element to include
	@return IArray<T>
]=]
function IArray.Slice<T>(self: IArray<T>, from: number, to: number): IArray<T>
	assert(isNumber(from), "Bad from")
	assert(isNumber(to), "Bad to")

	return wrap(ScalaArrayOps.slice(self._array, from, to))
end

--[=[
	Splits the IArray in two after `n` elements. This is [IArray.Take] and [IArray.Drop] in one
	call.

	```lua
	local first, rest = IArray.of(1, 2, 3):SplitAt(1)

	print(first, rest) --> IArray(1) IArray(2, 3)
	```

	@param n number
	@return IArray<T> -- The first `n` elements
	@return IArray<T> -- The other elements
]=]
function IArray.SplitAt<T>(self: IArray<T>, n: number): (IArray<T>, IArray<T>)
	assert(isNumber(n), "Bad n")

	local first, rest = ScalaArrayOps.splitAt(self._array, n)

	return wrap(first), wrap(rest)
end

--[=[
	Splits the IArray in two at the first element that fails the predicate: the elements before it,
	and the elements from it to the end. This is [IArray.TakeWhile] and [IArray.DropWhile] in one
	pass.

	```lua
	local small, rest = IArray.of(1, 2, 5, 1):Span(function(value: number)
		return value < 3
	end)

	print(small, rest) --> IArray(1, 2) IArray(5, 1)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T> -- The elements before the first one that fails
	@return IArray<T> -- The other elements
]=]
function IArray.Span<T>(self: IArray<T>, predicate: (value: T) -> boolean): (IArray<T>, IArray<T>)
	assert(type(predicate) == "function", "Bad predicate")

	local prefix, rest = ScalaArrayOps.span(self._array, predicate)

	return wrap(prefix), wrap(rest)
end

--[=[
	Splits the IArray in two: the elements that pass the predicate, and the elements that fail it.
	Both keep their order. The predicate is called once for each element.

	```lua
	local evens, odds = IArray.of(1, 2, 3, 4):Partition(function(value: number)
		return value % 2 == 0
	end)

	print(evens, odds) --> IArray(2, 4) IArray(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return IArray<T> -- The elements that pass
	@return IArray<T> -- The elements that fail
]=]
function IArray.Partition<T>(self: IArray<T>, predicate: (value: T) -> boolean): (IArray<T>, IArray<T>)
	assert(type(predicate) == "function", "Bad predicate")

	local passing, failing = ScalaArrayOps.partition(self._array, predicate)

	return wrap(passing), wrap(failing)
end

--[=[
	Splits the IArray in two with a function that returns an [Either] for each element: the values
	of the `Left`s, and the values of the `Right`s. Both keep their order.

	```lua
	local words, numbers = IArray.of("a", "1", "b", "2"):PartitionMap(function(text: string)
		local number = tonumber(text)
		if number then
			return Either.right(number)
		end

		return Either.left(text)
	end)

	print(words, numbers) --> IArray(a, b) IArray(1, 2)
	```

	Errors with `Bad f result` when `f` returns something that is not an [Either], and errors when
	the value an Either holds is `nil`, which cannot be an element.

	@param f (value: T) -> Either<A, B>
	@return IArray<A> -- The values of the lefts
	@return IArray<B> -- The values of the rights
]=]
function IArray.PartitionMap<T, A, B>(self: IArray<T>, f: (value: T) -> Either.Either<A, B>): (IArray<A>, IArray<B>)
	assert(type(f) == "function", "Bad f")

	local array = self._array
	local lefts: { any } = {}
	local rights: { any } = {}
	local leftCount, rightCount = 0, 0
	for index = 1, self._size do
		local either: any = f(array[index])
		assert(Either.isEither(either), "Bad f result")

		local value = either:Merge()
		if value == nil then
			error("[IArray.PartitionMap] - nil cannot be an element")
		end

		if either:IsLeft() then
			leftCount += 1
			lefts[leftCount] = value
		else
			rightCount += 1
			rights[rightCount] = value
		end
	end

	return wrap(lefts), wrap(rights)
end

--[=[
	Groups the elements by the key that `f` gives each of them. Returns a [HashMap] from every key to
	an IArray of the elements that have it. The keys are in the order in which they were first
	seen, and every group keeps the order of its elements. `f` is called once for each element.

	```lua
	print(IArray.of("apple", "avocado", "banana"):GroupBy(function(word: string)
		return string.sub(word, 1, 1)
	end)) --> HashMap(a -> IArray(apple, avocado), b -> IArray(banana))
	```

	Errors when a key is `nil` or NaN. A key that a different object can be equal to, such as a
	[Tuple] or a `Color3`, is compared with the other such keys one by one, so this takes time
	proportional to the square of the number of different such keys (see [IArray]).

	@param f (value: T) -> K
	@return HashMap<K, IArray<T>>
]=]
function IArray.GroupBy<T, K>(self: IArray<T>, f: (value: T) -> K): HashMap.HashMap<K, IArray<T>>
	assert(type(f) == "function", "Bad f")

	local keys, groups = ScalaArrayOps.groupBy(self._array, f)

	return groupsToMap(keys, groups)
end

--[=[
	Groups the elements by the key that `key` gives each of them, and keeps the result of `f` for
	each element in place of the element. Returns a [HashMap] from every key to an IArray of those
	results. The keys are in the order in which they were first seen, and every group keeps the
	order of the elements. For each element in turn, `key` and then `f` are called once.

	```lua
	print(IArray.of("apple", "avocado", "banana"):GroupMap(function(word: string)
		return string.sub(word, 1, 1)
	end, function(word: string)
		return #word
	end)) --> HashMap(a -> IArray(5, 7), b -> IArray(6))
	```

	Errors when a key is `nil` or NaN, and when `f` returns `nil`. A key that a different object can
	be equal to, such as a [Tuple] or a `Color3`, is compared with the other such keys one by one,
	so this takes time proportional to the square of the number of different such keys (see
	[IArray]).

	@param key (value: T) -> K -- Returns the key of the element
	@param f (value: T) -> U -- Returns what to keep of the element
	@return HashMap<K, IArray<U>>
]=]
function IArray.GroupMap<T, K, U>(self: IArray<T>, key: (value: T) -> K, f: (value: T) -> U): HashMap.HashMap<K, IArray<U>>
	assert(type(key) == "function", "Bad key")
	assert(type(f) == "function", "Bad f")

	local array = self._array
	local positions: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()
	local keys = {}
	local groups = {}
	local count = 0
	for index = 1, self._size do
		local element = array[index]
		local groupKey: any = key(element)
		checkKey(groupKey, "GroupMap")

		local position, isNew = positions:GetOrSet(groupKey, count + 1)
		local value: any = f(element)
		if value == nil then
			error("[IArray.GroupMap] - nil cannot be an element")
		end

		if isNew then
			count = position
			keys[count] = groupKey
			groups[count] = { value }
		else
			table.insert(groups[position], value)
		end
	end

	return groupsToMap(keys, groups)
end

--[=[
	Groups the elements by the key that `key` gives each of them, and combines the results of `f`
	for the elements of a group into one value with `reduce`. Returns a [HashMap] from every key to
	that value, with the keys in the order in which they were first seen.

	```lua
	local totals = IArray.of("apple", "avocado", "banana"):GroupMapReduce(function(word: string)
		return string.sub(word, 1, 1)
	end, function(word: string)
		return #word
	end, function(total: number, length: number)
		return total + length
	end)

	print(totals) --> HashMap(a -> 12, b -> 6)
	```

	For every element in turn, as in Scala, `key` is called once, then `f` once, and then, when the
	key was seen before, `reduce` once with the value the key has so far and the new one. The values
	of a key are therefore combined from the first to the last, as [IArray.Reduce] combines them,
	and `reduce` is not called for a key that has one value. Errors when a key is `nil` or NaN, and
	when `f` or `reduce` returns `nil`, which cannot be a value of a map. A key that a different
	object can be equal to, such as a [Tuple] or a `Color3`, is compared with the other such keys
	one by one, so this takes time proportional to the square of the number of different such keys
	(see [IArray]).

	@param key (value: T) -> K -- Returns the key of the element
	@param f (value: T) -> U -- Returns the value of the element
	@param reduce (accumulator: U, value: U) -> U -- Combines two values of the same key
	@return HashMap<K, U>
]=]
function IArray.GroupMapReduce<T, K, U>(
	self: IArray<T>,
	key: (value: T) -> K,
	f: (value: T) -> U,
	reduce: (accumulator: U, value: U) -> U
): HashMap.HashMap<K, U>
	assert(type(key) == "function", "Bad key")
	assert(type(f) == "function", "Bad f")
	assert(type(reduce) == "function", "Bad reduce")

	local array = self._array
	local positions: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()
	local keys = {}
	local totals = {}
	local count = 0
	for index = 1, self._size do
		local element = array[index]
		local groupKey: any = key(element)
		checkKey(groupKey, "GroupMapReduce")

		local position, isNew = positions:GetOrSet(groupKey, count + 1)
		local value: any = f(element)
		if value == nil then
			error("[IArray.GroupMapReduce] - nil cannot be a value")
		end

		if isNew then
			count = position
			keys[count] = groupKey
			totals[count] = value
		else
			local total: any = reduce(totals[position], value)
			if total == nil then
				error("[IArray.GroupMapReduce] - nil cannot be a value")
			end

			totals[position] = total
		end
	end

	local entries = table.create(count)
	for position = 1, count do
		entries[position] = Tuple.new(keys[position], totals[position])
	end

	return HashMap.from(entries)
end

--[=[
	Splits the IArray into consecutive IArrays of `size` elements. The last one is shorter when the
	elements do not divide evenly.

	```lua
	print(IArray.of(1, 2, 3, 4, 5):Grouped(2)) --> IArray(IArray(1, 2), IArray(3, 4), IArray(5))
	```

	@param size number -- A whole number of at least 1
	@return IArray<IArray<T>>
]=]
function IArray.Grouped<T>(self: IArray<T>, size: number): IArray<IArray<T>>
	assert(isPositiveInteger(size), "Bad size")

	return wrapEach(ScalaArrayOps.grouped(self._array, size))
end

--[=[
	Returns the windows of `size` elements that are seen when sliding over the IArray, moving `step`
	positions each time. The last window is shorter when the IArray ends inside it, and no window
	starts after one that reached the end. An IArray shorter than `size` gives one window holding
	all of it, and an empty IArray gives none.

	```lua
	print(IArray.of(1, 2, 3, 4):Sliding(2)) --> IArray(IArray(1, 2), IArray(2, 3), IArray(3, 4))
	print(IArray.of(1, 2, 3, 4, 5):Sliding(2, 2)) --> IArray(IArray(1, 2), IArray(3, 4), IArray(5))
	```

	@param size number -- A whole number of at least 1
	@param step number? -- A whole number of at least 1. Defaults to 1
	@return IArray<IArray<T>>
]=]
function IArray.Sliding<T>(self: IArray<T>, size: number, step: number?): IArray<IArray<T>>
	assert(isPositiveInteger(size), "Bad size")
	assert(step == nil or isPositiveInteger(step), "Bad step")

	return wrapEach(ScalaArrayOps.sliding(self._array, size, step))
end

--[=[
	Folds from the left like [IArray.FoldLeft], and returns every intermediate result. The result
	starts with `zero` and is one longer than this IArray.

	```lua
	print(IArray.of(1, 2, 3):ScanLeft(0, function(total: number, value: number)
		return total + value
	end)) --> IArray(0, 1, 3, 6)
	```

	Errors when `zero` or a result of `f` is `nil`, because they become elements.

	@param zero U
	@param f (accumulator: U, value: T) -> U
	@return IArray<U>
]=]
function IArray.ScanLeft<T, U>(self: IArray<T>, zero: U, f: (accumulator: U, value: T) -> U): IArray<U>
	assert(type(f) == "function", "Bad f")

	if zero == nil then
		error("[IArray.ScanLeft] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.scanLeft(self._array, zero, f))
end

--[=[
	Folds from the right like [IArray.FoldRight], and returns every intermediate result. The result
	ends with `zero` and is one longer than this IArray.

	```lua
	print(IArray.of(1, 2, 3):ScanRight(0, function(value: number, total: number)
		return value + total
	end)) --> IArray(6, 5, 3, 0)
	```

	Errors when `zero` or a result of `f` is `nil`, because they become elements.

	@param zero U
	@param f (value: T, accumulator: U) -> U
	@return IArray<U>
]=]
function IArray.ScanRight<T, U>(self: IArray<T>, zero: U, f: (value: T, accumulator: U) -> U): IArray<U>
	assert(type(f) == "function", "Bad f")

	if zero == nil then
		error("[IArray.ScanRight] - nil cannot be an element")
	end

	return wrap(ScalaArrayOps.scanRight(self._array, zero, f))
end

--[=[
	Returns every ending of the IArray, from the whole IArray down to the empty one.

	```lua
	print(IArray.of(1, 2):Tails()) --> IArray(IArray(1, 2), IArray(2), IArray())
	```

	:::info
	Scala returns an iterator. Here every ending is made at once, and for `n` elements they hold
	about `n * n / 2` elements together, so this is meant for small IArrays.
	:::

	@return IArray<IArray<T>>
]=]
function IArray.Tails<T>(self: IArray<T>): IArray<IArray<T>>
	return wrapEach(ScalaArrayOps.tails(self._array))
end

--[=[
	Returns every beginning of the IArray, from the whole IArray down to the empty one.

	```lua
	print(IArray.of(1, 2):Inits()) --> IArray(IArray(1, 2), IArray(1), IArray())
	```

	:::info
	Scala returns an iterator. Here every beginning is made at once, and for `n` elements they hold
	about `n * n / 2` elements together, so this is meant for small IArrays.
	:::

	@return IArray<IArray<T>>
]=]
function IArray.Inits<T>(self: IArray<T>): IArray<IArray<T>>
	return wrapEach(ScalaArrayOps.inits(self._array))
end

--[=[
	Returns the elements of this IArray without the elements of an iterable. Each element of `other`
	removes one equal element, the first one, so an element that occurs three times here and once
	in `other` is left twice. NaN is never removed.

	```lua
	print(IArray.of(1, 2, 2, 3):Diff({ 2, 3, 4 })) --> IArray(1, 2)
	```

	An element of this IArray that a different object can be equal to, such as a [Tuple] or a
	`Color3`, is compared with the other such elements one by one, so this takes time proportional
	to the size of both times the number of different such elements in this IArray (see [IArray]).

	@param other IterableOnce<T>
	@return IArray<T>
]=]
function IArray.Diff<T>(self: IArray<T>, other: any): IArray<T>
	return wrap(ScalaArrayOps.diff(self._array, elementsOf(other)))
end

--[=[
	Returns the elements of this IArray that are also in an iterable, in the order of this IArray.
	Each element of `other` keeps one equal element, the first one, so an element that occurs three
	times here and once in `other` is kept once. NaN is never kept.

	```lua
	print(IArray.of(1, 2, 2, 3):Intersect({ 2, 3, 4 })) --> IArray(2, 3)
	```

	An element of this IArray that a different object can be equal to, such as a [Tuple] or a
	`Color3`, is compared with the other such elements one by one, so this takes time proportional
	to the size of both times the number of different such elements in this IArray (see [IArray]).

	@param other IterableOnce<T>
	@return IArray<T>
]=]
function IArray.Intersect<T>(self: IArray<T>, other: any): IArray<T>
	return wrap(ScalaArrayOps.intersect(self._array, elementsOf(other)))
end

--[=[
	Calls `f` with every element, in order, and returns this IArray itself. Use it to look at the
	elements in the middle of a chain of calls.

	```lua
	print(IArray.of(1, 2)
		:TapEach(function(value: number)
			print("saw", value)
		end)
		:Sum())
	--> saw 1
	--> saw 2
	--> 3
	```

	@param f (value: T) -> ()
	@return IArray<T>
]=]
function IArray.TapEach<T>(self: IArray<T>, f: (value: T) -> ()): IArray<T>
	assert(type(f) == "function", "Bad f")

	local array = self._array
	for index = 1, self._size do
		f(array[index])
	end

	return self
end

--[=[
	Returns true when an element equals `element`. `nil` is never an element, so the result for it
	is false.

	```lua
	print(IArray.of(1, 2, 3):Contains(2)) --> true
	print(IArray.of(Tuple.new(1, 2)):Contains(Tuple.new(1, 2))) --> true
	```

	@param element T
	@return boolean
]=]
function IArray.Contains<T>(self: IArray<T>, element: T): boolean
	return ScalaArrayOps.contains(self._array, element)
end

--[=[
	Returns true when at least one element passes the predicate. Stops at the first one that does.

	```lua
	print(IArray.of(1, 2, 3):Exists(function(value: number)
		return value > 2
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function IArray.Exists<T>(self: IArray<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.exists(self._array, predicate)
end

--[=[
	Returns true when every element passes the predicate, which is also the case for an empty
	IArray. Stops at the first element that fails.

	```lua
	print(IArray.of(1, 2, 3):ForAll(function(value: number)
		return value > 0
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function IArray.ForAll<T>(self: IArray<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.forAll(self._array, predicate)
end

--[=[
	Returns the number of elements that pass the predicate.

	```lua
	print(IArray.of(1, 2, 3, 4):Count(function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param predicate (value: T) -> boolean
	@return number
]=]
function IArray.Count<T>(self: IArray<T>, predicate: (value: T) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.count(self._array, predicate)
end

--[=[
	Returns a `Some` holding the first element that passes the predicate, or `None` when none does.

	```lua
	print(IArray.of(1, 2, 3, 4):Find(function(value: number)
		return value % 2 == 0
	end)) --> Some(2)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function IArray.Find<T>(self: IArray<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	return Option.of(ScalaArrayOps.find(self._array, predicate))
end

--[=[
	Returns a `Some` holding the last element that passes the predicate, or `None` when none does.
	The search starts at the end.

	```lua
	print(IArray.of(1, 2, 3, 4):FindLast(function(value: number)
		return value % 2 == 0
	end)) --> Some(4)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function IArray.FindLast<T>(self: IArray<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	return Option.of(ScalaArrayOps.findLast(self._array, predicate))
end

--[=[
	Returns the position of the first element that equals `element`, or `nil` when there is none.
	The search starts at position `from`: one before the start searches everything, and one past
	the end finds nothing.

	```lua
	local letters = IArray.of("a", "b", "a")

	print(letters:IndexOf("a")) --> 1
	print(letters:IndexOf("a", 2)) --> 3
	print(letters:IndexOf("c")) --> nil
	```

	@param element T
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function IArray.IndexOf<T>(self: IArray<T>, element: T, from: number?): number?
	assert(from == nil or isNumber(from), "Bad from")

	return ScalaArrayOps.indexOf(self._array, element, from)
end

--[=[
	Returns the position of the last element that equals `element`, or `nil` when there is none.
	The search goes backwards from position `endIndex`: one past the end searches everything, and
	one before the start finds nothing.

	```lua
	local letters = IArray.of("a", "b", "a")

	print(letters:LastIndexOf("a")) --> 3
	print(letters:LastIndexOf("a", 2)) --> 1
	```

	@param element T
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function IArray.LastIndexOf<T>(self: IArray<T>, element: T, endIndex: number?): number?
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	return ScalaArrayOps.lastIndexOf(self._array, element, endIndex)
end

--[=[
	Returns the position of the first element that passes the predicate, or `nil` when none does.
	The search starts at position `from`: one before the start searches everything, and one past
	the end finds nothing.

	```lua
	print(IArray.of(1, 2, 3, 4):IndexWhere(function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param predicate (value: T) -> boolean
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function IArray.IndexWhere<T>(self: IArray<T>, predicate: (value: T) -> boolean, from: number?): number?
	assert(type(predicate) == "function", "Bad predicate")
	assert(from == nil or isNumber(from), "Bad from")

	return ScalaArrayOps.indexWhere(self._array, predicate, from)
end

--[=[
	Returns the position of the last element that passes the predicate, or `nil` when none does.
	The search goes backwards from position `endIndex`: one past the end searches everything, and
	one before the start finds nothing.

	```lua
	print(IArray.of(1, 2, 3, 4):LastIndexWhere(function(value: number)
		return value % 2 == 0
	end)) --> 4
	```

	@param predicate (value: T) -> boolean
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function IArray.LastIndexWhere<T>(self: IArray<T>, predicate: (value: T) -> boolean, endIndex: number?): number?
	assert(type(predicate) == "function", "Bad predicate")
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	return ScalaArrayOps.lastIndexWhere(self._array, predicate, endIndex)
end

--[=[
	Returns true when the elements, starting at position `offset`, begin with the elements of an
	iterable. Every IArray starts with an empty iterable, at any offset. An offset before the start
	is the start.

	```lua
	local numbers = IArray.of(1, 2, 3)

	print(numbers:StartsWith({ 1, 2 })) --> true
	print(numbers:StartsWith({ 2, 3 }, 2)) --> true
	print(numbers:StartsWith({ 2 })) --> false
	```

	@param other IterableOnce<T>
	@param offset number? -- The position to start comparing at. Defaults to 1
	@return boolean
]=]
function IArray.StartsWith<T>(self: IArray<T>, other: any, offset: number?): boolean
	assert(offset == nil or isNumber(offset), "Bad offset")

	return ScalaArrayOps.startsWith(self._array, elementsOf(other), offset)
end

--[=[
	Returns true when the elements end with the elements of an iterable. Every IArray ends with an
	empty iterable.

	```lua
	print(IArray.of(1, 2, 3):EndsWith({ 2, 3 })) --> true
	print(IArray.of(1, 2, 3):EndsWith({ 1, 2 })) --> false
	```

	@param other IterableOnce<T>
	@return boolean
]=]
function IArray.EndsWith<T>(self: IArray<T>, other: any): boolean
	return ScalaArrayOps.endsWith(self._array, elementsOf(other))
end

--[=[
	Returns true when an iterable holds equal elements in the same order. Unlike `==` this compares
	with any iterable, such as a plain array or another kind of collection.

	```lua
	print(IArray.of(1, 2):SameElements({ 1, 2 })) --> true
	print(IArray.of(1, 2):SameElements(HashSet.of(2, 1))) --> false
	```

	@param other IterableOnce<T>
	@return boolean
]=]
function IArray.SameElements<T>(self: IArray<T>, other: any): boolean
	return ScalaArrayOps.equals(self._array, elementsOf(other))
end

--[=[
	Returns true when an iterable has as many elements as this IArray and the predicate holds for
	every pair of elements at the same position. The predicate is not called when the sizes differ.

	```lua
	print(IArray.of(1, 2, 3):Corresponds({ 2, 4, 6 }, function(x: number, y: number)
		return y == x * 2
	end)) --> true
	```

	@param other IterableOnce<U>
	@param predicate (x: T, y: U) -> boolean
	@return boolean
]=]
function IArray.Corresponds<T, U>(self: IArray<T>, other: any, predicate: (x: T, y: U) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.corresponds(self._array, elementsOf(other), predicate)
end

--[=[
	Finds the first element the partial function is defined for, and returns a `Some` holding its
	result for that element, or `None` when it is defined for no element.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(IArray.of(1, 3, 4, 6):CollectFirst(half)) --> Some(2)
	print(IArray.of(1, 3):CollectFirst(half)) --> None
	```

	@param partialFunction PartialFunction<T, U>
	@return Option<U>
]=]
function IArray.CollectFirst<T, U>(self: IArray<T>, partialFunction: PartialFunction.PartialFunction<T, U>): Option.Option<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	local found, result = ScalaArrayOps.collectFirst(self._array, partialFunction)
	if found then
		return Option.some(result :: any)
	end

	return Option.none()
end

--[=[
	Combines the elements into one value, from the first to the last. `f` receives the value so far,
	which starts as `zero`, and the next element, and returns the new value so far.

	```lua
	print(IArray.of("a", "b", "c"):FoldLeft("", function(text: string, letter: string)
		return text .. letter
	end)) --> abc
	```

	@param zero U -- The value to start with, which is the result for an empty IArray
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function IArray.FoldLeft<T, U>(self: IArray<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	assert(type(f) == "function", "Bad f")

	return (ScalaArrayOps.foldLeft(self._array, zero, f))
end

--[=[
	Combines the elements into one value, from the last to the first. `f` receives the next element
	and the value so far, which starts as `zero`, and returns the new value so far.

	```lua
	print(IArray.of("a", "b", "c"):FoldRight("", function(letter: string, text: string)
		return text .. letter
	end)) --> cba
	```

	@param zero U -- The value to start with, which is the result for an empty IArray
	@param f (value: T, accumulator: U) -> U
	@return U
]=]
function IArray.FoldRight<T, U>(self: IArray<T>, zero: U, f: (value: T, accumulator: U) -> U): U
	assert(type(f) == "function", "Bad f")

	return (ScalaArrayOps.foldRight(self._array, zero, f))
end

--[=[
	The same as [IArray.FoldLeft]. In Scala `fold` may combine the elements in any order, and here
	the order is always from the first to the last.

	```lua
	print(IArray.of(1, 2, 3):Fold(10, function(total: number, value: number)
		return total + value
	end)) --> 16
	```

	@param zero U -- The value to start with, which is the result for an empty IArray
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function IArray.Fold<T, U>(self: IArray<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	return IArray.FoldLeft(self, zero, f)
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. This is the same as [IArray.ReduceLeft]. Errors when the IArray is empty: use
	[IArray.ReduceOption] or [IArray.FoldLeft] when it may be.

	```lua
	print(IArray.of(1, 2, 3):Reduce(function(total: number, value: number)
		return total + value
	end)) --> 6
	IArray.empty():Reduce(function(total: number, value: number)
		return total + value
	end) --> error: [IArray.Reduce] - empty collection
	```

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function IArray.Reduce<T>(self: IArray<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[IArray.Reduce] - empty collection")
	end

	return (ScalaArrayOps.reduceLeft(self._array, f))
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. `f` is not called for an IArray of one element. Errors when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):ReduceLeft(function(result: number, value: number)
		return result - value
	end)) --> -4
	```

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function IArray.ReduceLeft<T>(self: IArray<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[IArray.ReduceLeft] - empty collection")
	end

	return (ScalaArrayOps.reduceLeft(self._array, f))
end

--[=[
	Combines the elements into one value, from the last to the first, starting with the last
	element. `f` receives the next element and the value so far. Errors when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):ReduceRight(function(value: number, result: number)
		return value - result
	end)) --> 2
	```

	@param f (value: T, accumulator: T) -> T
	@return T
]=]
function IArray.ReduceRight<T>(self: IArray<T>, f: (value: T, accumulator: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[IArray.ReduceRight] - empty collection")
	end

	return (ScalaArrayOps.reduceRight(self._array, f))
end

--[=[
	Combines the elements like [IArray.Reduce], and returns the result in a `Some`, or `None` when
	the IArray is empty.

	```lua
	print(IArray.of(1, 5, 3):ReduceOption(math.max)) --> Some(5)
	print(IArray.empty():ReduceOption(math.max)) --> None
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function IArray.ReduceOption<T>(self: IArray<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.reduceLeft(self._array, f))
end

--[=[
	Combines the elements like [IArray.ReduceLeft], and returns the result in a `Some`, or `None`
	when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):ReduceLeftOption(function(result: number, value: number)
		return result - value
	end)) --> Some(-4)
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function IArray.ReduceLeftOption<T>(self: IArray<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.reduceLeft(self._array, f))
end

--[=[
	Combines the elements like [IArray.ReduceRight], and returns the result in a `Some`, or `None`
	when the IArray is empty.

	```lua
	print(IArray.of(1, 2, 3):ReduceRightOption(function(value: number, result: number)
		return value - result
	end)) --> Some(2)
	```

	@param f (value: T, accumulator: T) -> T
	@return Option<T>
]=]
function IArray.ReduceRightOption<T>(self: IArray<T>, f: (value: T, accumulator: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.reduceRight(self._array, f))
end

--[=[
	Returns the sum of an IArray of numbers, which is 0 for an empty IArray.

	```lua
	print(IArray.of(1, 2, 3):Sum()) --> 6
	```

	@return number
]=]
function IArray.Sum(self: IArray<number>): number
	return ScalaArrayOps.sum(self._array)
end

--[=[
	Returns the product of an IArray of numbers, which is 1 for an empty IArray.

	```lua
	print(IArray.of(2, 3, 4):Product()) --> 24
	```

	@return number
]=]
function IArray.Product(self: IArray<number>): number
	return ScalaArrayOps.product(self._array)
end

--[=[
	Returns the smallest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the smallest the first of them is returned. Errors when the
	IArray is empty.

	```lua
	print(IArray.of(3, 1, 2):Min()) --> 1
	print(IArray.of("pear", "fig", "apple"):Min(Ordering.by(function(word: string)
		return #word
	end))) --> fig
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function IArray.Min<T>(self: IArray<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[IArray.Min] - empty collection")
	end

	return ScalaArrayOps.min(self._array, comparing(ordering))
end

--[=[
	Returns the largest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the largest the first of them is returned. Errors when the
	IArray is empty.

	```lua
	print(IArray.of(3, 1, 2):Max()) --> 3
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function IArray.Max<T>(self: IArray<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[IArray.Max] - empty collection")
	end

	return ScalaArrayOps.max(self._array, comparing(ordering))
end

--[=[
	Returns the element for which `f` gives the smallest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	smallest result the first of them is returned. `f` is called once for each element. Errors when
	the IArray is empty.

	```lua
	print(IArray.of("pear", "fig", "apple"):MinBy(function(word: string)
		return #word
	end)) --> fig
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function IArray.MinBy<T, U>(self: IArray<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[IArray.MinBy] - empty collection")
	end

	return ScalaArrayOps.minBy(self._array, f, comparing(ordering))
end

--[=[
	Returns the element for which `f` gives the largest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	largest result the first of them is returned. `f` is called once for each element. Errors when
	the IArray is empty.

	```lua
	print(IArray.of("pear", "fig", "apple"):MaxBy(function(word: string)
		return #word
	end)) --> apple
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function IArray.MaxBy<T, U>(self: IArray<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[IArray.MaxBy] - empty collection")
	end

	return ScalaArrayOps.maxBy(self._array, f, comparing(ordering))
end

--[=[
	Returns a `Some` holding the smallest element, like [IArray.Min], or `None` when the IArray is
	empty.

	```lua
	print(IArray.of(3, 1, 2):MinOption()) --> Some(1)
	print(IArray.empty():MinOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function IArray.MinOption<T>(self: IArray<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.min(self._array, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the largest element, like [IArray.Max], or `None` when the IArray is
	empty.

	```lua
	print(IArray.of(3, 1, 2):MaxOption()) --> Some(3)
	print(IArray.empty():MaxOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function IArray.MaxOption<T>(self: IArray<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.max(self._array, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the element for which `f` gives the smallest result, like
	[IArray.MinBy], or `None` when the IArray is empty.

	```lua
	print(IArray.of("pear", "fig"):MinByOption(function(word: string)
		return #word
	end)) --> Some(fig)
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function IArray.MinByOption<T, U>(self: IArray<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): Option.Option<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.minBy(self._array, f, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the element for which `f` gives the largest result, like
	[IArray.MaxBy], or `None` when the IArray is empty.

	```lua
	print(IArray.of("pear", "fig"):MaxByOption(function(word: string)
		return #word
	end)) --> Some(pear)
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function IArray.MaxByOption<T, U>(self: IArray<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): Option.Option<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.maxBy(self._array, f, comparing(ordering)))
end

--[=[
	Calls `f` with every element, in order.

	```lua
	IArray.of("a", "b"):ForEach(print)
	--> a
	--> b
	```

	@param f (value: T) -> ()
]=]
function IArray.ForEach<T>(self: IArray<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local array = self._array
	for index = 1, self._size do
		f(array[index])
	end
end

--[=[
	Joins the elements into a string. Without arguments nothing goes between them. One argument is
	the separator. With more arguments they are what goes before the first element, the separator,
	and what goes after the last element, as in Scala's `mkString(start, sep, end)`, and one that is
	left out is the empty string.

	```lua
	local numbers = IArray.of(1, 2, 3)

	print(numbers:MkString()) --> 123
	print(numbers:MkString(", ")) --> 1, 2, 3
	print(numbers:MkString("[", ", ", "]")) --> [1, 2, 3]
	```

	@param startOrSeparator string? -- The separator, or what goes before the first element when more arguments follow
	@param separator string? -- What goes between the elements
	@param finish string? -- What goes after the last element
	@return string
]=]
function IArray.MkString<T>(self: IArray<T>, startOrSeparator: string?, separator: string?, finish: string?): string
	assert(startOrSeparator == nil or type(startOrSeparator) == "string", "Bad startOrSeparator")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(finish == nil or type(finish) == "string", "Bad finish")

	if separator == nil and finish == nil then
		return ScalaArrayOps.mkString(self._array, startOrSeparator)
	end

	return ScalaArrayOps.mkString(self._array, separator, startOrSeparator, finish)
end

--[=[
	Returns a new array of the elements, in order. The array is a copy, so changing it does not
	change the IArray, and every call returns another one.

	```lua
	local numbers = IArray.of(1, 2, 3)
	local array = numbers:ToArray()
	table.insert(array, 4)

	print(table.concat(array, ", ")) --> 1, 2, 3, 4
	print(numbers) --> IArray(1, 2, 3)
	```

	@return { T }
]=]
function IArray.ToArray<T>(self: IArray<T>): { T }
	return table.clone(self._array)
end

--[=[
	Returns a [HashSet] of the elements. Of several equal elements the first is kept.

	```lua
	print(IArray.of("b", "a", "b"):ToSet()) --> HashSet(b, a)
	```

	Errors when an element is NaN, which a set cannot hold. An element that a different object can
	be equal to, such as a [Tuple] or a `Color3`, is compared with the other such elements one by
	one, so this takes time proportional to the square of the number of different such elements
	(see [HashSet]).

	@return HashSet<T>
]=]
function IArray.ToSet<T>(self: IArray<T>): HashSet.HashSet<T>
	return HashSet.from(self._array)
end

--[=[
	Returns a [HashMap] of an IArray of [Tuple]s of a key and a value. Of several entries with
	the same key the position of the first and the value of the last are kept.

	```lua
	print(IArray.of(Tuple.new("a", 1), Tuple.new("b", 2)):ToMap()) --> HashMap(a -> 1, b -> 2)
	IArray.of(1, 2):ToMap() --> error: [IArray.ToMap] - expected a Tuple of 2, got 1
	```

	Errors when an element is not a tuple of two, when a key is `nil` or NaN, and when a value is
	`nil`. A key that a different object can be equal to, such as a [Tuple] or a `Color3`, is
	compared with the other such keys one by one, so this takes time proportional to the square of
	the number of different such keys (see [HashMap]).

	@return HashMap<K, V>
]=]
function IArray.ToMap<K, V>(self: IArray<Tuple.Tuple<K, V>>): HashMap.HashMap<K, V>
	local array = self._array
	for index = 1, self._size do
		local entry: any = array[index]
		if not Tuple.isTuple(entry) or entry.n ~= 2 then
			error(string.format("[IArray.ToMap] - expected a Tuple of 2, got %s", ScalaRunTime.stringOf(entry)))
		end
	end

	return HashMap.from(array)
end

--[=[
	Converts the IArray into another collection by handing it to the collection's `from`:
	`iarray:To(HashSet)` is a set of the elements. This is Scala's `to`.

	```lua
	print(IArray.of(1, 2, 1):To(HashSet)) --> HashSet(1, 2)
	print(IArray.of(Tuple.new("a", 1)):To(HashMap)) --> HashMap(a -> 1)
	```

	@param factory { from: (source: IArray<T>) -> C } -- A collection class, such as [HashSet]
	@return C
]=]
function IArray.To<T, C>(self: IArray<T>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function IArray.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. Without this an IArray that holds NaN
	-- would not be equal to itself.
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= IArray then
		return false
	end

	local size = self._size
	if size ~= other._size then
		return false
	end

	local array, otherArray = self._array, other._array
	for index = 1, size do
		if array[index] ~= otherArray[index] then
			return false
		end
	end

	return true
end

function IArray.__tostring(self: any): string
	return ScalaArrayOps.mkString(self._array, ", ", "IArray(", ")")
end

function IArray.__len(self: any): number
	return self._size
end

function IArray.__iter(self: any): () -> (number?, any)
	local array = self._array
	local size = self._size
	local index = 0

	return function()
		if index >= size then
			return nil, nil
		end

		index += 1
		return index, array[index]
	end
end

return IArray
