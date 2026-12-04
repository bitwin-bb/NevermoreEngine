--!strict
--[=[
	An immutable linked list: a sequence that is cheap to grow and to take apart at the front. Use
	it for a sequence that is built one element at a time, read from the start, or kept in several
	versions at once, such as a history, a stack of states or a path that branches. Adding an
	element in front of a list returns a new list that reuses every cell of the old one.

	https://www.scala-lang.org/api/current/scala/collection/immutable/List.html

	```lua
	local scores = List.of(12, 7, 31, 7, 18)

	local podium = scores:Distinct():Sorted(Ordering.natural():Reverse()):Take(3)

	print(podium) --> List(31, 18, 12)
	print(podium:MkString(" > ")) --> 31 > 18 > 12
	print(scores:Count(function(score: number)
		return score >= 10
	end)) --> 3
	```

	Lists are immutable. A method that adds, changes or removes elements leaves the list it was
	called on unchanged and returns another list. Lists compare by value: two lists are `==` when
	they hold equal elements in the same order. Elements are compared with `==`, so lists of
	[Tuple]s, [Option]s or other lists compare by their contents. A list is also always equal to
	itself, even when it holds NaN, as it is in Scala, and so is a tail that two lists share: the
	comparison stops there without reading the elements of that tail.

	The pairs that [List.Zip], [List.ZipWithIndex] and similar methods return are Nevermore
	[Tuple]s, which can be written to. Treat them as read-only, as Scala's tuples are: writing to
	one changes every list that holds it.

	A list is made of cells, and lists share them. [List.Prepended] and [List.cons] put one cell in
	front of a list and keep the whole list as the rest. [List.Tail], [List.Drop],
	[List.DropWhile] and [List.TakeRight] return a part of the list itself, and
	[List.PrependedAll], [List.Updated] and [List.Patch] keep the part after the elements they
	change. Nothing that is kept is copied, so many versions of a list cost little.

	```lua
	local saved = List.of("place block", "paint wall")
	local edited = saved:Prepended("remove door")

	print(edited) --> List(remove door, place block, paint wall)
	print(rawequal(edited:Tail(), saved)) --> true
	```

	A generic `for` loop yields the position and the value of every element, and `#list` is the
	number of elements.

	```lua
	for index, fruit in List.of("apple", "pear") do
		print(index, fruit)
	end
	--> 1 apple
	--> 2 pear
	```

	:::info
	Positions are 1-based: `list:Apply(1)` is the first element, [List.ZipWithIndex] counts from 1,
	and [List.Slice] includes both of its ends, as `string.sub` does. A search that finds nothing,
	such as [List.IndexOf], returns `nil` where Scala returns `-1`. Methods that return two lists in
	Scala, such as [List.Partition] and [List.SplitAt], return two values.
	:::

	:::info
	Scala's operators are methods here: `head :: tail` is [List.cons], `+:` is [List.Prepended],
	`:+` is [List.Appended], `++` is [List.Concat], `:::` and `++:` are [List.PrependedAll], and
	`list(index)` is [List.Apply]. Scala's `Nil` is [List.empty]. Convert a list to another
	collection with [List.To], as in `list:To(HashSet)`, and any collection or plain array to a
	list with [List.from].
	:::

	:::warning
	A list cannot hold `nil`. Giving `nil` as an element, or returning `nil` from a function that
	makes elements, such as the one given to [List.Map], is an error. Use an [Option] for a value
	that may be missing.
	:::

	:::tip
	[List.Prepended], [List.Head], [List.Tail], [List.Size] and [List.IsEmpty] take constant time.
	[List.Apply], [List.Last] and [List.Appended] walk the list, and take time proportional to the
	position or the size, so build a list by adding to the front and reversing it at the end, or
	in one go with [List.from], [List.tabulate] or [List.Map]. Use an [IArray] when elements are
	read by position. Every method walks the list with a loop, so a list of any length works.
	Most methods take time proportional to the size of what they read and return. The exceptions
	are [List.Sorted], [List.SortBy] and [List.SortWith], which make in the order of `n log n`
	comparisons, and the methods of the warning below.
	:::

	:::warning
	[List.Distinct], [List.DistinctBy], [List.Diff], [List.Intersect], [List.GroupBy],
	[List.GroupMap], [List.GroupMapReduce], [List.ToSet] and [List.ToMap] remember the elements or
	keys they have seen in a [ScalaKeyIndex]. An element or key that a different object can be
	equal to (a [Tuple], an [Option], an instance of a case class, a collection, or a Roblox
	datatype such as a `Color3` or a `Vector2`) is found by comparing it with the other such values
	one by one, so these methods take time proportional to the square of the number of different
	such values: removing the duplicates of a few thousand tuples takes seconds. Numbers, strings,
	booleans, `Vector3`s and instances are found at once, so when a value object can be described
	by a string or a number, compare by that instead, with [List.DistinctBy] or the key of
	[List.GroupBy].
	:::

	@class List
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

local List = {}
List.ClassName = "List"
List.__index = List

export type List<T> = typeof(setmetatable(
	{} :: {
		_head: T,
		-- The rest of the list, a List<T>. Typed any because a type that refers to itself is
		-- printed in full in every type error that mentions a list.
		_tail: any,
		_size: number,
	},
	{} :: typeof({
		__index = List,
		__iter = (nil :: any) :: (self: any) -> () -> (number?, any),
	})
))

-- The empty list, which every list ends with. Its head and tail are never read.
local NIL: List<any> = table.freeze(setmetatable({
	_head = nil :: any,
	_tail = nil :: any,
	_size = 0,
}, List)) :: any

local FALLBACK = table.freeze({})

local function returnFallback(): any
	return FALLBACK
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

-- A count of elements to make, which cannot be infinite. Minus infinity is below 1, which makes none.
local function isCount(value: any): boolean
	return isNumber(value) and value ~= math.huge
end

local function isFinite(value: any): boolean
	return isNumber(value) and value ~= math.huge and value ~= -math.huge
end

-- A whole number of at least 1. Infinity is not one: its remainder is NaN.
local function isPositiveInteger(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

-- Whether a number is the position of an element of a list of `size` elements
local function isPosition(index: number, size: number): boolean
	return index >= 1 and index <= size and index % 1 == 0
end

local function cons<T>(head: T, tail: List<T>): List<T>
	return table.freeze(setmetatable({
		_head = head,
		_tail = tail,
		_size = tail._size + 1,
	}, List)) :: any
end

-- Puts the first `count` elements of an array in front of `tail`, building from the last element
-- to the first, so the cells of `tail` are kept as they are.
local function prepend<T>(array: { T }, count: number, tail: List<T>): List<T>
	local list = tail
	for index = count, 1, -1 do
		list = cons(array[index], list)
	end

	return list
end

local function fromArray<T>(array: { T }): List<T>
	return prepend(array, #array, NIL)
end

-- Returns a new array of the first `count` elements, where 0 <= count <= size
local function headsOf<T>(list: List<T>, count: number): { T }
	local array = table.create(count)
	local node: any = list
	for index = 1, count do
		array[index] = node._head
		node = node._tail
	end

	return array
end

local function toArray<T>(list: List<T>): { T }
	return headsOf(list, list._size)
end

-- Returns the cell after the first `count` cells, where 0 <= count <= size. The result is a part
-- of the list, not a copy.
local function dropCells<T>(list: List<T>, count: number): List<T>
	local node: any = list
	for _ = 1, count do
		node = node._tail
	end

	return node
end

-- Returns a new list of the first `count` elements, where 0 <= count <= size
local function takeCells<T>(list: List<T>, count: number): List<T>
	return prepend(headsOf(list, count), count, NIL)
end

-- Rounds a count down and clamps it to 0..size
local function clampCount(n: number, size: number): number
	return math.clamp(math.floor(n), 0, size)
end

local function comparing<T>(ordering: Ordering.Ordering<T>?): (a: T, b: T) -> number
	local resolved: Ordering.Ordering<T> = ordering or Ordering.natural() :: any

	return function(a: T, b: T): number
		return resolved:Compare(a, b)
	end
end

local function checkKey(key: any, method: string): ()
	if key == nil then
		error(string.format("[List.%s] - nil cannot be a key", method))
	end

	-- NaN is not equal to itself, and neither is a Tuple that holds it
	if key ~= key then
		error(string.format("[List.%s] - NaN cannot be a key", method))
	end
end

local function expectPair(element: any, method: string): ()
	if not Tuple.isTuple(element) or element.n ~= 2 then
		error(string.format("[List.%s] - expected a Tuple of 2, got %s", method, ScalaRunTime.stringOf(element)))
	end
end

-- Returns a list of lists, one for every array, in order
local function listOfArrays(arrays: { { any } }): List<List<any>>
	local count = #arrays
	local lists = table.create(count)
	for index = 1, count do
		lists[index] = fromArray(arrays[index])
	end

	return prepend(lists, count, NIL)
end

--[[
	The folds and searches below work on a list that is not empty, and compare exactly the values
	that the ScalaArrayOps function of the same name compares, in the same order, so that a list
	and an array give the same result for any ordering.
]]
local function reduceLeft<T>(list: List<T>, f: (accumulator: T, value: T) -> T): T
	local accumulator = list._head
	local node: any = list._tail
	for _ = 2, list._size do
		accumulator = f(accumulator, node._head)
		node = node._tail
	end

	return accumulator
end

local function minimum<T>(list: List<T>, compare: (a: T, b: T) -> number): T
	local best = list._head
	local node: any = list._tail
	for _ = 2, list._size do
		local candidate = node._head
		if compare(best, candidate) > 0 then
			best = candidate
		end

		node = node._tail
	end

	return best
end

local function maximum<T>(list: List<T>, compare: (a: T, b: T) -> number): T
	local best = list._head
	local node: any = list._tail
	for _ = 2, list._size do
		local candidate = node._head
		if compare(best, candidate) < 0 then
			best = candidate
		end

		node = node._tail
	end

	return best
end

local function minimumBy<T, U>(list: List<T>, f: (value: T) -> U, compare: (a: U, b: U) -> number): T
	local best = list._head
	local bestKey = f(best)
	local node: any = list._tail
	for _ = 2, list._size do
		local candidate = node._head
		local candidateKey = f(candidate)
		if compare(candidateKey, bestKey) < 0 then
			best = candidate
			bestKey = candidateKey
		end

		node = node._tail
	end

	return best
end

local function maximumBy<T, U>(list: List<T>, f: (value: T) -> U, compare: (a: U, b: U) -> number): T
	local best = list._head
	local bestKey = f(best)
	local node: any = list._tail
	for _ = 2, list._size do
		local candidate = node._head
		local candidateKey = f(candidate)
		if compare(candidateKey, bestKey) > 0 then
			best = candidate
			bestKey = candidateKey
		end

		node = node._tail
	end

	return best
end

--[=[
	Constructs a list of the values given, in order.

	```lua
	print(List.of(1, 2, 3)) --> List(1, 2, 3)
	print(List.of()) --> List()
	```

	Errors when a value is `nil`.

	@param ... T -- The elements
	@return List<T>
]=]
function List.of<T>(...: T): List<T>
	local count = select("#", ...)
	local elements = { ... }
	for index = 1, count do
		if elements[index] == nil then
			error("[List.of] - nil cannot be an element")
		end
	end

	return prepend(elements, count, NIL)
end

--[=[
	Returns the empty list, which is Scala's `Nil`. There is one empty list: every call returns the
	same object, and so does every method whose result is empty.

	```lua
	print(List.empty()) --> List()
	print(rawequal(List.of(1):Tail(), List.empty())) --> true
	```

	@return List<T>
]=]
function List.empty<T>(): List<T>
	return NIL
end

--[=[
	Constructs a list of the elements of any iterable: a plain array, or any collection of this
	package or an [Option] (see [ScalaArrayOps.isIterable]). A list is returned as it is.

	```lua
	print(List.from({ "a", "b" })) --> List(a, b)
	print(List.from(Option.some(1))) --> List(1)
	print(List.from(HashMap.of("a", 1))) --> List((a, 1))
	```

	The source is only read, so changing the array afterwards does not change the list. Errors when
	the source is not iterable, and when it is an array with a `nil` in it.

	@param source IterableOnce<T>
	@return List<T>
]=]
function List.from<T>(source: any): List<T>
	-- Not isList, which is also true for the class table: only a real list may be handed back
	if getmetatable(source) == List then
		return source
	end

	return fromArray(ScalaArrayOps.copyOf(source))
end

--[=[
	Constructs a list that holds `element` `count` times. A count below 1 gives the empty list, and
	a fraction is rounded down.

	```lua
	print(List.fill(3, "x")) --> List(x, x, x)
	print(List.fill(0, "x")) --> List()
	```

	Errors when the count is NaN or `math.huge`, and when the element is `nil`, also when the count
	is 0.

	:::info
	Scala's `fill` takes the element by name, and computes it again for every position. Here the
	element is a value, and every position holds that same value. Use [List.tabulate] to compute a
	value for each position.
	:::

	@param count number
	@param element T
	@return List<T>
]=]
function List.fill<T>(count: number, element: T): List<T>
	assert(isCount(count), "Bad count")

	if element == nil then
		error("[List.fill] - nil cannot be an element")
	end

	local list = NIL
	for _ = 1, math.floor(count) do
		list = cons(element, list)
	end

	return list
end

--[=[
	Constructs a list of `count` elements, where the element at each position is what `f` returns
	for that position. `f` is called with 1, 2, and so on up to `count`, in that order.

	```lua
	print(List.tabulate(4, function(index: number)
		return index * index
	end)) --> List(1, 4, 9, 16)
	```

	A count below 1 gives the empty list, and a fraction is rounded down. Errors when the count is
	NaN or `math.huge`, and when `f` returns `nil`.

	@param count number
	@param f (index: number) -> T
	@return List<T>
]=]
function List.tabulate<T>(count: number, f: (index: number) -> T): List<T>
	assert(isCount(count), "Bad count")
	assert(type(f) == "function", "Bad f")

	local size = math.max(math.floor(count), 0)
	local elements = table.create(size)
	for index = 1, size do
		local element = f(index)
		if element == nil then
			error("[List.tabulate] - nil cannot be an element")
		end

		elements[index] = element
	end

	return prepend(elements, size, NIL)
end

--[=[
	Constructs a list of numbers from `start` up to `stop`, counting by `step`, where `stop` itself
	is left out. A negative step counts down, and the list then stops before it reaches `stop` from
	above.

	```lua
	print(List.range(1, 5)) --> List(1, 2, 3, 4)
	print(List.range(0, 10, 3)) --> List(0, 3, 6, 9)
	print(List.range(5, 0, -2)) --> List(5, 3, 1)
	print(List.range(0, 1, 0.25)) --> List(0, 0.25, 0.5, 0.75)
	```

	Element `i`, counting from 0, is `start + i * step`, so a fractional step does not drift. A
	step that counts away from `stop` gives the empty list. Errors when any of the three is not a
	finite number, and when the step is 0.

	:::info
	As in Scala's `List.range`, `stop` is not included. For a sequence of whole numbers that can
	include its end, and that does not hold its elements, use [Range].
	:::

	@param start number
	@param stop number -- The first number that is not included
	@param step number? -- Defaults to 1
	@return List<number>
]=]
function List.range(start: number, stop: number, step: number?): List<number>
	assert(isFinite(start), "Bad start")
	assert(isFinite(stop), "Bad stop")
	assert(step == nil or (isFinite(step) and step ~= 0), "Bad step")

	local increment: number = step or 1
	local count = 0
	if increment > 0 then
		while start + count * increment < stop do
			count += 1
		end
	else
		while start + count * increment > stop do
			count += 1
		end
	end

	local list = NIL
	for index = count - 1, 0, -1 do
		list = cons(start + index * increment, list)
	end

	return list
end

--[=[
	Constructs a list of `length` elements that starts with `start`, where every next element is
	what `f` returns for the one before it. `f` is called `length - 1` times.

	```lua
	print(List.iterate(1, 5, function(value: number)
		return value * 2
	end)) --> List(1, 2, 4, 8, 16)
	```

	A length below 1 gives the empty list, and a fraction is rounded down. Errors when the length is
	NaN or `math.huge`, when `start` is `nil`, also when the length is 0, and when `f` returns `nil`.

	@param start T
	@param length number
	@param f (value: T) -> T
	@return List<T>
]=]
function List.iterate<T>(start: T, length: number, f: (value: T) -> T): List<T>
	assert(isCount(length), "Bad length")
	assert(type(f) == "function", "Bad f")

	if start == nil then
		error("[List.iterate] - nil cannot be an element")
	end

	local size = math.max(math.floor(length), 0)
	local elements = table.create(size)
	local value = start
	for index = 1, size do
		if index > 1 then
			value = f(value)
			if value == nil then
				error("[List.iterate] - nil cannot be an element")
			end
		end

		elements[index] = value
	end

	return prepend(elements, size, NIL)
end

--[=[
	Constructs a list by calling `f` with a state, starting with `initial`, until it returns `nil`.
	Each call returns the next element and the state for the next call.

	```lua
	local countdown = List.unfold(3, function(state: number)
		if state == 0 then
			return nil, nil
		end

		return state, state - 1
	end)

	print(countdown) --> List(3, 2, 1)
	```

	The state may be any value, `nil` included: only the first result decides whether the list goes
	on. This does not return for a function that never returns `nil`.

	@param initial S
	@param f (state: S) -> (T?, S?) -- Returns the next element and the next state, or `nil` to stop
	@return List<T>
]=]
function List.unfold<T, S>(initial: S, f: (state: S) -> (T?, S?)): List<T>
	assert(type(f) == "function", "Bad f")

	local elements = {}
	local count = 0
	local state: any = initial
	while true do
		local element, nextState = f(state)
		if element == nil then
			break
		end

		count += 1
		elements[count] = element
		state = nextState
	end

	return prepend(elements, count, NIL)
end

--[=[
	Constructs a list of the elements of every iterable given, one after the other.

	```lua
	print(List.concat({ 1, 2 }, List.of(3), Option.some(4))) --> List(1, 2, 3, 4)
	print(List.concat()) --> List()
	```

	Errors when an argument is not iterable, or is an array with a `nil` in it.

	@param ... IterableOnce<T>
	@return List<T>
]=]
function List.concat<T>(...: any): List<T>
	local count = select("#", ...)
	local sources = { ... }

	-- Every source is read before the list is built, so a bad one errors before any work is done
	local arrays = table.create(count)
	for index = 1, count do
		arrays[index] = ScalaArrayOps.toArray(sources[index])
	end

	local list = NIL
	for index = count, 1, -1 do
		local array = arrays[index]
		list = prepend(array, #array, list)
	end

	return list
end

--[=[
	Constructs a list of `head` followed by the elements of `tail`. The new list is one cell in
	front of `tail`, which it keeps as its rest. This is Scala's `head :: tail`.

	```lua
	local tail = List.of(2, 3)
	local list = List.cons(1, tail)

	print(list) --> List(1, 2, 3)
	print(rawequal(list:Tail(), tail)) --> true
	```

	Errors when `head` is `nil`.

	@param head T
	@param tail List<T>
	@return List<T>
]=]
function List.cons<T>(head: T, tail: List<T>): List<T>
	-- The new cell shares the tail's cells, so the tail has to be a real list of this module
	assert(getmetatable(tail) == List, "Bad tail")

	if head == nil then
		error("[List.cons] - nil cannot be an element")
	end

	return cons(head, tail)
end

--[=[
	Returns whether a value is a list.

	```lua
	print(List.isList(List.of(1))) --> true
	print(List.isList({ 1 })) --> false
	```

	@param value any
	@return boolean
]=]
function List.isList(value: any): boolean
	return DuckTypeUtils.isImplementation(List, value)
end

--[=[
	Returns the element at a position. The first element is at position 1. This is Scala's
	`list(index)`.

	```lua
	local list = List.of("a", "b", "c")

	print(list:Apply(2)) --> b
	list:Apply(4) --> error: [List.Apply] - index out of bounds: 4
	```

	Errors when there is no element at the position: a position below 1 or past the end, a
	fraction, NaN or an infinity. The list is walked from the start, so this takes time
	proportional to the position.

	@param index number
	@return T
]=]
function List.Apply<T>(self: List<T>, index: number): T
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, self._size) then
		error(string.format("[List.Apply] - index out of bounds: %s", tostring(index)))
	end

	return dropCells(self, index - 1)._head
end

--[=[
	Returns a `Some` holding the element at a position, or `None` when there is no element there.
	It never errors for a number.

	```lua
	local list = List.of("a", "b")

	print(list:Lift(1)) --> Some(a)
	print(list:Lift(3)) --> None
	```

	@param index number
	@return Option<T>
]=]
function List.Lift<T>(self: List<T>, index: number): Option.Option<T>
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, self._size) then
		return Option.none()
	end

	return Option.some(dropCells(self, index - 1)._head)
end

--[=[
	Returns true when there is an element at a position, which is a whole number from 1 to the
	size.

	```lua
	local list = List.of("a", "b")

	print(list:IsDefinedAt(2)) --> true
	print(list:IsDefinedAt(0)) --> false
	```

	@param index number
	@return boolean
]=]
function List.IsDefinedAt<T>(self: List<T>, index: number): boolean
	assert(type(index) == "number", "Bad index")

	return isPosition(index, self._size)
end

--[=[
	Returns the first element. Errors when the list is empty.

	```lua
	print(List.of(1, 2):Head()) --> 1
	List.empty():Head() --> error: [List.Head] - head of empty list
	```

	@return T
]=]
function List.Head<T>(self: List<T>): T
	if self._size == 0 then
		error("[List.Head] - head of empty list")
	end

	return self._head
end

--[=[
	Returns a `Some` holding the first element, or `None` when the list is empty.

	```lua
	print(List.of(1, 2):HeadOption()) --> Some(1)
	print(List.empty():HeadOption()) --> None
	```

	@return Option<T>
]=]
function List.HeadOption<T>(self: List<T>): Option.Option<T>
	if self._size == 0 then
		return Option.none()
	end

	return Option.some(self._head)
end

--[=[
	Returns the last element. Errors when the list is empty. The list is walked to its end, so this
	takes time proportional to its size.

	```lua
	print(List.of(1, 2):Last()) --> 2
	List.empty():Last() --> error: [List.Last] - last of empty list
	```

	@return T
]=]
function List.Last<T>(self: List<T>): T
	local size = self._size
	if size == 0 then
		error("[List.Last] - last of empty list")
	end

	return dropCells(self, size - 1)._head
end

--[=[
	Returns a `Some` holding the last element, or `None` when the list is empty.

	```lua
	print(List.of(1, 2):LastOption()) --> Some(2)
	print(List.empty():LastOption()) --> None
	```

	@return Option<T>
]=]
function List.LastOption<T>(self: List<T>): Option.Option<T>
	local size = self._size
	if size == 0 then
		return Option.none()
	end

	return Option.some(dropCells(self, size - 1)._head)
end

--[=[
	Returns the list without its first element. This is the rest of the list itself, so it takes
	constant time. Errors when the list is empty.

	```lua
	print(List.of(1, 2, 3):Tail()) --> List(2, 3)
	List.empty():Tail() --> error: [List.Tail] - tail of empty list
	```

	@return List<T>
]=]
function List.Tail<T>(self: List<T>): List<T>
	if self._size == 0 then
		error("[List.Tail] - tail of empty list")
	end

	return self._tail
end

--[=[
	Returns a new list of every element but the last. Errors when the list is empty.

	```lua
	print(List.of(1, 2, 3):Init()) --> List(1, 2)
	List.empty():Init() --> error: [List.Init] - init of empty list
	```

	@return List<T>
]=]
function List.Init<T>(self: List<T>): List<T>
	local size = self._size
	if size == 0 then
		error("[List.Init] - init of empty list")
	end

	return takeCells(self, size - 1)
end

--[=[
	Returns the number of elements, which a list knows without counting. `#list` is the same.

	```lua
	local list = List.of("a", "b", "c")

	print(list:Size(), #list) --> 3 3
	```

	@return number
]=]
function List.Size<T>(self: List<T>): number
	return self._size
end

--[=[
	The same as [List.Size].

	```lua
	print(List.of("a", "b"):Length()) --> 2
	```

	@return number
]=]
function List.Length<T>(self: List<T>): number
	return self._size
end

--[=[
	Returns true when the list holds nothing.

	```lua
	print(List.empty():IsEmpty(), List.of(1):IsEmpty()) --> true false
	```

	@return boolean
]=]
function List.IsEmpty<T>(self: List<T>): boolean
	return self._size == 0
end

--[=[
	Returns true when the list holds at least one element.

	```lua
	print(List.of(1):NonEmpty(), List.empty():NonEmpty()) --> true false
	```

	@return boolean
]=]
function List.NonEmpty<T>(self: List<T>): boolean
	return self._size > 0
end

--[=[
	Returns a list of `element` followed by the elements of this list, which the new list keeps as
	its rest. This takes constant time. This is Scala's `element +: list`.

	```lua
	local list = List.of(2, 3)

	print(list:Prepended(1)) --> List(1, 2, 3)
	print(rawequal(list:Prepended(1):Tail(), list)) --> true
	```

	Errors when the element is `nil`.

	@param element T
	@return List<T>
]=]
function List.Prepended<T>(self: List<T>, element: T): List<T>
	if element == nil then
		error("[List.Prepended] - nil cannot be an element")
	end

	return cons(element, self)
end

--[=[
	Returns a new list of the elements of this list followed by `element`. This copies every cell,
	so building a list by appending in a loop takes time proportional to the square of its length:
	prepend and reverse instead. This is Scala's `list :+ element`.

	```lua
	print(List.of(1, 2):Appended(3)) --> List(1, 2, 3)
	```

	Errors when the element is `nil`.

	@param element T
	@return List<T>
]=]
function List.Appended<T>(self: List<T>, element: T): List<T>
	if element == nil then
		error("[List.Appended] - nil cannot be an element")
	end

	return prepend(toArray(self), self._size, cons(element, NIL))
end

--[=[
	Returns a list of the elements of `source`, which can be any iterable, followed by the elements
	of this list. The new list keeps this list as the part after the new elements, so this takes
	time proportional to the size of `source` only. This is Scala's `prefix ++: list`, and `:::`
	when `source` is a list.

	```lua
	local list = List.of(3, 4)
	local longer = list:PrependedAll({ 1, 2 })

	print(longer) --> List(1, 2, 3, 4)
	print(rawequal(longer:Drop(2), list)) --> true
	```

	Errors when `source` is not iterable, or is an array with a `nil` in it.

	@param source IterableOnce<T>
	@return List<T>
]=]
function List.PrependedAll<T>(self: List<T>, source: any): List<T>
	if self._size == 0 and getmetatable(source) == List then
		return source
	end

	local array = ScalaArrayOps.toArray(source)
	local count = #array
	if count == 0 then
		return self
	end

	return prepend(array, count, self)
end

--[=[
	Returns a list of the elements of this list followed by the elements of `source`, which can be
	any iterable. When `source` is a list, the new list keeps it as its end and only the cells of
	this list are copied. This is Scala's `list ++ suffix`.

	```lua
	print(List.of(1, 2):AppendedAll({ 3, 4 })) --> List(1, 2, 3, 4)
	print(List.of(1, 2):AppendedAll(Option.some(3))) --> List(1, 2, 3)
	```

	Errors when `source` is not iterable, or is an array with a `nil` in it.

	@param source IterableOnce<T>
	@return List<T>
]=]
function List.AppendedAll<T>(self: List<T>, source: any): List<T>
	if getmetatable(source) == List then
		if source._size == 0 then
			return self
		end

		return prepend(toArray(self), self._size, source)
	end

	local array = ScalaArrayOps.toArray(source)
	local count = #array
	if count == 0 then
		return self
	end

	return prepend(toArray(self), self._size, prepend(array, count, NIL))
end

--[=[
	The same as [List.AppendedAll]. This is Scala's `++` and `concat`.

	```lua
	print(List.of(1, 2):Concat(List.of(3))) --> List(1, 2, 3)
	```

	@param source IterableOnce<T>
	@return List<T>
]=]
function List.Concat<T>(self: List<T>, source: any): List<T>
	return List.AppendedAll(self, source)
end

--[=[
	Returns a list in which the element at a position is replaced. The cells before the position
	are copied, and the new list keeps the cells after it, so this takes time proportional to the
	position.

	```lua
	print(List.of("a", "b", "c"):Updated(2, "x")) --> List(a, x, c)
	List.of("a"):Updated(2, "x") --> error: [List.Updated] - index out of bounds: 2
	```

	Errors when there is no element at the position, as [List.Apply] does, and when the element is
	`nil`.

	@param index number
	@param element T
	@return List<T>
]=]
function List.Updated<T>(self: List<T>, index: number, element: T): List<T>
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, self._size) then
		error(string.format("[List.Updated] - index out of bounds: %s", tostring(index)))
	end

	if element == nil then
		error("[List.Updated] - nil cannot be an element")
	end

	local before = index - 1

	return prepend(headsOf(self, before), before, cons(element, dropCells(self, index)))
end

--[=[
	Returns a list in which `replaced` elements, starting at position `from`, are replaced by the
	elements of `other`, which can be any iterable. The two do not have to be the same length, so
	this can also insert (replace nothing) and remove (replace with nothing). The new list keeps the
	cells after the replaced ones.

	```lua
	print(List.of(1, 2, 3, 4, 5):Patch(2, { 9, 9 }, 3)) --> List(1, 9, 9, 5)
	print(List.of(1, 2, 3):Patch(2, { 9 }, 0)) --> List(1, 9, 2, 3)
	print(List.of(1, 2, 3):Patch(2, {}, 1)) --> List(1, 3)
	```

	A `from` before the start is the start, and one past the end appends. A `replaced` below zero
	replaces nothing, and one that reaches past the end replaces what there is. Fractions are
	rounded down. Errors when `from` or `replaced` is NaN, and when `other` is not iterable or is
	an array with a `nil` in it.

	:::info
	Scala's `patch` counts `from` from 0. `patch(1, other, 3)` in Scala is `Patch(2, other, 3)`
	here.
	:::

	@param from number -- The position of the first element to replace
	@param other IterableOnce<T> -- The elements to put in their place
	@param replaced number -- How many elements to replace
	@return List<T>
]=]
function List.Patch<T>(self: List<T>, from: number, other: any, replaced: number): List<T>
	assert(isNumber(from), "Bad from")
	assert(isNumber(replaced), "Bad replaced")

	local array = ScalaArrayOps.toArray(other)
	local size = self._size
	local start = math.clamp(math.floor(from), 1, size + 1)
	local removed = math.clamp(math.floor(replaced), 0, size - start + 1)
	local before = start - 1

	local kept = dropCells(self, before + removed)

	return prepend(headsOf(self, before), before, prepend(array, #array, kept))
end

--[=[
	Returns a list that is at least `length` long, by appending `element` as often as needed. A list
	that is already long enough is returned as it is. A fraction is rounded down.

	```lua
	print(List.of(1, 2):PadTo(4, 0)) --> List(1, 2, 0, 0)
	print(List.of(1, 2):PadTo(1, 0)) --> List(1, 2)
	```

	Errors when the length is NaN or `math.huge`, and when the element is `nil`, also when the list
	is long enough.

	@param length number
	@param element T
	@return List<T>
]=]
function List.PadTo<T>(self: List<T>, length: number, element: T): List<T>
	assert(isCount(length), "Bad length")

	if element == nil then
		error("[List.PadTo] - nil cannot be an element")
	end

	local size = self._size
	local target = math.floor(length)
	if target <= size then
		return self
	end

	local padding = NIL
	for _ = 1, target - size do
		padding = cons(element, padding)
	end

	return prepend(toArray(self), size, padding)
end

--[=[
	Returns a new list of the results of applying `f` to every element, in order.

	```lua
	print(List.of(1, 2, 3):Map(function(value: number)
		return value * 10
	end)) --> List(10, 20, 30)
	```

	Only the first value that `f` returns is kept. Errors when `f` returns `nil`.

	@param f (value: T) -> U
	@return List<U>
]=]
function List.Map<T, U>(self: List<T>, f: (value: T) -> U): List<U>
	assert(type(f) == "function", "Bad f")

	local size = self._size
	local results = table.create(size)
	local node: any = self
	for index = 1, size do
		local mapped = f(node._head)
		if mapped == nil then
			error("[List.Map] - nil cannot be an element")
		end

		results[index] = mapped
		node = node._tail
	end

	return prepend(results, size, NIL)
end

--[=[
	Applies `f` to every element and returns a list of the elements of everything it returns, in
	order. `f` returns any iterable: an array, another list, an [Option] or any other collection.

	```lua
	print(List.of(1, 2):FlatMap(function(value: number)
		return { value, value * 10 }
	end)) --> List(1, 10, 2, 20)

	print(List.of(1, 2, 3):FlatMap(function(value: number)
		return Option.when(value ~= 2, function()
			return value
		end)
	end)) --> List(1, 3)
	```

	Errors when `f` returns something that is not iterable, or an array with a `nil` in it.

	@param f (value: T) -> IterableOnce<U>
	@return List<U>
]=]
function List.FlatMap<T>(self: List<T>, f: (value: T) -> any): List<any>
	assert(type(f) == "function", "Bad f")

	return fromArray(ScalaArrayOps.flatMap(toArray(self), f))
end

--[=[
	Returns a list of the elements of the elements of this list, which must all be iterable: a list
	of lists, of arrays, of [Option]s or of any other collections.

	```lua
	print(List.of({ 1, 2 }, {}, { 3 }):Flatten()) --> List(1, 2, 3)
	print(List.of(Option.some(1), Option.none(), Option.some(3)):Flatten()) --> List(1, 3)
	```

	Errors when an element is not iterable, or is an array with a `nil` in it.

	@return List<T>
]=]
function List.Flatten(self: List<any>): List<any>
	return fromArray(ScalaArrayOps.flatten(toArray(self)))
end

--[=[
	Filters and maps in one pass: returns a list of the results of the partial function for the
	elements it is defined for, in order.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(List.of(1, 2, 3, 4):Collect(half)) --> List(1, 2)
	```

	The partial function decides and applies in one step for each element. Errors when it returns
	`nil`.

	@param partialFunction PartialFunction<T, U>
	@return List<U>
]=]
function List.Collect<T, U>(self: List<T>, partialFunction: PartialFunction.PartialFunction<T, U>): List<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return fromArray(ScalaArrayOps.collect(toArray(self), partialFunction))
end

--[=[
	Returns a new list of the elements that pass the predicate, in order.

	```lua
	print(List.of(1, 2, 3, 4):Filter(function(value: number)
		return value % 2 == 0
	end)) --> List(2, 4)
	```

	@param predicate (value: T) -> boolean
	@return List<T>
]=]
function List.Filter<T>(self: List<T>, predicate: (value: T) -> boolean): List<T>
	assert(type(predicate) == "function", "Bad predicate")

	local kept = {}
	local count = 0
	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		if predicate(element) then
			count += 1
			kept[count] = element
		end

		node = node._tail
	end

	return prepend(kept, count, NIL)
end

--[=[
	Returns a new list of the elements that fail the predicate, in order.

	```lua
	print(List.of(1, 2, 3, 4):FilterNot(function(value: number)
		return value % 2 == 0
	end)) --> List(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return List<T>
]=]
function List.FilterNot<T>(self: List<T>, predicate: (value: T) -> boolean): List<T>
	assert(type(predicate) == "function", "Bad predicate")

	local kept = {}
	local count = 0
	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		if not predicate(element) then
			count += 1
			kept[count] = element
		end

		node = node._tail
	end

	return prepend(kept, count, NIL)
end

--[=[
	The same as [List.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	`withFilter` returns a view that filters when it is read, and this returns a list at once.

	```lua
	print(List.of(1, 2, 3, 4):WithFilter(function(value: number)
		return value > 2
	end)) --> List(3, 4)
	```

	@param predicate (value: T) -> boolean
	@return List<T>
]=]
function List.WithFilter<T>(self: List<T>, predicate: (value: T) -> boolean): List<T>
	return List.Filter(self, predicate)
end

--[=[
	Returns a new list of the elements in the opposite order.

	```lua
	print(List.of(1, 2, 3):Reverse()) --> List(3, 2, 1)
	```

	@return List<T>
]=]
function List.Reverse<T>(self: List<T>): List<T>
	local reversed = NIL
	local node: any = self
	for _ = 1, self._size do
		reversed = cons(node._head, reversed)
		node = node._tail
	end

	return reversed
end

--[=[
	Returns a new list without duplicates. The first of several equal elements is the one that is
	kept, so the order of the list is preserved. NaN is not equal to itself, so every NaN is kept.

	```lua
	print(List.of(1, 2, 1, 3, 2):Distinct()) --> List(1, 2, 3)
	print(List.of(Tuple.new(1, 2), Tuple.new(1, 2)):Distinct()) --> List((1, 2))
	```

	An element that a different object can be equal to, such as a [Tuple] or a `Color3`, is compared
	with the other such elements one by one, so this takes time proportional to the square of the
	number of different such elements (see [List]).

	@return List<T>
]=]
function List.Distinct<T>(self: List<T>): List<T>
	return fromArray(ScalaArrayOps.distinct(toArray(self)))
end

--[=[
	Returns a new list in which no two elements give the same result for `f`. The first of several
	such elements is the one that is kept. `f` is called once for each element. A result of `nil`
	is compared like any other, and NaN is not equal to itself, so every element that gives NaN is
	kept.

	```lua
	print(List.of("apple", "avocado", "banana"):DistinctBy(function(word: string)
		return string.sub(word, 1, 1)
	end)) --> List(apple, banana)
	```

	A result of `f` that a different object can be equal to, such as a [Tuple] or a `Color3`, is
	compared with the other such results one by one, so this takes time proportional to the square
	of the number of different such results (see [List]).

	@param f (value: T) -> K -- Returns what to compare the element by
	@return List<T>
]=]
function List.DistinctBy<T, K>(self: List<T>, f: (value: T) -> K): List<T>
	assert(type(f) == "function", "Bad f")

	return fromArray(ScalaArrayOps.distinctBy(toArray(self), f))
end

--[=[
	Returns a new list of the elements in order according to `ordering`, or to [Ordering.natural]
	when none is given. The sort is stable: elements that the ordering finds equivalent keep the
	order they had.

	```lua
	print(List.of(3, 1, 2):Sorted()) --> List(1, 2, 3)
	print(List.of(3, 1, 2):Sorted(Ordering.natural():Reverse())) --> List(3, 2, 1)
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return List<T>
]=]
function List.Sorted<T>(self: List<T>, ordering: Ordering.Ordering<T>?): List<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	return fromArray(ScalaArrayOps.sorted(toArray(self), comparing(ordering)))
end

--[=[
	Returns a new list of the elements in order of the key that `f` gives each of them. The keys are
	compared with `ordering`, or with [Ordering.natural] when none is given. `f` is called once for
	each element, and the sort is stable.

	```lua
	print(List.of("pear", "fig", "apple", "kiwi"):SortBy(function(word: string)
		return #word
	end)) --> List(fig, pear, kiwi, apple)
	```

	@param f (value: T) -> U -- Returns the key to sort the element by
	@param ordering Ordering<U>? -- How to order the keys. Defaults to [Ordering.natural]
	@return List<T>
]=]
function List.SortBy<T, U>(self: List<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): List<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local elements = toArray(self)
	local size = #elements
	local keys = table.create(size)
	local positions = table.create(size)
	for position = 1, size do
		keys[position] = f(elements[position])
		positions[position] = position
	end

	-- The positions are sorted by their keys, so that each key is computed once
	local compare = comparing(ordering)
	local order = ScalaArrayOps.sorted(positions, function(a: number, b: number): number
		return compare(keys[a], keys[b])
	end)

	local sorted = table.create(size)
	for index = 1, size do
		sorted[index] = elements[order[index]]
	end

	return prepend(sorted, size, NIL)
end

--[=[
	Returns a new list of the elements in the order that `lessThan` gives, which tells whether `a`
	goes before `b`, as the function that `table.sort` takes does. The sort is stable. This is
	`list:Sorted(Ordering.fromLessThan(lessThan))`.

	```lua
	print(List.of("b", "C", "a"):SortWith(function(a: string, b: string)
		return string.lower(a) < string.lower(b)
	end)) --> List(a, b, C)
	```

	@param lessThan (a: T, b: T) -> boolean
	@return List<T>
]=]
function List.SortWith<T>(self: List<T>, lessThan: (a: T, b: T) -> boolean): List<T>
	assert(type(lessThan) == "function", "Bad lessThan")

	return List.Sorted(self, Ordering.fromLessThan(lessThan))
end

--[=[
	Pairs the elements of this list with the elements of `other`, which can be any iterable, by
	position. Returns a list of [Tuple]s that is as long as the shorter of the two.

	```lua
	print(List.of(1, 2, 3):Zip({ "a", "b" })) --> List((1, a), (2, b))
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it.

	@param other IterableOnce<U>
	@return List<Tuple<T, U>>
]=]
function List.Zip<T, U>(self: List<T>, other: any): List<Tuple.Tuple<T, U>>
	local array = ScalaArrayOps.toArray(other)
	local count = math.min(self._size, #array)
	local zipped = table.create(count)
	local node: any = self
	for index = 1, count do
		zipped[index] = Tuple.new(node._head, array[index])
		node = node._tail
	end

	return prepend(zipped, count, NIL)
end

--[=[
	Pairs the elements of this list with the elements of `other`, which can be any iterable, like
	[List.Zip], but goes on to the end of the longer one. `thisElement` stands in for the elements
	this list lacks, and `thatElement` for the elements `other` lacks.

	```lua
	print(List.of(1, 2, 3):ZipAll({ "a" }, 0, "-")) --> List((1, a), (2, -), (3, -))
	print(List.of(1):ZipAll({ "a", "b" }, 0, "-")) --> List((1, a), (0, b))
	```

	Errors when either stand-in is `nil`, also when it is not needed, and when `other` is not
	iterable or is an array with a `nil` in it.

	@param other IterableOnce<U>
	@param thisElement T -- Used where this list is shorter
	@param thatElement U -- Used where `other` is shorter
	@return List<Tuple<T, U>>
]=]
function List.ZipAll<T, U>(self: List<T>, other: any, thisElement: T, thatElement: U): List<Tuple.Tuple<T, U>>
	if thisElement == nil or thatElement == nil then
		error("[List.ZipAll] - nil cannot be an element")
	end

	local array = ScalaArrayOps.toArray(other)

	return fromArray(ScalaArrayOps.zipAll(toArray(self), array, thisElement, thatElement))
end

--[=[
	Pairs every element with its position. Returns a list of [Tuple]s of the element and its
	position, which counts from 1.

	```lua
	print(List.of("a", "b"):ZipWithIndex()) --> List((a, 1), (b, 2))
	```

	@return List<Tuple<T, number>>
]=]
function List.ZipWithIndex<T>(self: List<T>): List<Tuple.Tuple<T, number>>
	local size = self._size
	local numbered = table.create(size)
	local node: any = self
	for index = 1, size do
		numbered[index] = Tuple.new(node._head, index)
		node = node._tail
	end

	return prepend(numbered, size, NIL)
end

--[=[
	Splits a list of [Tuple]s of two into a list of the first values and a list of the second
	values. This undoes [List.Zip].

	```lua
	local numbers, letters = List.of(Tuple.new(1, "a"), Tuple.new(2, "b")):Unzip()

	print(numbers, letters) --> List(1, 2) List(a, b)
	```

	Errors when an element is not a tuple of two, and when a tuple holds `nil`.

	@return List<A>
	@return List<B>
]=]
function List.Unzip<A, B>(self: List<Tuple.Tuple<A, B>>): (List<A>, List<B>)
	local size = self._size
	local firsts = table.create(size)
	local seconds = table.create(size)
	local node: any = self
	for index = 1, size do
		local pair = node._head
		expectPair(pair, "Unzip")

		local first, second = pair[1], pair[2]
		if first == nil or second == nil then
			error("[List.Unzip] - nil cannot be an element")
		end

		firsts[index] = first
		seconds[index] = second
		node = node._tail
	end

	return prepend(firsts, size, NIL), prepend(seconds, size, NIL)
end

--[=[
	Returns a list of the first `n` elements: all of them when there are fewer, and none when `n`
	is 0 or less. A fraction is rounded down.

	```lua
	print(List.of(1, 2, 3):Take(2)) --> List(1, 2)
	print(List.of(1, 2, 3):Take(10)) --> List(1, 2, 3)
	```

	Errors when `n` is NaN.

	@param n number
	@return List<T>
]=]
function List.Take<T>(self: List<T>, n: number): List<T>
	assert(isNumber(n), "Bad n")

	local size = self._size
	local count = clampCount(n, size)
	if count == size then
		return self
	end

	return takeCells(self, count)
end

--[=[
	Returns the last `n` elements: all of them when there are fewer, and none when `n` is 0 or
	less. A fraction is rounded down. The result is the end of this list itself, not a copy.

	```lua
	print(List.of(1, 2, 3):TakeRight(2)) --> List(2, 3)
	```

	Errors when `n` is NaN.

	@param n number
	@return List<T>
]=]
function List.TakeRight<T>(self: List<T>, n: number): List<T>
	assert(isNumber(n), "Bad n")

	local size = self._size

	return dropCells(self, size - clampCount(n, size))
end

--[=[
	Returns a list of the elements from the start up to the first one that fails the predicate. The
	predicate is not called after that element.

	```lua
	print(List.of(1, 2, 5, 1):TakeWhile(function(value: number)
		return value < 3
	end)) --> List(1, 2)
	```

	@param predicate (value: T) -> boolean
	@return List<T>
]=]
function List.TakeWhile<T>(self: List<T>, predicate: (value: T) -> boolean): List<T>
	assert(type(predicate) == "function", "Bad predicate")

	local taken = {}
	local count = 0
	local node: any = self
	while node._size > 0 and predicate(node._head) do
		count += 1
		taken[count] = node._head
		node = node._tail
	end

	if node._size == 0 then
		return self
	end

	return prepend(taken, count, NIL)
end

--[=[
	Returns the list without its first `n` elements: empty when there are no more than `n`, and the
	whole list when `n` is 0 or less. A fraction is rounded down. The result is the end of this
	list itself, not a copy.

	```lua
	local list = List.of(1, 2, 3)

	print(list:Drop(2)) --> List(3)
	print(rawequal(list:Drop(1), list:Tail())) --> true
	```

	Errors when `n` is NaN.

	@param n number
	@return List<T>
]=]
function List.Drop<T>(self: List<T>, n: number): List<T>
	assert(isNumber(n), "Bad n")

	return dropCells(self, clampCount(n, self._size))
end

--[=[
	Returns a new list without the last `n` elements: empty when there are no more than `n`, and
	the whole list when `n` is 0 or less. A fraction is rounded down.

	```lua
	print(List.of(1, 2, 3):DropRight(2)) --> List(1)
	```

	Errors when `n` is NaN.

	@param n number
	@return List<T>
]=]
function List.DropRight<T>(self: List<T>, n: number): List<T>
	assert(isNumber(n), "Bad n")

	local size = self._size
	local count = clampCount(n, size)
	if count == 0 then
		return self
	end

	return takeCells(self, size - count)
end

--[=[
	Returns the list from the first element that fails the predicate to the end. The predicate is
	not called after that element. The result is the end of this list itself, not a copy.

	```lua
	print(List.of(1, 2, 5, 1):DropWhile(function(value: number)
		return value < 3
	end)) --> List(5, 1)
	```

	@param predicate (value: T) -> boolean
	@return List<T>
]=]
function List.DropWhile<T>(self: List<T>, predicate: (value: T) -> boolean): List<T>
	assert(type(predicate) == "function", "Bad predicate")

	local node: any = self
	while node._size > 0 and predicate(node._head) do
		node = node._tail
	end

	return node
end

--[=[
	Returns a list of the elements from position `from` to position `to`, both included, as
	`string.sub` does for the characters of a string. A range that reaches past either end stops
	there, and the result is empty when `from` is greater than `to`. Fractions are rounded down.

	```lua
	print(List.of("a", "b", "c", "d"):Slice(2, 3)) --> List(b, c)
	print(List.of("a", "b", "c", "d"):Slice(0, 99)) --> List(a, b, c, d)
	```

	Errors when `from` or `to` is NaN.

	:::info
	Scala's `slice(from, until)` counts from 0 and leaves out `until`. `slice(1, 3)` in Scala is
	`Slice(2, 3)` here.
	:::

	@param from number -- The position of the first element to include
	@param to number -- The position of the last element to include
	@return List<T>
]=]
function List.Slice<T>(self: List<T>, from: number, to: number): List<T>
	assert(isNumber(from), "Bad from")
	assert(isNumber(to), "Bad to")

	local size = self._size
	local first = math.max(math.floor(from), 1)
	local last = math.min(math.floor(to), size)
	if first > last then
		return NIL
	end

	local rest = dropCells(self, first - 1)
	if last == size then
		return rest
	end

	return takeCells(rest, last - first + 1)
end

--[=[
	Splits the list in two after `n` elements. This is [List.Take] and [List.Drop] in one call, and
	the second list is the end of this list itself.

	```lua
	local first, rest = List.of(1, 2, 3):SplitAt(1)

	print(first, rest) --> List(1) List(2, 3)
	```

	Errors when `n` is NaN.

	@param n number
	@return List<T> -- The first `n` elements
	@return List<T> -- The other elements
]=]
function List.SplitAt<T>(self: List<T>, n: number): (List<T>, List<T>)
	assert(isNumber(n), "Bad n")

	local count = clampCount(n, self._size)

	return takeCells(self, count), dropCells(self, count)
end

--[=[
	Splits the list in two at the first element that fails the predicate: the elements before it,
	and the elements from it to the end. This is [List.TakeWhile] and [List.DropWhile] in one pass,
	and the second list is the end of this list itself.

	```lua
	local small, rest = List.of(1, 2, 5, 1):Span(function(value: number)
		return value < 3
	end)

	print(small, rest) --> List(1, 2) List(5, 1)
	```

	@param predicate (value: T) -> boolean
	@return List<T> -- The elements before the first one that fails
	@return List<T> -- The other elements
]=]
function List.Span<T>(self: List<T>, predicate: (value: T) -> boolean): (List<T>, List<T>)
	assert(type(predicate) == "function", "Bad predicate")

	local taken = {}
	local count = 0
	local node: any = self
	while node._size > 0 and predicate(node._head) do
		count += 1
		taken[count] = node._head
		node = node._tail
	end

	return prepend(taken, count, NIL), node
end

--[=[
	Splits the list in two: the elements that pass the predicate, and the elements that fail it.
	Both keep their order, and the predicate is called once for each element.

	```lua
	local evens, odds = List.of(1, 2, 3, 4):Partition(function(value: number)
		return value % 2 == 0
	end)

	print(evens, odds) --> List(2, 4) List(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return List<T> -- The elements that pass
	@return List<T> -- The elements that fail
]=]
function List.Partition<T>(self: List<T>, predicate: (value: T) -> boolean): (List<T>, List<T>)
	assert(type(predicate) == "function", "Bad predicate")

	local passing, failing = {}, {}
	local passingCount, failingCount = 0, 0
	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		if predicate(element) then
			passingCount += 1
			passing[passingCount] = element
		else
			failingCount += 1
			failing[failingCount] = element
		end

		node = node._tail
	end

	return prepend(passing, passingCount, NIL), prepend(failing, failingCount, NIL)
end

--[=[
	Splits the list in two by an [Either] that `f` makes of every element: the values of the
	`Left`s, and the values of the `Right`s. Both keep their order, and `f` is called once for each
	element.

	```lua
	local words, numbers = List.of("a", "1", "b", "2"):PartitionMap(function(text: string)
		local number = tonumber(text)
		if number then
			return Either.right(number)
		end

		return Either.left(text)
	end)

	print(words, numbers) --> List(a, b) List(1, 2)
	```

	Errors when `f` returns something that is not an either, and when the either holds `nil`.

	@param f (value: T) -> Either<A, B>
	@return List<A> -- The values of the `Left`s
	@return List<B> -- The values of the `Right`s
]=]
function List.PartitionMap<T, A, B>(self: List<T>, f: (value: T) -> Either.Either<A, B>): (List<A>, List<B>)
	assert(type(f) == "function", "Bad f")

	local lefts, rights = {}, {}
	local leftCount, rightCount = 0, 0
	local node: any = self
	for _ = 1, self._size do
		local result: any = f(node._head)
		assert(Either.isEither(result), "Bad f result")

		local value = result:Merge()
		if value == nil then
			error("[List.PartitionMap] - nil cannot be an element")
		end

		if result:IsLeft() then
			leftCount += 1
			lefts[leftCount] = value
		else
			rightCount += 1
			rights[rightCount] = value
		end

		node = node._tail
	end

	return prepend(lefts, leftCount, NIL), prepend(rights, rightCount, NIL)
end

--[=[
	Groups the elements by the key that `f` gives each of them. Returns a [HashMap] from every key
	to a list of its elements. The keys are in the order in which they were first seen, each list
	keeps the order of the elements, and `f` is called once for each element.

	```lua
	print(List.of("apple", "avocado", "banana"):GroupBy(function(word: string)
		return string.sub(word, 1, 1)
	end)) --> HashMap(a -> List(apple, avocado), b -> List(banana))
	```

	Keys are compared with `==`, as a map compares them. Errors when a key is `nil` or NaN. A key
	that a different object can be equal to, such as a [Tuple] or a `Color3`, is compared with the
	other such keys one by one, so this takes time proportional to the square of the number of
	different such keys (see [List]).

	@param f (value: T) -> K
	@return HashMap<K, List<T>>
]=]
function List.GroupBy<T, K>(self: List<T>, f: (value: T) -> K): HashMap.HashMap<K, List<T>>
	assert(type(f) == "function", "Bad f")

	local keys, groups = ScalaArrayOps.groupBy(toArray(self), f)
	local entries = table.create(#keys)
	for index = 1, #keys do
		entries[index] = Tuple.new(keys[index], fromArray(groups[index]))
	end

	return HashMap.from(entries)
end

--[=[
	Groups the elements by the key that `key` gives each of them, and maps every element with `f`.
	Returns a [HashMap] from every key to a list of what `f` returned for its elements. The keys are
	in the order in which they were first seen, and each list keeps the order of the elements. For
	every element in turn, as in Scala, `key` is called once, the key is looked up among the keys
	seen so far, and then `f` is called once. Keys are compared with `==`, as a map compares them.

	```lua
	local scores = List.of(Tuple.new("red", 3), Tuple.new("blue", 5), Tuple.new("red", 4))

	print(scores:GroupMap(function(entry: Tuple.Tuple<string, number>)
		return entry[1]
	end, function(entry: Tuple.Tuple<string, number>)
		return entry[2]
	end)) --> HashMap(red -> List(3, 4), blue -> List(5))
	```

	Errors when a key is `nil` or NaN, and when `f` returns `nil`. A key that a different object can
	be equal to, such as a [Tuple] or a `Color3`, is compared with the other such keys one by one,
	so this takes time proportional to the square of the number of different such keys (see
	[List]).

	@param key (value: T) -> K -- Returns the key of the element
	@param f (value: T) -> U -- Returns what to put in the group
	@return HashMap<K, List<U>>
]=]
function List.GroupMap<T, K, U>(self: List<T>, key: (value: T) -> K, f: (value: T) -> U): HashMap.HashMap<K, List<U>>
	assert(type(key) == "function", "Bad key")
	assert(type(f) == "function", "Bad f")

	local positions: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()
	local keys = {}
	local groups: { { any } } = {}
	local count = 0
	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		local groupKey: any = key(element)
		checkKey(groupKey, "GroupMap")

		-- Scala finds the group of the key before it calls f, which a key with its own __eq can
		-- observe, so the lookup cannot wait until every element has been mapped
		local position = positions:Get(groupKey)
		local value: any = f(element)
		if value == nil then
			error("[List.GroupMap] - nil cannot be an element")
		end

		if position then
			table.insert(groups[position], value)
		else
			count += 1
			positions:Set(groupKey, count)
			keys[count] = groupKey
			groups[count] = { value }
		end

		node = node._tail
	end

	local entries = table.create(count)
	for index = 1, count do
		entries[index] = Tuple.new(keys[index], fromArray(groups[index]))
	end

	return HashMap.from(entries)
end

--[=[
	Groups the elements by the key that `key` gives each of them, maps every element with `f`, and
	combines the values of each key with `reduce`. Returns a [HashMap] from every key to its
	combined value. The keys are in the order in which they were first seen.

	```lua
	local scores = List.of(Tuple.new("red", 3), Tuple.new("blue", 5), Tuple.new("red", 4))

	print(scores:GroupMapReduce(function(entry: Tuple.Tuple<string, number>)
		return entry[1]
	end, function(entry: Tuple.Tuple<string, number>)
		return entry[2]
	end, function(total: number, score: number)
		return total + score
	end)) --> HashMap(red -> 7, blue -> 5)
	```

	For every element in turn, as in Scala, `key` is called once, the key is looked up among the
	keys seen so far, `f` is called once, and then, when the key was seen before, `reduce` is
	called once with the value the key has so far and the new one. The values of a key are
	therefore combined from the first to the last, as [List.Reduce] combines them, and `reduce` is
	not called for a key that has one value. Keys are compared with `==`, as a map compares them.
	Errors when a key is `nil` or NaN, and when `f` or `reduce` returns `nil`, which cannot be a
	value of a map. A key that a different object can be equal to, such as a [Tuple] or a `Color3`,
	is compared with the other such keys one by one, so this takes time proportional to the square
	of the number of different such keys (see [List]).

	@param key (value: T) -> K -- Returns the key of the element
	@param f (value: T) -> U -- Returns the value of the element
	@param reduce (accumulator: U, value: U) -> U -- Combines two values of the same key
	@return HashMap<K, U>
]=]
function List.GroupMapReduce<T, K, U>(
	self: List<T>,
	key: (value: T) -> K,
	f: (value: T) -> U,
	reduce: (accumulator: U, value: U) -> U
): HashMap.HashMap<K, U>
	assert(type(key) == "function", "Bad key")
	assert(type(f) == "function", "Bad f")
	assert(type(reduce) == "function", "Bad reduce")

	local positions: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()
	local keys = {}
	local totals = {}
	local count = 0
	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		local groupKey: any = key(element)
		checkKey(groupKey, "GroupMapReduce")

		local position = positions:Get(groupKey)
		local value: any = f(element)
		if value == nil then
			error("[List.GroupMapReduce] - nil cannot be a value")
		end

		-- Scala folds each value into its key's total at once, so reduce runs between the
		-- callbacks of the elements, and a nil from it stops the walk before the next key
		if position then
			local total: any = reduce(totals[position], value)
			if total == nil then
				error("[List.GroupMapReduce] - nil cannot be a value")
			end

			totals[position] = total
		else
			count += 1
			positions:Set(groupKey, count)
			keys[count] = groupKey
			totals[count] = value
		end

		node = node._tail
	end

	local entries = table.create(count)
	for position = 1, count do
		entries[position] = Tuple.new(keys[position], totals[position])
	end

	return HashMap.from(entries)
end

--[=[
	Splits the list into consecutive lists of `size` elements. The last one is shorter when the
	elements do not divide evenly.

	```lua
	print(List.of(1, 2, 3, 4, 5):Grouped(2)) --> List(List(1, 2), List(3, 4), List(5))
	```

	Errors when `size` is not a whole number of at least 1.

	@param size number
	@return List<List<T>>
]=]
function List.Grouped<T>(self: List<T>, size: number): List<List<T>>
	assert(isPositiveInteger(size), "Bad size")

	return listOfArrays(ScalaArrayOps.grouped(toArray(self), size))
end

--[=[
	Returns the windows of `size` elements that are seen when sliding over the list, moving `step`
	positions each time.

	The last window is shorter when the list ends inside it, and no window starts after one that
	reached the end. A list shorter than `size` gives one window holding all of it, and an empty
	list gives none.

	```lua
	print(List.of(1, 2, 3, 4):Sliding(2)) --> List(List(1, 2), List(2, 3), List(3, 4))
	print(List.of(1, 2, 3, 4, 5, 6):Sliding(2, 3)) --> List(List(1, 2), List(4, 5))
	print(List.of(1, 2, 3, 4, 5):Sliding(2, 2)) --> List(List(1, 2), List(3, 4), List(5))
	```

	Errors when `size` or `step` is not a whole number of at least 1.

	@param size number
	@param step number? -- Defaults to 1
	@return List<List<T>>
]=]
function List.Sliding<T>(self: List<T>, size: number, step: number?): List<List<T>>
	assert(isPositiveInteger(size), "Bad size")
	assert(step == nil or isPositiveInteger(step), "Bad step")

	return listOfArrays(ScalaArrayOps.sliding(toArray(self), size, step))
end

--[=[
	Folds from the left like [List.FoldLeft], and returns every intermediate result. The result
	starts with `zero` and is one longer than the list. Unlike in a fold, `zero` and the results of
	`f` become elements, so they cannot be `nil`.

	```lua
	print(List.of(1, 2, 3):ScanLeft(0, function(total: number, value: number)
		return total + value
	end)) --> List(0, 1, 3, 6)
	```

	@param zero U
	@param f (accumulator: U, value: T) -> U
	@return List<U>
]=]
function List.ScanLeft<T, U>(self: List<T>, zero: U, f: (accumulator: U, value: T) -> U): List<U>
	assert(type(f) == "function", "Bad f")

	return fromArray(ScalaArrayOps.scanLeft(toArray(self), zero, f))
end

--[=[
	Folds from the right like [List.FoldRight], and returns every intermediate result. The result
	ends with `zero` and is one longer than the list. Unlike in a fold, `zero` and the results of
	`f` become elements, so they cannot be `nil`.

	```lua
	print(List.of(1, 2, 3):ScanRight(0, function(value: number, total: number)
		return value + total
	end)) --> List(6, 5, 3, 0)
	```

	@param zero U
	@param f (value: T, accumulator: U) -> U
	@return List<U>
]=]
function List.ScanRight<T, U>(self: List<T>, zero: U, f: (value: T, accumulator: U) -> U): List<U>
	assert(type(f) == "function", "Bad f")

	return fromArray(ScalaArrayOps.scanRight(toArray(self), zero, f))
end

--[=[
	Returns every ending of the list, from the whole list down to the empty one. Every ending is a
	part of this list itself, so this takes time proportional to the size of the list.

	```lua
	print(List.of(1, 2, 3):Tails()) --> List(List(1, 2, 3), List(2, 3), List(3), List())
	```

	@return List<List<T>>
]=]
function List.Tails<T>(self: List<T>): List<List<T>>
	local size = self._size
	local endings = table.create(size + 1)
	local node: any = self
	for index = 1, size + 1 do
		endings[index] = node
		node = node._tail
	end

	return prepend(endings, size + 1, NIL)
end

--[=[
	Returns every beginning of the list, from the whole list down to the empty one.

	```lua
	print(List.of(1, 2, 3):Inits()) --> List(List(1, 2, 3), List(1, 2), List(1), List())
	```

	:::info
	Scala returns an iterator. Here every beginning is made at once, and for `n` elements they hold
	about `n * n / 2` elements together, so this is meant for short lists.
	:::

	@return List<List<T>>
]=]
function List.Inits<T>(self: List<T>): List<List<T>>
	local elements = toArray(self)
	local size = #elements
	local beginnings = table.create(size + 1)
	for count = size, 0, -1 do
		beginnings[size - count + 1] = prepend(elements, count, NIL)
	end

	return prepend(beginnings, size + 1, NIL)
end

--[=[
	Returns a new list of the elements without the elements of `other`, which can be any iterable.
	Each element of `other` removes one equal element of this list, the first one, so an element
	that occurs three times in this list and once in `other` is left twice. NaN is never removed.

	```lua
	print(List.of(1, 2, 2, 3):Diff({ 2, 3, 4 })) --> List(1, 2)
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it. An element of this list
	that a different object can be equal to, such as a [Tuple] or a `Color3`, is compared with the
	other such elements one by one, so this takes time proportional to the size of both times the
	number of different such elements in this list (see [List]).

	@param other IterableOnce<T>
	@return List<T>
]=]
function List.Diff<T>(self: List<T>, other: any): List<T>
	local array = ScalaArrayOps.toArray(other)

	return fromArray(ScalaArrayOps.diff(toArray(self), array))
end

--[=[
	Returns a new list of the elements that are also in `other`, which can be any iterable, in the
	order of this list. Each element of `other` keeps one equal element of this list, the first
	one, so an element that occurs three times in this list and once in `other` is kept once. NaN
	is never kept.

	```lua
	print(List.of(1, 2, 2, 3):Intersect({ 2, 3, 4 })) --> List(2, 3)
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it. An element of this list
	that a different object can be equal to, such as a [Tuple] or a `Color3`, is compared with the
	other such elements one by one, so this takes time proportional to the size of both times the
	number of different such elements in this list (see [List]).

	@param other IterableOnce<T>
	@return List<T>
]=]
function List.Intersect<T>(self: List<T>, other: any): List<T>
	local array = ScalaArrayOps.toArray(other)

	return fromArray(ScalaArrayOps.intersect(toArray(self), array))
end

--[=[
	Calls `f` with every element, in order, and returns this list itself. Use it to look at the
	elements in the middle of a chain of calls.

	```lua
	local total = List.of(1, 2)
		:TapEach(print)
		:Sum()
	--> 1
	--> 2

	print(total) --> 3
	```

	@param f (value: T) -> ()
	@return List<T>
]=]
function List.TapEach<T>(self: List<T>, f: (value: T) -> ()): List<T>
	assert(type(f) == "function", "Bad f")

	local node: any = self
	for _ = 1, self._size do
		f(node._head)
		node = node._tail
	end

	return self
end

--[=[
	Returns true when an element of the list equals `element`. Stops at the first one that does.
	`nil` is never an element, so the result for it is false.

	```lua
	print(List.of(1, 2, 3):Contains(2)) --> true
	print(List.of(Tuple.new(1, 2)):Contains(Tuple.new(1, 2))) --> true
	```

	@param element T
	@return boolean
]=]
function List.Contains<T>(self: List<T>, element: T): boolean
	local node: any = self
	for _ = 1, self._size do
		if node._head == element then
			return true
		end

		node = node._tail
	end

	return false
end

--[=[
	Returns true when at least one element passes the predicate. Stops at the first one that does.

	```lua
	print(List.of(1, 2, 3):Exists(function(value: number)
		return value > 2
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function List.Exists<T>(self: List<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local node: any = self
	for _ = 1, self._size do
		if predicate(node._head) then
			return true
		end

		node = node._tail
	end

	return false
end

--[=[
	Returns true when every element passes the predicate, which is also the case for the empty list.
	Stops at the first element that fails.

	```lua
	print(List.of(1, 2, 3):ForAll(function(value: number)
		return value > 0
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function List.ForAll<T>(self: List<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local node: any = self
	for _ = 1, self._size do
		if not predicate(node._head) then
			return false
		end

		node = node._tail
	end

	return true
end

--[=[
	Returns the number of elements that pass the predicate, which is called once for each element.

	```lua
	print(List.of(1, 2, 3, 4):Count(function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param predicate (value: T) -> boolean
	@return number
]=]
function List.Count<T>(self: List<T>, predicate: (value: T) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	local count = 0
	local node: any = self
	for _ = 1, self._size do
		if predicate(node._head) then
			count += 1
		end

		node = node._tail
	end

	return count
end

--[=[
	Returns a `Some` holding the first element that passes the predicate, or `None` when none does.
	Stops at the first one that does.

	```lua
	print(List.of(1, 2, 3, 4):Find(function(value: number)
		return value % 2 == 0
	end)) --> Some(2)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function List.Find<T>(self: List<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	local node: any = self
	for _ = 1, self._size do
		local element = node._head
		if predicate(element) then
			return Option.some(element)
		end

		node = node._tail
	end

	return Option.none()
end

--[=[
	Returns a `Some` holding the last element that passes the predicate, or `None` when none does.
	The search starts at the end of the list and stops at the first element that passes.

	```lua
	print(List.of(1, 2, 3, 4):FindLast(function(value: number)
		return value % 2 == 0
	end)) --> Some(4)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function List.FindLast<T>(self: List<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	local found = ScalaArrayOps.findLast(toArray(self), predicate)
	if found == nil then
		return Option.none()
	end

	return Option.some(found)
end

--[=[
	Returns the position of the first element that equals `element`, or `nil` when there is none.
	The search starts at position `from` and stops at the first element that equals: a `from` before
	the start searches the whole list, and one past the end finds nothing. A fraction is rounded
	down.

	```lua
	local letters = List.of("a", "b", "a")

	print(letters:IndexOf("a")) --> 1
	print(letters:IndexOf("a", 2)) --> 3
	print(letters:IndexOf("c")) --> nil
	```

	Errors when `from` is NaN.

	@param element T
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function List.IndexOf<T>(self: List<T>, element: T, from: number?): number?
	assert(from == nil or isNumber(from), "Bad from")

	local size = self._size
	local start = if from then math.max(math.floor(from), 1) else 1
	if start > size then
		return nil
	end

	local node: any = dropCells(self, start - 1)
	for index = start, size do
		if node._head == element then
			return index
		end

		node = node._tail
	end

	return nil
end

--[=[
	Returns the position of the last element that equals `element`, or `nil` when there is none.
	The search goes backwards from position `endIndex` and stops at the first element that equals:
	an `endIndex` past the end searches the whole list, and one before the start finds nothing. A
	fraction is rounded down.

	```lua
	local letters = List.of("a", "b", "a")

	print(letters:LastIndexOf("a")) --> 3
	print(letters:LastIndexOf("a", 2)) --> 1
	```

	Errors when `endIndex` is NaN.

	@param element T
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function List.LastIndexOf<T>(self: List<T>, element: T, endIndex: number?): number?
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	return ScalaArrayOps.lastIndexOf(toArray(self), element, endIndex)
end

--[=[
	Returns the position of the first element that passes the predicate, or `nil` when none does.
	The search starts at position `from` and stops at the first element that passes: a `from`
	before the start searches the whole list, and one past the end finds nothing. A fraction is
	rounded down.

	```lua
	print(List.of(1, 2, 3, 4):IndexWhere(function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	Errors when `from` is NaN.

	@param predicate (value: T) -> boolean
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function List.IndexWhere<T>(self: List<T>, predicate: (value: T) -> boolean, from: number?): number?
	assert(type(predicate) == "function", "Bad predicate")
	assert(from == nil or isNumber(from), "Bad from")

	local size = self._size
	local start = if from then math.max(math.floor(from), 1) else 1
	if start > size then
		return nil
	end

	local node: any = dropCells(self, start - 1)
	for index = start, size do
		if predicate(node._head) then
			return index
		end

		node = node._tail
	end

	return nil
end

--[=[
	Returns the position of the last element that passes the predicate, or `nil` when none does.
	The search goes backwards from position `endIndex` and stops at the first element that passes:
	an `endIndex` past the end searches the whole list, and one before the start finds nothing. A
	fraction is rounded down.

	```lua
	print(List.of(1, 2, 3, 4):LastIndexWhere(function(value: number)
		return value % 2 == 0
	end)) --> 4
	```

	Errors when `endIndex` is NaN.

	@param predicate (value: T) -> boolean
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function List.LastIndexWhere<T>(self: List<T>, predicate: (value: T) -> boolean, endIndex: number?): number?
	assert(type(predicate) == "function", "Bad predicate")
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	return ScalaArrayOps.lastIndexWhere(toArray(self), predicate, endIndex)
end

--[=[
	Returns true when the elements of the list, starting at position `offset`, begin with the
	elements of `other`, which can be any iterable. Every list starts with an empty one, at any
	offset. An offset before the start is the start, and a fraction is rounded down. The comparison
	stops at the first element that differs.

	```lua
	local list = List.of(1, 2, 3)

	print(list:StartsWith({ 1, 2 })) --> true
	print(list:StartsWith({ 2, 3 }, 2)) --> true
	print(list:StartsWith(List.of(2))) --> false
	```

	Errors when `offset` is NaN, and when `other` is not iterable or is an array with a `nil` in
	it.

	@param other IterableOnce<T>
	@param offset number? -- The position to start comparing at. Defaults to 1
	@return boolean
]=]
function List.StartsWith<T>(self: List<T>, other: any, offset: number?): boolean
	assert(offset == nil or isNumber(offset), "Bad offset")

	local array = ScalaArrayOps.toArray(other)
	local count = #array
	if count == 0 then
		return true
	end

	local shift = if offset then math.max(math.floor(offset), 1) - 1 else 0
	if shift + count > self._size then
		return false
	end

	local node: any = dropCells(self, shift)
	for index = 1, count do
		if node._head ~= array[index] then
			return false
		end

		node = node._tail
	end

	return true
end

--[=[
	Returns true when the list ends with the elements of `other`, which can be any iterable. Every
	list ends with an empty one. The comparison stops at the first element that differs.

	```lua
	print(List.of(1, 2, 3):EndsWith({ 2, 3 })) --> true
	print(List.of(1, 2, 3):EndsWith({ 1, 2 })) --> false
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it.

	@param other IterableOnce<T>
	@return boolean
]=]
function List.EndsWith<T>(self: List<T>, other: any): boolean
	local array = ScalaArrayOps.toArray(other)
	local count = #array
	local shift = self._size - count
	if shift < 0 then
		return false
	end

	local node: any = dropCells(self, shift)
	for index = 1, count do
		if node._head ~= array[index] then
			return false
		end

		node = node._tail
	end

	return true
end

--[=[
	Returns true when `other`, which can be any iterable, holds equal elements in the same order.
	Unlike `==`, which is only true for another list, this compares with an array, an [IArray] or
	any other collection. The comparison stops at the first element that differs, and compares
	nothing when the sizes differ. Given a list, it also stops, as `==` does, where the two lists
	share their cells: the same list, or a tail that both share, is the same elements whatever it
	holds, as in Scala.

	```lua
	print(List.of(1, 2):SameElements({ 1, 2 })) --> true
	print(List.of(1, 2):SameElements(List.of(2, 1))) --> false
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it.

	@param other IterableOnce<T>
	@return boolean
]=]
function List.SameElements<T>(self: List<T>, other: any): boolean
	local size = self._size
	local node: any = self

	if getmetatable(other) == List then
		if other._size ~= size then
			return false
		end

		local otherNode: any = other
		for _ = 1, size do
			-- As in Scala, the same list or a tail that both lists share needs no comparing
			if rawequal(node, otherNode) then
				return true
			end

			if node._head ~= otherNode._head then
				return false
			end

			node = node._tail
			otherNode = otherNode._tail
		end

		return true
	end

	local array = ScalaArrayOps.toArray(other)
	if #array ~= size then
		return false
	end

	for index = 1, size do
		if node._head ~= array[index] then
			return false
		end

		node = node._tail
	end

	return true
end

--[=[
	Returns true when `other`, which can be any iterable, has as many elements as this list, and the
	predicate holds for every pair of elements at the same position. The predicate is not called
	when the sizes differ, and the comparison stops at the first pair that fails.

	```lua
	print(List.of(1, 2, 3):Corresponds({ 2, 4, 6 }, function(x: number, y: number)
		return y == x * 2
	end)) --> true
	```

	Errors when `other` is not iterable, or is an array with a `nil` in it.

	@param other IterableOnce<U>
	@param predicate (x: T, y: U) -> boolean
	@return boolean
]=]
function List.Corresponds<T, U>(self: List<T>, other: any, predicate: (x: T, y: U) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local array = ScalaArrayOps.toArray(other)
	local size = self._size
	if #array ~= size then
		return false
	end

	local node: any = self
	for index = 1, size do
		if not predicate(node._head, array[index]) then
			return false
		end

		node = node._tail
	end

	return true
end

--[=[
	Finds the first element the partial function is defined for, and returns a `Some` holding its
	result for that element, or `None` when it is defined for no element. Stops at the first element
	it is defined for.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(List.of(1, 3, 4, 6):CollectFirst(half)) --> Some(2)
	print(List.of(1, 3):CollectFirst(half)) --> None
	```

	@param partialFunction PartialFunction<T, U>
	@return Option<U>
]=]
function List.CollectFirst<T, U>(self: List<T>, partialFunction: PartialFunction.PartialFunction<T, U>): Option.Option<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	local node: any = self
	for _ = 1, self._size do
		local result: any = partialFunction:ApplyOrElse(node._head, returnFallback)
		if result ~= FALLBACK then
			return Option.some(result)
		end

		node = node._tail
	end

	return Option.none()
end

--[=[
	Combines the elements into one value, from the first to the last. `f` receives the value so far,
	which starts as `zero`, and the next element, and returns the new value so far.

	```lua
	print(List.of("a", "b", "c"):FoldLeft("", function(text: string, letter: string)
		return text .. letter
	end)) --> abc
	```

	@param zero U -- The value to start with, which is the result for the empty list
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function List.FoldLeft<T, U>(self: List<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	assert(type(f) == "function", "Bad f")

	local accumulator = zero
	local node: any = self
	for _ = 1, self._size do
		accumulator = f(accumulator, node._head)
		node = node._tail
	end

	return accumulator
end

--[=[
	Combines the elements into one value, from the last to the first. `f` receives the next element
	and the value so far, which starts as `zero`, and returns the new value so far.

	```lua
	print(List.of("a", "b", "c"):FoldRight("", function(letter: string, text: string)
		return text .. letter
	end)) --> cba
	```

	The elements are read into an array first, so this works for a list of any length.

	@param zero U -- The value to start with, which is the result for the empty list
	@param f (value: T, accumulator: U) -> U
	@return U
]=]
function List.FoldRight<T, U>(self: List<T>, zero: U, f: (value: T, accumulator: U) -> U): U
	assert(type(f) == "function", "Bad f")

	return ScalaArrayOps.foldRight(toArray(self), zero, f)
end

--[=[
	The same as [List.FoldLeft]. In Scala `fold` may combine the elements in any order, and here
	the order is always from the first to the last.

	```lua
	print(List.of(1, 2, 3):Fold(10, function(total: number, value: number)
		return total + value
	end)) --> 16
	```

	@param zero U -- The value to start with, which is the result for the empty list
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function List.Fold<T, U>(self: List<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	return List.FoldLeft(self, zero, f)
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. This is the same as [List.ReduceLeft]. Errors when the list is empty: use
	[List.ReduceOption] or [List.FoldLeft] when it may be.

	```lua
	print(List.of(1, 2, 3):Reduce(function(total: number, value: number)
		return total + value
	end)) --> 6
	List.empty():Reduce(function(total: number, value: number)
		return total + value
	end) --> error: [List.Reduce] - empty collection
	```

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function List.Reduce<T>(self: List<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[List.Reduce] - empty collection")
	end

	return reduceLeft(self, f)
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. Errors when the list is empty.

	```lua
	print(List.of(1, 2, 3):ReduceLeft(function(result: number, value: number)
		return result - value
	end)) --> -4
	```

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function List.ReduceLeft<T>(self: List<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[List.ReduceLeft] - empty collection")
	end

	return reduceLeft(self, f)
end

--[=[
	Combines the elements into one value, from the last to the first, starting with the last
	element. Errors when the list is empty.

	```lua
	print(List.of(1, 2, 3):ReduceRight(function(value: number, result: number)
		return value - result
	end)) --> 2
	```

	@param f (value: T, accumulator: T) -> T
	@return T
]=]
function List.ReduceRight<T>(self: List<T>, f: (value: T, accumulator: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		error("[List.ReduceRight] - empty collection")
	end

	return ScalaArrayOps.reduceRight(toArray(self), f)
end

--[=[
	Combines the elements like [List.Reduce], and returns the result in a `Some`, or `None` when
	the list is empty.

	```lua
	print(List.of(1, 2, 3):ReduceOption(math.max)) --> Some(3)
	print(List.empty():ReduceOption(math.max)) --> None
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function List.ReduceOption<T>(self: List<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(reduceLeft(self, f))
end

--[=[
	Combines the elements like [List.ReduceLeft], and returns the result in a `Some`, or `None`
	when the list is empty.

	```lua
	print(List.of(1, 2, 3):ReduceLeftOption(function(result: number, value: number)
		return result - value
	end)) --> Some(-4)
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function List.ReduceLeftOption<T>(self: List<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(reduceLeft(self, f))
end

--[=[
	Combines the elements like [List.ReduceRight], and returns the result in a `Some`, or `None`
	when the list is empty.

	```lua
	print(List.of(1, 2, 3):ReduceRightOption(function(value: number, result: number)
		return value - result
	end)) --> Some(2)
	```

	@param f (value: T, accumulator: T) -> T
	@return Option<T>
]=]
function List.ReduceRightOption<T>(self: List<T>, f: (value: T, accumulator: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.reduceRight(toArray(self), f))
end

--[=[
	Returns the sum of a list of numbers, which is 0 for the empty list. The elements are added
	with `+`.

	```lua
	print(List.of(1, 2, 3):Sum()) --> 6
	```

	@return number
]=]
function List.Sum(self: List<number>): number
	local total = 0
	local node: any = self
	for _ = 1, self._size do
		total += node._head
		node = node._tail
	end

	return total
end

--[=[
	Returns the product of a list of numbers, which is 1 for the empty list. The elements are
	multiplied with `*`.

	```lua
	print(List.of(2, 3, 4):Product()) --> 24
	```

	@return number
]=]
function List.Product(self: List<number>): number
	local total = 1
	local node: any = self
	for _ = 1, self._size do
		total *= node._head
		node = node._tail
	end

	return total
end

--[=[
	Returns the smallest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the smallest, the first of them is returned. Errors when the
	list is empty.

	```lua
	print(List.of(3, 1, 2):Min()) --> 1
	print(List.of("pear", "fig", "apple"):Min(Ordering.by(function(word: string)
		return #word
	end))) --> fig
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function List.Min<T>(self: List<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[List.Min] - empty collection")
	end

	return minimum(self, comparing(ordering))
end

--[=[
	Returns the largest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the largest, the first of them is returned. Errors when the
	list is empty.

	```lua
	print(List.of(3, 1, 2):Max()) --> 3
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function List.Max<T>(self: List<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[List.Max] - empty collection")
	end

	return maximum(self, comparing(ordering))
end

--[=[
	Returns the element for which `f` gives the smallest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	smallest result, the first of them is returned. `f` is called once for each element. Errors
	when the list is empty.

	```lua
	print(List.of("pear", "fig", "apple"):MinBy(function(word: string)
		return #word
	end)) --> fig
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function List.MinBy<T, U>(self: List<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[List.MinBy] - empty collection")
	end

	return minimumBy(self, f, comparing(ordering))
end

--[=[
	Returns the element for which `f` gives the largest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	largest result, the first of them is returned. `f` is called once for each element. Errors
	when the list is empty.

	```lua
	print(List.of("pear", "fig", "apple"):MaxBy(function(word: string)
		return #word
	end)) --> apple
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function List.MaxBy<T, U>(self: List<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		error("[List.MaxBy] - empty collection")
	end

	return maximumBy(self, f, comparing(ordering))
end

--[=[
	Returns a `Some` holding the smallest element, like [List.Min], or `None` when the list is
	empty.

	```lua
	print(List.of(3, 1, 2):MinOption()) --> Some(1)
	print(List.empty():MinOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function List.MinOption<T>(self: List<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(minimum(self, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the largest element, like [List.Max], or `None` when the list is
	empty.

	```lua
	print(List.of(3, 1, 2):MaxOption()) --> Some(3)
	print(List.empty():MaxOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function List.MaxOption<T>(self: List<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(maximum(self, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the element for which `f` gives the smallest result, like
	[List.MinBy], or `None` when the list is empty.

	```lua
	print(List.of("pear", "fig"):MinByOption(function(word: string)
		return #word
	end)) --> Some(fig)
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function List.MinByOption<T, U>(self: List<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): Option.Option<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(minimumBy(self, f, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the element for which `f` gives the largest result, like
	[List.MaxBy], or `None` when the list is empty.

	```lua
	print(List.of("pear", "fig"):MaxByOption(function(word: string)
		return #word
	end)) --> Some(pear)
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function List.MaxByOption<T, U>(self: List<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): Option.Option<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if self._size == 0 then
		return Option.none()
	end

	return Option.some(maximumBy(self, f, comparing(ordering)))
end

--[=[
	Calls `f` with every element, in order.

	```lua
	List.of("a", "b"):ForEach(print)
	--> a
	--> b
	```

	@param f (value: T) -> ()
]=]
function List.ForEach<T>(self: List<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local node: any = self
	for _ = 1, self._size do
		f(node._head)
		node = node._tail
	end
end

--[=[
	Joins the elements into a string, each shown with [ScalaRunTime.stringOf]. Without arguments
	nothing goes between them. One argument is the separator. With more arguments they are what goes
	before the first element, the separator, and what goes after the last element, as in Scala's
	`mkString(start, sep, end)`, and one that is left out is the empty string.

	```lua
	local list = List.of(1, 2, 3)

	print(list:MkString()) --> 123
	print(list:MkString(", ")) --> 1, 2, 3
	print(list:MkString("[", ", ", "]")) --> [1, 2, 3]
	```

	@param startOrSeparator string? -- The separator, or what goes before the first element when more arguments follow
	@param separator string? -- What goes between the elements
	@param finish string? -- What goes after the last element
	@return string
]=]
function List.MkString<T>(self: List<T>, startOrSeparator: string?, separator: string?, finish: string?): string
	assert(startOrSeparator == nil or type(startOrSeparator) == "string", "Bad startOrSeparator")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(finish == nil or type(finish) == "string", "Bad finish")

	local elements = toArray(self)
	if separator == nil and finish == nil then
		return ScalaArrayOps.mkString(elements, startOrSeparator)
	end

	return ScalaArrayOps.mkString(elements, separator, startOrSeparator, finish)
end

--[=[
	Returns a new array of the elements, in order. The array is a copy, so changing it does not
	change the list.

	```lua
	local list = List.of(1, 2, 3)
	local array = list:ToArray()
	table.insert(array, 4)

	print(table.concat(array, ", ")) --> 1, 2, 3, 4
	print(list) --> List(1, 2, 3)
	```

	@return { T }
]=]
function List.ToArray<T>(self: List<T>): { T }
	return toArray(self)
end

--[=[
	Returns a [HashSet] of the elements. Equal elements become one, at the position of the first.
	This is `HashSet.from(list)`.

	```lua
	print(List.of(1, 2, 1, 3):ToSet()) --> HashSet(1, 2, 3)
	```

	Errors when an element is NaN, which a set cannot hold. An element that a different object can
	be equal to, such as a [Tuple] or a `Color3`, is compared with the other such elements one by
	one, so this takes time proportional to the square of the number of different such elements
	(see [HashSet]).

	@return HashSet<T>
]=]
function List.ToSet<T>(self: List<T>): HashSet.HashSet<T>
	return HashSet.from(self)
end

--[=[
	Returns a [HashMap] of a list of [Tuple]s of a key and a value. A key that occurs more than once
	is held once, at the position of the first, with the value that came last. This is
	`HashMap.from(list)`, after every element is checked to be a tuple of two.

	```lua
	print(List.of(Tuple.new("a", 1), Tuple.new("b", 2)):ToMap()) --> HashMap(a -> 1, b -> 2)
	List.of("a"):ToMap() --> error: [List.ToMap] - expected a Tuple of 2, got a
	```

	Errors when an element is not a tuple of two, when a key is `nil` or NaN, and when a value is
	`nil`. A key that a different object can be equal to, such as a [Tuple] or a `Color3`, is
	compared with the other such keys one by one, so this takes time proportional to the square of
	the number of different such keys (see [HashMap]).

	@return HashMap<K, V>
]=]
function List.ToMap<K, V>(self: List<Tuple.Tuple<K, V>>): HashMap.HashMap<K, V>
	local node: any = self
	for _ = 1, self._size do
		expectPair(node._head, "ToMap")
		node = node._tail
	end

	return HashMap.from(self)
end

--[=[
	Converts the list into another collection by handing it to the collection's `from`:
	`list:To(HashSet)` is a set of the elements. This is Scala's `to`.

	```lua
	print(List.of(1, 2, 1):To(HashSet)) --> HashSet(1, 2)
	```

	@param factory { from: (source: List<T>) -> C } -- A collection class, such as [IArray] or [HashSet]
	@return C
]=]
function List.To<T, C>(self: List<T>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function List.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. Without this a list that holds NaN
	-- would not be equal to itself, which it is in Scala.
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= List or self._size ~= other._size then
		return false
	end

	-- The two lists have the same size and both end in the one empty list, so the walks meet there
	-- at the latest. They meet earlier at a tail that both lists share, which is a list compared
	-- with itself and so equal whatever it holds. Scala's List equality stops there too.
	local node: any = self
	local otherNode: any = other
	repeat
		if node._head ~= otherNode._head then
			return false
		end

		node = node._tail
		otherNode = otherNode._tail
	until rawequal(node, otherNode)

	return true
end

function List.__tostring(self: any): string
	local size = self._size
	local parts = table.create(size)
	local node: any = self
	for index = 1, size do
		parts[index] = ScalaRunTime.stringOf(node._head)
		node = node._tail
	end

	return "List(" .. table.concat(parts, ", ") .. ")"
end

function List.__len(self: any): number
	return self._size
end

function List.__iter(self: any): () -> (number?, any)
	local node: any = self
	local index = 0

	return function(): (number?, any)
		if node._size == 0 then
			return nil, nil
		end

		local value = node._head
		node = node._tail
		index += 1

		return index, value
	end
end

return List
