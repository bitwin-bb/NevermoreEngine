--!strict
--[=[
	An immutable set: a collection that holds every element once, and that can tell quickly whether
	it holds a value. Use it to remember what has been seen, unlocked or selected, and to combine
	such groups with unions, intersections and differences. It is named `HashSet` because Nevermore
	already has a `Set` module.

	https://www.scala-lang.org/api/current/scala/collection/immutable/HashSet.html

	```lua
	local unlocked = HashSet.of("sword", "shield")
	local afterQuest = unlocked:Incl("bow"):Incl("sword")

	print(afterQuest) --> HashSet(sword, shield, bow)
	print(unlocked) --> HashSet(sword, shield)

	local required = HashSet.of("bow", "rope")

	print(required:SubsetOf(afterQuest)) --> false
	print(required:Diff(afterQuest)) --> HashSet(rope)
	```

	Sets are immutable. A method that adds or removes elements leaves the set it was called on
	unchanged and returns another set, or that same set when there is nothing to add or remove.
	Sets compare by value: two sets are `==` when they hold the same elements, in whatever order
	those were added.

	The elements are kept in the order in which they were added, and every method reads them in that
	order. A generic `for` loop yields the elements alone, and `#set` is the number of elements.

	```lua
	for element in HashSet.of("a", "b") do
		print(element)
	end
	--> a
	--> b
	```

	Elements are compared with `==`, so a value object such as a [Tuple], an [Option], an instance
	of a case class or another set is found by its contents.

	```lua
	local visited = HashSet.of(Tuple.new(1, 1), Tuple.new(1, 2))

	print(visited:Contains(Tuple.new(1, 2))) --> true
	print(visited:Incl(Tuple.new(1, 1)):Size()) --> 2
	```

	:::info
	Scala's operators are methods here: `+` is [HashSet.Incl], `-` is [HashSet.Excl], `++` and `|`
	are [HashSet.Concat] and [HashSet.Union], `&` is [HashSet.Intersect], and `--` and `&~` are
	[HashSet.RemovedAll] and [HashSet.Diff]. Scala's `set(element)` is [HashSet.Contains].
	:::

	:::info
	Scala's `HashSet` makes no promise about the order of its elements. Here the order is always the
	order in which the elements were added, and an element that is removed and added again goes to
	the end. The order plays no part in whether two sets are equal.
	:::

	:::info
	A set cannot hold `nil`. It cannot hold a value that is not equal to itself either, because
	such a value could never be found again: that is NaN, and a [Tuple] that holds NaN. Adding one
	is an error, and asking for one is not: [HashSet.Contains] returns false. An object of this
	package that holds NaN, such as `Option.some(0 / 0)`, is equal to itself and to no other
	object, so a set can hold it, and finds it by that same object only. As in a Luau table, `0`
	and `-0` are the same element.
	:::

	:::info
	The methods that need a position or another order, such as `Last`, `Take` and `Sorted`, belong
	to the sequences. Convert the set first, as in `set:To(List)`.
	:::

	:::tip
	[HashSet.Contains] takes constant time for most elements. Every method that returns a changed
	set copies the set, which takes time proportional to its size. Build a large set in one go with
	[HashSet.from] or [HashSet.Concat] instead of calling [HashSet.Incl] in a loop.
	:::

	:::warning
	An element that a different object can be equal to (a [Tuple], an [Option], an instance of a
	case class, another collection, or a Roblox datatype such as a `Color3`) is found by comparing
	it with the other such elements one by one. Looking one up takes time proportional to the number
	of such elements in the set. Adding values that may repeat compares each new one with those
	already held, so making a set of them ([HashSet.from], [HashSet.Concat], [HashSet.Map] and the
	like) takes time proportional to the square of their number. Keeping part of a set
	([HashSet.Filter], [HashSet.Partition], [HashSet.Excl]) does not compare its elements with each
	other. [HashSet.Intersect] and [HashSet.Diff] look up each element of this set in a `source`
	that is a set, and each element of any other `source` in this set. An object whose
	`__metatable` field shows a table without `__eq` in place of its metatable is found by identity
	only (see [ScalaKeyIndex.isStructuralKey]).
	:::

	:::warning
	An element must not change what it is equal to while it is in a set. A [Tuple] can be assigned
	to, so do not change one that a set holds.
	:::

	@class HashSet
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaKeyIndex = require("ScalaKeyIndex")

local HashSet = {}
HashSet.ClassName = "HashSet"
HashSet.__index = HashSet

export type HashSet<T> = typeof(setmetatable(
	{} :: {
		_elements: { T },
		_index: ScalaKeyIndex.ScalaKeyIndex<T, boolean>,
	},
	{} :: typeof({
		__index = HashSet,
		__iter = (nil :: any) :: (self: any) -> () -> any,
	})
))

local EMPTY: HashSet<any> = table.freeze(setmetatable({
	_elements = table.freeze({}),
	_index = ScalaKeyIndex.new(),
}, HashSet)) :: any

--[[
	Wraps the elements of a set, in order and without duplicates, and the index that holds exactly
	those elements. The set keeps both, so neither may be changed afterwards.
]]
local function construct<T>(elements: { T }, index: ScalaKeyIndex.ScalaKeyIndex<T, boolean>): HashSet<T>
	if #elements == 0 then
		return EMPTY
	end

	return table.freeze(setmetatable({
		_elements = table.freeze(elements),
		_index = index,
	}, HashSet)) :: any
end

local function checkElement(element: any, method: string): ()
	if element == nil then
		error(string.format("[HashSet.%s] - nil cannot be an element", method))
	end

	-- NaN is not equal to itself, and neither is a Tuple that holds it
	if element ~= element then
		error(string.format("[HashSet.%s] - NaN cannot be an element", method))
	end
end

--[[
	Makes a set of the first `size` values of an array that nothing else holds. Of several equal
	values the first is kept. The array is reused as the array of the set when it has no duplicates.
]]
local function distinct(candidates: { any }, size: number, method: string): HashSet<any>
	local index: ScalaKeyIndex.ScalaKeyIndex<any, boolean> = ScalaKeyIndex.new()
	local count = 0
	for position = 1, size do
		local element = candidates[position]
		checkElement(element, method)

		if index:Set(element, true) then
			count += 1
			candidates[count] = element
		end
	end

	if count < size then
		candidates = table.move(candidates, 1, count, 1, table.create(count))
	end

	return construct(candidates, index)
end

--[[
	Returns the set that holds `kept` where `kept` and `removed` are, between them, the elements of
	`set`, each in the order of the set. `kept` becomes the array of the result. The elements of a
	set are already distinct, so the index is built from them without searching: removing elements
	from a copy of the index, or adding them one by one, compares each value object with the others.
]]
local function subset<T>(set: HashSet<T>, kept: { T }, removed: { T }): HashSet<T>
	if #removed == 0 then
		return set
	end

	local keptCount = #kept
	if keptCount == 0 then
		return EMPTY
	end

	return construct(kept, ScalaKeyIndex.fromDistinct(kept, table.create(keptCount, true)))
end

-- Returns the elements of an iterable. The array may belong to the caller or to a set, so it must
-- not be changed or kept.
local function elementsOf(source: any): { any }
	if getmetatable(source) == HashSet then
		return source._elements
	end

	return ScalaArrayOps.toArray(source)
end

--[[
	Returns an index that holds the elements of `set` that are also in `source`, and maybe more. The
	index of a set is returned as it is, so it must not be changed. Any other source is walked once
	and each of its elements is looked up in `set`, so only what `set` holds is indexed: indexing the
	whole source would cost the square of its value objects.
]]
local function sharedWith<T>(set: HashSet<T>, source: any): ScalaKeyIndex.ScalaKeyIndex<any, boolean>
	if getmetatable(source) == HashSet then
		return source._index
	end

	local array = ScalaArrayOps.toArray(source)
	local own = set._index
	local shared: ScalaKeyIndex.ScalaKeyIndex<any, boolean> = ScalaKeyIndex.new()
	for position = 1, #array do
		local element = array[position]

		-- A value that is not equal to itself, as NaN is, is never found
		if own:Has(element) then
			shared:Set(element, true)
		end
	end

	return shared
end

local function comparing<T>(ordering: Ordering.Ordering<T>?): (a: T, b: T) -> number
	local resolved: Ordering.Ordering<T> = ordering or Ordering.natural() :: any

	return function(a: T, b: T): number
		return resolved:Compare(a, b)
	end
end

--[=[
	Constructs a set of the values given. A value that is given more than once is held once, at the
	position of the first.

	```lua
	print(HashSet.of(1, 2, 2, 3)) --> HashSet(1, 2, 3)
	print(HashSet.of()) --> HashSet()
	```

	Errors when a value is `nil` or NaN.

	@param ... T -- The elements
	@return HashSet<T>
]=]
function HashSet.of<T>(...: T): HashSet<T>
	return distinct({ ... }, select("#", ...), "of")
end

--[=[
	Returns the set that holds nothing. There is one such set: every call returns the same object,
	and so does every method whose result holds nothing.

	```lua
	print(HashSet.empty()) --> HashSet()
	print(rawequal(HashSet.of(1):Excl(1), HashSet.empty())) --> true
	```

	@return HashSet<T>
]=]
function HashSet.empty<T>(): HashSet<T>
	return EMPTY
end

--[=[
	Constructs a set of the elements of any iterable: a plain array, or any collection of this
	package or an [Option] (see [ScalaArrayOps.isIterable]). An element that occurs more than once
	is held once, at the position of the first. A set is returned as it is.

	```lua
	print(HashSet.from({ "a", "b", "a" })) --> HashSet(a, b)
	print(HashSet.from(Option.some(1))) --> HashSet(1)
	```

	The source is copied, so changing the array afterwards does not change the set. Errors when the
	source is not iterable, and when an element is `nil` or NaN.

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.from<T>(source: any): HashSet<T>
	-- Not isHashSet, which is also true for the class table: only a real set may be handed back
	if getmetatable(source) == HashSet then
		return source
	end

	local elements = ScalaArrayOps.copyOf(source)

	return distinct(elements, #elements, "from")
end

--[=[
	Returns whether a value is a set.

	```lua
	print(HashSet.isHashSet(HashSet.of(1))) --> true
	print(HashSet.isHashSet({ 1 })) --> false
	```

	@param value any
	@return boolean
]=]
function HashSet.isHashSet(value: any): boolean
	return DuckTypeUtils.isImplementation(HashSet, value)
end

--[=[
	Returns true when the set holds a value equal to `element`. This is also what Scala's
	`set(element)` returns. `nil` and NaN are never held, so the result for them is false.

	```lua
	local set = HashSet.of("a", "b")

	print(set:Contains("a"), set:Contains("c")) --> true false
	```

	@param element T
	@return boolean
]=]
function HashSet.Contains<T>(self: HashSet<T>, element: T): boolean
	return self._index:Has(element)
end

--[=[
	Returns the number of elements. `#set` is the same.

	```lua
	local set = HashSet.of("a", "b", "a")

	print(set:Size(), #set) --> 2 2
	```

	@return number
]=]
function HashSet.Size<T>(self: HashSet<T>): number
	return #self._elements
end

--[=[
	Returns true when the set holds nothing.

	```lua
	print(HashSet.empty():IsEmpty(), HashSet.of(1):IsEmpty()) --> true false
	```

	@return boolean
]=]
function HashSet.IsEmpty<T>(self: HashSet<T>): boolean
	return #self._elements == 0
end

--[=[
	Returns true when the set holds at least one element.

	```lua
	print(HashSet.of(1):NonEmpty(), HashSet.empty():NonEmpty()) --> true false
	```

	@return boolean
]=]
function HashSet.NonEmpty<T>(self: HashSet<T>): boolean
	return #self._elements > 0
end

--[=[
	Returns a set that also holds `element`, which goes after the other elements. Returns this set
	itself when it already holds the element. This is Scala's `+`.

	```lua
	local set = HashSet.of(1, 2)

	print(set:Incl(3)) --> HashSet(1, 2, 3)
	print(rawequal(set:Incl(1), set)) --> true
	```

	Errors when the element is `nil` or NaN.

	@param element T
	@return HashSet<T>
]=]
function HashSet.Incl<T>(self: HashSet<T>, element: T): HashSet<T>
	checkElement(element, "Incl")

	if self._index:Has(element) then
		return self
	end

	local index = self._index:Clone()
	index:Set(element, true)

	return construct(ScalaArrayOps.appended(self._elements, element), index)
end

--[=[
	Returns a set without `element`. The other elements keep their order. Returns this set itself
	when it does not hold the element, which is always the case for `nil` and NaN. This is Scala's
	`-`.

	```lua
	print(HashSet.of(1, 2, 3):Excl(2)) --> HashSet(1, 3)
	```

	@param element T
	@return HashSet<T>
]=]
function HashSet.Excl<T>(self: HashSet<T>, element: T): HashSet<T>
	if not self._index:Has(element) then
		return self
	end

	local elements = self._elements
	local size = #elements
	if size == 1 then
		return EMPTY
	end

	-- Found the way the index finds it, so that both drop the same element: a structural element
	-- with == among the structural ones only, and any other the way a Luau table finds a key, which
	-- is by identity for a table or a userdata even when == would call it equal to another one (a
	-- hidden metatable).
	local structural = ScalaKeyIndex.isStructuralKey(element)
	local found = size
	for position = 1, size - 1 do
		local held = elements[position]
		local matches = if structural
			then element == held and ScalaKeyIndex.isStructuralKey(held)
			else rawequal(element, held)
		if matches then
			found = position
			break
		end
	end

	local remaining = table.create(size - 1)
	table.move(elements, 1, found - 1, 1, remaining)
	table.move(elements, found + 1, size, found, remaining)

	local index = self._index:Clone()
	index:Remove(element)

	return construct(remaining, index)
end

--[=[
	Returns a set that also holds the elements of `source`, which can be any iterable. The elements
	of this set keep their order, and the elements that are new follow in the order of `source`.
	This is Scala's `++`.

	```lua
	print(HashSet.of(1, 2):Concat({ 3, 2, 4 })) --> HashSet(1, 2, 3, 4)
	print(HashSet.of(1, 2):Concat(HashSet.of(0, 1))) --> HashSet(1, 2, 0)
	```

	Errors when `source` is not iterable, and when one of its elements is `nil` or NaN.

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.Concat<T>(self: HashSet<T>, source: any): HashSet<T>
	local added = elementsOf(source)
	local addedSize = #added
	if addedSize == 0 then
		return self
	end

	local size = #self._elements
	local index = self._index:Clone()
	local elements = table.move(self._elements, 1, size, 1, table.create(size + addedSize))
	local count = size
	for position = 1, addedSize do
		local element = added[position]
		checkElement(element, "Concat")

		if index:Set(element, true) then
			count += 1
			elements[count] = element
		end
	end

	if count == size then
		return self
	end

	return construct(elements, index)
end

--[=[
	The same as [HashSet.Concat]. This is Scala's `union` and `|`.

	```lua
	print(HashSet.of(1, 2):Union(HashSet.of(2, 3))) --> HashSet(1, 2, 3)
	```

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.Union<T>(self: HashSet<T>, source: any): HashSet<T>
	return HashSet.Concat(self, source)
end

--[=[
	Returns a set of the elements of this set that are also in `source`, which can be any iterable.
	They keep the order they have in this set. This is Scala's `&`.

	```lua
	print(HashSet.of(1, 2, 3):Intersect(HashSet.of(3, 4, 1))) --> HashSet(1, 3)
	print(HashSet.of(1, 2, 3):Intersect({ 2, 5 })) --> HashSet(2)
	```

	Errors when `source` is not iterable, and when it is an array with a `nil` in it.

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.Intersect<T>(self: HashSet<T>, source: any): HashSet<T>
	local others = sharedWith(self, source)
	local kept, removed = ScalaArrayOps.partition(self._elements, function(element: T): boolean
		return others:Has(element)
	end)

	return subset(self, kept, removed)
end

--[=[
	Returns a set of the elements of this set that are not in `source`, which can be any iterable.
	They keep their order. This is Scala's `&~`.

	```lua
	print(HashSet.of(1, 2, 3):Diff({ 2, 4 })) --> HashSet(1, 3)
	```

	Errors when `source` is not iterable, and when it is an array with a `nil` in it.

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.Diff<T>(self: HashSet<T>, source: any): HashSet<T>
	local others = sharedWith(self, source)
	local removed, kept = ScalaArrayOps.partition(self._elements, function(element: T): boolean
		return others:Has(element)
	end)

	return subset(self, kept, removed)
end

--[=[
	The same as [HashSet.Diff]. This is Scala's `--`.

	```lua
	print(HashSet.of(1, 2, 3):RemovedAll(HashSet.of(1, 3))) --> HashSet(2)
	```

	@param source IterableOnce<T>
	@return HashSet<T>
]=]
function HashSet.RemovedAll<T>(self: HashSet<T>, source: any): HashSet<T>
	return HashSet.Diff(self, source)
end

--[=[
	Returns true when every element of this set is also in `other`. The empty set is a subset of
	every set, and a set is a subset of itself.

	```lua
	print(HashSet.of(1, 2):SubsetOf(HashSet.of(3, 2, 1))) --> true
	print(HashSet.of(1, 4):SubsetOf(HashSet.of(3, 2, 1))) --> false
	```

	@param other HashSet<T>
	@return boolean
]=]
function HashSet.SubsetOf<T>(self: HashSet<T>, other: HashSet<T>): boolean
	-- Not isHashSet: this reads the other set's private fields, which only a real set of this module
	-- has, and isHashSet raises its own error for an object whose class errors on a missing member
	assert(getmetatable(other :: any) == HashSet, "Bad other")

	local elements = self._elements
	local size = #elements
	if size > #other._elements then
		return false
	end

	local otherIndex = other._index
	for position = 1, size do
		if not otherIndex:Has(elements[position]) then
			return false
		end
	end

	return true
end

--[=[
	Returns a set of the results of applying `f` to every element. Results that are equal become
	one element, at the position of the first, so the result can be smaller than this set.

	```lua
	print(HashSet.of(1, 2, 3, 4):Map(function(value: number)
		return value % 3
	end)) --> HashSet(1, 2, 0)
	```

	Errors when `f` returns `nil` or NaN.

	@param f (value: T) -> U
	@return HashSet<U>
]=]
function HashSet.Map<T, U>(self: HashSet<T>, f: (value: T) -> U): HashSet<U>
	assert(type(f) == "function", "Bad f")

	local mapped = ScalaArrayOps.map(self._elements, f)

	return distinct(mapped, #mapped, "Map")
end

--[=[
	Applies `f` to every element and returns a set of the elements of everything it returns. `f`
	returns any iterable: an array, another set, an [Option]. Elements that are equal become one
	element, at the position of the first.

	```lua
	print(HashSet.of(1, 2):FlatMap(function(value: number)
		return { value, value + 1 }
	end)) --> HashSet(1, 2, 3)
	```

	Errors when `f` returns something that is not iterable, and when an element of what it returns
	is `nil` or NaN.

	@param f (value: T) -> IterableOnce<U>
	@return HashSet<U>
]=]
function HashSet.FlatMap<T>(self: HashSet<T>, f: (value: T) -> any): HashSet<any>
	assert(type(f) == "function", "Bad f")

	local index: ScalaKeyIndex.ScalaKeyIndex<any, boolean> = ScalaKeyIndex.new()
	local elements = {}
	local count = 0

	local own = self._elements
	for ownPosition = 1, #own do
		local produced = f(own[ownPosition])
		local inner = elementsOf(produced)
		for position = 1, #inner do
			local element = inner[position]
			checkElement(element, "FlatMap")

			if index:Set(element, true) then
				count += 1
				elements[count] = element
			end
		end
	end

	return construct(elements, index)
end

--[=[
	Returns a set of the elements that pass the predicate. They keep their order.

	```lua
	print(HashSet.of(1, 2, 3, 4):Filter(function(value: number)
		return value % 2 == 0
	end)) --> HashSet(2, 4)
	```

	@param predicate (value: T) -> boolean
	@return HashSet<T>
]=]
function HashSet.Filter<T>(self: HashSet<T>, predicate: (value: T) -> boolean): HashSet<T>
	assert(type(predicate) == "function", "Bad predicate")

	local kept, removed = ScalaArrayOps.partition(self._elements, predicate)

	return subset(self, kept, removed)
end

--[=[
	Returns a set of the elements that fail the predicate. They keep their order.

	```lua
	print(HashSet.of(1, 2, 3, 4):FilterNot(function(value: number)
		return value % 2 == 0
	end)) --> HashSet(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return HashSet<T>
]=]
function HashSet.FilterNot<T>(self: HashSet<T>, predicate: (value: T) -> boolean): HashSet<T>
	assert(type(predicate) == "function", "Bad predicate")

	local removed, kept = ScalaArrayOps.partition(self._elements, predicate)

	return subset(self, kept, removed)
end

--[=[
	The same as [HashSet.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	`withFilter` returns a view that filters when it is read, and this returns a set at once.

	```lua
	print(HashSet.of(1, 2, 3, 4):WithFilter(function(value: number)
		return value > 2
	end)) --> HashSet(3, 4)
	```

	@param predicate (value: T) -> boolean
	@return HashSet<T>
]=]
function HashSet.WithFilter<T>(self: HashSet<T>, predicate: (value: T) -> boolean): HashSet<T>
	return HashSet.Filter(self, predicate)
end

--[=[
	Splits the set in two: a set of the elements that pass the predicate, and a set of the elements
	that fail it. Both keep the order of this set. The predicate is called once for each element.

	```lua
	local evens, odds = HashSet.of(1, 2, 3, 4):Partition(function(value: number)
		return value % 2 == 0
	end)

	print(evens) --> HashSet(2, 4)
	print(odds) --> HashSet(1, 3)
	```

	@param predicate (value: T) -> boolean
	@return HashSet<T> -- The elements that pass
	@return HashSet<T> -- The elements that fail
]=]
function HashSet.Partition<T>(self: HashSet<T>, predicate: (value: T) -> boolean): (HashSet<T>, HashSet<T>)
	assert(type(predicate) == "function", "Bad predicate")

	local passing, failing = ScalaArrayOps.partition(self._elements, predicate)

	return subset(self, passing, failing), subset(self, failing, passing)
end

--[=[
	Filters and maps in one pass: returns a set of the results of the partial function for the
	elements it is defined for. Results that are equal become one element, at the position of the
	first.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(HashSet.of(1, 2, 3, 4):Collect(half)) --> HashSet(1, 2)
	```

	Errors when the partial function returns `nil` or NaN.

	@param partialFunction PartialFunction<T, U>
	@return HashSet<U>
]=]
function HashSet.Collect<T, U>(self: HashSet<T>, partialFunction: PartialFunction.PartialFunction<T, U>): HashSet<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	local collected = ScalaArrayOps.collect(self._elements, partialFunction)

	return distinct(collected, #collected, "Collect")
end

--[=[
	Calls `f` with every element, in the order in which they were added.

	```lua
	HashSet.of("a", "b"):ForEach(print)
	--> a
	--> b
	```

	@param f (value: T) -> ()
]=]
function HashSet.ForEach<T>(self: HashSet<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local elements = self._elements
	for position = 1, #elements do
		f(elements[position])
	end
end

--[=[
	Returns true when at least one element passes the predicate. Stops at the first one that does.

	```lua
	print(HashSet.of(1, 2, 3):Exists(function(value: number)
		return value > 2
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function HashSet.Exists<T>(self: HashSet<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.exists(self._elements, predicate)
end

--[=[
	Returns true when every element passes the predicate, which is also the case for the empty set.
	Stops at the first element that fails.

	```lua
	print(HashSet.of(1, 2, 3):ForAll(function(value: number)
		return value > 0
	end)) --> true
	```

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function HashSet.ForAll<T>(self: HashSet<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.forAll(self._elements, predicate)
end

--[=[
	Returns the number of elements that pass the predicate.

	```lua
	print(HashSet.of(1, 2, 3, 4):Count(function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param predicate (value: T) -> boolean
	@return number
]=]
function HashSet.Count<T>(self: HashSet<T>, predicate: (value: T) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	return ScalaArrayOps.count(self._elements, predicate)
end

--[=[
	Returns a `Some` holding the first element that passes the predicate, in the order in which the
	elements were added, or `None` when none does.

	```lua
	print(HashSet.of(1, 2, 3, 4):Find(function(value: number)
		return value % 2 == 0
	end)) --> Some(2)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function HashSet.Find<T>(self: HashSet<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	local found = ScalaArrayOps.find(self._elements, predicate)

	return Option.of(found)
end

--[=[
	Combines the elements into one value, in the order in which they were added. `f` receives the
	value so far, which starts as `zero`, and the next element, and returns the new value so far.

	```lua
	print(HashSet.of("a", "b", "c"):FoldLeft("", function(text: string, letter: string)
		return text .. letter
	end)) --> abc
	```

	@param zero U -- The value to start with, which is the result for the empty set
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function HashSet.FoldLeft<T, U>(self: HashSet<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	assert(type(f) == "function", "Bad f")

	return ScalaArrayOps.foldLeft(self._elements, zero, f)
end

--[=[
	The same as [HashSet.FoldLeft]. In Scala `fold` may combine the elements in any order, and here
	the order is always the order in which they were added.

	```lua
	print(HashSet.of(1, 2, 3):Fold(10, function(total: number, value: number)
		return total + value
	end)) --> 16
	```

	@param zero U -- The value to start with, which is the result for the empty set
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function HashSet.Fold<T, U>(self: HashSet<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	return HashSet.FoldLeft(self, zero, f)
end

--[=[
	Combines the elements into one value, in the order in which they were added, starting with the
	first element. Errors when the set is empty: use [HashSet.ReduceOption] or [HashSet.FoldLeft]
	when it may be.

	```lua
	print(HashSet.of(1, 2, 3):Reduce(function(total: number, value: number)
		return total + value
	end)) --> 6
	HashSet.empty():Reduce(function(total: number, value: number)
		return total + value
	end) --> error: [HashSet.Reduce] - empty collection
	```

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function HashSet.Reduce<T>(self: HashSet<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	if #self._elements == 0 then
		error("[HashSet.Reduce] - empty collection")
	end

	return ScalaArrayOps.reduceLeft(self._elements, f)
end

--[=[
	Combines the elements like [HashSet.Reduce], and returns the result in a `Some`, or `None` when
	the set is empty.

	```lua
	print(HashSet.of(1, 2, 3):ReduceOption(math.max)) --> Some(3)
	print(HashSet.empty():ReduceOption(math.max)) --> None
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function HashSet.ReduceOption<T>(self: HashSet<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if #self._elements == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.reduceLeft(self._elements, f))
end

--[=[
	Returns the sum of a set of numbers, which is 0 for the empty set.

	```lua
	print(HashSet.of(1, 2, 3):Sum()) --> 6
	```

	@return number
]=]
function HashSet.Sum(self: HashSet<number>): number
	return ScalaArrayOps.sum(self._elements)
end

--[=[
	Returns the product of a set of numbers, which is 1 for the empty set.

	```lua
	print(HashSet.of(2, 3, 4):Product()) --> 24
	```

	@return number
]=]
function HashSet.Product(self: HashSet<number>): number
	return ScalaArrayOps.product(self._elements)
end

--[=[
	Returns the smallest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the smallest, the one that was added first is returned. Errors
	when the set is empty.

	```lua
	print(HashSet.of(3, 1, 2):Min()) --> 1
	print(HashSet.of("pear", "fig", "apple"):Min(Ordering.by(function(word: string)
		return #word
	end))) --> fig
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function HashSet.Min<T>(self: HashSet<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		error("[HashSet.Min] - empty collection")
	end

	return ScalaArrayOps.min(self._elements, comparing(ordering))
end

--[=[
	Returns the largest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the largest, the one that was added first is returned. Errors
	when the set is empty.

	```lua
	print(HashSet.of(3, 1, 2):Max()) --> 3
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function HashSet.Max<T>(self: HashSet<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		error("[HashSet.Max] - empty collection")
	end

	return ScalaArrayOps.max(self._elements, comparing(ordering))
end

--[=[
	Returns a `Some` holding the smallest element, like [HashSet.Min], or `None` when the set is
	empty.

	```lua
	print(HashSet.of(3, 1, 2):MinOption()) --> Some(1)
	print(HashSet.empty():MinOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function HashSet.MinOption<T>(self: HashSet<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.min(self._elements, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the largest element, like [HashSet.Max], or `None` when the set is
	empty.

	```lua
	print(HashSet.of(3, 1, 2):MaxOption()) --> Some(3)
	print(HashSet.empty():MaxOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function HashSet.MaxOption<T>(self: HashSet<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.max(self._elements, comparing(ordering)))
end

--[=[
	Returns the element for which `f` gives the smallest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	smallest result, the one that was added first is returned. `f` is called once for each element.
	Errors when the set is empty.

	```lua
	print(HashSet.of("pear", "fig", "apple"):MinBy(function(word: string)
		return #word
	end)) --> fig
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function HashSet.MinBy<T, U>(self: HashSet<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		error("[HashSet.MinBy] - empty collection")
	end

	return ScalaArrayOps.minBy(self._elements, f, comparing(ordering))
end

--[=[
	Returns the element for which `f` gives the largest result. The results are compared with
	`ordering`, or with [Ordering.natural] when none is given. When several elements give the
	largest result, the one that was added first is returned. `f` is called once for each element.
	Errors when the set is empty.

	```lua
	print(HashSet.of("pear", "fig", "apple"):MaxBy(function(word: string)
		return #word
	end)) --> apple
	```

	@param f (value: T) -> U -- Returns what to compare the element by
	@param ordering Ordering<U>? -- Defaults to [Ordering.natural]
	@return T
]=]
function HashSet.MaxBy<T, U>(self: HashSet<T>, f: (value: T) -> U, ordering: Ordering.Ordering<U>?): T
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	if #self._elements == 0 then
		error("[HashSet.MaxBy] - empty collection")
	end

	return ScalaArrayOps.maxBy(self._elements, f, comparing(ordering))
end

--[=[
	Returns the element that was added first. Errors when the set is empty.

	```lua
	print(HashSet.of("a", "b"):Head()) --> a
	HashSet.empty():Head() --> error: [HashSet.Head] - head of empty HashSet
	```

	@return T
]=]
function HashSet.Head<T>(self: HashSet<T>): T
	local elements = self._elements
	if #elements == 0 then
		error("[HashSet.Head] - head of empty HashSet")
	end

	return elements[1]
end

--[=[
	Returns a `Some` holding the element that was added first, or `None` when the set is empty.

	```lua
	print(HashSet.of("a", "b"):HeadOption()) --> Some(a)
	print(HashSet.empty():HeadOption()) --> None
	```

	@return Option<T>
]=]
function HashSet.HeadOption<T>(self: HashSet<T>): Option.Option<T>
	local elements = self._elements
	if #elements == 0 then
		return Option.none()
	end

	return Option.some(elements[1])
end

--[=[
	Joins the elements into a string. Without arguments nothing goes between them. One argument is
	the separator. With more arguments they are what goes before the first element, the separator,
	and what goes after the last element, as in Scala's `mkString(start, sep, end)`, and one that
	is left out is the empty string.

	```lua
	local set = HashSet.of(1, 2, 3)

	print(set:MkString()) --> 123
	print(set:MkString(", ")) --> 1, 2, 3
	print(set:MkString("[", ", ", "]")) --> [1, 2, 3]
	```

	@param startOrSeparator string? -- The separator, or what goes before the first element when more arguments follow
	@param separator string? -- What goes between the elements
	@param finish string? -- What goes after the last element
	@return string
]=]
function HashSet.MkString<T>(self: HashSet<T>, startOrSeparator: string?, separator: string?, finish: string?): string
	assert(startOrSeparator == nil or type(startOrSeparator) == "string", "Bad startOrSeparator")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(finish == nil or type(finish) == "string", "Bad finish")

	if separator == nil and finish == nil then
		return ScalaArrayOps.mkString(self._elements, startOrSeparator)
	end

	return ScalaArrayOps.mkString(self._elements, separator, startOrSeparator, finish)
end

--[=[
	Returns a new array of the elements, in the order in which they were added. The array is a copy,
	so changing it does not change the set.

	```lua
	local set = HashSet.of(1, 2, 3)
	local array = set:ToArray()
	table.insert(array, 4)

	print(table.concat(array, ", ")) --> 1, 2, 3, 4
	print(set) --> HashSet(1, 2, 3)
	```

	@return { T }
]=]
function HashSet.ToArray<T>(self: HashSet<T>): { T }
	return table.clone(self._elements)
end

--[=[
	Converts the set into another collection by handing it to the collection's `from`: `set:To(List)`
	is a list of the elements, in the order of the set. This is Scala's `to`.

	```lua
	local entries = HashSet.of(Tuple.new("a", 1), Tuple.new("b", 2))

	print(entries:To(HashMap)) --> HashMap(a -> 1, b -> 2)
	```

	@param factory { from: (source: HashSet<T>) -> C } -- A collection class, such as [List]
	@return C
]=]
function HashSet.To<T, C>(self: HashSet<T>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function HashSet.__eq(self: any, other: any): boolean
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= HashSet then
		return false
	end

	local elements = self._elements
	local size = #elements
	if size ~= #other._elements then
		return false
	end

	local otherIndex = other._index
	for position = 1, size do
		if not otherIndex:Has(elements[position]) then
			return false
		end
	end

	return true
end

function HashSet.__tostring(self: any): string
	return ScalaArrayOps.mkString(self._elements, ", ", "HashSet(", ")")
end

function HashSet.__len(self: any): number
	return #self._elements
end

function HashSet.__iter(self: any): () -> any
	local elements = self._elements
	local position = 0

	return function(): any
		position += 1

		return elements[position]
	end
end

return HashSet
