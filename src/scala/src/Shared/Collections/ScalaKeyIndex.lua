--!strict
--[=[
	A mutable table from keys to values that finds a key with `==` instead of by identity. Two
	different objects that are equal, such as two [Tuple]s holding the same values or two `Color3`s
	of the same color, are the same key.

	It is the storage behind [HashSet] and [HashMap], and the set of values already seen behind
	operations such as [ScalaArrayOps.distinct] and [ScalaArrayOps.groupBy]. Prefer those: unlike
	the collections, an index is mutable, and it cannot list what it holds.

	```lua
	local index: ScalaKeyIndex.ScalaKeyIndex<any, string> = ScalaKeyIndex.new()

	index:Set(Tuple.new(1, 2), "first")
	index:Set("name", "second")

	print(index:Get(Tuple.new(1, 2))) --> first
	print(index:Has("name"), index:Size()) --> true 2
	```

	Most keys are ones that a Luau table already finds the way `==` does: numbers, strings,
	booleans, vectors, functions, instances, enum items and tables without an `__eq` metamethod.
	They are kept in one Luau table and found in constant time. A key that a different object
	could be equal to (see [ScalaKeyIndex.isStructuralKey]) is kept in an array that is searched
	from start to end, so finding it takes time proportional to the number of such keys in the
	index.

	:::info
	A key or a value cannot be `nil`. A key cannot be NaN either, because NaN is not equal to itself
	and could never be found again. NaN here means every key that is not equal to itself: `0 / 0`,
	a vector with a NaN component, and a [Tuple] that holds NaN. As in a Luau table, `0` and `-0`
	are the same key.
	:::

	:::info
	An object of this package that holds NaN, such as `Option.some(0 / 0)`, is equal to itself, as
	it is in Scala, so it can be a key. A second `Option.some(0 / 0)` is not equal to it, because NaN
	is not equal to NaN, so that key is found by the same object only.
	:::

	:::warning
	A key must not change what it is equal to while it is in the index. A [Tuple] can be written
	to, and the index does not notice when one of its keys is: the key is no longer found by what
	it held, and the index can end up holding two keys that are equal.
	:::

	@class ScalaKeyIndex
]=]

local ScalaKeyIndex = {}
ScalaKeyIndex.ClassName = "ScalaKeyIndex"
ScalaKeyIndex.__index = ScalaKeyIndex

export type ScalaKeyIndex<K, V> = typeof(setmetatable(
	{} :: {
		_values: { [K]: V },
		_structuralKeys: { K },
		_structuralValues: { V },
		_size: number,
	},
	{} :: typeof({ __index = ScalaKeyIndex })
))

local function findStructural(keys: { any }, key: any): number?
	for index = 1, #keys do
		if key == keys[index] then
			return index
		end
	end

	return nil
end

--[=[
	Constructs an empty index.

	```lua
	local index = ScalaKeyIndex.new()

	print(index:Size()) --> 0
	```

	@return ScalaKeyIndex<K, V>
]=]
function ScalaKeyIndex.new<K, V>(): ScalaKeyIndex<K, V>
	return setmetatable({
		_values = {},
		_structuralKeys = {},
		_structuralValues = {},
		_size = 0,
	}, ScalaKeyIndex) :: any
end

