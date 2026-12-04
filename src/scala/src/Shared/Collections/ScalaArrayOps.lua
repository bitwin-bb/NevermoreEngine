--!strict
--[=[
	Scala's collection operations for plain Luau arrays. A function takes an array, leaves it
	unchanged, and returns a new array or a single value. Only [ScalaArrayOps.toArray] can return
	the array it was given. [IArray] and [HashSet] are thin wrappers over these functions, [List]
	uses them for the operations that need the whole sequence, such as sorting, and they can also
	be called directly on any array.

	https://www.scala-lang.org/api/current/scala/collection/ArrayOps.html

	```lua
	local scores = { 12, 7, 31, 7, 18 }

	local ranked = ScalaArrayOps.sorted(ScalaArrayOps.distinct(scores), function(a: number, b: number)
		return b - a
	end)

	print(ScalaArrayOps.mkString(ScalaArrayOps.take(ranked, 3), ", ")) --> 31, 18, 12
	```

	Prefer a collection class such as [List] or [IArray] when calls are chained: `list:Map(f):Filter(p)`
	reads better than nested calls, and its result cannot be changed by accident.

	:::info
	Positions are 1-based: the first element is at position 1, and [ScalaArrayOps.slice] includes
	both of its ends. A search that finds nothing returns `nil`, where Scala returns `-1` or `None`.
	Functions that return two collections in Scala, such as [ScalaArrayOps.partition], return two
	values.
	:::

	:::info
	Elements are compared with `==`. Two tables are equal when they are the same table, and two
	value objects such as a [Tuple], an [Option] or a `Vector3` are equal when their contents are.
	NaN is not equal to anything, itself included.
	:::

	:::warning
	An array cannot hold `nil`. A function that is given a new element, such as
	[ScalaArrayOps.appended], or that makes elements from a callback, such as [ScalaArrayOps.map],
	errors when that element is `nil`. The functions that read any iterable,
	[ScalaArrayOps.toArray], [ScalaArrayOps.copyOf], [ScalaArrayOps.flatMap] and
	[ScalaArrayOps.flatten], check every plain array they read for holes and error for one. The
	other functions trust the arrays they are given to have none: pass an array that comes from
	somewhere else through `toArray` first. Keys other than the positions are ignored everywhere.
	:::

	Counts and positions are clamped instead of rejected: taking more elements than there are takes
	them all, and a slice that reaches past either end stops there. One that is not a whole number
	is rounded down, and NaN is an error. The exceptions are [ScalaArrayOps.updated], which needs
	the position of an element, and the sizes of [ScalaArrayOps.grouped] and
	[ScalaArrayOps.sliding], which have to be whole numbers of at least 1.

	A function runs in time proportional to the size of what it reads and returns, except
	[ScalaArrayOps.sorted], which makes in the order of `n log n` comparisons.
	[ScalaArrayOps.distinct], [ScalaArrayOps.distinctBy] and [ScalaArrayOps.groupBy] remember what
	they have seen in a [ScalaKeyIndex], which finds a value object such as a [Tuple] by comparing
	it with the other value objects one by one. With many different value objects (or keys) they
	take time proportional to the square of that number. [ScalaArrayOps.diff] and
	[ScalaArrayOps.intersect] remember only the different value objects of `a`, and compare each
	element of both arrays with those at most, so an empty `a` costs nothing.

	@class ScalaArrayOps
]=]

local require = require(script.Parent.loader).load(script)

local PartialFunction = require("PartialFunction")
local ScalaKeyIndex = require("ScalaKeyIndex")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local FALLBACK = table.freeze({})

local NIL_ELEMENT_MESSAGE = "[ScalaArrayOps.%s] - nil cannot be an element"

local function returnFallback(): any
	return FALLBACK
end

local function isPlainTable(value: any): boolean
	return type(value) == "table" and getmetatable(value) == nil
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

