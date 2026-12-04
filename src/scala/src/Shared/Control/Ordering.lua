--!strict
--[=[
	A rule for putting the values of a type in order: given two values, it says which one sorts
	first. Collections take an ordering wherever they sort or pick the smallest or largest element,
	as [List.Sorted], [List.Max] and [HashSet.Min] do, and they use [Ordering.natural] when none is
	given. Build your own to sort by a field, to reverse an order or to break ties.

	https://www.scala-lang.org/api/current/scala/math/Ordering.html

	```lua
	local byScore = Ordering.by(function(entry)
		return entry.score
	end)

	-- Highest score first, and by name among equal scores
	local leaderboard = byScore:Reverse():OrElseBy(function(entry)
		return entry.name
	end)

	local entries = {
		{ name = "Bo", score = 20 },
		{ name = "Cy", score = 35 },
		{ name = "Al", score = 20 },
	}

	table.sort(entries, function(a, b)
		return leaderboard:Lt(a, b)
	end)

	for _, entry in entries do
		print(entry.name, entry.score)
	end
	--> Cy 35
	--> Al 20
	--> Bo 20
	```

	Orderings are immutable. The methods that make one ordering out of another, such as
	[Ordering.Reverse] and [Ordering.OrElse], return a different ordering and leave the original
	as it was. An ordering wraps a function, so two orderings are only `==` when they are the same
	object.

	:::info
	Scala finds an ordering implicitly from the type of the elements. Luau has no implicit
	arguments, so an ordering is an ordinary optional argument, and [Ordering.natural] takes the
	place of the built in instances such as `Ordering.Int` and `Ordering.String`. Scala's
	`Ordering.Option` is [Ordering.option], and `Ordering.Tuple2` to `Ordering.Tuple9` are
	[Ordering.tuple].
	:::

	:::info
	The `<` operator does not order booleans in Luau, so there is no `Ordering.Boolean`. Use
	[Ordering.by] with a function that turns the boolean into a number.
	:::

	:::info
	Scala's `compare` returns an `Int`. A compare function here returns any number, of which only
	the sign carries meaning. NaN counts as zero, which is what it becomes when Scala converts it
	to an `Int`, so the two values are equivalent. [ScalaArrayOps.sorted] reads the compare
	function it is given in the same way: sorting with an ordering and sorting with the function
	it was made from give the same order.
	:::

	:::warning
	A compare function has to be consistent: swapping the two values must swap the sign of the
	result, and when `a` sorts before `b` and `b` sorts before `c`, `a` must sort before `c`.
	Sorting with an ordering that breaks these rules gives an unspecified order, and `table.sort`
	can raise an error.
	:::

	:::warning
	An ordering built from another one with [Ordering.OrElse], [Ordering.OrElseBy], [Ordering.On],
	[Ordering.by], [Ordering.option] or [Ordering.tuple] compares through it, so a chain of such
	calls fails with a stack overflow error after some thousands of links (about 10,000 for a chain
	of `OrElse` calls): to break ties by thousands of keys, build one ordering with [Ordering.new]
	whose compare function loops over them.
	:::

	@class Ordering
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Option = require("Option")
local Tuple = require("Tuple")

local Ordering = {}
Ordering.ClassName = "Ordering"
Ordering.__index = Ordering

export type Ordering<T> = typeof(setmetatable(
	{} :: {
		_compare: (a: T, b: T) -> number,
		-- The opposite ordering, an Ordering<T>. Typed any because a type that refers to itself
		-- is printed in full in every type error that mentions an ordering.
		_reverse: any,
	},
	{} :: typeof({ __index = Ordering })
))

-- Reads what a compare function makes of two values. It has to be a number, and of several values
-- returned only the first is read. NaN is a tie: Scala's compare returns an Int, converting NaN to
-- an Int gives 0, and NaN is what `a - b` gives for two equal infinities. Negative zero, which a
-- compare function that negates its result returns for a tie, becomes plain zero: it is zero all
-- the same, but it prints as -0 and is not what a test that expects 0 will accept. So the number
-- returned is never NaN and never negative zero.
local function orderOf<T>(compare: (a: T, b: T) -> number, a: T, b: T): number
	local order: any = compare(a, b)
	if type(order) ~= "number" then
		error("[Ordering.Compare] - compare must return a number")
	end

	if order ~= order or order == 0 then
		return 0
	end

	return order
end

-- An ordering and its reverse are built as a pair that point at each other. Reverse then never
-- builds anything, and reversing twice gives back the very same ordering.
--
-- The function of an ordering that is built from another one returns exactly one value, as this
-- one does: the parentheses drop whatever else the compare function behind it returns.
local function construct<T>(compare: (a: T, b: T) -> number): Ordering<T>
	local ordering = setmetatable({
		_compare = compare,
		_reverse = nil :: any,
	}, Ordering)

	ordering._reverse = table.freeze(setmetatable({
		_compare = function(a: T, b: T): number
			return (compare(b, a))
		end,
		_reverse = ordering,
	}, Ordering))

	return table.freeze(ordering) :: any
end

-- NaN is the one number that `<` does not order. Left alone it would be equivalent to every
-- number, which is not transitive and makes a sort meaningless, so it is placed last instead.
-- Only numbers are tested for NaN: an object is ordered by its `__lt` alone, and `a ~= a` would
-- call its `__eq`. `<` raises for two values of different types, so when `a` is a number `b` is
-- one as well.
local function compareNatural(a: any, b: any): number
	if a < b then
		return -1
	elseif b < a then
		return 1
	elseif type(a) == "number" then
		if a ~= a then
			return if b ~= b then 0 else 1
		elseif b ~= b then
			return -1
		end
	end

	return 0
end

local NATURAL: Ordering<any> = construct(compareNatural)

local function orNatural<T>(ordering: Ordering<T>?): Ordering<T>
	if ordering then
		return ordering
	end

	return NATURAL
end

-- Compares two values by the key `f` gives each of them. Each key goes into a local, which keeps
-- only the first value `f` returns: a call that is the last argument passes on everything it
-- returns, and a second value would reach `compare` as a third argument.
local function compareBy<T, U>(f: (value: T) -> U, compare: (a: U, b: U) -> number): (a: T, b: T) -> number
	return function(a: T, b: T): number
		local keyA = f(a)
		local keyB = f(b)

		return (compare(keyA, keyB))
	end
end

local function expectOption(value: any): ()
	if not Option.isOption(value) then
		error(string.format("[Ordering.option] - expected an Option, got %s", typeof(value)))
	end
end

local function expectTuple(value: any, count: number): ()
	if not Tuple.isTuple(value) then
		error(string.format("[Ordering.tuple] - expected a Tuple of %d, got %s", count, typeof(value)))
	elseif value.n ~= count then
		error(string.format("[Ordering.tuple] - expected a Tuple of %d, got a Tuple of %d", count, value.n))
	end
end

--[=[
	Constructs an ordering from a compare function. The function returns a negative number when
	`a` sorts before `b`, zero when neither sorts before the other, and a positive number when `a`
	sorts after `b`.

	```lua
	local byLength = Ordering.new(function(a: string, b: string)
		return #a - #b
	end)

	print(byLength:Compare("pear", "fig")) --> 1
	print(byLength:Lt("fig", "pear")) --> true
	```

	What the function returns is checked each time the ordering compares two values, see
	[Ordering.Compare]. A result of NaN is read as zero, so a function that subtracts also orders
	two equal infinities: `math.huge - math.huge` is NaN, and the two are equivalent.

	:::tip
	Subtracting does not order a number that is NaN itself: `a - b` is then NaN whatever the other
	number is, which makes NaN equivalent to every number. That is not a consistent order, so
	numbers that include NaN are left in an unspecified order by a sort. [Ordering.natural] puts
	NaN after every other number.
	:::

	@param compare (a: T, b: T) -> number
	@return Ordering<T>
]=]
function Ordering.new<T>(compare: (a: T, b: T) -> number): Ordering<T>
	assert(type(compare) == "function", "Bad compare")

	return construct(compare)
end

--[=[
	Returns the ordering that the `<` operator gives: numbers from low to high, strings byte by
	byte (so upper case letters sort before lower case ones), and objects whose metatable has
	`__lt`. Every call returns the same object. This is the ordering collections use when they are
	not given one, and it takes the place of Scala's implicit `Ordering.Int`, `Ordering.String`
	and so on.

	```lua
	print(Ordering.natural():Compare(1, 2)) --> -1
	print(Ordering.natural():Max("apple", "banana")) --> banana
	```

	Comparing values that `<` cannot compare, such as two booleans, a number with a string, or
	tables without `__lt`, raises Luau's own error.

	:::info
	`<` does not order NaN. So that sorting numbers always gives a definite result, the natural
	ordering puts NaN after every other number and treats it as equivalent to itself, as Scala's
	default ordering of `Double` does. Unlike in Scala, `0` and `-0` are equivalent, as they are
	for `==`.
	:::

	@return Ordering<T>
]=]
function Ordering.natural<T>(): Ordering<T>
	return NATURAL
end

--[=[
	Constructs an ordering that orders values by a key computed from each of them. The keys are
	compared with `ordering`, or with [Ordering.natural] when none is given. This is the same as
	calling [Ordering.On] on that ordering.

	```lua
	local byLength = Ordering.by(function(text: string)
		return #text
	end)

	print(byLength:Lt("fig", "pear")) --> true
	print(byLength:Max("fig", "pear")) --> pear
	```

	`f` is called for both values on every comparison, so it should be cheap. Only the first value
	it returns is used as the key.

	@param f (value: T) -> U -- Returns the key to order a value by
	@param ordering Ordering<U>? -- How to order the keys. Defaults to [Ordering.natural]
	@return Ordering<T>
]=]
function Ordering.by<T, U>(f: (value: T) -> U, ordering: Ordering<U>?): Ordering<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	return construct(compareBy(f, orNatural(ordering)._compare))
end

--[=[
	Constructs an ordering from a function that tells whether `a` sorts before `b`, which is the
	kind of function `table.sort` takes. Two values are equivalent when neither sorts before the
	other, so the function has to return false for two values that are equal, as `<` does and
	`<=` does not.

	```lua
	local descending = Ordering.fromLessThan(function(a: number, b: number)
		return a > b
	end)

	print(descending:Compare(1, 2)) --> 1
	print(descending:Max(1, 2)) --> 1
	```

	A comparison calls `lessThan(a, b)` and then, only when that is false, `lessThan(b, a)`.

	@param lessThan (a: T, b: T) -> boolean
	@return Ordering<T>
]=]
function Ordering.fromLessThan<T>(lessThan: (a: T, b: T) -> boolean): Ordering<T>
	assert(type(lessThan) == "function", "Bad lessThan")

	return construct(function(a: T, b: T): number
		if lessThan(a, b) then
			return -1
		elseif lessThan(b, a) then
			return 1
		end

		return 0
	end)
end

--[=[
	Constructs an ordering of [Option] values. `None` sorts before every `Some`, and two `Some`s
	are ordered by the values they hold with `ordering`, or with [Ordering.natural] when none is
	given. This is Scala's `Ordering.Option`.

	```lua
	local ordering = Ordering.option()

	print(ordering:Lt(Option.none(), Option.some(1))) --> true
	print(ordering:Compare(Option.some(2), Option.some(1))) --> 1
	```

	Comparing a value that is not an option is an error.

	@param ordering Ordering<T>? -- How to order the values held. Defaults to [Ordering.natural]
	@return Ordering<Option<T>>
]=]
function Ordering.option<T>(ordering: Ordering<T>?): Ordering<Option.Option<T>>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local compare = orNatural(ordering)._compare

	return construct(function(a: Option.Option<T>, b: Option.Option<T>): number
		expectOption(a)
		expectOption(b)

		if a:IsEmpty() then
			return if b:IsEmpty() then 0 else -1
		elseif b:IsEmpty() then
			return 1
		end

		return (compare(a:Get(), b:Get()))
	end)
end

--[=[
	Constructs an ordering of [Tuple] values that compares them field by field: the first fields
	decide, and a later field only matters when every field before it is equivalent. Give one
	ordering per field, in order. This is Scala's `Ordering.Tuple2` to `Ordering.Tuple9`, for any
	number of fields.

	```lua
	local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural():Reverse())

	print(ordering:Lt(Tuple.new(1, "a"), Tuple.new(2, "a"))) --> true
	print(ordering:Lt(Tuple.new(1, "a"), Tuple.new(1, "b"))) --> false
	```

	Comparing a value that is not a tuple, or a tuple that does not have exactly one field per
	ordering, is an error.

	@param ... Ordering<any> -- The ordering of each field
	@return Ordering<Tuple>
]=]
function Ordering.tuple(...: Ordering<any>): Ordering<Tuple.Tuple<...any>>
	local orderings = table.pack(...)
	local count = orderings.n
	local compares = table.create(count)

	for index = 1, count do
		local ordering = orderings[index]
		assert(Ordering.isOrdering(ordering), "Bad ordering")

		compares[index] = ordering._compare
	end

	table.freeze(compares)

	return construct(function(a: any, b: any): number
		expectTuple(a, count)
		expectTuple(b, count)

		for index = 1, count do
			-- Read with orderOf, so that a field that compares as NaN is the tie it stands for and
			-- the next field decides.
			local order = orderOf(compares[index], a[index], b[index])
			if order ~= 0 then
				return order
			end
		end

		return 0
	end)
end

--[=[
	Returns whether a value is an ordering. A compare function is not one: wrap it with
	[Ordering.new].

	```lua
	local function compare(a: number, b: number)
		return a - b
	end

	print(Ordering.isOrdering(Ordering.new(compare))) --> true
	print(Ordering.isOrdering(compare)) --> false
	```

	@param value any
	@return boolean
]=]
function Ordering.isOrdering(value: any): boolean
	return DuckTypeUtils.isImplementation(Ordering, value)
end

--[=[
	Compares two values. Returns a negative number when `a` sorts before `b`, zero when neither
	sorts before the other, and a positive number when `a` sorts after `b`. Only the sign of the
	result carries meaning.

	```lua
	local natural = Ordering.natural()

	print(natural:Compare(1, 2)) --> -1
	print(natural:Compare(2, 2)) --> 0
	print(natural:Compare(3, 2)) --> 1
	```

	Errors when the compare function behind the ordering returns something that is not a number.
	When it returns NaN the two values are equivalent, and the result is zero. The number returned
	is never NaN and never negative zero.

	```lua
	local ascending = Ordering.new(function(a: number, b: number)
		return a - b
	end)

	-- math.huge - math.huge is NaN
	print(ascending:Compare(math.huge, math.huge)) --> 0
	print(ascending:Equiv(math.huge, math.huge)) --> true
	```

	@param a T
	@param b T
	@return number
]=]
function Ordering.Compare<T>(self: Ordering<T>, a: T, b: T): number
	-- An ordering built from another one hands the inner result back as it is, or reads it with
	-- orderOf where it has to know whether there is a tie. So a compare function is checked at
	-- any depth.
	return orderOf(self._compare, a, b)
end

--[=[
	Returns true when `a` sorts before `b`.

	```lua
	print(Ordering.natural():Lt(1, 2)) --> true
	print(Ordering.natural():Lt(2, 2)) --> false
	```

	@param a T
	@param b T
	@return boolean
]=]
function Ordering.Lt<T>(self: Ordering<T>, a: T, b: T): boolean
	return Ordering.Compare(self, a, b) < 0
end

--[=[
	Returns true when `a` sorts after `b`.

	```lua
	print(Ordering.natural():Gt(3, 2)) --> true
	print(Ordering.natural():Gt(2, 2)) --> false
	```

	@param a T
	@param b T
	@return boolean
]=]
function Ordering.Gt<T>(self: Ordering<T>, a: T, b: T): boolean
	return Ordering.Compare(self, a, b) > 0
end

--[=[
	Returns true when `a` sorts before `b` or is equivalent to it.

	```lua
	print(Ordering.natural():Lteq(2, 2)) --> true
	print(Ordering.natural():Lteq(3, 2)) --> false
	```

	@param a T
	@param b T
	@return boolean
]=]
function Ordering.Lteq<T>(self: Ordering<T>, a: T, b: T): boolean
	return Ordering.Compare(self, a, b) <= 0
end

--[=[
	Returns true when `a` sorts after `b` or is equivalent to it.

	```lua
	print(Ordering.natural():Gteq(2, 2)) --> true
	print(Ordering.natural():Gteq(1, 2)) --> false
	```

	@param a T
	@param b T
	@return boolean
]=]
function Ordering.Gteq<T>(self: Ordering<T>, a: T, b: T): boolean
	return Ordering.Compare(self, a, b) >= 0
end

--[=[
	Returns true when neither value sorts before the other. This is about the ordering and not
	about `==`: two different values are equivalent when the ordering does not tell them apart.

	```lua
	local byLength = Ordering.by(function(text: string)
		return #text
	end)

	print(byLength:Equiv("pear", "bear")) --> true
	print(byLength:Equiv("pear", "fig")) --> false
	```

	@param a T
	@param b T
	@return boolean
]=]
function Ordering.Equiv<T>(self: Ordering<T>, a: T, b: T): boolean
	return Ordering.Compare(self, a, b) == 0
end

--[=[
	Returns whichever of the two values sorts last. Returns `a` when they are equivalent.

	```lua
	local byLength = Ordering.by(function(text: string)
		return #text
	end)

	print(byLength:Max("fig", "pear")) --> pear
	print(byLength:Max("pear", "bear")) --> pear
	```

	@param a T
	@param b T
	@return T
]=]
function Ordering.Max<T>(self: Ordering<T>, a: T, b: T): T
	if Ordering.Compare(self, a, b) >= 0 then
		return a
	end

	return b
end

--[=[
	Returns whichever of the two values sorts first. Returns `a` when they are equivalent.

	```lua
	local byLength = Ordering.by(function(text: string)
		return #text
	end)

	print(byLength:Min("fig", "pear")) --> fig
	print(byLength:Min("pear", "bear")) --> pear
	```

	@param a T
	@param b T
	@return T
]=]
function Ordering.Min<T>(self: Ordering<T>, a: T, b: T): T
	if Ordering.Compare(self, a, b) <= 0 then
		return a
	end

	return b
end

--[=[
	Returns the opposite ordering: what sorted first now sorts last. Values that were equivalent
	stay equivalent.

	```lua
	local descending = Ordering.natural():Reverse()

	print(descending:Compare(1, 2)) --> 1
	print(descending:Max(1, 2)) --> 1
	```

	An ordering has one reverse. Every call returns the same object, and reversing that one
	returns the original ordering itself.

	@return Ordering<T>
]=]
function Ordering.Reverse<T>(self: Ordering<T>): Ordering<T>
	return self._reverse
end

--[=[
	Returns an ordering for values of another type, which applies `f` to each value and compares
	the results with this ordering. `ordering:On(f)` is the same as `Ordering.by(f, ordering)`.

	```lua
	local byLength = Ordering.natural():On(function(text: string)
		return #text
	end)

	print(byLength:Lt("fig", "pear")) --> true
	```

	`f` is called for both values on every comparison, so it should be cheap.

	@param f (value: U) -> T
	@return Ordering<U>
]=]
function Ordering.On<T, U>(self: Ordering<T>, f: (value: U) -> T): Ordering<U>
	assert(type(f) == "function", "Bad f")

	return construct(compareBy(f, self._compare))
end

--[=[
	Returns an ordering that orders by this ordering and, where this one finds two values
	equivalent, by `other`. The other ordering is only asked to break ties.

	```lua
	local byLength = Ordering.by(function(text: string)
		return #text
	end)
	local byLengthThenAlphabet = byLength:OrElse(Ordering.natural())

	print(byLength:Lt("bear", "pear")) --> false
	print(byLengthThenAlphabet:Lt("bear", "pear")) --> true
	```

	@param other Ordering<T>
	@return Ordering<T>
]=]
function Ordering.OrElse<T>(self: Ordering<T>, other: Ordering<T>): Ordering<T>
	assert(Ordering.isOrdering(other), "Bad other")

	local compare = self._compare
	local otherCompare = other._compare

	return construct(function(a: T, b: T): number
		-- Read with orderOf, so that a NaN from this ordering is the tie it stands for and the
		-- other ordering is asked.
		local order = orderOf(compare, a, b)
		if order ~= 0 then
			return order
		end

		return (otherCompare(a, b))
	end)
end

--[=[
	Returns an ordering that orders by this ordering and, where this one finds two values
	equivalent, by a key computed from each of them. The keys are compared with `ordering`, or
	with [Ordering.natural] when none is given. `first:OrElseBy(f, ordering)` is the same as
	`first:OrElse(Ordering.by(f, ordering))`.

	```lua
	local byLevelThenName = Ordering.by(function(pet)
		return pet.level
	end):OrElseBy(function(pet)
		return pet.name
	end)

	print(byLevelThenName:Lt({ name = "Ash", level = 3 }, { name = "Bo", level = 3 })) --> true
	```

	`f` is only called to break ties.

	@param f (value: T) -> U -- Returns the key to break a tie with
	@param ordering Ordering<U>? -- How to order the keys. Defaults to [Ordering.natural]
	@return Ordering<T>
]=]
function Ordering.OrElseBy<T, U>(self: Ordering<T>, f: (value: T) -> U, ordering: Ordering<U>?): Ordering<T>
	assert(type(f) == "function", "Bad f")
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local compare = self._compare
	local compareKeys = compareBy(f, orNatural(ordering)._compare)

	return construct(function(a: T, b: T): number
		-- Read with orderOf, as OrElse does
		local order = orderOf(compare, a, b)
		if order ~= 0 then
			return order
		end

		return (compareKeys(a, b))
	end)
end

return Ordering