--[=[
	Constructs an index from keys that are already known to be distinct, storing `values[n]` for
	`keys[n]`. Unlike [ScalaKeyIndex.Set], it does not search for each key among the ones before
	it, so it takes time proportional to the number of keys even when they are value objects. It
	is meant for a collection that rebuilds an index from keys it already holds, such as
	[HashMap.MapValues] or [HashSet.Filter].

	```lua
	local keys: { any } = { Tuple.new(1, 2), "name" }
	local index = ScalaKeyIndex.fromDistinct(keys, { "first", "second" })

	print(index:Get(Tuple.new(1, 2)), index:Size()) --> first 2
	```

	Errors when a key is `nil` or NaN, when a value is `nil`, and when the two arrays differ in
	length.

	```lua
	ScalaKeyIndex.fromDistinct({ 0 / 0 }, { 1 }) --> error: [ScalaKeyIndex.fromDistinct] - NaN cannot be a key
	```

	:::warning
	The keys are not compared with each other. Two keys that are equal give an index that holds
	both: [ScalaKeyIndex.Size] counts both, and a lookup finds one of them. Use [ScalaKeyIndex.Set]
	when the keys may repeat.
	:::

	The arrays are only read: changing the index later does not change them.

	@param keys { K } -- Keys that are not equal to each other
	@param values { V } -- The value for the key at the same position
	@return ScalaKeyIndex<K, V>
]=]
function ScalaKeyIndex.fromDistinct<K, V>(keys: { K }, values: { V }): ScalaKeyIndex<K, V>
	assert(type(keys) == "table", "Bad keys")
	assert(type(values) == "table", "Bad values")

	local count = #keys
	if #values ~= count then
		error("[ScalaKeyIndex.fromDistinct] - keys and values differ in length")
	end

	local ordinary: { [K]: V } = {}
	local structuralKeys: { K } = {}
	local structuralValues: { V } = {}
	local structuralCount = 0
	for position = 1, count do
		local key = keys[position]
		if key == nil then
			error("[ScalaKeyIndex.fromDistinct] - nil cannot be a key")
		end

		if key ~= key then
			error("[ScalaKeyIndex.fromDistinct] - NaN cannot be a key")
		end

		local value = values[position]
		if value == nil then
			error("[ScalaKeyIndex.fromDistinct] - nil cannot be a value")
		end

		if ScalaKeyIndex.isStructuralKey(key) then
			structuralCount += 1
			structuralKeys[structuralCount] = key
			structuralValues[structuralCount] = value
		else
			ordinary[key] = value
		end
	end

	return setmetatable({
		_values = ordinary,
		_structuralKeys = structuralKeys,
		_structuralValues = structuralValues,
		_size = count,
	}, ScalaKeyIndex) :: any
end

--[=[
	Returns true when a different object could be equal to the key, which means the key has to be
	searched for with `==`. That is a table or a userdata whose metatable has an `__eq` metamethod,
	and a Roblox datatype that compares by value, such as a `Color3`, a `CFrame` or a `UDim2`.

	Every other key is found through an ordinary Luau table, which agrees with `==` for it.
	Numbers, strings, booleans and vectors (a `Vector3` is one) are looked up by what they hold.
	Functions, threads, buffers, instances, enum items, and tables and userdata without `__eq` can
	only be equal to themselves.

	```lua
	print(ScalaKeyIndex.isStructuralKey(Tuple.new(1, 2))) --> true
	print(ScalaKeyIndex.isStructuralKey(Color3.new(1, 0, 0))) --> true
	print(ScalaKeyIndex.isStructuralKey({ 1, 2 })) --> false
	print(ScalaKeyIndex.isStructuralKey(workspace)) --> false
	```

	Roblox locks the metatable of its datatypes, so they are told apart by `typeof`: every userdata
	datatype is structural except `Instance`, `EnumItem` and `Enum`, which Roblox hands out once
	per object. A table whose metatable is hidden behind a `__metatable` field that is not itself a
	table also counts as structural, because there is no way to tell whether it has `__eq`.

	:::warning
	When `__metatable` is itself a table, `getmetatable` returns that table in place of the real
	metatable, and it is the one that is looked at. An object that has `__eq` but shows a table
	without it there is found by identity only.
	:::

	@param key any
	@return boolean
]=]
function ScalaKeyIndex.isStructuralKey(key: any): boolean
	local keyType = type(key)
	if keyType ~= "table" and keyType ~= "userdata" then
		return false
	end

	local metatable = getmetatable(key)
	if metatable == nil then
		return false
	end

	if type(metatable) == "table" then
		return rawget(metatable, "__eq") ~= nil
	end

	-- The metatable is hidden, so whether it has __eq has to be assumed.
	if keyType == "userdata" then
		local typeName = typeof(key)

		return typeName ~= "Instance" and typeName ~= "EnumItem" and typeName ~= "Enum"
	end

	return true
end