local function isPositiveInteger(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

local function orderOf(compare: (a: any, b: any) -> number, a: any, b: any, name: string): number
	local order = compare(a, b)
	if type(order) ~= "number" then
		error(string.format("[ScalaArrayOps.%s] - compare must return a number", name))
	end

	-- A NaN result is a tie, as it is for an Ordering. Subtracting two equal infinities gives one.
	if order ~= order then
		return 0
	end

	return order
end

--[[
	The check for holes, which every function that reads an iterable makes once for each array it
	reads: errors, naming the function, when there is a nil before an element, or an element behind
	the position that the length of the array stops at. Keys that are not positions, such as the n
	of table.pack, are ignored. Returns the number of elements.

	With a target, the elements are also written to it, after the `count` it holds, in the same
	pass. The two loops are kept apart because asking for the target at every element makes the
	check alone a third slower. The elements are written one by one on purpose: table.move grows the
	array it writes to by exactly what it needs, so appending with it copies the whole result on
	every call.
]]
local function checkElements(array: { any }, name: string, target: { any }?, count: number): number
	local size = #array
	if target then
		for index = 1, size do
			local element = array[index]
			if element == nil then
				error(string.format(NIL_ELEMENT_MESSAGE, name))
			end

			target[count + index] = element
		end
	else
		for index = 1, size do
			if array[index] == nil then
				error(string.format(NIL_ELEMENT_MESSAGE, name))
			end
		end
	end

	-- The length of a table with holes is the position before any one of them, so an element can
	-- sit past it. table.maxn finds the last numeric key without a loop in Luau.
	if table.maxn(array) > size then
		for key in array do
			if type(key) == "number" and key > size and key % 1 == 0 then
				error(string.format(NIL_ELEMENT_MESSAGE, name))
			end
		end
	end

	return size
end

-- Whether a value is iterable (see ScalaArrayOps.isIterable). Its elements are not looked at.
local function isIterableSource(source: any): boolean
	if type(source) ~= "table" then
		return false
	end

	local metatable = getmetatable(source)
	if metatable == nil then
		-- A table that has keys while its length is 0 is a dictionary.
		return #source > 0 or next(source) == nil
	end

	return type(metatable) == "table"
		and type(rawget(metatable, "ToArray")) == "function"
		and type(rawget(metatable, "Size")) == "function"
end

--[[
	Returns the elements of an iterable: a plain array as it is, without looking for holes, which is
	left to checkElements, and the array a collection returns, once it is checked against the size
	of the collection. The errors name toArray, whichever function called.
]]
local function readElements(source: any): { any }
	if not isIterableSource(source) then
		error(string.format("[ScalaArrayOps.toArray] - expected an array or a collection, got %s", typeof(source)))
	end

	local metatable = getmetatable(source)
	if metatable == nil then
		return source
	end

	local toArray: any = rawget(metatable, "ToArray")
	local getSize: any = rawget(metatable, "Size")

	local array = toArray(source)
	if not isPlainTable(array) then
		error("[ScalaArrayOps.toArray] - ToArray did not return an array")
	end

	-- A nil element leaves the array shorter than the collection says it is.
	if #array ~= getSize(source) then
		error("[ScalaArrayOps.toArray] - nil cannot be an element")
	end

	return array
end

--[[
	For diff and intersect: counts how many elements of `other` are equal to each element of
	`array`. Returns one counter for each position of `array`, shared by the positions that hold
	equal elements; NaN gets none, because it can never be matched. Only the different elements of
	`array` are indexed, so an element of `other` costs one lookup among them and nothing more when
	it is not in `array`, and an empty `array` costs nothing however long `other` is.
]]
local function countMatches(array: { any }, other: { any }): { { number } }
	local size = #array
	local counters: { { number } } = table.create(size)
	if size == 0 then
		return counters
	end

	local index: ScalaKeyIndex.ScalaKeyIndex<any, { number }> = ScalaKeyIndex.new()
	for position = 1, size do
		local element = array[position]
		if element == element then
			-- Equal elements share one counter; GetOrSet finds or adds it in a single scan
			counters[position] = (index:GetOrSet(element, { 0 }))
		end
	end

	for position = 1, #other do
		local counter = index:Get(other[position])
		if counter then
			counter[1] += 1
		end
	end

	return counters
end

--[[
	Scala's sliding rule: windows start at 1, 1 + step, and so on, each is cut off at the end of the
	array, and the first window that reaches the end is the last one.
]]
local function windows(array: { any }, size: number, step: number): { { any } }
	local length = #array
	local result = {}
	local count = 0
	local start = 1

	while start <= length do
		local stop = math.min(start + size - 1, length)
		count += 1
		result[count] = table.move(array, start, stop, 1, table.create(stop - start + 1))

		if stop == length then
			break
		end

		start += step
	end

	return result
end

local ScalaArrayOps = {}

--[=[
	Returns whether a value is iterable, which is what [ScalaArrayOps.toArray] and every parameter
	that takes any iterable accept: a plain array (a table without a metatable that is not a
	dictionary), or an object whose class has both a `ToArray` and a `Size` method, which every
	collection in this package and [Option] have.

	A [Tuple], an [Either], a [Try], a string and a dictionary are not iterable. An empty table is
	an empty array, and a table that has keys while its length is 0 is a dictionary.

	Only the kind of value is looked at, not its elements. An array with a hole is iterable, and
	`toArray` errors for it, as it does for an [Option] that holds `nil`.

	:::info
	The two methods are looked for on the class table itself, which is the metatable of the object.
	Methods that a class only inherits from a base class are not seen, so a subclass of a collection
	has to define both again.
	:::

	```lua
	print(ScalaArrayOps.isIterable({ 1, 2, 3 })) --> true
	print(ScalaArrayOps.isIterable(Option.some(1))) --> true
	print(ScalaArrayOps.isIterable({ name = "a" })) --> false
	print(ScalaArrayOps.isIterable(Tuple.new(1, 2))) --> false

	local holey: { any } = { 1, nil, 3 }
	print(ScalaArrayOps.isIterable(holey)) --> true
	```

	@param source any
	@return boolean
]=]
function ScalaArrayOps.isIterable(source: any): boolean
	return isIterableSource(source)
end

--[=[
	Returns the elements of an iterable as an array. This is how every collection reads the
	elements of another one, and what "any iterable" means throughout this package (see
	[ScalaArrayOps.isIterable]).

	A plain array is returned as it is, without copying it, so the result must not be changed or
	kept. Use [ScalaArrayOps.copyOf] for an array to keep.

	Errors for a value that is not iterable, for a plain array with a hole, and for a collection
	that holds `nil`, which only `Option.some(nil)` does, or whose array has a hole. An array has
	a hole when there is a `nil` before one of its elements, or an element after the position that
	its length `#` stops at. Keys that are not positions, such as the `n` of `table.pack`, are
	ignored. The check takes time proportional to the length of the array, so an array that this
	returns never has a hole.

	```lua
	local array = { 1, 2, 3 }
	print(rawequal(ScalaArrayOps.toArray(array), array)) --> true
	print(table.concat(ScalaArrayOps.toArray(Option.some(5)), ", ")) --> 5
	print(#ScalaArrayOps.toArray(Option.none())) --> 0

	local holey: { any } = { 1, nil, 3 }
	ScalaArrayOps.toArray(holey) --> error: [ScalaArrayOps.toArray] - nil cannot be an element
	ScalaArrayOps.toArray({ name = "a" }) --> error: expected an array or a collection, got table
	```

	@param source IterableOnce<T>
	@return { T }
]=]
function ScalaArrayOps.toArray(source: any): { any }
	local array = readElements(source)

	-- The array of a collection is checked as well: a collection written outside this package can
	-- return an array with a hole whose length still matches its size.
	checkElements(array, "toArray", nil, 0)

	return array
end

--[=[
	Returns the elements of an iterable as a new array that is safe to change and to keep. This is
	[ScalaArrayOps.toArray] followed by a copy.

	It errors as `toArray` does, but names itself for an array with a hole. Only the positions are
	copied: a key such as the `n` of `table.pack` is left out.

	```lua
	local original = { 1, 2, 3 }
	local copy = ScalaArrayOps.copyOf(original)
	copy[1] = 10

	print(original[1]) --> 1

	local holey: { any } = { 1, nil, 3 }
	ScalaArrayOps.copyOf(holey) --> error: [ScalaArrayOps.copyOf] - nil cannot be an element
	```

	@param source IterableOnce<T>
	@return { T }
]=]
function ScalaArrayOps.copyOf(source: any): { any }
	local array = readElements(source)
	local size = checkElements(array, "copyOf", nil, 0)

	return table.move(array, 1, size, 1, table.create(size))
end

--[=[
	Joins the elements into a string, each shown with [ScalaRunTime.stringOf]: as `tostring` shows
	it, except that a [Tuple] is put in parentheses. The separator goes between the elements, the
	prefix before the first and the suffix after the last.

	```lua
	print(ScalaArrayOps.mkString({ 1, 2, 3 })) --> 123
	print(ScalaArrayOps.mkString({ 1, 2, 3 }, ", ")) --> 1, 2, 3
	print(ScalaArrayOps.mkString({ 1, 2, 3 }, ", ", "[", "]")) --> [1, 2, 3]
	print(ScalaArrayOps.mkString({ Tuple.new("a", 1), Tuple.new("b", 2) }, ", ")) --> (a, 1), (b, 2)
	```

	:::info
	Scala's three argument `mkString` takes `start, sep, end`. Here the separator always comes
	first.
	:::

	@param array { T }
	@param separator string? -- Defaults to an empty string
	@param prefix string? -- Defaults to an empty string
	@param suffix string? -- Defaults to an empty string
	@return string
]=]
function ScalaArrayOps.mkString<T>(array: { T }, separator: string?, prefix: string?, suffix: string?): string
	assert(isPlainTable(array), "Bad array")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(prefix == nil or type(prefix) == "string", "Bad prefix")
	assert(suffix == nil or type(suffix) == "string", "Bad suffix")

	local size = #array
	local parts = table.create(size)
	for index = 1, size do
		parts[index] = ScalaRunTime.stringOf(array[index])
	end

	return (prefix or "") .. table.concat(parts, separator or "") .. (suffix or "")
end

--[=[
	Returns true when both arrays have the same length and hold equal elements in the same order.
	This is Scala's `sameElements`.

	```lua
	print(ScalaArrayOps.equals({ 1, 2 }, { 1, 2 })) --> true
	print(ScalaArrayOps.equals({ 1, 2 }, { 2, 1 })) --> false
	```

	@param a { any }
	@param b { any }
	@return boolean
]=]
function ScalaArrayOps.equals(a: { any }, b: { any }): boolean
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	local size = #a
	if size ~= #b then
		return false
	end

	for index = 1, size do
		if a[index] ~= b[index] then
			return false
		end
	end

	return true
end

--[=[
	Returns a new array holding the result of applying `f` to every element.

	```lua
	local doubled = ScalaArrayOps.map({ 1, 2, 3 }, function(value: number)
		return value * 2
	end)
	print(table.concat(doubled, ", ")) --> 2, 4, 6
	```

	@param array { T }
	@param f (value: T) -> U
	@return { U }
]=]
function ScalaArrayOps.map<T, U>(array: { T }, f: (value: T) -> U): { U }
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local size = #array
	local result = table.create(size)
	for index = 1, size do
		local mapped = f(array[index])
		if mapped == nil then
			error("[ScalaArrayOps.map] - nil cannot be an element")
		end

		result[index] = mapped
	end

	return result
end

--[=[
	Applies `f` to every element and joins the iterables it returns into one array. What `f` returns
	is read with [ScalaArrayOps.toArray], which errors when it is not iterable. An array that `f`
	returns is checked for holes as [ScalaArrayOps.copyOf] checks one, because its elements become
	elements of the result.

	```lua
	local expanded = ScalaArrayOps.flatMap({ 1, 2 }, function(value: number)
		return { value, value * 10 }
	end)
	print(table.concat(expanded, ", ")) --> 1, 10, 2, 20
	```

	@param array { T }
	@param f (value: T) -> IterableOnce<U> -- Returns an array or any other iterable
	@return { U }
]=]
function ScalaArrayOps.flatMap<T>(array: { T }, f: (value: T) -> any): { any }
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local result = {}
	local count = 0
	for index = 1, #array do
		local inner = f(array[index])
		count += checkElements(readElements(inner), "flatMap", result, count)
	end

	return result
end

--[=[
	Joins an array of iterables into one array. Each element is read with [ScalaArrayOps.toArray],
	which errors when it is not iterable. An array among them is checked for holes as
	[ScalaArrayOps.copyOf] checks one, because its elements become elements of the result.

	```lua
	local flat = ScalaArrayOps.flatten({ { 1, 2 }, {}, { 3 } })
	local values = ScalaArrayOps.flatten({ Option.some(1), Option.none(), Option.some(3) })
	print(table.concat(flat, ", ")) --> 1, 2, 3
	print(table.concat(values, ", ")) --> 1, 3
	```

	@param array { IterableOnce<T> } -- Each element is an array or any other iterable
	@return { T }
]=]
function ScalaArrayOps.flatten(array: { any }): { any }
	assert(isPlainTable(array), "Bad array")

	local result = {}
	local count = 0
	for index = 1, #array do
		count += checkElements(readElements(array[index]), "flatten", result, count)
	end

	return result
end

--[=[
	Returns a new array holding the elements that pass the predicate.

	```lua
	local evens = ScalaArrayOps.filter({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)
	print(table.concat(evens, ", ")) --> 2, 4
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T }
]=]
function ScalaArrayOps.filter<T>(array: { T }, predicate: (value: T) -> boolean): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local result = {}
	local count = 0
	for index = 1, #array do
		local element = array[index]
		if predicate(element) then
			count += 1
			result[count] = element
		end
	end

	return result
end

--[=[
	Returns a new array holding the elements that fail the predicate.

	```lua
	local odds = ScalaArrayOps.filterNot({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)
	print(table.concat(odds, ", ")) --> 1, 3
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T }
]=]
function ScalaArrayOps.filterNot<T>(array: { T }, predicate: (value: T) -> boolean): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local result = {}
	local count = 0
	for index = 1, #array do
		local element = array[index]
		if not predicate(element) then
			count += 1
			result[count] = element
		end
	end

	return result
end

--[=[
	Filters and maps in one pass: returns the results of the partial function for the elements it
	is defined for, and leaves the other elements out.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	local halves = ScalaArrayOps.collect({ 1, 2, 3, 4 }, half)
	print(table.concat(halves, ", ")) --> 1, 2
	```

	@param array { T }
	@param partialFunction PartialFunction<T, U>
	@return { U }
]=]
function ScalaArrayOps.collect<T, U>(array: { T }, partialFunction: PartialFunction.PartialFunction<T, U>): { U }
	assert(isPlainTable(array), "Bad array")
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	local result = {}
	local count = 0
	for index = 1, #array do
		local mapped: any = partialFunction:ApplyOrElse(array[index], returnFallback)
		if mapped ~= FALLBACK then
			if mapped == nil then
				error("[ScalaArrayOps.collect] - nil cannot be an element")
			end

			count += 1
			result[count] = mapped
		end
	end

	return result
end

--[=[
	Returns a new array holding the elements in the opposite order.

	```lua
	local reversed = ScalaArrayOps.reverse({ 1, 2, 3 })
	print(table.concat(reversed, ", ")) --> 3, 2, 1
	```

	@param array { T }
	@return { T }
]=]
function ScalaArrayOps.reverse<T>(array: { T }): { T }
	assert(isPlainTable(array), "Bad array")

	local size = #array
	local result = table.create(size)
	for index = 1, size do
		result[index] = array[size - index + 1]
	end

	return result
end

--[=[
	Returns a new array without duplicates. The first of several equal elements is the one that is
	kept, so the order of the array is preserved. NaN is not equal to itself, so every NaN is kept.

	```lua
	local unique = ScalaArrayOps.distinct({ 1, 2, 1, 3, 2 })
	print(table.concat(unique, ", ")) --> 1, 2, 3
	```

	@param array { T }
	@return { T }
]=]
function ScalaArrayOps.distinct<T>(array: { T }): { T }
	assert(isPlainTable(array), "Bad array")

	local seen: ScalaKeyIndex.ScalaKeyIndex<any, boolean> = ScalaKeyIndex.new()
	local result = {}
	local count = 0
	for index = 1, #array do
		local element = array[index]

		-- NaN is not equal to anything, so it is never a duplicate.
		if element ~= element or seen:Set(element, true) then
			count += 1
			result[count] = element
		end
	end

	return result
end

--[=[
	Returns a new array in which no two elements give the same result for `f`. The first of several
	such elements is the one that is kept. A result of `nil` is compared like any other, and a
	result of NaN is not equal to itself, so every element that gives NaN is kept.

	```lua
	local oneOfEachLetter = ScalaArrayOps.distinctBy({ "apple", "avocado", "banana" }, function(word: string)
		return string.sub(word, 1, 1)
	end)
	print(table.concat(oneOfEachLetter, ", ")) --> apple, banana
	```

	@param array { T }
	@param f (value: T) -> K -- Returns what to compare the element by
	@return { T }
]=]
function ScalaArrayOps.distinctBy<T, K>(array: { T }, f: (value: T) -> K): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local seen: ScalaKeyIndex.ScalaKeyIndex<any, boolean> = ScalaKeyIndex.new()
	local seenNil = false
	local result = {}
	local count = 0
	for index = 1, #array do
		local element = array[index]
		local key: any = f(element)

		local isNew
		if key == nil then
			isNew = not seenNil
			seenNil = true
		else
			-- NaN is not equal to anything, so it is never a duplicate.
			isNew = key ~= key or seen:Set(key, true)
		end

		if isNew then
			count += 1
			result[count] = element
		end
	end

	return result
end

--[=[
	Returns a new array sorted with a comparison function, which returns a negative number when
	`a` goes before `b`, a positive number when it goes after, and zero when the order of the two
	does not matter.

	The sort is stable: elements that compare as equal keep the order they had.

	```lua
	local ascending = ScalaArrayOps.sorted({ 3, 1, 2 }, function(a: number, b: number)
		return a - b
	end)
	print(table.concat(ascending, ", ")) --> 1, 2, 3
	```

	Errors when the comparison function returns something that is not a number. A result of NaN is
	read as zero, so `a - b` also orders an array that holds `math.huge` more than once.

	:::tip
	The comparison function is not the "less than" function that `table.sort` takes. An [Ordering]
	can be made from one, or from the natural order of the elements, and is passed here as
	`function(a, b) return ordering:Compare(a, b) end`.
	:::

	@param array { T }
	@param compare (a: T, b: T) -> number
	@return { T }
]=]
function ScalaArrayOps.sorted<T>(array: { T }, compare: (a: T, b: T) -> number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(compare) == "function", "Bad compare")

	local size = #array
	local source = table.move(array, 1, size, 1, table.create(size))
	local target = table.create(size)

	-- A bottom up merge sort, because table.sort is not stable. Sorted runs of `width` elements are
	-- merged in pairs from one buffer into the other until a single run is left.
	local width = 1
	while width < size do
		for start = 1, size, 2 * width do
			local middle = math.min(start + width, size + 1)
			local stop = math.min(start + 2 * width, size + 1)

			if
				middle == stop
				or (width > 1 and orderOf(compare, source[middle - 1], source[middle], "sorted") <= 0)
			then
				-- There is no second run, or the two runs are already in order.
				table.move(source, start, stop - 1, start, target)
			else
				local left, right, out = start, middle, start
				while left < middle and right < stop do
					local leftValue, rightValue = source[left], source[right]
					local order = compare(leftValue, rightValue)
					if type(order) ~= "number" then
						error("[ScalaArrayOps.sorted] - compare must return a number")
					end

					-- Only a right element that goes first is taken before the left one, which is
					-- what makes the sort stable. A NaN result is not above zero, so it is a tie.
					if order > 0 then
						target[out] = rightValue
						right += 1
					else
						target[out] = leftValue
						left += 1
					end

					out += 1
				end

				if left < middle then
					table.move(source, left, middle - 1, out, target)
				else
					table.move(source, right, stop - 1, out, target)
				end
			end
		end

		source, target = target, source
		width *= 2
	end

	return source
end

--[=[
	Returns a new array holding the first `n` elements: all of them when there are fewer, and none
	when `n` is 0 or less.

	```lua
	local firstTwo = ScalaArrayOps.take({ 1, 2, 3 }, 2)
	print(table.concat(firstTwo, ", ")) --> 1, 2
	```

	@param array { T }
	@param n number
	@return { T }
]=]
function ScalaArrayOps.take<T>(array: { T }, n: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(n), "Bad n")

	local count = math.clamp(math.floor(n), 0, #array)

	return table.move(array, 1, count, 1, table.create(count))
end

--[=[
	Returns a new array holding the last `n` elements: all of them when there are fewer, and none
	when `n` is 0 or less.

	```lua
	local lastTwo = ScalaArrayOps.takeRight({ 1, 2, 3 }, 2)
	print(table.concat(lastTwo, ", ")) --> 2, 3
	```

	@param array { T }
	@param n number
	@return { T }
]=]
function ScalaArrayOps.takeRight<T>(array: { T }, n: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(n), "Bad n")

	local size = #array
	local count = math.clamp(math.floor(n), 0, size)

	return table.move(array, size - count + 1, size, 1, table.create(count))
end

--[=[
	Returns a new array without the first `n` elements: empty when there are no more than `n`, and
	a copy of the whole array when `n` is 0 or less.

	```lua
	local rest = ScalaArrayOps.drop({ 1, 2, 3 }, 2)
	print(table.concat(rest, ", ")) --> 3
	```

	@param array { T }
	@param n number
	@return { T }
]=]
function ScalaArrayOps.drop<T>(array: { T }, n: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(n), "Bad n")

	local size = #array
	local count = math.clamp(math.floor(n), 0, size)

	return table.move(array, count + 1, size, 1, table.create(size - count))
end

--[=[
	Returns a new array without the last `n` elements: empty when there are no more than `n`, and a
	copy of the whole array when `n` is 0 or less.

	```lua
	local start = ScalaArrayOps.dropRight({ 1, 2, 3 }, 2)
	print(table.concat(start, ", ")) --> 1
	```

	@param array { T }
	@param n number
	@return { T }
]=]
function ScalaArrayOps.dropRight<T>(array: { T }, n: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(n), "Bad n")

	local size = #array
	local count = math.clamp(math.floor(n), 0, size)

	return table.move(array, 1, size - count, 1, table.create(size - count))
end

--[=[
	Returns a new array holding the elements from the start up to the first one that fails the
	predicate.

	```lua
	local small = ScalaArrayOps.takeWhile({ 1, 2, 5, 1 }, function(value: number)
		return value < 3
	end)
	print(table.concat(small, ", ")) --> 1, 2
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T }
]=]
function ScalaArrayOps.takeWhile<T>(array: { T }, predicate: (value: T) -> boolean): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local size = #array
	local count = 0
	while count < size and predicate(array[count + 1]) do
		count += 1
	end

	return table.move(array, 1, count, 1, table.create(count))
