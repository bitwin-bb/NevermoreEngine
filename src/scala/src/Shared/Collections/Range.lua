--!strict
--[=[
	A range of whole numbers that counts from a start to a bound in equal steps, such as 1 to 10 or
	10 down to 0 in steps of 2. A range holds only its bounds and its step, and computes its
	elements when they are asked for. Use it to loop over numbers, to ask whether a number falls in
	a range, and to build an [IArray] of numbers, without making an array first.

	https://www.scala-lang.org/api/current/scala/collection/immutable/Range.html

	```lua
	local floors = Range.inclusive(1, 12)

	print(floors:Contains(7), floors:Contains(13)) --> true false
	print(floors:Size(), floors:Sum()) --> 12 78

	local countdown = Range.inclusive(10, 0, -2)

	print(countdown) --> Range 10 to 0 by -2
	print(countdown:ToIArray()) --> IArray(10, 8, 6, 4, 2, 0)
	```

	Ranges are immutable and compare by their elements: two ranges are `==` when they produce the
	same numbers, so `Range.inclusive(1, 3) == Range.exclusive(1, 4)`, and every empty range equals
	every other. Luau compares two values with `__eq` only when both have the same one, so unlike
	in Scala a range is never `==` to another kind of collection: compare with an [IArray] or a
	plain array through [Range.SameElements].

	A generic `for` loop yields the position and the number, and `#range` is the number of
	elements. A range is iterable, so every collection's `from` reads it, as in
	`IArray.from(range)` or `HashSet.from(range)`.

	```lua
	for index, seconds in Range.inclusive(0, 20, 10) do
		print(index, seconds)
	end
	--> 1 0
	--> 2 10
	--> 3 20
	```

	:::info
	Scala writes `1 to 10` and `1 until 10`. `until` is a keyword in Luau, so here they are
	[Range.inclusive] and [Range.exclusive], and `by` is their third argument or [Range.By].
	Positions are 1-based: `Apply(1)` is the first element, [Range.IndexOf] counts from 1 and
	returns `nil` where Scala returns `-1`, and [Range.Slice] includes both of its ends, as
	`string.sub` does. Counts, such as the `n` of [Range.Take] and [Range.Drop], are as in Scala.
	:::

	:::info
	[Range.Take], [Range.Drop], [Range.Slice], [Range.Reverse] and the other methods that keep some
	of the elements in order return a range. Methods that make other values, such as [Range.Map]
	and [Range.Filter], return an [IArray].
	:::

	:::tip
	[Range.Size], [Range.Apply], [Range.Last], [Range.Contains], [Range.IndexOf], [Range.Sum], and
	[Range.Min] and [Range.Max] in the natural order or its reverse, take constant time, as do
	[Range.Take], [Range.Drop], [Range.Slice], [Range.Reverse] and the other methods that return a
	range. So `Range.inclusive(1, 1e9)` costs no more than `Range.inclusive(1, 10)` until it is
	converted or walked.
	:::

	:::warning
	The step defaults to 1, also when the bound is below the start: `Range.inclusive(10, 1)` is
	empty, as in Scala, and counting down needs a negative step. The arithmetic is exact only while
	the bounds, the sizes and the sums stay below 2^53 (9007199254740992): up to there a Luau
	number holds every whole number exactly, and above it some of them are rounded.
	:::

	@class Range
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local IArray = require("IArray")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaRunTime = require("ScalaRunTime")

local Range = {}
Range.ClassName = "Range"
Range.__index = Range

export type Range = typeof(setmetatable(
	{} :: {
		_start: number,
		_end: number,
		_step: number,
		_inclusive: boolean,
	},
	{} :: typeof({
		__index = Range,
		__iter = (nil :: any) :: (self: any) -> () -> (number?, any),
	})
))

-- A whole number. NaN and the infinities are not: their remainder is NaN.
local function isWhole(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

-- Adding 0 turns -0 into 0, so that a range never shows "-0"
local function construct(start: number, stop: number, step: number, inclusive: boolean): Range
	return table.freeze(setmetatable({
		_start = start + 0,
		_end = stop + 0,
		_step = step + 0,
		_inclusive = inclusive,
	}, Range)) :: any
end

local function sizeOf(self: any): number
	local start, step = self._start, self._step

	-- The elements are whole numbers, so an exclusive bound is an inclusive one, one closer to the
	-- start
	local bound = self._end
	if not self._inclusive then
		bound = if step > 0 then bound - 1 else bound + 1
	end

	if step > 0 then
		if start > bound then
			return 0
		end

		return math.floor((bound - start) / step) + 1
	end

	if start < bound then
		return 0
	end

	return math.floor((start - bound) / -step) + 1
end

-- The element at a position, which must be one
local function elementAt(self: any, index: number): number
	return self._start + (index - 1) * self._step
end

local function isPosition(index: number, size: number): boolean
	return index >= 1 and index <= size and index % 1 == 0
end

-- Scala's empty range at a value, which is what the methods that keep nothing return
local function emptyAt(value: number, step: number): Range
	return construct(value, value, step, false)
end

-- Take, Drop, TakeRight and DropRight for a count that is a whole number or an infinity
local function takeCount(self: any, count: number, size: number): Range
	if count <= 0 or size == 0 then
		return emptyAt(self._start, self._step)
	elseif count >= size then
		return self
	end

	return construct(self._start, elementAt(self, count), self._step, true)
end

local function dropCount(self: any, count: number, size: number): Range
	if count <= 0 or size == 0 then
		return self
	elseif count >= size then
		return emptyAt(self._end, self._step)
	end

	return construct(elementAt(self, count + 1), self._end, self._step, self._inclusive)
end

-- The smallest element for Min and the largest for Max, the first of several that are tied
local function extreme(self: any, ordering: Ordering.Ordering<number>?, method: string): number
	local size = sizeOf(self)
	if size == 0 then
		error(string.format("[Range.%s] - empty collection", method))
	end

	local start, step = self._start, self._step
	local natural: Ordering.Ordering<number> = Ordering.natural()
	local isMin = method == "Min"
	if ordering ~= nil and not rawequal(ordering, natural) and not rawequal(ordering, natural:Reverse()) then
		-- The comparisons that ScalaArrayOps.min and ScalaArrayOps.max make, in the same order
		local best = start
		for offset = 1, size - 1 do
			local candidate = start + offset * step
			local order = ordering:Compare(best, candidate)
			if if isMin then order > 0 else order < 0 then
				best = candidate
			end
		end

		return best
	end

	-- As in Scala, the natural ordering and its reverse need no comparison: the answer is the
	-- first or the last element, depending on the direction the range counts in
	local reversed = ordering ~= nil and not rawequal(ordering, natural)
	local isFirst = (step > 0) == (isMin ~= reversed)

	return if isFirst then start else elementAt(self, size)
end

--[=[
	Constructs the range from `start` to `stop`, `stop` included when the steps land on it. This is
	Scala's `start to stop by step`.

	```lua
	print(Range.inclusive(1, 5):ToIArray()) --> IArray(1, 2, 3, 4, 5)
	print(Range.inclusive(1, 10, 4):ToIArray()) --> IArray(1, 5, 9)
	print(Range.inclusive(3, 1, -1):ToIArray()) --> IArray(3, 2, 1)
	print(Range.inclusive(3, 1):IsEmpty()) --> true
	```

	Errors when a number is not whole (a fraction, NaN or infinite), and when the step is 0.

	@param start number -- The first element
	@param stop number -- The bound, which is included
	@param step number? -- The difference between two elements, negative to count down. Defaults to 1
	@return Range
]=]
function Range.inclusive(start: number, stop: number, step: number?): Range
	assert(isWhole(start), "Bad start")
	assert(isWhole(stop), "Bad stop")
	assert(step == nil or (isWhole(step) and step ~= 0), "Bad step")

	return construct(start, stop, if step == nil then 1 else step, true)
end

--[=[
	Constructs the range from `start` up to `stop`, `stop` left out. This is Scala's
	`start until stop by step`.

	```lua
	print(Range.exclusive(1, 5):ToIArray()) --> IArray(1, 2, 3, 4)
	print(Range.exclusive(0, 10, 5):ToIArray()) --> IArray(0, 5)
	print(Range.exclusive(3, 0, -1):ToIArray()) --> IArray(3, 2, 1)
	print(Range.exclusive(1, 1):IsEmpty()) --> true
	```

	Errors when a number is not whole (a fraction, NaN or infinite), and when the step is 0.

	@param start number -- The first element
	@param stop number -- The bound, which is left out
	@param step number? -- The difference between two elements, negative to count down. Defaults to 1
	@return Range
]=]
function Range.exclusive(start: number, stop: number, step: number?): Range
	assert(isWhole(start), "Bad start")
	assert(isWhole(stop), "Bad stop")
	assert(step == nil or (isWhole(step) and step ~= 0), "Bad step")

	return construct(start, stop, if step == nil then 1 else step, false)
end

--[=[
	Returns whether a value is a range.

	```lua
	print(Range.isRange(Range.inclusive(1, 3))) --> true
	print(Range.isRange({ 1, 2, 3 })) --> false
	```

	@param value any
	@return boolean
]=]
function Range.isRange(value: any): boolean
	return DuckTypeUtils.isImplementation(Range, value)
end

--[=[
	Returns the start, as it was given. It is the first element unless the range is empty.

	```lua
	print(Range.inclusive(1, 10):Start()) --> 1
	```

	@return number
]=]
function Range.Start(self: Range): number
	return self._start
end

--[=[
	Returns the bound, as it was given. It is not always an element: it is left out of an exclusive
	range, and the steps may not land on it. [Range.Last] is the last element.

	```lua
	print(Range.inclusive(1, 10, 4):End(), Range.inclusive(1, 10, 4):Last()) --> 10 9
	```

	@return number
]=]
function Range.End(self: Range): number
	return self._end
end

--[=[
	Returns the step, the difference between two elements.

	```lua
	print(Range.inclusive(10, 0, -5):Step()) --> -5
	```

	@return number
]=]
function Range.Step(self: Range): number
	return self._step
end

--[=[
	Returns true for a range made with [Range.inclusive], whose bound is included when the steps land
	on it, and false for one made with [Range.exclusive].

	```lua
	print(Range.inclusive(1, 3):IsInclusive(), Range.exclusive(1, 3):IsInclusive()) --> true false
	```

	@return boolean
]=]
function Range.IsInclusive(self: Range): boolean
	return self._inclusive
end

--[=[
	Returns a range with the same start, bound and kind and another step. This is Scala's `by`.

	```lua
	print(Range.inclusive(1, 10):By(3)) --> Range 1 to 10 by 3
	print(Range.inclusive(1, 10):By(3):ToIArray()) --> IArray(1, 4, 7, 10)
	```

	Errors when the step is not whole, and when it is 0.

	@param step number
	@return Range
]=]
function Range.By(self: Range, step: number): Range
	assert(isWhole(step) and step ~= 0, "Bad step")

	return construct(self._start, self._end, step, self._inclusive)
end

--[=[
	Returns the number of elements. Takes constant time. `#range` is the same.

	```lua
	print(Range.inclusive(1, 10):Size()) --> 10
	print(Range.exclusive(0, 10, 3):Size()) --> 4
	print(Range.inclusive(1, 1e9):Size()) --> 1000000000
	```

	@return number
]=]
function Range.Size(self: Range): number
	return sizeOf(self)
end

--[=[
	Returns the number of elements. This is the same as [Range.Size].

	```lua
	print(Range.exclusive(1, 4):Length()) --> 3
	```

	@return number
]=]
function Range.Length(self: Range): number
	return sizeOf(self)
end

--[=[
	Returns true when the range has no elements.

	```lua
	print(Range.exclusive(1, 1):IsEmpty(), Range.inclusive(1, 1):IsEmpty()) --> true false
	```

	@return boolean
]=]
function Range.IsEmpty(self: Range): boolean
	return sizeOf(self) == 0
end

--[=[
	Returns true when the range has at least one element.

	```lua
	print(Range.inclusive(1, 1):NonEmpty(), Range.inclusive(2, 1):NonEmpty()) --> true false
	```

	@return boolean
]=]
function Range.NonEmpty(self: Range): boolean
	return sizeOf(self) > 0
end

--[=[
	Returns the element at a position. Takes constant time. This is Scala's `range(index)`.

	```lua
	local evens = Range.inclusive(0, 100, 2)

	print(evens:Apply(1), evens:Apply(4)) --> 0 6
	evens:Apply(52) --> error: [Range.Apply] - index out of bounds: 52
	```

	Errors when there is no element at that position: below 1, above the size, a fraction, NaN or
	infinite. Use [Range.Lift] when the position may be out of bounds.

	@param index number -- The position, from 1
	@return number
]=]
function Range.Apply(self: Range, index: number): number
	assert(type(index) == "number", "Bad index")

	if not isPosition(index, sizeOf(self)) then
		error(string.format("[Range.Apply] - index out of bounds: %s", tostring(index)))
	end

	return elementAt(self, index)
end

--[=[
	Returns a `Some` holding the element at a position, or `None` when there is no element there.
	Never errors for a number.

	```lua
	local evens = Range.inclusive(0, 100, 2)

	print(evens:Lift(2)) --> Some(2)
	print(evens:Lift(52)) --> None
	```

	@param index number -- The position, from 1
	@return Option<number>
]=]
function Range.Lift(self: Range, index: number): Option.Option<number>
	assert(type(index) == "number", "Bad index")

	if isPosition(index, sizeOf(self)) then
		return Option.some(elementAt(self, index))
	end

	return Option.none()
end

--[=[
	Returns the first element. Errors when the range is empty.

	```lua
	print(Range.inclusive(5, 9):Head()) --> 5
	Range.exclusive(5, 5):Head() --> error: [Range.Head] - head of empty Range
	```

	@return number
]=]
function Range.Head(self: Range): number
	if sizeOf(self) == 0 then
		error("[Range.Head] - head of empty Range")
	end

	return self._start
end

--[=[
	Returns a `Some` holding the first element, or `None` when the range is empty.

	```lua
	print(Range.inclusive(5, 9):HeadOption()) --> Some(5)
	print(Range.exclusive(5, 5):HeadOption()) --> None
	```

	@return Option<number>
]=]
function Range.HeadOption(self: Range): Option.Option<number>
	if sizeOf(self) == 0 then
		return Option.none()
	end

	return Option.some(self._start)
end

--[=[
	Returns the last element. Takes constant time. It differs from [Range.End] when the bound is left
	out or the steps do not land on it. Errors when the range is empty.

	```lua
	print(Range.inclusive(1, 10, 4):Last()) --> 9
	print(Range.exclusive(1, 10):Last()) --> 9
	Range.exclusive(5, 5):Last() --> error: [Range.Last] - last of empty Range
	```

	@return number
]=]
function Range.Last(self: Range): number
	local size = sizeOf(self)
	if size == 0 then
		error("[Range.Last] - last of empty Range")
	end

	return elementAt(self, size)
end

--[=[
	Returns a `Some` holding the last element, or `None` when the range is empty.

	```lua
	print(Range.inclusive(1, 10, 4):LastOption()) --> Some(9)
	print(Range.exclusive(5, 5):LastOption()) --> None
	```

	@return Option<number>
]=]
function Range.LastOption(self: Range): Option.Option<number>
	local size = sizeOf(self)
	if size == 0 then
		return Option.none()
	end

	return Option.some(elementAt(self, size))
end

--[=[
	Returns true when a value is one of the elements. Takes constant time. The result is false for a
	value that is not a whole number, `nil` and NaN included.

	```lua
	local evens = Range.inclusive(0, 100, 2)

	print(evens:Contains(42), evens:Contains(43), evens:Contains(102)) --> true false false
	print(Range.inclusive(1, 1e9):Contains(5e8)) --> true
	```

	@param value number
	@return boolean
]=]
function Range.Contains(self: Range, value: number): boolean
	if not isWhole(value) then
		return false
	end

	local size = sizeOf(self)
	if size == 0 then
		return false
	end

	local start, step = self._start, self._step
	local last = elementAt(self, size)
	if step > 0 then
		if value < start or value > last then
			return false
		end
	elseif value > start or value < last then
		return false
	end

	return (value - start) % step == 0
end

--[=[
	Returns the position of a value among the elements, counted from 1, or `nil` when it is not one
	of them. The search starts at position `from`, as it does in [IArray.IndexOf]. Takes constant
	time.

	```lua
	local evens = Range.inclusive(0, 100, 2)

	print(evens:IndexOf(6), evens:IndexOf(7)) --> 4 nil
	print(evens:IndexOf(6, 5)) --> nil
	```

	@param value number
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function Range.IndexOf(self: Range, value: number, from: number?): number?
	assert(from == nil or isNumber(from), "Bad from")

	if not Range.Contains(self, value) then
		return nil
	end

	-- A value is at one place only, so starting the search later finds it there or nowhere
	local position = (value - self._start) / self._step + 1
	if from and position < math.floor(from) then
		return nil
	end

	return position
end

--[=[
	Returns a range of the same elements in the opposite order.

	```lua
	print(Range.inclusive(1, 10, 4):Reverse()) --> Range 9 to 1 by -4
	print(Range.inclusive(1, 10, 4):Reverse():ToIArray()) --> IArray(9, 5, 1)
	```

	@return Range
]=]
function Range.Reverse(self: Range): Range
	local size = sizeOf(self)
	if size == 0 then
		return self
	end

	return construct(elementAt(self, size), self._start, -self._step, true)
end

--[=[
	Returns a range of the first `n` elements: all of them when there are fewer, and none when `n` is
	0 or less. A fraction is rounded down.

	```lua
	print(Range.inclusive(1, 10):Take(3)) --> Range 1 to 3
	print(Range.inclusive(1, 10):Take(50):Size()) --> 10
	```

	@param n number
	@return Range
]=]
function Range.Take(self: Range, n: number): Range
	assert(isNumber(n), "Bad n")

	return takeCount(self, math.floor(n), sizeOf(self))
end

--[=[
	Returns a range without the first `n` elements: empty when there are no more than `n`, and every
	element when `n` is 0 or less. A fraction is rounded down.

	```lua
	print(Range.inclusive(1, 10):Drop(7)) --> Range 8 to 10
	print(Range.inclusive(1, 10):Drop(50):IsEmpty()) --> true
	```

	@param n number
	@return Range
]=]
function Range.Drop(self: Range, n: number): Range
	assert(isNumber(n), "Bad n")

	return dropCount(self, math.floor(n), sizeOf(self))
end

--[=[
	Returns a range of the last `n` elements: all of them when there are fewer, and none when `n` is
	0 or less. A fraction is rounded down.

	```lua
	print(Range.inclusive(1, 10):TakeRight(3):ToIArray()) --> IArray(8, 9, 10)
	```

	@param n number
	@return Range
]=]
function Range.TakeRight(self: Range, n: number): Range
	assert(isNumber(n), "Bad n")

	local count = math.floor(n)
	if count <= 0 then
		return emptyAt(self._start, self._step)
	end

	local size = sizeOf(self)

	return dropCount(self, size - count, size)
end

--[=[
	Returns a range without the last `n` elements: empty when there are no more than `n`, and every
	element when `n` is 0 or less. A fraction is rounded down.

	```lua
	print(Range.inclusive(1, 10):DropRight(7):ToIArray()) --> IArray(1, 2, 3)
	```

	@param n number
	@return Range
]=]
function Range.DropRight(self: Range, n: number): Range
	assert(isNumber(n), "Bad n")

	local count = math.floor(n)
	if count <= 0 then
		return self
	end

	local size = sizeOf(self)

	return takeCount(self, size - count, size)
end

--[=[
	Returns a range of every element but the first. Errors when the range is empty.

	```lua
	print(Range.inclusive(1, 5):Tail()) --> Range 2 to 5
	Range.exclusive(1, 1):Tail() --> error: [Range.Tail] - tail of empty Range
	```

	@return Range
]=]
function Range.Tail(self: Range): Range
	local size = sizeOf(self)
	if size == 0 then
		error("[Range.Tail] - tail of empty Range")
	end

	return dropCount(self, 1, size)
end

--[=[
	Returns a range of every element but the last. Errors when the range is empty.

	```lua
	print(Range.inclusive(1, 5):Init()) --> Range 1 to 4
	Range.exclusive(1, 1):Init() --> error: [Range.Init] - init of empty Range
	```

	@return Range
]=]
function Range.Init(self: Range): Range
	local size = sizeOf(self)
	if size == 0 then
		error("[Range.Init] - init of empty Range")
	end

	return takeCount(self, size - 1, size)
end

--[=[
	Returns a range of the elements from position `from` to position `to`, both included, as
	`string.sub` does for the characters of a string. A range of positions that reaches past either
	end stops there, and the result is empty when `from` is greater than `to`. Fractions are rounded
	down.

	```lua
	local tens = Range.inclusive(10, 100, 10)

	print(tens:Slice(2, 4):ToIArray()) --> IArray(20, 30, 40)
	print(tens:Slice(0, 99):Size()) --> 10
	print(tens:Slice(4, 2):IsEmpty()) --> true
	```

	:::info
	Scala's `slice(from, until)` counts from 0 and leaves out `until`. `slice(1, 4)` in Scala is
	`Slice(2, 4)` here.
	:::

	@param from number -- The position of the first element to include
	@param to number -- The position of the last element to include
	@return Range
]=]
function Range.Slice(self: Range, from: number, to: number): Range
	assert(isNumber(from), "Bad from")
	assert(isNumber(to), "Bad to")

	-- Scala's slice(from - 1, to), which counts the elements it skips and stops before its end,
	-- and hands an empty range back as it is
	local size = sizeOf(self)
	if size == 0 then
		return self
	end

	local skipped = math.floor(from) - 1
	local reached = math.floor(to)
	if skipped <= 0 then
		return takeCount(self, reached, size)
	elseif reached >= size then
		return dropCount(self, skipped, size)
	elseif skipped >= reached then
		-- Scala puts the empty range where `from` points. Past the end it is put one step after
		-- the last element, so that a huge or infinite `from` still gives whole numbers.
		return emptyAt(elementAt(self, math.min(skipped, size) + 1), self._step)
	end

	return construct(elementAt(self, skipped + 1), elementAt(self, reached), self._step, true)
end

--[=[
	Returns an [IArray] of the result of `f` for every element.

	```lua
	print(Range.inclusive(1, 4):Map(function(value: number)
		return value * value
	end)) --> IArray(1, 4, 9, 16)
	```

	Errors when `f` returns `nil`.

	@param f (value: number) -> U
	@return IArray<U>
]=]
function Range.Map<U>(self: Range, f: (value: number) -> U): IArray.IArray<U>
	assert(type(f) == "function", "Bad f")

	return Range.ToIArray(self):Map(f)
end

--[=[
	Applies `f` to every element and joins the iterables it returns into one [IArray].

	```lua
	print(Range.inclusive(1, 3):FlatMap(function(value: number)
		return Range.inclusive(1, value)
	end)) --> IArray(1, 1, 2, 1, 2, 3)
	```

	Errors when `f` returns something that is not iterable, and when it returns a plain array with a
	hole.

	@param f (value: number) -> IterableOnce<U>
	@return IArray<U>
]=]
function Range.FlatMap(self: Range, f: (value: number) -> any): IArray.IArray<any>
	assert(type(f) == "function", "Bad f")

	return Range.ToIArray(self):FlatMap(f)
end

--[=[
	Returns an [IArray] of the elements that pass the predicate, in order.

	```lua
	print(Range.inclusive(1, 20):Filter(function(value: number)
		return value % 7 == 0
	end)) --> IArray(7, 14)
	```

	@param predicate (value: number) -> boolean
	@return IArray<number>
]=]
function Range.Filter(self: Range, predicate: (value: number) -> boolean): IArray.IArray<number>
	assert(type(predicate) == "function", "Bad predicate")

	return Range.ToIArray(self):Filter(predicate)
end

--[=[
	Returns an [IArray] of the elements that fail the predicate, in order.

	```lua
	print(Range.inclusive(1, 6):FilterNot(function(value: number)
		return value % 3 == 0
	end)) --> IArray(1, 2, 4, 5)
	```

	@param predicate (value: number) -> boolean
	@return IArray<number>
]=]
function Range.FilterNot(self: Range, predicate: (value: number) -> boolean): IArray.IArray<number>
	assert(type(predicate) == "function", "Bad predicate")

	return Range.ToIArray(self):FilterNot(predicate)
end

--[=[
	The same as [Range.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	`withFilter` returns a view that filters when it is read, and this returns an [IArray] at once.

	```lua
	print(Range.inclusive(1, 6):WithFilter(function(value: number)
		return value > 4
	end)) --> IArray(5, 6)
	```

	@param predicate (value: number) -> boolean
	@return IArray<number>
]=]
function Range.WithFilter(self: Range, predicate: (value: number) -> boolean): IArray.IArray<number>
	return Range.Filter(self, predicate)
end

--[=[
	Filters and maps in one pass: returns an [IArray] of the results of the partial function for the
	elements it is defined for, and leaves the other elements out.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(Range.inclusive(1, 6):Collect(half)) --> IArray(1, 2, 3)
	```

	Errors when the partial function returns `nil`.

	@param partialFunction PartialFunction<number, U>
	@return IArray<U>
]=]
function Range.Collect<U>(self: Range, partialFunction: PartialFunction.PartialFunction<number, U>): IArray.IArray<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return Range.ToIArray(self):Collect(partialFunction)
end

--[=[
	Calls `f` with every element, in order.

	```lua
	Range.inclusive(3, 1, -1):ForEach(print)
	--> 3
	--> 2
	--> 1
	```

	@param f (value: number) -> ()
]=]
function Range.ForEach(self: Range, f: (value: number) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local start, step = self._start, self._step
	for offset = 0, sizeOf(self) - 1 do
		f(start + offset * step)
	end
end

--[=[
	Combines the elements into one value, from the first to the last. `f` receives the value so far,
	which starts as `zero`, and the next element, and returns the new value so far.

	```lua
	print(Range.inclusive(1, 5):FoldLeft(1, function(product: number, value: number)
		return product * value
	end)) --> 120
	```

	@param zero U -- The value to start with, which is the result for an empty range
	@param f (accumulator: U, value: number) -> U
	@return U
]=]
function Range.FoldLeft<U>(self: Range, zero: U, f: (accumulator: U, value: number) -> U): U
	assert(type(f) == "function", "Bad f")

	local start, step = self._start, self._step
	local accumulator = zero
	for offset = 0, sizeOf(self) - 1 do
		accumulator = f(accumulator, start + offset * step)
	end

	return accumulator
end

--[=[
	Returns the sum of the elements, which is 0 for an empty range. Takes constant time.

	```lua
	print(Range.inclusive(1, 100):Sum()) --> 5050
	print(Range.inclusive(1, 1e9):Sum()) --> 500000000500000000
	```

	@return number
]=]
function Range.Sum(self: Range): number
	local size = sizeOf(self)
	if size == 0 then
		return 0
	end

	-- The sum of an arithmetic series. Halving a number is exact, so the result is exact whenever
	-- the sum is below 2^53, whether the size or the sum of the two ends is the even factor.
	return size * ((self._start + elementAt(self, size)) / 2)
end

--[=[
	Returns the product of the elements, which is 1 for an empty range.

	```lua
	print(Range.inclusive(1, 5):Product()) --> 120
	```

	@return number
]=]
function Range.Product(self: Range): number
	local start, step = self._start, self._step
	local product = 1
	for offset = 0, sizeOf(self) - 1 do
		product *= start + offset * step
	end

	return product
end

--[=[
	Returns the smallest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the smallest the first of them is returned. Errors when the
	range is empty.

	```lua
	print(Range.inclusive(10, 1, -3):Min()) --> 1
	print(Range.inclusive(1, 9):Min(Ordering.by(function(value: number)
		return value % 5
	end))) --> 5
	Range.exclusive(1, 1):Min() --> error: [Range.Min] - empty collection
	```

	With [Ordering.natural] and its [Ordering.Reverse] the answer is an end of the range, found in
	constant time, as in Scala. Any other ordering compares the elements one by one, as
	[IArray.Min] does.

	@param ordering Ordering<number>? -- Defaults to [Ordering.natural]
	@return number
]=]
function Range.Min(self: Range, ordering: Ordering.Ordering<number>?): number
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	return extreme(self, ordering, "Min")
end

--[=[
	Returns the largest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the largest the first of them is returned. Errors when the
	range is empty.

	```lua
	print(Range.inclusive(10, 1, -3):Max()) --> 10
	print(Range.inclusive(1, 9):Max(Ordering.by(function(value: number)
		return value % 5
	end))) --> 4
	Range.exclusive(1, 1):Max() --> error: [Range.Max] - empty collection
	```

	With [Ordering.natural] and its [Ordering.Reverse] the answer is an end of the range, found in
	constant time, as in Scala. Any other ordering compares the elements one by one, as
	[IArray.Max] does.

	@param ordering Ordering<number>? -- Defaults to [Ordering.natural]
	@return number
]=]
function Range.Max(self: Range, ordering: Ordering.Ordering<number>?): number
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	return extreme(self, ordering, "Max")
end

--[=[
	Returns true when at least one element passes the predicate. Stops at the first one that does.

	```lua
	print(Range.inclusive(1, 10):Exists(function(value: number)
		return value * value == 49
	end)) --> true
	```

	@param predicate (value: number) -> boolean
	@return boolean
]=]
function Range.Exists(self: Range, predicate: (value: number) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local start, step = self._start, self._step
	for offset = 0, sizeOf(self) - 1 do
		if predicate(start + offset * step) then
			return true
		end
	end

	return false
end

--[=[
	Returns true when every element passes the predicate, which is also the case for an empty range.
	Stops at the first element that fails.

	```lua
	print(Range.inclusive(2, 10, 2):ForAll(function(value: number)
		return value % 2 == 0
	end)) --> true
	```

	@param predicate (value: number) -> boolean
	@return boolean
]=]
function Range.ForAll(self: Range, predicate: (value: number) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local start, step = self._start, self._step
	for offset = 0, sizeOf(self) - 1 do
		if not predicate(start + offset * step) then
			return false
		end
	end

	return true
end

--[=[
	Returns the number of elements that pass the predicate.

	```lua
	print(Range.inclusive(1, 100):Count(function(value: number)
		return value % 10 == 0
	end)) --> 10
	```

	@param predicate (value: number) -> boolean
	@return number
]=]
function Range.Count(self: Range, predicate: (value: number) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	local start, step = self._start, self._step
	local count = 0
	for offset = 0, sizeOf(self) - 1 do
		if predicate(start + offset * step) then
			count += 1
		end
	end

	return count
end

--[=[
	Returns a `Some` holding the first element that passes the predicate, or `None` when none does.

	```lua
	print(Range.inclusive(1, 100):Find(function(value: number)
		return value * value > 50
	end)) --> Some(8)
	```

	@param predicate (value: number) -> boolean
	@return Option<number>
]=]
function Range.Find(self: Range, predicate: (value: number) -> boolean): Option.Option<number>
	assert(type(predicate) == "function", "Bad predicate")

	local start, step = self._start, self._step
	for offset = 0, sizeOf(self) - 1 do
		local value = start + offset * step
		if predicate(value) then
			return Option.some(value)
		end
	end

	return Option.none()
end

--[=[
	Returns true when an iterable holds the same numbers in the same order. Unlike `==` this
	compares with any iterable, such as a plain array or an [IArray].

	```lua
	print(Range.inclusive(1, 3):SameElements({ 1, 2, 3 })) --> true
	print(Range.inclusive(1, 3):SameElements(IArray.of(3, 2, 1))) --> false
	```

	Errors when `other` is not iterable, and when a plain array has a hole.

	@param other IterableOnce<number>
	@return boolean
]=]
function Range.SameElements(self: Range, other: any): boolean
	if getmetatable(other) == Range then
		return (self :: any) == other
	end

	local elements = ScalaArrayOps.toArray(other)
	local size = sizeOf(self)
	if #elements ~= size then
		return false
	end

	local start, step = self._start, self._step
	for index = 1, size do
		if elements[index] ~= start + (index - 1) * step then
			return false
		end
	end

	return true
end

--[=[
	Joins the elements into a string. Without arguments nothing goes between them. One argument is
	the separator. With more arguments they are what goes before the first element, the separator,
	and what goes after the last element, as in Scala's `mkString(start, sep, end)`, and one that is
	left out is the empty string.

	```lua
	local numbers = Range.inclusive(1, 3)

	print(numbers:MkString()) --> 123
	print(numbers:MkString(", ")) --> 1, 2, 3
	print(numbers:MkString("[", ", ", "]")) --> [1, 2, 3]
	```

	@param startOrSeparator string? -- The separator, or what goes before the first element when more arguments follow
	@param separator string? -- What goes between the elements
	@param finish string? -- What goes after the last element
	@return string
]=]
function Range.MkString(self: Range, startOrSeparator: string?, separator: string?, finish: string?): string
	assert(startOrSeparator == nil or type(startOrSeparator) == "string", "Bad startOrSeparator")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(finish == nil or type(finish) == "string", "Bad finish")

	local prefix, between, suffix = "", startOrSeparator or "", ""
	if separator ~= nil or finish ~= nil then
		prefix, between, suffix = startOrSeparator or "", separator or "", finish or ""
	end

	local size = sizeOf(self)
	local start, step = self._start, self._step
	local parts = table.create(size)
	for index = 1, size do
		parts[index] = ScalaRunTime.stringOf(start + (index - 1) * step)
	end

	return prefix .. table.concat(parts, between) .. suffix
end

--[=[
	Returns a new array of the elements, in order.

	```lua
	print(table.concat(Range.inclusive(1, 9, 4):ToArray(), " ")) --> 1 5 9
	```

	@return { number }
]=]
function Range.ToArray(self: Range): { number }
	local size = sizeOf(self)
	local start, step = self._start, self._step
	local result = table.create(size)
	for index = 1, size do
		result[index] = start + (index - 1) * step
	end

	return result
end

--[=[
	Returns an [IArray] of the elements, in order.

	```lua
	print(Range.exclusive(0, 12, 4):ToIArray()) --> IArray(0, 4, 8)
	```

	@return IArray<number>
]=]
function Range.ToIArray(self: Range): IArray.IArray<number>
	local start, step = self._start, self._step

	return IArray.tabulate(sizeOf(self), function(index: number): number
		return start + (index - 1) * step
	end)
end

--[=[
	Converts the range into a collection by handing it to the collection's `from`:
	`range:To(HashSet)` is a set of the elements. This is Scala's `to`.

	```lua
	print(Range.inclusive(1, 3):To(IArray)) --> IArray(1, 2, 3)
	print(Range.inclusive(1, 3):To(HashSet)) --> HashSet(1, 2, 3)
	```

	@param factory { from: (source: Range) -> C } -- A collection class, such as [IArray]
	@return C
]=]
function Range.To<C>(self: Range, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function Range.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= Range then
		return false
	end

	-- Scala's rule: the same elements, which needs the same first and last element and, for more
	-- than one element, the same step
	local size, otherSize = sizeOf(self), sizeOf(other)
	if size == 0 or otherSize == 0 then
		return size == otherSize
	end

	return size == otherSize and self._start == other._start and (size == 1 or self._step == other._step)
end

function Range.__tostring(self: any): string
	local prefix = ""
	if sizeOf(self) == 0 then
		prefix = "empty "
	elseif (self._end - self._start) % self._step ~= 0 then
		prefix = "inexact "
	end

	local preposition = if self._inclusive then "to" else "until"
	local stepped = if self._step == 1 then "" else " by " .. ScalaRunTime.stringOf(self._step)

	return string.format(
		"%sRange %s %s %s%s",
		prefix,
		ScalaRunTime.stringOf(self._start),
		preposition,
		ScalaRunTime.stringOf(self._end),
		stepped
	)
end

function Range.__len(self: any): number
	return sizeOf(self)
end

function Range.__iter(self: any): () -> (number?, any)
	local start, step = self._start, self._step
	local size = sizeOf(self)
	local index = 0

	return function()
		if index >= size then
			return nil, nil
		end

		index += 1
		return index, start + (index - 1) * step
	end
end

return Range