--[=[
	Returns true when the value is not equal to itself, which means it can never be found by a
	lookup. That is NaN, a vector with a NaN component, and an object whose `__eq` says so, such
	as a [Tuple] holding NaN.

	```lua
	print(ScalaKeyIndex.isNaN(0 / 0)) --> true
	print(ScalaKeyIndex.isNaN(1)) --> false
	print(ScalaKeyIndex.isNaN(Tuple.new(0 / 0))) --> true
	```

	An object of this package is equal to itself whatever it holds, so an [Option] that holds NaN
	is not NaN in this sense.

	```lua
	print(ScalaKeyIndex.isNaN(Option.some(0 / 0))) --> false
	```

	@param value any
	@return boolean
]=]
function ScalaKeyIndex.isNaN(value: any): boolean
	return value ~= value
end

--[=[
	Returns the value stored for the key, or `nil` when there is none. A key that is `nil` or NaN is
	never stored, so it returns `nil` as well.

	```lua
	local index = ScalaKeyIndex.new()
	index:Set(Tuple.new("x", 1), 10)

	print(index:Get(Tuple.new("x", 1))) --> 10
	print(index:Get(Tuple.new("x", 2))) --> nil
	```

	@param key K
	@return V?
]=]
function ScalaKeyIndex.Get<K, V>(self: ScalaKeyIndex<K, V>, key: K): V?
	local value = self._values[key]
	if value ~= nil then
		return value
	end

	local keys = self._structuralKeys
	if #keys > 0 and ScalaKeyIndex.isStructuralKey(key) then
		local index = findStructural(keys, key)
		if index then
			return self._structuralValues[index]
		end
	end

	return nil
end

--[=[
	Returns true when a value is stored for the key.

	```lua
	local index = ScalaKeyIndex.new()
	index:Set("a", false)

	print(index:Has("a"), index:Has("b")) --> true false
	```

	@param key K
	@return boolean
]=]
function ScalaKeyIndex.Has<K, V>(self: ScalaKeyIndex<K, V>, key: K): boolean
	return ScalaKeyIndex.Get(self, key) ~= nil
end

--[=[
	Stores the value for the key, replacing the value that an equal key already has. Returns true
	when the key was new.

	Errors when the key is `nil` or NaN, and when the value is `nil`. A key that is not equal to
	itself, such as a [Tuple] holding NaN, is refused as NaN is (see [ScalaKeyIndex.isNaN]).

	```lua
	local index: ScalaKeyIndex.ScalaKeyIndex<any, string> = ScalaKeyIndex.new()

	print(index:Set(Tuple.new(1, 2), "a")) --> true
	print(index:Set(Tuple.new(1, 2), "b")) --> false
	print(index:Get(Tuple.new(1, 2)), index:Size()) --> b 1

	index:Set(0 / 0, "c") --> error: [ScalaKeyIndex.Set] - NaN cannot be a key
	index:Set(Tuple.new(0 / 0), "c") --> error: [ScalaKeyIndex.Set] - NaN cannot be a key
	```

	An object of this package that holds NaN is equal to itself, so it is accepted. A second
	`Option.some(0 / 0)` is not equal to the first, so it does not find it.

	```lua
	local index = ScalaKeyIndex.new()
	local option = Option.some(0 / 0)

	print(index:Set(option, "a")) --> true
	print(index:Get(option), index:Get(Option.some(0 / 0))) --> a nil
	```

	@param key K
	@param value V
	@return boolean -- True when the key was not in the index before
]=]
function ScalaKeyIndex.Set<K, V>(self: ScalaKeyIndex<K, V>, key: K, value: V): boolean
	if key == nil then
		error("[ScalaKeyIndex.Set] - nil cannot be a key")
	end

	if key ~= key then
		error("[ScalaKeyIndex.Set] - NaN cannot be a key")
	end

	if value == nil then
		error("[ScalaKeyIndex.Set] - nil cannot be a value")
	end

	local values = self._values
	if values[key] ~= nil then
		values[key] = value
		return false
	end

	if ScalaKeyIndex.isStructuralKey(key) then
		local keys = self._structuralKeys
		local found = findStructural(keys, key)
		if found then
			self._structuralValues[found] = value
			return false
		end

		local last = #keys + 1
		keys[last] = key
		self._structuralValues[last] = value
	else
		values[key] = value
	end

	self._size += 1

	return true
end

