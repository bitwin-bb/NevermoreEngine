--!strict
--[=[
	An immutable map: a collection that holds a value for each of its keys, and that finds the value
	of a key quickly. Use it to look things up by a name, an id or a position, and to keep data that
	changes over time without changing it in place, because every change returns another map.

	https://www.scala-lang.org/api/current/scala/collection/immutable/HashMap.html

	```lua
	local stock = HashMap.of("apple", 3, "pear", 0)
	local restocked = stock:Updated("pear", 5):Updated("fig", 2)

	print(restocked) --> HashMap(apple -> 3, pear -> 5, fig -> 2)
	print(stock) --> HashMap(apple -> 3, pear -> 0)

	print(restocked:Get("fig")) --> Some(2)
	print(restocked:Get("kiwi")) --> None
	print(restocked:GetOrElse("kiwi", 0)) --> 0
	```

	Maps are immutable. A method that adds, changes or removes entries leaves the map it was called
	on unchanged and returns another map. Some return that same map when they have nothing to
	change, as [HashMap.Removed] does for a key that the map does not hold. Maps compare by value:
	two maps are `==` when they hold the same keys with equal values, in whatever order those were
	added.

	The entries are kept in the order in which their keys were added, and every method reads them in
	that order. Giving a key another value keeps the position of the key. A generic `for` loop yields
	the key and the value of every entry, and `#map` is the number of entries.

	```lua
	for name, count in HashMap.of("apple", 3, "pear", 5) do
		print(name, count)
	end
	--> apple 3
	--> pear 5
	```

	Keys are compared with `==`, so a value object such as a [Tuple], an [Option] or an instance of
	a case class is found by its contents.

	```lua
	local tiles = HashMap.of(Tuple.new(0, 0), "grass", Tuple.new(1, 0), "water")

	print(tiles:Get(Tuple.new(1, 0))) --> Some(water)
	```

	:::info
	In Scala a map is a collection of pairs, and the functions given to its methods receive one
	tuple. Here they receive the key and the value as two arguments, and the function given to
	[HashMap.Map] returns two values. An entry is only made into a [Tuple] where it has to be one
	value: in [HashMap.ToArray], in the result of [HashMap.Find], and in what [HashMap.from],
	[HashMap.Concat] and the function given to [HashMap.FlatMap] hand in.
	:::

	:::info
	Scala's operators are methods here: `map(key)` is [HashMap.Apply], `+` is [HashMap.Updated],
	`-` is [HashMap.Removed], `++` is [HashMap.Concat] and `--` is [HashMap.RemovedAll].
	:::

	:::info
	Scala's `HashMap` makes no promise about the order of its entries. Here the order is always the
	order in which the keys were added, and a key that is removed and added again goes to the end.
	The order plays no part in whether two maps are equal.
	:::

	:::info
	A key cannot be `nil`, and it cannot be a value that is not equal to itself, because such a key
	could never be found again: that is NaN, and a [Tuple] that holds NaN. A value cannot be `nil`,
	and it can be NaN. Adding such a key or value is an error, and asking for one is not:
	[HashMap.Get] returns `None`. An object of this package that holds NaN, such as
	`Option.some(0 / 0)`, is equal to itself and to no other object, so it can be a key, and is
	found by that same object only. As in a Luau table, `0` and `-0` are the same key.
	:::

	:::info
	The methods of the sequences, such as `Sorted`, `Take` and `MkString`, are not repeated here.
	Convert the map first: `map:To(List)` is a list of pairs, and [HashMap.Keys] and
	[HashMap.Values] return arrays.
	:::

	:::tip
	[HashMap.Get] takes constant time for most keys. Every method that returns a changed map copies
	the map, which takes time proportional to its size. Build a large map in one go with
	[HashMap.from], [HashMap.fromTable] or [HashMap.Concat] instead of calling [HashMap.Updated] in
	a loop.
	:::

	:::warning
	A key that a different object can be equal to (a [Tuple], an [Option], an instance of a case
	class, a collection, or a Roblox datatype such as a `Color3`) is found by comparing it with the
	other such keys one by one. Looking one up takes time proportional to the number of such keys in
	the map, and so does each key that [HashMap.Updated], [HashMap.Concat], [HashMap.Removed] and
	[HashMap.RemovedAll] are given. Building a map of such keys with [HashMap.of], [HashMap.from],
	[HashMap.fromTable], [HashMap.Map] or [HashMap.FlatMap] takes time proportional to the square of
	their number. The
	methods that keep all or some of the keys of a map, such as [HashMap.MapValues],
	[HashMap.Transform], [HashMap.Filter] and [HashMap.Partition], do not compare keys. An object
	whose `__metatable` field shows a table without `__eq` in place of its metatable is found by
	identity only (see [ScalaKeyIndex.isStructuralKey]).
	:::

	:::warning
	A key must not change what it is equal to while it is in a map. A [Tuple] can be assigned to, so
	do not change one that a map holds as a key.
	:::

	@class HashMap
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local HashSet = require("HashSet")
local Option = require("Option")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaKeyIndex = require("ScalaKeyIndex")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local HashMap = {}
HashMap.ClassName = "HashMap"
HashMap.__index = HashMap

export type HashMap<K, V> = typeof(setmetatable(
	{} :: {
		_keys: { K },
		_values: { V },
		_index: ScalaKeyIndex.ScalaKeyIndex<K, V>,
	},
	{} :: typeof({
		__index = HashMap,
		__iter = (nil :: any) :: (self: any) -> () -> (any, any),
	})
))

-- The entries of a map that is being built. Unlike a map it is changed in place.
type Builder = {
	keys: { any },
	values: { any },
	index: ScalaKeyIndex.ScalaKeyIndex<any, any>,
	count: number,
	replaced: boolean,
}

local EMPTY: HashMap<any, any> = table.freeze(setmetatable({
	_keys = table.freeze({}),
	_values = table.freeze({}),
	_index = ScalaKeyIndex.new(),
}, HashMap)) :: any

-- Freezing a table twice is an error, and maps share the arrays that a change leaves as they are
local function frozen<T>(array: { T }): { T }
	if table.isfrozen(array) then
		return array
	end

	return table.freeze(array)
end

--[[
	Wraps the keys of a map in order, the value of every key at the position of the key, and the
	index that holds exactly those entries. The map keeps all three, so none of them may be changed
	afterwards.
]]
local function construct<K, V>(keys: { K }, values: { V }, index: ScalaKeyIndex.ScalaKeyIndex<K, V>): HashMap<K, V>
	if #keys == 0 then
		return EMPTY
	end

	return table.freeze(setmetatable({
		_keys = frozen(keys),
		_values = frozen(values),
		_index = index,
	}, HashMap)) :: any
end

local function checkKey(key: any, method: string): ()
	if key == nil then
		error(string.format("[HashMap.%s] - nil cannot be a key", method))
	end

	-- NaN is not equal to itself, and neither is a Tuple that holds it
	if key ~= key then
		error(string.format("[HashMap.%s] - NaN cannot be a key", method))
	end
end

local function checkValue(value: any, method: string): ()
	if value == nil then
		error(string.format("[HashMap.%s] - nil cannot be a value", method))
	end
end

-- True when putting `replacement` in the place of `previous` changes nothing. 0 and -0 are raw
-- equal, and they are still two values.
local function isSameValue(previous: any, replacement: any): boolean
	return rawequal(previous, replacement) and (previous ~= 0 or 1 / previous == 1 / replacement)
end

--[[
	Whether a plain table that is not iterable is a dictionary, which is what HashMap.from names
	fromTable for. fromTable would accept the two other such tables without an error and build a
	wrong map: an array whose positions start after 1 (a hole), and a class table, which a call of
	HashMap:from with a colon passes.
]]
local function isDictionary(source: { [any]: any }): boolean
	if rawequal(rawget(source, "__index"), source) then
		return false
	end

	for key in source do
		if type(key) == "number" and key >= 1 and key % 1 == 0 then
			return false
		end
	end

	return true
end

--[[
	Returns the position of a key that the map holds. A key is matched the way the index matches it,
	so that both find the same key: a structural key with == among the other structural keys, and
	any other key the way a Luau table finds it, which is by identity for a table or a userdata even
	when == calls it equal to another one (a metatable hidden behind a table).
]]
local function positionOf(keys: { any }, key: any): number
	local last = #keys
	if ScalaKeyIndex.isStructuralKey(key) then
		for position = 1, last - 1 do
			local held = keys[position]
			if key == held and ScalaKeyIndex.isStructuralKey(held) then
				return position
			end
		end
	else
		for position = 1, last - 1 do
			if rawequal(key, keys[position]) then
				return position
			end
		end
	end

	return last
end

-- Returns a copy of the array without the element at the position
local function without<T>(array: { T }, position: number): { T }
	local size = #array
	local remaining = table.create(size - 1)
	table.move(array, 1, position - 1, 1, remaining)
	table.move(array, position + 1, size, position, remaining)

	return remaining
end

local function newBuilder(capacity: number): Builder
	return {
		keys = table.create(capacity),
		values = table.create(capacity),
		index = ScalaKeyIndex.new(),
		count = 0,
		replaced = false,
	}
end

-- Returns a builder that starts with the entries of a map, and leaves room for `extra` more
local function builderOf(map: HashMap<any, any>, extra: number): Builder
	local size = #map._keys

	return {
		keys = table.move(map._keys, 1, size, 1, table.create(size + extra)),
		values = table.move(map._values, 1, size, 1, table.create(size + extra)),
		index = map._index:Clone(),
		count = size,
		replaced = false,
	}
end

--[[
	Adds an entry. A key that is there already keeps its position and gets the new value, which
	reaches the array of values when the map is built.
]]
local function put(builder: Builder, key: any, value: any, method: string): ()
	checkKey(key, method)
	checkValue(value, method)

	if builder.index:Set(key, value) then
		local count = builder.count + 1
		builder.count = count
		builder.keys[count] = key
		builder.values[count] = value
	else
		builder.replaced = true
	end
end

-- Adds the entries of a map
local function putMap(builder: Builder, map: HashMap<any, any>, method: string): ()
	local keys, values = map._keys, map._values
	for position = 1, #keys do
		put(builder, keys[position], values[position], method)
	end
end

-- Adds the entries that an array holds as tuples of a key and a value. The array is only read.
local function putTuples(builder: Builder, entries: { any }, method: string): ()
	for position = 1, #entries do
		local entry = entries[position]
		if not Tuple.isTuple(entry) or entry.n ~= 2 then
			error(string.format("[HashMap.%s] - expected a Tuple of 2, got %s", method, ScalaRunTime.stringOf(entry)))
		end

		put(builder, entry[1], entry[2], method)
	end
end

local function build(builder: Builder): HashMap<any, any>
	local keys, values, index = builder.keys, builder.values, builder.index
	if builder.replaced then
		-- Only the index has the value of a key that was given more than once
		for position = 1, builder.count do
			values[position] = index:Get(keys[position])
		end
	end

	return construct(keys, values, index)
end

--[[
	Returns the map with the value for the key, which are both valid. A new key goes after the
	others, and a key that the map holds keeps its position.
]]
local function updated<K, V>(map: HashMap<K, V>, key: K, value: V): HashMap<K, V>
	local keys = map._keys

	-- nil when the map lacks the key, and a value is never nil
	local previous = map._index:Get(key)
	if isSameValue(previous, value) then
		return map
	end

	local index = map._index:Clone()
	index:Set(key, value)

	if previous == nil then
		return construct(ScalaArrayOps.appended(keys, key), ScalaArrayOps.appended(map._values, value), index)
	end

	-- The keys stay as they are, so both maps hold the same array of them
	local values = table.clone(map._values)
	values[positionOf(keys, key)] = value

	return construct(keys, values, index)
end

--[[
	Splits the entries of a map by a predicate. Returns the keys and the values of the entries that
	pass, and then those of the entries that fail, each in the order of the map.
]]
local function partition<K, V>(map: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): ({ K }, { V }, { K }, { V })
	local keys, values = map._keys, map._values
	local passingKeys, passingValues = {}, {}
	local failingKeys, failingValues = {}, {}
	local passingCount, failingCount = 0, 0
	for position = 1, #keys do
		local key, value = keys[position], values[position]
		if predicate(key, value) then
			passingCount += 1
			passingKeys[passingCount] = key
			passingValues[passingCount] = value
		else
			failingCount += 1
			failingKeys[failingCount] = key
			failingValues[failingCount] = value
		end
	end

	return passingKeys, passingValues, failingKeys, failingValues
end

--[[
	Returns the map that holds the kept entries, where the kept and the removed keys are, between
	them, the keys of `map`, each in the order of the map. The arrays of the kept entries become
	those of the result. The kept keys are keys of a map, so they are distinct, and the index is
	built from them without comparing them with each other.
]]
local function subset<K, V>(map: HashMap<K, V>, keptKeys: { K }, keptValues: { V }, removedKeys: { K }): HashMap<K, V>
	if #removedKeys == 0 then
		return map
	end

	if #keptKeys == 0 then
		return EMPTY
	end

	return construct(keptKeys, keptValues, ScalaKeyIndex.fromDistinct(keptKeys, keptValues))
end

--[[
	Returns the map with the same keys and the value that `f` returns for every entry. The keys do
	not change, so both maps hold the same array of them, and the index is built from them without
	comparing them with each other.
]]
local function transform<K, V, W>(map: HashMap<K, V>, f: (key: K, value: V) -> W, method: string): HashMap<K, W>
	local keys, values = map._keys, map._values
	local size = #keys
	local transformed = table.create(size)
	for position = 1, size do
		local value = f(keys[position], values[position])
		checkValue(value, method)

		transformed[position] = value
	end

	return construct(keys, transformed, ScalaKeyIndex.fromDistinct(keys, transformed))
end

--[=[
	Constructs a map of the keys and values given in turn: a key, its value, the next key, its
	value. A key that is given more than once is held once, at the position of the first, with the
	value that was given last.

	```lua
	print(HashMap.of("a", 1, "b", 2)) --> HashMap(a -> 1, b -> 2)
	print(HashMap.of("a", 1, "b", 2, "a", 3)) --> HashMap(a -> 3, b -> 2)
	HashMap.of("a", 1, "b") --> error: [HashMap.of] - expected an even number of arguments, got 3
	```

	Errors when a key is `nil` or NaN, and when a value is `nil`.

	@param ... any -- A key and its value for every entry
	@return HashMap<K, V>
]=]
function HashMap.of<K, V>(...: any): HashMap<K, V>
	local count = select("#", ...)
	if count % 2 ~= 0 then
		error(string.format("[HashMap.of] - expected an even number of arguments, got %d", count))
	end

	local arguments = { ... }
	local builder = newBuilder(count / 2)
	for position = 1, count, 2 do
		put(builder, arguments[position], arguments[position + 1], "of")
	end

	return build(builder)
end

--[=[
	Returns the map that holds nothing. There is one such map: every call returns the same object,
	and so does every method whose result holds nothing.

	```lua
	print(HashMap.empty()) --> HashMap()
	print(rawequal(HashMap.of("a", 1):Removed("a"), HashMap.empty())) --> true
	```

	@return HashMap<K, V>
]=]
function HashMap.empty<K, V>(): HashMap<K, V>
	return EMPTY
end

--[=[
	Constructs a map of the entries of any iterable whose elements are [Tuple]s of a key and a
	value: a plain array, or any collection of this package or an [Option] (see
	[ScalaArrayOps.isIterable]). A key that occurs more than once is held once, at the position of
	the first, with the value that came last. A map is returned as it is.

	```lua
	print(HashMap.from({ Tuple.new("a", 1), Tuple.new("b", 2) })) --> HashMap(a -> 1, b -> 2)
	print(HashMap.from({ Tuple.new("a", 1), Tuple.new("b", 2), Tuple.new("a", 3) })) --> HashMap(a -> 3, b -> 2)
	HashMap.from({ "a", "b" }) --> error: [HashMap.from] - expected a Tuple of 2, got a
	HashMap.from({ a = 1 }) --> error: [HashMap.from] - expected an array or a collection, got a dictionary: use HashMap.fromTable
	```

	The map keeps neither the array nor its tuples, so changing them afterwards does not change the
	map. Errors when the source is not iterable, when an element is not a tuple of two, when a key
	is `nil` or NaN, and when a value is `nil`. An empty table is an empty array, so it gives the
	empty map. A Luau dictionary is not iterable: read one with [HashMap.fromTable], which the
	error for a dictionary names. That error does not name it for a table with an element at a
	position but none at 1, which is an array with a hole, or for a class table, which
	`HashMap:from(...)` with a colon passes in place of the source.

	```lua
	HashMap:from({ Tuple.new("a", 1) }) --> error: [HashMap.from] - expected an array or a collection, got table
	```

	@param source IterableOnce<Tuple<K, V>>
	@return HashMap<K, V>
]=]
function HashMap.from<K, V>(source: any): HashMap<K, V>
	-- Not isHashMap, which is also true for the class table: only a real map may be handed back
	if getmetatable(source) == HashMap then
		return source
	end

	-- The error of copyOf would name a function that the caller never called. A table with a
	-- metatable is left to copyOf: fromTable refuses it too.
	if
		type(source) == "table"
		and getmetatable(source) == nil
		and next(source) ~= nil
		and not ScalaArrayOps.isIterable(source)
	then
		if isDictionary(source) then
			error("[HashMap.from] - expected an array or a collection, got a dictionary: use HashMap.fromTable")
		end

		error("[HashMap.from] - expected an array or a collection, got table")
	end

	local entries = ScalaArrayOps.copyOf(source)
	local builder = newBuilder(#entries)
	putTuples(builder, entries, "from")

	return build(builder)
end

--[=[
	Constructs a map of the entries of a Luau dictionary, which is a plain table. This is the one
	function that reads a dictionary. A Luau table has no order of its own, so the entries are in
	whatever order Luau iterates them.

	```lua
	local prices = HashMap.fromTable({ apple = 3 })

	print(prices) --> HashMap(apple -> 3)
	print(prices:Get("apple")) --> Some(3)
	```

	The dictionary is only read, so changing it afterwards does not change the map. Keys of the
	dictionary that are different objects and equal, such as two [Tuple]s of the same values, become
	one key. Errors when `dictionary` is not a table or has a metatable, as a map and a [Tuple] do,
	and when a key is not equal to itself, as a tuple that holds NaN is.

	@param dictionary { [K]: V }
	@return HashMap<K, V>
]=]
function HashMap.fromTable<K, V>(dictionary: { [K]: V }): HashMap<K, V>
	assert(type(dictionary) == "table" and getmetatable(dictionary :: any) == nil, "Bad dictionary")

	local builder = newBuilder(0)
	for key, value in dictionary do
		put(builder, key, value, "fromTable")
	end

	return build(builder)
end

--[=[
	Returns whether a value is a map.

	```lua
	print(HashMap.isHashMap(HashMap.of("a", 1))) --> true
	print(HashMap.isHashMap({ a = 1 })) --> false
	```

	@param value any
	@return boolean
]=]
function HashMap.isHashMap(value: any): boolean
	return DuckTypeUtils.isImplementation(HashMap, value)
end

--[=[
	Returns a `Some` holding the value of the key, or `None` when the map does not hold the key.
	`nil` and NaN are never keys, so the result for them is `None`.

	```lua
	local map = HashMap.of("a", 1)

	print(map:Get("a")) --> Some(1)
	print(map:Get("b")) --> None
	```

	@param key K
	@return Option<V>
]=]
function HashMap.Get<K, V>(self: HashMap<K, V>, key: K): Option.Option<V>
	return Option.of(self._index:Get(key))
end

--[=[
	Returns the value of the key. Errors when the map does not hold the key: use [HashMap.Get] or
	[HashMap.GetOrElse] when it may not. This is Scala's `map(key)`.

	```lua
	local map = HashMap.of("a", 1)

	print(map:Apply("a")) --> 1
	map:Apply("b") --> error: [HashMap.Apply] - key not found: b
	```

	@param key K
	@return V
]=]
function HashMap.Apply<K, V>(self: HashMap<K, V>, key: K): V
	local value = self._index:Get(key)
	if value == nil then
		error(string.format("[HashMap.Apply] - key not found: %s", ScalaRunTime.stringOf(key)))
	end

	return value
end

--[=[
	Returns the value of the key, or `default` when the map does not hold the key.

	```lua
	local map = HashMap.of("a", 1)

	print(map:GetOrElse("a", 0), map:GetOrElse("b", 0)) --> 1 0
	```

	@param key K
	@param default V
	@return V
]=]
function HashMap.GetOrElse<K, V>(self: HashMap<K, V>, key: K, default: V): V
	local value = self._index:Get(key)
	if value == nil then
		return default
	end

	return value
end

--[=[
	Returns the value of the key, or the result of `default` when the map does not hold the key.
	The default is only computed when it is needed.

	```lua
	local map = HashMap.of("a", 1)

	print(map:GetOrElseLazy("b", function()
		return 100
	end)) --> 100
	```

	@param key K
	@param default () -> V
	@return V
]=]
function HashMap.GetOrElseLazy<K, V>(self: HashMap<K, V>, key: K, default: () -> V): V
	assert(type(default) == "function", "Bad default")

	local value = self._index:Get(key)
	if value == nil then
		local computed = default()

		return computed
	end

	return value
end

--[=[
	Returns true when the map holds the key. `nil` and NaN are never keys, so the result for them is
	false.

	```lua
	local map = HashMap.of("a", 1)

	print(map:Contains("a"), map:Contains("b")) --> true false
	```

	@param key K
	@return boolean
]=]
function HashMap.Contains<K, V>(self: HashMap<K, V>, key: K): boolean
	return self._index:Has(key)
end

--[=[
	Returns the number of entries. `#map` is the same.

	```lua
	local map = HashMap.of("a", 1, "b", 2)

	print(map:Size(), #map) --> 2 2
	```

	@return number
]=]
function HashMap.Size<K, V>(self: HashMap<K, V>): number
	return #self._keys
end

--[=[
	Returns true when the map holds nothing.

	```lua
	print(HashMap.empty():IsEmpty(), HashMap.of("a", 1):IsEmpty()) --> true false
	```

	@return boolean
]=]
function HashMap.IsEmpty<K, V>(self: HashMap<K, V>): boolean
	return #self._keys == 0
end

--[=[
	Returns true when the map holds at least one entry.

	```lua
	print(HashMap.of("a", 1):NonEmpty(), HashMap.empty():NonEmpty()) --> true false
	```

	@return boolean
]=]
function HashMap.NonEmpty<K, V>(self: HashMap<K, V>): boolean
	return #self._keys > 0
end

--[=[
	Returns a map in which the key has the value. A new key goes after the other keys, and a key
	that the map already holds keeps its position. Returns this map itself when the key already has
	that very value. This is Scala's `updated` and `+`.

	```lua
	local map = HashMap.of("a", 1, "b", 2)

	print(map:Updated("c", 3)) --> HashMap(a -> 1, b -> 2, c -> 3)
	print(map:Updated("a", 10)) --> HashMap(a -> 10, b -> 2)
	```

	Errors when the key is `nil` or NaN, and when the value is `nil`.

	@param key K
	@param value V
	@return HashMap<K, V>
]=]
function HashMap.Updated<K, V>(self: HashMap<K, V>, key: K, value: V): HashMap<K, V>
	checkKey(key, "Updated")
	checkValue(value, "Updated")

	return updated(self, key, value)
end

--[=[
	Returns a map in which the value of the key is what `remap` makes of its present value. `remap`
	receives a `Some` holding the value, or `None` when the map does not hold the key. A `Some` it
	returns sets the value, as [HashMap.Updated] does, and `None` removes the key, or leaves it out.

	```lua
	local counts = HashMap.of("a", 1)
	local function increment(count: Option.Option<number>)
		return Option.some(count:GetOrElse(0) + 1)
	end

	print(counts:UpdatedWith("a", increment)) --> HashMap(a -> 2)
	print(counts:UpdatedWith("b", increment)) --> HashMap(a -> 1, b -> 1)
	print(counts:UpdatedWith("a", Option.none)) --> HashMap()
	```

	Errors when the key is `nil` or NaN, which is checked before `remap` is called, when `remap`
	does not return an [Option], and when it returns a `Some` that holds `nil`.

	@param key K
	@param remap (value: Option<V>) -> Option<V>
	@return HashMap<K, V>
]=]
function HashMap.UpdatedWith<K, V>(
	self: HashMap<K, V>,
	key: K,
	remap: (value: Option.Option<V>) -> Option.Option<V>
): HashMap<K, V>
	assert(type(remap) == "function", "Bad remap")
	checkKey(key, "UpdatedWith")

	local remapped = remap(Option.of(self._index:Get(key)))
	assert(Option.isOption(remapped), "Bad remap result")

	if remapped:IsEmpty() then
		return HashMap.Removed(self, key)
	end

	local value = remapped:Get()
	checkValue(value, "UpdatedWith")

	return updated(self, key, value)
end

--[=[
	Returns a map without the key. The other entries keep their order. Returns this map itself when
	it does not hold the key, which is always the case for `nil` and NaN. This is Scala's `removed`
	and `-`.

	```lua
	local map = HashMap.of("a", 1, "b", 2)

	print(map:Removed("a")) --> HashMap(b -> 2)
	print(rawequal(map:Removed("c"), map)) --> true
	```

	@param key K
	@return HashMap<K, V>
]=]
function HashMap.Removed<K, V>(self: HashMap<K, V>, key: K): HashMap<K, V>
	if not self._index:Has(key) then
		return self
	end

	local keys = self._keys
	if #keys == 1 then
		return EMPTY
	end

	local position = positionOf(keys, key)
	local index = self._index:Clone()
	index:Remove(key)

	return construct(without(keys, position), without(self._values, position), index)
end

--[=[
	Returns a map without the keys that `keys` holds, which can be any iterable. The other entries
	keep their order. This is Scala's `removedAll` and `--`.

	```lua
	print(HashMap.of("a", 1, "b", 2, "c", 3):RemovedAll({ "a", "c", "d" })) --> HashMap(b -> 2)
	print(HashMap.of("a", 1, "b", 2):RemovedAll(HashSet.of("b"))) --> HashMap(a -> 1)
	```

	Errors when `keys` is not iterable, and when it is an array with a `nil` in it.

	@param keys IterableOnce<K>
	@return HashMap<K, V>
]=]
function HashMap.RemovedAll<K, V>(self: HashMap<K, V>, keys: any): HashMap<K, V>
	local array = ScalaArrayOps.toArray(keys)
	local mapKeys = self._keys
	if #mapKeys == 0 then
		return self
	end

	-- Every key given is only compared with the keys that are left, never with the other keys given.
	-- A key is removed once, so the keys that were removed are distinct. NaN is held by no map.
	local remaining = self._index:Clone()
	local hits = {}
	local hitCount = 0
	for position = 1, #array do
		local key = array[position]
		if remaining:Remove(key) then
			hitCount += 1
			hits[hitCount] = key
		end
	end

	if hitCount == 0 then
		return self
	end

	local remainingCount = remaining:Size()
	if remainingCount == 0 then
		return EMPTY
	end

	-- Whether a key of the map was removed is asked of whichever index holds fewer keys
	local removed = if hitCount <= remainingCount
		then ScalaKeyIndex.fromDistinct(hits, table.create(hitCount, true))
		else nil
	local mapValues = self._values
	local keptKeys, keptValues = table.create(remainingCount), table.create(remainingCount)
	local keptCount = 0
	for position = 1, #mapKeys do
		local key = mapKeys[position]
		local isRemoved = if removed then removed:Has(key) else not remaining:Has(key)
		if not isRemoved then
			keptCount += 1
			keptKeys[keptCount] = key
			keptValues[keptCount] = mapValues[position]
		end
	end

	return construct(keptKeys, keptValues, remaining)
end

--[=[
	Returns a map that also holds the entries of `source`, which can be any iterable whose elements
	are [Tuple]s of a key and a value, such as another map. The keys of this map keep their order,
	and the keys that are new follow in the order of `source`. A key that both hold gets the value
	from `source`. This is Scala's `++`.

	```lua
	local defaults = HashMap.of("volume", 5, "muted", false)
	local saved = HashMap.of("volume", 8, "theme", "dark")

	print(defaults:Concat(saved)) --> HashMap(volume -> 8, muted -> false, theme -> dark)
	print(defaults:Concat({ Tuple.new("muted", true) })) --> HashMap(volume -> 5, muted -> true)
	```

	Errors when `source` is not iterable, when one of its elements is not a tuple of two, when a key
	is `nil` or NaN, and when a value is `nil`.

	@param source IterableOnce<Tuple<K, V>>
	@return HashMap<K, V>
]=]
function HashMap.Concat<K, V>(self: HashMap<K, V>, source: any): HashMap<K, V>
	local builder: Builder
	if getmetatable(source) == HashMap then
		local added = #source._keys
		if added == 0 then
			return self
		end

		if #self._keys == 0 then
			return source
		end

		builder = builderOf(self, added)
		putMap(builder, source, "Concat")
	else
		local entries = ScalaArrayOps.toArray(source)
		local added = #entries
		if added == 0 then
			return self
		end

		builder = builderOf(self, added)
		putTuples(builder, entries, "Concat")
	end

	return build(builder)
end

--[=[
	Returns a new array of the keys, in the order in which they were added.

	```lua
	print(table.concat(HashMap.of("a", 1, "b", 2):Keys(), ", ")) --> a, b
	```

	@return { K }
]=]
function HashMap.Keys<K, V>(self: HashMap<K, V>): { K }
	return table.clone(self._keys)
end

--[=[
	Returns a new array of the values, in the order in which their keys were added. A value that
	several keys have occurs as many times.

	```lua
	print(table.concat(HashMap.of("a", 1, "b", 2, "c", 1):Values(), ", ")) --> 1, 2, 1
	```

	@return { V }
]=]
function HashMap.Values<K, V>(self: HashMap<K, V>): { V }
	return table.clone(self._values)
end

--[=[
	Returns a set of the keys, in the order in which they were added.

	```lua
	print(HashMap.of("a", 1, "b", 2):KeySet()) --> HashSet(a, b)
	```

	:::info
	Scala's `keySet` returns a view of the map. This builds a new set on every call, which takes
	time proportional to the size of the map.
	:::

	@return HashSet<K>
]=]
function HashMap.KeySet<K, V>(self: HashMap<K, V>): HashSet.HashSet<K>
	return HashSet.from(self._keys)
end

--[=[
	Returns a map of the entries that `f` makes of the entries of this map. `f` receives a key and
	its value, and returns the new key and the new value as two results. When it returns a key more
	than once, that key is held once, at the position of the first, with the value that came last.

	```lua
	print(HashMap.of("a", 1, "b", 2):Map(function(key: string, value: number)
		return value, key
	end)) --> HashMap(1 -> a, 2 -> b)
	print(HashMap.of("a", 1, "b", 2):Map(function(_key: string, value: number)
		return "last", value
	end)) --> HashMap(last -> 2)
	```

	Errors when the first result of `f` is `nil` or NaN, and when the second is `nil`. To make one
	value of every entry, which is not a map, convert first: [HashMap.Keys], [HashMap.Values], or
	`map:To(List)` for a list of pairs. To change only the values use [HashMap.MapValues] or
	[HashMap.Transform].

	@param f (key: K, value: V) -> (K2, V2)
	@return HashMap<K2, V2>
]=]
function HashMap.Map<K, V, K2, V2>(self: HashMap<K, V>, f: (key: K, value: V) -> (K2, V2)): HashMap<K2, V2>
	assert(type(f) == "function", "Bad f")

	local keys, values = self._keys, self._values
	local size = #keys
	local builder = newBuilder(size)
	for position = 1, size do
		local key, value = f(keys[position], values[position])
		put(builder, key, value, "Map")
	end

	return build(builder)
end

--[=[
	Returns a map with the same keys, in which every value is the result of applying `f` to the
	value in this map.

	```lua
	print(HashMap.of("a", 1, "b", 2):MapValues(function(value: number)
		return value * 10
	end)) --> HashMap(a -> 10, b -> 20)
	```

	Errors when `f` returns `nil`.

	:::info
	Scala's `mapValues` returns a view that applies the function every time a value is read. This
	returns a map at once, and calls `f` once for each entry.
	:::

	@param f (value: V) -> W
	@return HashMap<K, W>
]=]
function HashMap.MapValues<K, V, W>(self: HashMap<K, V>, f: (value: V) -> W): HashMap<K, W>
	assert(type(f) == "function", "Bad f")

	return transform(self, function(_key: K, value: V): W
		return (f(value))
	end, "MapValues")
end

--[=[
	Returns a map with the same keys, in which every value is the result of applying `f` to the key
	and the value in this map. This is [HashMap.MapValues] with a function that also sees the key.

	```lua
	print(HashMap.of("a", 1, "b", 2):Transform(function(key: string, value: number)
		return key .. value
	end)) --> HashMap(a -> a1, b -> b2)
	```

	Errors when `f` returns `nil`.

	@param f (key: K, value: V) -> W
	@return HashMap<K, W>
]=]
function HashMap.Transform<K, V, W>(self: HashMap<K, V>, f: (key: K, value: V) -> W): HashMap<K, W>
	assert(type(f) == "function", "Bad f")

	return transform(self, f, "Transform")
end

--[=[
	Applies `f` to every entry and returns a map of the entries of everything it returns. `f`
	receives a key and its value, and returns any iterable whose elements are [Tuple]s of a key and
	a value: an array, another map, an [Option]. A key that occurs more than once is held once, at
	the position of the first, with the value that came last.

	```lua
	print(HashMap.of("a", 1, "b", 2):FlatMap(function(key: string, value: number)
		return { Tuple.new(key, value), Tuple.new(key .. key, value * 11) }
	end)) --> HashMap(a -> 1, aa -> 11, b -> 2, bb -> 22)
	```

	Errors when `f` returns something that is not iterable, when an element of what it returns is
	not a tuple of two, when a key is `nil` or NaN, and when a value is `nil`.

	@param f (key: K, value: V) -> IterableOnce<Tuple<K2, V2>>
	@return HashMap<K2, V2>
]=]
function HashMap.FlatMap<K, V>(self: HashMap<K, V>, f: (key: K, value: V) -> any): HashMap<any, any>
	assert(type(f) == "function", "Bad f")

	local keys, values = self._keys, self._values
	local builder = newBuilder(0)
	for position = 1, #keys do
		local produced = f(keys[position], values[position])
		if getmetatable(produced) == HashMap then
			putMap(builder, produced, "FlatMap")
		else
			putTuples(builder, ScalaArrayOps.toArray(produced), "FlatMap")
		end
	end

	return build(builder)
end

--[=[
	Returns a map of the entries that pass the predicate, which receives a key and its value. They
	keep their order.

	```lua
	print(HashMap.of("a", 1, "b", 2, "c", 3):Filter(function(_key: string, value: number)
		return value > 1
	end)) --> HashMap(b -> 2, c -> 3)
	```

	@param predicate (key: K, value: V) -> boolean
	@return HashMap<K, V>
]=]
function HashMap.Filter<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): HashMap<K, V>
	assert(type(predicate) == "function", "Bad predicate")

	local keptKeys, keptValues, removedKeys = partition(self, predicate)

	return subset(self, keptKeys, keptValues, removedKeys)
end

--[=[
	Returns a map of the entries that fail the predicate, which receives a key and its value. They
	keep their order.

	```lua
	print(HashMap.of("a", 1, "b", 2, "c", 3):FilterNot(function(_key: string, value: number)
		return value > 1
	end)) --> HashMap(a -> 1)
	```

	@param predicate (key: K, value: V) -> boolean
	@return HashMap<K, V>
]=]
function HashMap.FilterNot<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): HashMap<K, V>
	assert(type(predicate) == "function", "Bad predicate")

	local removedKeys, _, keptKeys, keptValues = partition(self, predicate)

	return subset(self, keptKeys, keptValues, removedKeys)
end

--[=[
	The same as [HashMap.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	`withFilter` returns a view that filters when it is read, and this returns a map at once.

	```lua
	print(HashMap.of("a", 1, "b", 2):WithFilter(function(key: string, _value: number)
		return key ~= "a"
	end)) --> HashMap(b -> 2)
	```

	@param predicate (key: K, value: V) -> boolean
	@return HashMap<K, V>
]=]
function HashMap.WithFilter<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): HashMap<K, V>
	return HashMap.Filter(self, predicate)
end

--[=[
	Splits the map in two: a map of the entries that pass the predicate, and a map of the entries
	that fail it. Both keep the order of this map. The predicate receives a key and its value, and
	is called once for each entry.

	```lua
	local big, small = HashMap.of("a", 1, "b", 20, "c", 3):Partition(function(_key: string, value: number)
		return value > 10
	end)

	print(big) --> HashMap(b -> 20)
	print(small) --> HashMap(a -> 1, c -> 3)
	```

	@param predicate (key: K, value: V) -> boolean
	@return HashMap<K, V> -- The entries that pass
	@return HashMap<K, V> -- The entries that fail
]=]
function HashMap.Partition<K, V>(
	self: HashMap<K, V>,
	predicate: (key: K, value: V) -> boolean
): (HashMap<K, V>, HashMap<K, V>)
	assert(type(predicate) == "function", "Bad predicate")

	local passingKeys, passingValues, failingKeys, failingValues = partition(self, predicate)

	return subset(self, passingKeys, passingValues, failingKeys), subset(self, failingKeys, failingValues, passingKeys)
end

--[=[
	Calls `f` with the key and the value of every entry, in the order in which the keys were added.

	```lua
	HashMap.of("a", 1, "b", 2):ForEach(print)
	--> a 1
	--> b 2
	```

	@param f (key: K, value: V) -> ()
]=]
function HashMap.ForEach<K, V>(self: HashMap<K, V>, f: (key: K, value: V) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local keys, values = self._keys, self._values
	for position = 1, #keys do
		f(keys[position], values[position])
	end
end

--[=[
	Returns true when at least one entry passes the predicate, which receives a key and its value.
	Stops at the first entry that does.

	```lua
	print(HashMap.of("a", 1, "b", 2):Exists(function(_key: string, value: number)
		return value > 1
	end)) --> true
	```

	@param predicate (key: K, value: V) -> boolean
	@return boolean
]=]
function HashMap.Exists<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local keys, values = self._keys, self._values
	for position = 1, #keys do
		if predicate(keys[position], values[position]) then
			return true
		end
	end

	return false
end

--[=[
	Returns true when every entry passes the predicate, which receives a key and its value. That is
	also the case for the empty map. Stops at the first entry that fails.

	```lua
	print(HashMap.of("a", 1, "b", 2):ForAll(function(_key: string, value: number)
		return value > 1
	end)) --> false
	```

	@param predicate (key: K, value: V) -> boolean
	@return boolean
]=]
function HashMap.ForAll<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local keys, values = self._keys, self._values
	for position = 1, #keys do
		if not predicate(keys[position], values[position]) then
			return false
		end
	end

	return true
end

--[=[
	Returns the number of entries that pass the predicate, which receives a key and its value.

	```lua
	print(HashMap.of("a", 1, "b", 2, "c", 3):Count(function(_key: string, value: number)
		return value > 1
	end)) --> 2
	```

	@param predicate (key: K, value: V) -> boolean
	@return number
]=]
function HashMap.Count<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	local keys, values = self._keys, self._values
	local count = 0
	for position = 1, #keys do
		if predicate(keys[position], values[position]) then
			count += 1
		end
	end

	return count
end

--[=[
	Returns a `Some` holding the first entry that passes the predicate, in the order in which the
	keys were added, or `None` when none does. The predicate receives a key and its value, and the
	entry is a [Tuple] of the two.

	```lua
	print(HashMap.of("a", 1, "b", 2, "c", 3):Find(function(_key: string, value: number)
		return value > 1
	end)) --> Some((b, 2))
	```

	@param predicate (key: K, value: V) -> boolean
	@return Option<Tuple<K, V>>
]=]
function HashMap.Find<K, V>(self: HashMap<K, V>, predicate: (key: K, value: V) -> boolean): Option.Option<Tuple.Tuple<K, V>>
	assert(type(predicate) == "function", "Bad predicate")

	local keys, values = self._keys, self._values
	for position = 1, #keys do
		local key, value = keys[position], values[position]
		if predicate(key, value) then
			return Option.some(Tuple.new(key, value))
		end
	end

	return Option.none()
end

--[=[
	Combines the entries into one value, in the order in which the keys were added. `f` receives the
	value so far, which starts as `zero`, and the key and the value of the next entry, and returns
	the new value so far.

	```lua
	print(HashMap.of("a", 1, "b", 2):FoldLeft("", function(text: string, key: string, value: number)
		return text .. key .. value
	end)) --> a1b2
	```

	@param zero U -- The value to start with, which is the result for the empty map
	@param f (accumulator: U, key: K, value: V) -> U
	@return U
]=]
function HashMap.FoldLeft<K, V, U>(self: HashMap<K, V>, zero: U, f: (accumulator: U, key: K, value: V) -> U): U
	assert(type(f) == "function", "Bad f")

	local keys, values = self._keys, self._values
	local accumulator = zero
	for position = 1, #keys do
		accumulator = f(accumulator, keys[position], values[position])
	end

	return accumulator
end

--[=[
	Returns a new array of the entries, each a [Tuple] of a key and its value, in the order in which
	the keys were added. This is what makes a map an iterable of pairs, so that it can be given to
	every function that takes an iterable.

	```lua
	local entries = HashMap.of("a", 1, "b", 2):ToArray() --> { (a, 1), (b, 2) }

	print(#entries, entries[2][1], entries[2][2]) --> 2 b 2
	```

	Every call makes new tuples, so changing the array or a tuple does not change the map.

	@return { Tuple<K, V> }
]=]
function HashMap.ToArray<K, V>(self: HashMap<K, V>): { Tuple.Tuple<K, V> }
	local keys, values = self._keys, self._values
	local size = #keys
	local entries = table.create(size)
	for position = 1, size do
		entries[position] = Tuple.new(keys[position], values[position])
	end

	return entries
end

--[=[
	Returns a new Luau dictionary of the entries. This undoes [HashMap.fromTable]. A table has no
	order, so the order of the entries is lost.

	```lua
	local scores = HashMap.of("ada", 3, "bob", 5):ToTable()

	print(scores.ada, scores.bob) --> 3 5
	```

	:::warning
	A Luau table finds a key that is a table by identity. A key that is a value object, such as a
	[Tuple], is only found in the dictionary by that same object, and not by an equal one.
	:::

	@return { [K]: V }
]=]
function HashMap.ToTable<K, V>(self: HashMap<K, V>): { [K]: V }
	local keys, values = self._keys, self._values
	local dictionary = {}
	for position = 1, #keys do
		dictionary[keys[position]] = values[position]
	end

	return dictionary
end

--[=[
	Converts the map into another collection by handing it to the collection's `from`, which reads
	the entries as [Tuple]s of a key and a value. This is Scala's `to`.

	```lua
	print(HashMap.of("a", 1, "b", 2):To(HashSet)) --> HashSet((a, 1), (b, 2))
	```

	@param factory { from: (source: HashMap<K, V>) -> C } -- A collection class, such as [List]
	@return C
]=]
function HashMap.To<K, V, C>(self: HashMap<K, V>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function HashMap.__eq(self: any, other: any): boolean
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= HashMap then
		return false
	end

	local keys = self._keys
	local size = #keys
	if size ~= #other._keys then
		return false
	end

	local values = self._values
	local otherIndex = other._index
	for position = 1, size do
		-- A key that the other map lacks gives nil, which no value is equal to
		if otherIndex:Get(keys[position]) ~= values[position] then
			return false
		end
	end

	return true
end

function HashMap.__tostring(self: any): string
	local keys, values = self._keys, self._values
	local size = #keys
	local entries = table.create(size)
	for position = 1, size do
		entries[position] = ScalaRunTime.stringOf(keys[position]) .. " -> " .. ScalaRunTime.stringOf(values[position])
	end

	return "HashMap(" .. table.concat(entries, ", ") .. ")"
end

function HashMap.__len(self: any): number
	return #self._keys
end

function HashMap.__iter(self: any): () -> (any, any)
	local keys, values = self._keys, self._values
	local position = 0

	return function(): (any, any)
		position += 1

		return keys[position], values[position]
	end
end

return HashMap