end

--[=[
	Returns a new array holding the elements from the first one that fails the predicate to the
	end.

	```lua
	local rest = ScalaArrayOps.dropWhile({ 1, 2, 5, 1 }, function(value: number)
		return value < 3
	end)
	print(table.concat(rest, ", ")) --> 5, 1
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T }
]=]
function ScalaArrayOps.dropWhile<T>(array: { T }, predicate: (value: T) -> boolean): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local size = #array
	local count = 0
	while count < size and predicate(array[count + 1]) do
		count += 1
	end

	return table.move(array, count + 1, size, 1, table.create(size - count))
end

--[=[
	Returns a new array holding the elements from position `from` to position `to`, both included,
	as `string.sub` does for the characters of a string. A range that reaches past either end of
	the array stops there, and the result is empty when `from` is greater than `to`.

	```lua
	local middle = ScalaArrayOps.slice({ "a", "b", "c", "d" }, 2, 3)
	print(table.concat(middle, ", ")) --> b, c
	```

	:::info
	Scala's `slice(from, until)` counts from 0 and leaves out `until`. `slice(1, 3)` in Scala is
	`slice(2, 3)` here.
	:::

	@param array { T }
	@param from number -- The position of the first element to include
	@param to number -- The position of the last element to include
	@return { T }
]=]
function ScalaArrayOps.slice<T>(array: { T }, from: number, to: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(from), "Bad from")
	assert(isNumber(to), "Bad to")

	local first = math.max(math.floor(from), 1)
	local last = math.min(math.floor(to), #array)
	if first > last then
		return {}
	end

	return table.move(array, first, last, 1, table.create(last - first + 1))
end

--[=[
	Returns a new array in which the element at a position is replaced. Errors when there is no
	element at that position.

	```lua
	local changed = ScalaArrayOps.updated({ "a", "b", "c" }, 2, "x")
	print(table.concat(changed, ", ")) --> a, x, c
	```

	@param array { T }
	@param index number
	@param element T
	@return { T }
]=]
function ScalaArrayOps.updated<T>(array: { T }, index: number, element: T): { T }
	assert(isPlainTable(array), "Bad array")
	assert(type(index) == "number", "Bad index")

	local size = #array
	if not (index >= 1 and index <= size and index % 1 == 0) then
		error(string.format("[ScalaArrayOps.updated] - index out of bounds: %s", tostring(index)))
	end

	if element == nil then
		error("[ScalaArrayOps.updated] - nil cannot be an element")
	end

	local result = table.move(array, 1, size, 1, table.create(size))
	result[index] = element

	return result
end

--[=[
	Returns a new array in which `replaced` elements, starting at position `from`, are replaced by
	the elements of `other`. The two do not have to be the same length, so this can also insert
	(replace nothing) and remove (replace with nothing).

	A `from` before the start is the start and one past the end appends. A `replaced` below zero
	replaces nothing, and one that reaches past the end replaces what there is.

	```lua
	local patched = ScalaArrayOps.patch({ 1, 2, 3, 4, 5 }, 2, { 9, 9 }, 3)
	local inserted = ScalaArrayOps.patch({ 1, 2, 3 }, 2, { 9 }, 0)
	local removed = ScalaArrayOps.patch({ 1, 2, 3 }, 2, {}, 1)
	print(table.concat(patched, ", ")) --> 1, 9, 9, 5
	print(table.concat(inserted, ", ")) --> 1, 9, 2, 3
	print(table.concat(removed, ", ")) --> 1, 3
	```

	@param array { T }
	@param from number -- The position of the first element to replace
	@param other { T } -- The elements to put in their place
	@param replaced number -- How many elements to replace
	@return { T }
]=]
function ScalaArrayOps.patch<T>(array: { T }, from: number, other: { T }, replaced: number): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(from), "Bad from")
	assert(isPlainTable(other), "Bad other")
	assert(isNumber(replaced), "Bad replaced")

	local size = #array
	local otherSize = #other
	local start = math.clamp(math.floor(from), 1, size + 1)
	local removed = math.clamp(math.floor(replaced), 0, size - start + 1)
	local result = table.create(size - removed + otherSize)

	table.move(array, 1, start - 1, 1, result)
	table.move(other, 1, otherSize, start, result)
	table.move(array, start + removed, size, start + otherSize, result)

	return result
end

--[=[
	Returns a new array that is at least `length` long, by appending `element` as often as needed.
	An array that is already long enough is only copied. `element` cannot be `nil`, also when it
	turns out not to be needed, and `length` cannot be `math.huge`.

	```lua
	local padded = ScalaArrayOps.padTo({ 1, 2 }, 4, 0)
	print(table.concat(padded, ", ")) --> 1, 2, 0, 0
	```

	@param array { T }
	@param length number
	@param element T
	@return { T }
]=]
function ScalaArrayOps.padTo<T>(array: { T }, length: number, element: T): { T }
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(length) and length < math.huge, "Bad length")

	if element == nil then
		error("[ScalaArrayOps.padTo] - nil cannot be an element")
	end

	local size = #array
	local target = math.max(math.floor(length), size)
	local result = table.move(array, 1, size, 1, table.create(target))
	for index = size + 1, target do
		result[index] = element
	end

	return result
end

--[=[
	Returns a new array with the element added in front.

	```lua
	local longer = ScalaArrayOps.prepended({ 2, 3 }, 1)
	print(table.concat(longer, ", ")) --> 1, 2, 3
	```

	@param array { T }
	@param element T
	@return { T }
]=]
function ScalaArrayOps.prepended<T>(array: { T }, element: T): { T }
	assert(isPlainTable(array), "Bad array")

	if element == nil then
		error("[ScalaArrayOps.prepended] - nil cannot be an element")
	end

	local size = #array
	local result = table.create(size + 1)
	result[1] = element

	return table.move(array, 1, size, 2, result)
end

--[=[
	Returns a new array with the element added at the end.

	```lua
	local longer = ScalaArrayOps.appended({ 1, 2 }, 3)
	print(table.concat(longer, ", ")) --> 1, 2, 3
	```

	@param array { T }
	@param element T
	@return { T }
]=]
function ScalaArrayOps.appended<T>(array: { T }, element: T): { T }
	assert(isPlainTable(array), "Bad array")

	if element == nil then
		error("[ScalaArrayOps.appended] - nil cannot be an element")
	end

	local size = #array
	local result = table.move(array, 1, size, 1, table.create(size + 1))
	result[size + 1] = element

	return result
end

--[=[
	Returns a new array holding the elements of `a` followed by the elements of `b`.

	```lua
	local joined = ScalaArrayOps.concat({ 1, 2 }, { 3 })
	print(table.concat(joined, ", ")) --> 1, 2, 3
	```

	@param a { T }
	@param b { T }
	@return { T }
]=]
function ScalaArrayOps.concat<T>(a: { T }, b: { T }): { T }
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	local sizeA = #a
	local sizeB = #b
	local result = table.create(sizeA + sizeB)
	table.move(a, 1, sizeA, 1, result)
	table.move(b, 1, sizeB, sizeA + 1, result)

	return result
end

--[=[
	Pairs the elements of two arrays by position. Returns an array of [Tuple]s that is as long as
	the shorter of the two.

	```lua
	local zipped = ScalaArrayOps.zip({ 1, 2, 3 }, { "a", "b" })
	print(ScalaArrayOps.mkString(zipped, ", ")) --> (1, a), (2, b)
	```

	@param a { T }
	@param b { U }
	@return { Tuple<T, U> }
]=]
function ScalaArrayOps.zip<T, U>(a: { T }, b: { U }): { Tuple.Tuple<T, U> }
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	local size = math.min(#a, #b)
	local result = table.create(size)
	for index = 1, size do
		result[index] = Tuple.new(a[index], b[index])
	end

	return result
end

--[=[
	Pairs the elements of two arrays by position, like [ScalaArrayOps.zip], but goes on to the end
	of the longer one. `thisElement` stands in for the elements that `a` lacks and `thatElement` for
	the elements that `b` lacks. Neither can be `nil`, also when it turns out not to be needed.

	```lua
	local zipped = ScalaArrayOps.zipAll({ 1, 2, 3 }, { "a" }, 0, "-")
	print(ScalaArrayOps.mkString(zipped, ", ")) --> (1, a), (2, -), (3, -)
	```

	@param a { T }
	@param b { U }
	@param thisElement T -- Used where `a` is shorter
	@param thatElement U -- Used where `b` is shorter
	@return { Tuple<T, U> }
]=]
function ScalaArrayOps.zipAll<T, U>(a: { T }, b: { U }, thisElement: T, thatElement: U): { Tuple.Tuple<T, U> }
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	if thisElement == nil or thatElement == nil then
		error("[ScalaArrayOps.zipAll] - nil cannot be an element")
	end

	local sizeA = #a
	local sizeB = #b
	local size = math.max(sizeA, sizeB)
	local result = table.create(size)
	for index = 1, size do
		result[index] = Tuple.new(
			if index <= sizeA then a[index] else thisElement,
			if index <= sizeB then b[index] else thatElement
		)
	end

	return result
end

--[=[
	Pairs every element with its position. Returns an array of [Tuple]s of the element and its
	1-based index.

	```lua
	local numbered = ScalaArrayOps.zipWithIndex({ "a", "b" })
	print(ScalaArrayOps.mkString(numbered, ", ")) --> (a, 1), (b, 2)
	```

	@param array { T }
	@return { Tuple<T, number> }
]=]
function ScalaArrayOps.zipWithIndex<T>(array: { T }): { Tuple.Tuple<T, number> }
	assert(isPlainTable(array), "Bad array")

	local size = #array
	local result = table.create(size)
	for index = 1, size do
		result[index] = Tuple.new(array[index], index)
	end

	return result
end

--[=[
	Splits the array into consecutive arrays of `size` elements. The last one is shorter when the
	elements do not divide evenly.

	```lua
	for _, page in ScalaArrayOps.grouped({ 1, 2, 3, 4, 5 }, 2) do
		print(table.concat(page, ", "))
	end
	--> 1, 2
	--> 3, 4
	--> 5
	```

	@param array { T }
	@param size number -- A whole number of at least 1
	@return { { T } }
]=]
function ScalaArrayOps.grouped<T>(array: { T }, size: number): { { T } }
	assert(isPlainTable(array), "Bad array")
	assert(isPositiveInteger(size), "Bad size")

	return windows(array, size, size)
end

--[=[
	Returns the windows of `size` elements that are seen when sliding over the array, moving `step`
	positions each time.

	The last window is shorter when the array ends inside it, and no window starts after one that
	reached the end. An array shorter than `size` gives one window holding all of it, and an empty
	array gives none.

	```lua
	for _, window in ScalaArrayOps.sliding({ 1, 2, 3, 4 }, 2) do
		print(table.concat(window, ", "))
	end
	--> 1, 2
	--> 2, 3
	--> 3, 4

	for _, window in ScalaArrayOps.sliding({ 1, 2, 3, 4, 5, 6 }, 2, 3) do
		print(table.concat(window, ", "))
	end
	--> 1, 2
	--> 4, 5
	```

	@param array { T }
	@param size number -- A whole number of at least 1
	@param step number? -- A whole number of at least 1. Defaults to 1
	@return { { T } }
]=]
function ScalaArrayOps.sliding<T>(array: { T }, size: number, step: number?): { { T } }
	assert(isPlainTable(array), "Bad array")
	assert(isPositiveInteger(size), "Bad size")
	assert(step == nil or isPositiveInteger(step), "Bad step")

	return windows(array, size, step or 1)
end

--[=[
	Folds from the left like [ScalaArrayOps.foldLeft], and returns every intermediate result. The
	result starts with `zero` and is one longer than the array. Unlike in a fold, `zero` and the
	results of `f` become elements, so they cannot be `nil`.

	```lua
	local runningTotals = ScalaArrayOps.scanLeft({ 1, 2, 3 }, 0, function(total: number, value: number)
		return total + value
	end)
	print(table.concat(runningTotals, ", ")) --> 0, 1, 3, 6
	```

	@param array { T }
	@param zero U
	@param f (accumulator: U, value: T) -> U
	@return { U }
]=]
function ScalaArrayOps.scanLeft<T, U>(array: { T }, zero: U, f: (accumulator: U, value: T) -> U): { U }
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	if zero == nil then
		error("[ScalaArrayOps.scanLeft] - nil cannot be an element")
	end

	local size = #array
	local result = table.create(size + 1)
	local accumulator = zero
	result[1] = accumulator
	for index = 1, size do
		accumulator = f(accumulator, array[index])
		if accumulator == nil then
			error("[ScalaArrayOps.scanLeft] - nil cannot be an element")
		end

		result[index + 1] = accumulator
	end

	return result
end

--[=[
	Folds from the right like [ScalaArrayOps.foldRight], and returns every intermediate result. The
	result ends with `zero` and is one longer than the array. Unlike in a fold, `zero` and the
	results of `f` become elements, so they cannot be `nil`.

	```lua
	local totalsFromHere = ScalaArrayOps.scanRight({ 1, 2, 3 }, 0, function(value: number, total: number)
		return value + total
	end)
	print(table.concat(totalsFromHere, ", ")) --> 6, 5, 3, 0
	```

	@param array { T }
	@param zero U
	@param f (value: T, accumulator: U) -> U
	@return { U }
]=]
function ScalaArrayOps.scanRight<T, U>(array: { T }, zero: U, f: (value: T, accumulator: U) -> U): { U }
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	if zero == nil then
		error("[ScalaArrayOps.scanRight] - nil cannot be an element")
	end

	local size = #array
	local result = table.create(size + 1)
	local accumulator = zero
	result[size + 1] = accumulator
	for index = size, 1, -1 do
		accumulator = f(array[index], accumulator)
		if accumulator == nil then
			error("[ScalaArrayOps.scanRight] - nil cannot be an element")
		end

		result[index] = accumulator
	end

	return result
end

--[=[
	Returns every ending of the array, from the whole array down to the empty one.

	```lua
	local endings = ScalaArrayOps.tails({ 1, 2, 3 })
	print(#endings) --> 4
	print(table.concat(endings[1], ", ")) --> 1, 2, 3
	print(table.concat(endings[3], ", ")) --> 3
	print(#endings[4]) --> 0
	```

	:::info
	Scala returns an iterator. Here every ending is made at once, and for `n` elements they hold
	about `n * n / 2` elements together, so this is meant for small arrays.
	:::

	@param array { T }
	@return { { T } }
]=]
function ScalaArrayOps.tails<T>(array: { T }): { { T } }
	assert(isPlainTable(array), "Bad array")

	local size = #array
	local result = table.create(size + 1)
	for start = 1, size + 1 do
		result[start] = table.move(array, start, size, 1, table.create(size - start + 1))
	end

	return result
end

--[=[
	Returns every beginning of the array, from the whole array down to the empty one.

	```lua
	local beginnings = ScalaArrayOps.inits({ 1, 2, 3 })
	print(#beginnings) --> 4
	print(table.concat(beginnings[1], ", ")) --> 1, 2, 3
	print(table.concat(beginnings[3], ", ")) --> 1
	print(#beginnings[4]) --> 0
	```

	:::info
	Scala returns an iterator. Here every beginning is made at once, and for `n` elements they
	hold about `n * n / 2` elements together, so this is meant for small arrays.
	:::

	@param array { T }
	@return { { T } }
]=]
function ScalaArrayOps.inits<T>(array: { T }): { { T } }
	assert(isPlainTable(array), "Bad array")

	local size = #array
	local result = table.create(size + 1)
	for count = size, 0, -1 do
		result[size - count + 1] = table.move(array, 1, count, 1, table.create(count))
	end

	return result
end

--[=[
	Returns the elements of `a` without the elements of `b`. Each element of `b` removes one equal
	element of `a`, the first one, so an element that occurs three times in `a` and once in `b` is
	left twice. NaN is not equal to itself, so it is never removed.

	```lua
	local left = ScalaArrayOps.diff({ 1, 2, 2, 3 }, { 2, 3, 4 })
	print(table.concat(left, ", ")) --> 1, 2
	```

	@param a { T }
	@param b { T }
	@return { T }
]=]
function ScalaArrayOps.diff<T>(a: { T }, b: { T }): { T }
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	local counters = countMatches(a, b)
	local result = {}
	local count = 0
	for index = 1, #a do
		local counter = counters[index]
		if counter and counter[1] > 0 then
			counter[1] -= 1
		else
			count += 1
			result[count] = a[index]
		end
	end

	return result
end

--[=[
	Returns the elements of `a` that are also in `b`, in the order of `a`. Each element of `b`
	keeps one equal element of `a`, the first one, so an element that occurs three times in `a` and
	once in `b` is kept once. NaN is not equal to itself, so it is never kept.

	```lua
	local shared = ScalaArrayOps.intersect({ 1, 2, 2, 3 }, { 2, 3, 4 })
	print(table.concat(shared, ", ")) --> 2, 3
	```

	@param a { T }
	@param b { T }
	@return { T }
]=]
function ScalaArrayOps.intersect<T>(a: { T }, b: { T }): { T }
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")

	local counters = countMatches(a, b)
	local result = {}
	local count = 0
	for index = 1, #a do
		local counter = counters[index]
		if counter and counter[1] > 0 then
			counter[1] -= 1
			count += 1
			result[count] = a[index]
		end
	end

	return result
end

--[=[
	Splits the array in two: the elements that pass the predicate, and the elements that fail it.
	Both keep their order.

	```lua
	local evens, odds = ScalaArrayOps.partition({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)
	print(table.concat(evens, ", ")) --> 2, 4
	print(table.concat(odds, ", ")) --> 1, 3
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T } -- The elements that pass
	@return { T } -- The elements that fail
]=]
function ScalaArrayOps.partition<T>(array: { T }, predicate: (value: T) -> boolean): ({ T }, { T })
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local passing = {}
	local failing = {}
	local passingCount = 0
	local failingCount = 0
	for index = 1, #array do
		local element = array[index]
		if predicate(element) then
			passingCount += 1
			passing[passingCount] = element
		else
			failingCount += 1
			failing[failingCount] = element
		end
	end

	return passing, failing
end

--[=[
	Splits the array in two at the first element that fails the predicate: the elements before it,
	and the elements from it to the end. This is [ScalaArrayOps.takeWhile] and
	[ScalaArrayOps.dropWhile] in one pass.

	```lua
	local small, rest = ScalaArrayOps.span({ 1, 2, 5, 1 }, function(value: number)
		return value < 3
	end)
	print(table.concat(small, ", ")) --> 1, 2
	print(table.concat(rest, ", ")) --> 5, 1
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return { T } -- The elements before the first one that fails
	@return { T } -- The other elements
]=]
function ScalaArrayOps.span<T>(array: { T }, predicate: (value: T) -> boolean): ({ T }, { T })
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local size = #array
	local count = 0
	while count < size and predicate(array[count + 1]) do
		count += 1
	end

	return table.move(array, 1, count, 1, table.create(count)),
		table.move(array, count + 1, size, 1, table.create(size - count))
end

--[=[
	Splits the array in two after `n` elements. This is [ScalaArrayOps.take] and
	[ScalaArrayOps.drop] in one call.

	```lua
	local first, rest = ScalaArrayOps.splitAt({ 1, 2, 3 }, 1)
	print(table.concat(first, ", ")) --> 1
	print(table.concat(rest, ", ")) --> 2, 3
	```

	@param array { T }
	@param n number
	@return { T } -- The first `n` elements
	@return { T } -- The other elements
]=]
function ScalaArrayOps.splitAt<T>(array: { T }, n: number): ({ T }, { T })
	assert(isPlainTable(array), "Bad array")
	assert(isNumber(n), "Bad n")

	local size = #array
	local count = math.clamp(math.floor(n), 0, size)

	return table.move(array, 1, count, 1, table.create(count)),
		table.move(array, count + 1, size, 1, table.create(size - count))
end

--[=[
	Splits an array of [Tuple]s of two into an array of the first values and an array of the second
	values. This undoes [ScalaArrayOps.zip]. Errors when an element is not a tuple of two, and when
	a tuple holds `nil`.

	```lua
	local numbers, letters = ScalaArrayOps.unzip({ Tuple.new(1, "a"), Tuple.new(2, "b") })
	print(table.concat(numbers, ", ")) --> 1, 2
	print(table.concat(letters, ", ")) --> a, b
	```

	@param array { Tuple<A, B> }
	@return { A }
	@return { B }
]=]
function ScalaArrayOps.unzip<A, B>(array: { Tuple.Tuple<A, B> }): ({ A }, { B })
	assert(isPlainTable(array), "Bad array")

	local size = #array
	local firsts = table.create(size)
	local seconds = table.create(size)
	for index = 1, size do
		local pair: any = array[index]
		if not Tuple.isTuple(pair) or pair.n ~= 2 then
			error(string.format("[ScalaArrayOps.unzip] - expected a Tuple of 2, got %s", ScalaRunTime.stringOf(pair)))
		end

		local first, second = pair[1], pair[2]
		if first == nil or second == nil then
			error("[ScalaArrayOps.unzip] - nil cannot be an element")
		end

		firsts[index] = first
		seconds[index] = second
	end

	return firsts, seconds
end

--[=[
	Groups the elements by the key that `f` gives them. Returns the keys in the order they were
	first seen, and the groups in the same order, so `groups[i]` holds the elements whose key is
	`keys[i]`. The elements of a group keep their order.

	Errors when a key is `nil` or NaN.

	```lua
	local keys, groups = ScalaArrayOps.groupBy({ "apple", "avocado", "banana" }, function(word: string)
		return string.sub(word, 1, 1)
	end)
	print(table.concat(keys, ", ")) --> a, b
	print(table.concat(groups[1], ", ")) --> apple, avocado
	print(table.concat(groups[2], ", ")) --> banana
	```

	@param array { T }
	@param f (value: T) -> K
	@return { K } -- The keys
	@return { { T } } -- The group of each key
]=]
function ScalaArrayOps.groupBy<T, K>(array: { T }, f: (value: T) -> K): ({ K }, { { T } })
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local positions: ScalaKeyIndex.ScalaKeyIndex<any, number> = ScalaKeyIndex.new()
	local keys = {}
	local groups = {}
	local count = 0
	for index = 1, #array do
		local element = array[index]
		local key: any = f(element)
		if key == nil then
			error("[ScalaArrayOps.groupBy] - nil cannot be a key")
		end

		if key ~= key then
			error("[ScalaArrayOps.groupBy] - NaN cannot be a key")
		end

		-- One scan per element: Get then Set would compare a new value-object key with every key twice
		local position, isNew = positions:GetOrSet(key, count + 1)
		if isNew then
			count = position
			keys[count] = key
			groups[count] = { element }
		else
			table.insert(groups[position], element)
		end
	end

	return keys, groups
end

--[=[
	Finds the first element the partial function is defined for, and applies it. Returns true and
	the result, or false when it is defined for no element. The result itself may be `nil`, which
	is why there are two return values.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(ScalaArrayOps.collectFirst({ 1, 3, 4, 6 }, half)) --> true 2
	print(ScalaArrayOps.collectFirst({ 1, 3 }, half)) --> false nil
	```

	@param array { T }
	@param partialFunction PartialFunction<T, U>
	@return boolean -- Whether the partial function was defined for an element
	@return U? -- Its result for that element
]=]
function ScalaArrayOps.collectFirst<T, U>(array: { T }, partialFunction: PartialFunction.PartialFunction<T, U>): (boolean, U?)
	assert(isPlainTable(array), "Bad array")
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	for index = 1, #array do
		local result: any = partialFunction:ApplyOrElse(array[index], returnFallback)
		if result ~= FALLBACK then
			return true, result
		end
	end

	return false, nil
end

--[=[
	Returns true when an element of the array equals `element`.

	```lua
	print(ScalaArrayOps.contains({ 1, 2, 3 }, 2)) --> true
	```

	@param array { T }
	@param element T
	@return boolean
]=]
function ScalaArrayOps.contains<T>(array: { T }, element: T): boolean
	assert(isPlainTable(array), "Bad array")

	for index = 1, #array do
		if array[index] == element then
			return true
		end
	end

	return false
end

--[=[
	Returns true when at least one element passes the predicate. Stops at the first one that does.

	```lua
	print(ScalaArrayOps.exists({ 1, 2, 3 }, function(value: number)
		return value > 2
	end)) --> true
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return boolean
]=]
function ScalaArrayOps.exists<T>(array: { T }, predicate: (value: T) -> boolean): boolean
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	for index = 1, #array do
		if predicate(array[index]) then
			return true
		end
	end

	return false
end

--[=[
	Returns true when every element passes the predicate, which is also the case for an empty
	array. Stops at the first element that fails.

	```lua
	print(ScalaArrayOps.forAll({ 1, 2, 3 }, function(value: number)
		return value > 0
	end)) --> true
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return boolean
]=]
function ScalaArrayOps.forAll<T>(array: { T }, predicate: (value: T) -> boolean): boolean
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	for index = 1, #array do
		if not predicate(array[index]) then
			return false
		end
	end

	return true
end

--[=[
	Returns the number of elements that pass the predicate.

	```lua
	print(ScalaArrayOps.count({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return number
]=]
function ScalaArrayOps.count<T>(array: { T }, predicate: (value: T) -> boolean): number
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	local count = 0
	for index = 1, #array do
		if predicate(array[index]) then
			count += 1
		end
	end

	return count
end

--[=[
	Returns the first element that passes the predicate, or `nil` when none does.

	```lua
	print(ScalaArrayOps.find({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return T?
]=]
function ScalaArrayOps.find<T>(array: { T }, predicate: (value: T) -> boolean): T?
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	for index = 1, #array do
		local element = array[index]
		if predicate(element) then
			return element
		end
	end

	return nil
end

--[=[
	Returns the last element that passes the predicate, or `nil` when none does. The search starts
	at the end of the array.

	```lua
	print(ScalaArrayOps.findLast({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)) --> 4
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@return T?
]=]
function ScalaArrayOps.findLast<T>(array: { T }, predicate: (value: T) -> boolean): T?
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")

	for index = #array, 1, -1 do
		local element = array[index]
		if predicate(element) then
			return element
		end
	end

	return nil
end

--[=[
	Returns the position of the first element that equals `element`, or `nil` when there is none.
	The search starts at position `from`: one before the start searches the whole array, and one
	past the end finds nothing.

	```lua
	print(ScalaArrayOps.indexOf({ "a", "b", "a" }, "a")) --> 1
	print(ScalaArrayOps.indexOf({ "a", "b", "a" }, "a", 2)) --> 3
	print(ScalaArrayOps.indexOf({ "a", "b", "a" }, "c")) --> nil
	```

	@param array { T }
	@param element T
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function ScalaArrayOps.indexOf<T>(array: { T }, element: T, from: number?): number?
	assert(isPlainTable(array), "Bad array")
	assert(from == nil or isNumber(from), "Bad from")

	for index = if from then math.max(math.floor(from), 1) else 1, #array do
		if array[index] == element then
			return index
		end
	end

	return nil
end

--[=[
	Returns the position of the last element that equals `element`, or `nil` when there is none.
	The search goes backwards from position `endIndex`: one past the end searches the whole array,
	and one before the start finds nothing.

	```lua
	print(ScalaArrayOps.lastIndexOf({ "a", "b", "a" }, "a")) --> 3
	print(ScalaArrayOps.lastIndexOf({ "a", "b", "a" }, "a", 2)) --> 1
	```

	@param array { T }
	@param element T
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function ScalaArrayOps.lastIndexOf<T>(array: { T }, element: T, endIndex: number?): number?
	assert(isPlainTable(array), "Bad array")
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	local size = #array
	for index = if endIndex then math.min(math.floor(endIndex), size) else size, 1, -1 do
		if array[index] == element then
			return index
		end
	end

	return nil
end

--[=[
	Returns the position of the first element that passes the predicate, or `nil` when none does.
	The search starts at position `from`: one before the start searches the whole array, and one
	past the end finds nothing.

	```lua
	print(ScalaArrayOps.indexWhere({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)) --> 2
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function ScalaArrayOps.indexWhere<T>(array: { T }, predicate: (value: T) -> boolean, from: number?): number?
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")
	assert(from == nil or isNumber(from), "Bad from")

	for index = if from then math.max(math.floor(from), 1) else 1, #array do
		if predicate(array[index]) then
			return index
		end
	end

	return nil
end

--[=[
	Returns the position of the last element that passes the predicate, or `nil` when none does.
	The search goes backwards from position `endIndex`: one past the end searches the whole array,
	and one before the start finds nothing.

	```lua
	print(ScalaArrayOps.lastIndexWhere({ 1, 2, 3, 4 }, function(value: number)
		return value % 2 == 0
	end)) --> 4
	```

	@param array { T }
	@param predicate (value: T) -> boolean
	@param endIndex number? -- The position to start searching backwards from. Defaults to the last one
	@return number?
]=]
function ScalaArrayOps.lastIndexWhere<T>(array: { T }, predicate: (value: T) -> boolean, endIndex: number?): number?
	assert(isPlainTable(array), "Bad array")
	assert(type(predicate) == "function", "Bad predicate")
	assert(endIndex == nil or isNumber(endIndex), "Bad endIndex")

	local size = #array
	for index = if endIndex then math.min(math.floor(endIndex), size) else size, 1, -1 do
		if predicate(array[index]) then
			return index
		end
	end

	return nil
end

--[=[
	Returns true when the elements of the array, starting at position `offset`, begin with the
	elements of `other`. Every array starts with the empty array, at any offset. An offset before
	the start is the start.

	```lua
	print(ScalaArrayOps.startsWith({ 1, 2, 3 }, { 1, 2 })) --> true
	print(ScalaArrayOps.startsWith({ 1, 2, 3 }, { 2, 3 }, 2)) --> true
	print(ScalaArrayOps.startsWith({ 1, 2, 3 }, { 2 })) --> false
	```

	@param array { T }
	@param other { T }
	@param offset number? -- The position to start comparing at. Defaults to 1
	@return boolean
]=]
function ScalaArrayOps.startsWith<T>(array: { T }, other: { T }, offset: number?): boolean
	assert(isPlainTable(array), "Bad array")
	assert(isPlainTable(other), "Bad other")
	assert(offset == nil or isNumber(offset), "Bad offset")

	local otherSize = #other
	if otherSize == 0 then
		return true
	end

	local shift = if offset then math.max(math.floor(offset), 1) - 1 else 0
	if shift + otherSize > #array then
		return false
	end

	for index = 1, otherSize do
		if array[shift + index] ~= other[index] then
			return false
		end
	end

	return true
end

--[=[
	Returns true when the array ends with the elements of `other`. Every array ends with the empty
	array.

	```lua
	print(ScalaArrayOps.endsWith({ 1, 2, 3 }, { 2, 3 })) --> true
	print(ScalaArrayOps.endsWith({ 1, 2, 3 }, { 1, 2 })) --> false
	```

	@param array { T }
	@param other { T }
	@return boolean
]=]
function ScalaArrayOps.endsWith<T>(array: { T }, other: { T }): boolean
	assert(isPlainTable(array), "Bad array")
	assert(isPlainTable(other), "Bad other")

	local otherSize = #other
	local shift = #array - otherSize
	if shift < 0 then
		return false
	end

	for index = 1, otherSize do
		if array[shift + index] ~= other[index] then
			return false
		end
	end

	return true
end

--[=[
	Returns true when both arrays have the same length and the predicate holds for every pair of
	elements at the same position. The predicate is not called when the lengths differ.

	```lua
	print(ScalaArrayOps.corresponds({ 1, 2, 3 }, { 2, 4, 6 }, function(x: number, y: number)
		return y == x * 2
	end)) --> true
	```

	@param a { T }
	@param b { U }
	@param predicate (x: T, y: U) -> boolean
	@return boolean
]=]
function ScalaArrayOps.corresponds<T, U>(a: { T }, b: { U }, predicate: (x: T, y: U) -> boolean): boolean
	assert(isPlainTable(a), "Bad a")
	assert(isPlainTable(b), "Bad b")
	assert(type(predicate) == "function", "Bad predicate")

	local size = #a
	if size ~= #b then
		return false
	end

	for index = 1, size do
		if not predicate(a[index], b[index]) then
			return false
		end
	end

	return true
end

--[=[
	Combines the elements into one value, from the first to the last. `f` receives the value so far,
	which starts as `zero`, and the next element, and returns the new value so far.

	```lua
	print(ScalaArrayOps.foldLeft({ "a", "b", "c" }, "", function(text: string, letter: string)
		return text .. letter
	end)) --> abc
	```

	@param array { T }
	@param zero U -- The value to start with, which is the result for an empty array
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function ScalaArrayOps.foldLeft<T, U>(array: { T }, zero: U, f: (accumulator: U, value: T) -> U): U
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local accumulator = zero
	for index = 1, #array do
		accumulator = f(accumulator, array[index])
	end

	return accumulator
end

--[=[
	Combines the elements into one value, from the last to the first. `f` receives the next element
	and the value so far, which starts as `zero`, and returns the new value so far.

	```lua
	print(ScalaArrayOps.foldRight({ "a", "b", "c" }, "", function(letter: string, text: string)
		return text .. letter
	end)) --> cba
	```

	@param array { T }
	@param zero U -- The value to start with, which is the result for an empty array
	@param f (value: T, accumulator: U) -> U
	@return U
]=]
function ScalaArrayOps.foldRight<T, U>(array: { T }, zero: U, f: (value: T, accumulator: U) -> U): U
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local accumulator = zero
	for index = #array, 1, -1 do
		accumulator = f(array[index], accumulator)
	end

	return accumulator
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. Errors when the array is empty.

	```lua
	print(ScalaArrayOps.reduceLeft({ 1, 2, 3 }, function(result: number, value: number)
		return result - value
	end)) --> -4
	```

	@param array { T }
	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function ScalaArrayOps.reduceLeft<T>(array: { T }, f: (accumulator: T, value: T) -> T): T
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.reduceLeft] - empty collection")
	end

	local accumulator = array[1]
	for index = 2, size do
		accumulator = f(accumulator, array[index])
	end

	return accumulator
end

--[=[
	Combines the elements into one value, from the last to the first, starting with the last
	element. Errors when the array is empty.

	```lua
	print(ScalaArrayOps.reduceRight({ 1, 2, 3 }, function(value: number, result: number)
		return value - result
	end)) --> 2
	```

	@param array { T }
	@param f (value: T, accumulator: T) -> T
	@return T
]=]
function ScalaArrayOps.reduceRight<T>(array: { T }, f: (value: T, accumulator: T) -> T): T
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.reduceRight] - empty collection")
	end

	local accumulator = array[size]
	for index = size - 1, 1, -1 do
		accumulator = f(array[index], accumulator)
	end

	return accumulator
end

--[=[
	Returns the sum of an array of numbers, which is 0 for an empty array.

	```lua
	print(ScalaArrayOps.sum({ 1, 2, 3 })) --> 6
	```

	@param array { number }
	@return number
]=]
function ScalaArrayOps.sum(array: { number }): number
	assert(isPlainTable(array), "Bad array")

	local total = 0
	for index = 1, #array do
		total += array[index]
	end

	return total
end

--[=[
	Returns the product of an array of numbers, which is 1 for an empty array.

	```lua
	print(ScalaArrayOps.product({ 2, 3, 4 })) --> 24
	```

	@param array { number }
	@return number
]=]
function ScalaArrayOps.product(array: { number }): number
	assert(isPlainTable(array), "Bad array")

	local total = 1
	for index = 1, #array do
		total *= array[index]
	end

	return total
end

--[=[
	Returns the smallest element according to a comparison function (see [ScalaArrayOps.sorted]).
	When several elements are the smallest the first of them is returned. Errors when the array is
	empty.

	```lua
	print(ScalaArrayOps.min({ 3, 1, 2 }, function(a: number, b: number)
		return a - b
	end)) --> 1
	```

	@param array { T }
	@param compare (a: T, b: T) -> number
	@return T
]=]
function ScalaArrayOps.min<T>(array: { T }, compare: (a: T, b: T) -> number): T
	assert(isPlainTable(array), "Bad array")
	assert(type(compare) == "function", "Bad compare")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.min] - empty collection")
	end

	local best = array[1]
	for index = 2, size do
		local candidate = array[index]
		if orderOf(compare, best, candidate, "min") > 0 then
			best = candidate
		end
	end

	return best
end

--[=[
	Returns the largest element according to a comparison function (see [ScalaArrayOps.sorted]).
	When several elements are the largest the first of them is returned. Errors when the array is
	empty.

	```lua
	print(ScalaArrayOps.max({ 3, 1, 2 }, function(a: number, b: number)
		return a - b
	end)) --> 3
	```

	@param array { T }
	@param compare (a: T, b: T) -> number
	@return T
]=]
function ScalaArrayOps.max<T>(array: { T }, compare: (a: T, b: T) -> number): T
	assert(isPlainTable(array), "Bad array")
	assert(type(compare) == "function", "Bad compare")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.max] - empty collection")
	end

	local best = array[1]
	for index = 2, size do
		local candidate = array[index]
		if orderOf(compare, best, candidate, "max") < 0 then
			best = candidate
		end
	end

	return best
end

--[=[
	Returns the element for which `f` gives the smallest result, according to a comparison function
	for those results (see [ScalaArrayOps.sorted]). When several elements give the smallest result
	the first of them is returned. `f` is called once for each element. Errors when the array is
	empty.

	```lua
	print(ScalaArrayOps.minBy({ "pear", "fig", "apple" }, function(word: string)
		return #word
	end, function(a: number, b: number)
		return a - b
	end)) --> fig
	```

	@param array { T }
	@param f (value: T) -> U -- Returns what to compare the element by
	@param compare (a: U, b: U) -> number
	@return T
]=]
function ScalaArrayOps.minBy<T, U>(array: { T }, f: (value: T) -> U, compare: (a: U, b: U) -> number): T
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")
	assert(type(compare) == "function", "Bad compare")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.minBy] - empty collection")
	end

	local best = array[1]
	local bestKey = f(best)
	for index = 2, size do
		local candidate = array[index]
		local candidateKey = f(candidate)
		if orderOf(compare, candidateKey, bestKey, "minBy") < 0 then
			best = candidate
			bestKey = candidateKey
		end
	end

	return best
end

--[=[
	Returns the element for which `f` gives the largest result, according to a comparison function
	for those results (see [ScalaArrayOps.sorted]). When several elements give the largest result
	the first of them is returned. `f` is called once for each element. Errors when the array is
	empty.

	```lua
	print(ScalaArrayOps.maxBy({ "pear", "fig", "apple" }, function(word: string)
		return #word
	end, function(a: number, b: number)
		return a - b
	end)) --> apple
	```

	@param array { T }
	@param f (value: T) -> U -- Returns what to compare the element by
	@param compare (a: U, b: U) -> number
	@return T
]=]
function ScalaArrayOps.maxBy<T, U>(array: { T }, f: (value: T) -> U, compare: (a: U, b: U) -> number): T
	assert(isPlainTable(array), "Bad array")
	assert(type(f) == "function", "Bad f")
	assert(type(compare) == "function", "Bad compare")

	local size = #array
	if size == 0 then
		error("[ScalaArrayOps.maxBy] - empty collection")
	end

	local best = array[1]
	local bestKey = f(best)
	for index = 2, size do
		local candidate = array[index]
		local candidateKey = f(candidate)
		if orderOf(compare, candidateKey, bestKey, "maxBy") > 0 then
			best = candidate
			bestKey = candidateKey
		end
	end

	return best
end

return ScalaArrayOps