--[=[
	Returns the value stored for the key and false when there is one. Otherwise stores the value
	for the key and returns it and true. It searches for the key once, where [ScalaKeyIndex.Get]
	followed by [ScalaKeyIndex.Set] searches twice. This is Scala's `getOrElseUpdate`, except that
	the value is given, not computed only when the key is missing.

	```lua
	local index: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()

	print(index:GetOrSet(Tuple.new(1, 2), 1)) --> 1 true
	print(index:GetOrSet(Tuple.new(1, 2), 2)) --> 1 false
	print(index:Size()) --> 1
	```

	Errors as [ScalaKeyIndex.Set] does: when the key is `nil` or NaN, and when the value is `nil`,
	also for a key that is already stored.

	```lua
	local index = ScalaKeyIndex.new()

	index:GetOrSet(0 / 0, 1) --> error: [ScalaKeyIndex.GetOrSet] - NaN cannot be a key
	```

	@param key K
	@param value V -- The value to store when the key is new
	@return V -- The value stored for the key
	@return boolean -- True when the key was not in the index before
]=]
function ScalaKeyIndex.GetOrSet<K, V>(self: ScalaKeyIndex<K, V>, key: K, value: V): (V, boolean)
	if key == nil then
		error("[ScalaKeyIndex.GetOrSet] - nil cannot be a key")
	end

	if key ~= key then
		error("[ScalaKeyIndex.GetOrSet] - NaN cannot be a key")
	end

	if value == nil then
		error("[ScalaKeyIndex.GetOrSet] - nil cannot be a value")
	end

	local values = self._values
	local existing = values[key]
	if existing ~= nil then
		return existing, false
	end

	if ScalaKeyIndex.isStructuralKey(key) then
		local keys = self._structuralKeys
		local found = findStructural(keys, key)
		if found then
			return self._structuralValues[found], false
		end

		local last = #keys + 1
		keys[last] = key
		self._structuralValues[last] = value
	else
		values[key] = value
	end

	self._size += 1

	return value, true
end

--[=[
	Removes the key and its value. Returns true when there was something to remove.

	```lua
	local index = ScalaKeyIndex.new()
	index:Set("a", 1)

	print(index:Remove("a")) --> true
	print(index:Remove("a")) --> false
	```

	@param key K
	@return boolean -- True when the key was in the index
]=]
function ScalaKeyIndex.Remove<K, V>(self: ScalaKeyIndex<K, V>, key: K): boolean
	local values = self._values
	if values[key] ~= nil then
		values[key] = nil
		self._size -= 1

		return true
	end

	local keys = self._structuralKeys
	if #keys == 0 or not ScalaKeyIndex.isStructuralKey(key) then
		return false
	end

	local found = findStructural(keys, key)
	if not found then
		return false
	end

	-- The order of the structural keys is never observed, so the last one fills the gap.
	local structuralValues = self._structuralValues
	local last = #keys
	keys[found] = keys[last]
	keys[last] = nil
	structuralValues[found] = structuralValues[last]
	structuralValues[last] = nil
	self._size -= 1

	return true
end

--[=[
	Returns the number of keys stored. Keys that are equal count once.

	```lua
	local index: ScalaKeyIndex.ScalaKeyIndex<any, string> = ScalaKeyIndex.new()
	index:Set(Tuple.new(1, 2), "a")
	index:Set(Tuple.new(1, 2), "b")
	index:Set("name", "c")

	print(index:Size()) --> 2
	```

	@return number
]=]
function ScalaKeyIndex.Size<K, V>(self: ScalaKeyIndex<K, V>): number
	return self._size
end

--[=[
	Returns a copy that can be changed without changing this index. The keys and values themselves
	are not copied.

	```lua
	local index = ScalaKeyIndex.new()
	index:Set("a", 1)

	local copy = index:Clone()
	copy:Set("b", 2)

	print(index:Size(), copy:Size()) --> 1 2
	```

	@return ScalaKeyIndex<K, V>
]=]
function ScalaKeyIndex.Clone<K, V>(self: ScalaKeyIndex<K, V>): ScalaKeyIndex<K, V>
	return setmetatable({
		_values = table.clone(self._values),
		_structuralKeys = table.clone(self._structuralKeys),
		_structuralValues = table.clone(self._structuralValues),
		_size = self._size,
	}, ScalaKeyIndex) :: any
end

return ScalaKeyIndex
