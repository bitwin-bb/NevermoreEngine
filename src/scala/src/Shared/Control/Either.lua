--!strict
--[=[
	A value that is one of two things: a `Left` or a `Right`. By convention a `Right` holds the
	result of something that worked and a `Left` holds the reason it did not. Use it to return a
	failure that the caller is expected to handle and that says what went wrong, where an [Option]
	can only say that there is no value.

	https://www.scala-lang.org/api/current/scala/util/Either.html

	```lua
	local function parseAmount(text: string): Either.Either<string, number>
		local amount = tonumber(text)
		if amount == nil then
			return Either.left(string.format("%q is not a number", text))
		end

		return Either.right(amount)
	end

	local message = parseAmount("250")
		:FilterOrElse(function(amount: number)
			return amount > 0
		end, "the amount must be positive")
		:Map(function(amount: number)
			return amount * 2
		end)
		:Fold(function(problem: string)
			return "Cannot buy: " .. problem
		end, function(amount: number)
			return string.format("Buying for %d", amount)
		end)

	print(message) --> Buying for 500
	```

	Eithers are immutable and compare by value, so `Either.right(1) == Either.right(1)`. Two eithers
	are equal when they are the same side and their values are `==`. An either is also always equal
	to itself, even when it holds NaN, as it is in Scala.

	:::info
	An either is right-biased, as it is in Scala 2.12 and later. Its methods work on the value of a
	`Right` and treat a `Left` as holding nothing: [Either.Map] and [Either.FlatMap] hand a `Left`
	back unchanged, and [Either.GetOrElse] returns its default for one. To work on the value of a
	`Left` use [Either.Left] or [Either.Swap]. Scala's `right` projection, which right-bias made
	redundant and Scala deprecated, is not ported.
	:::

	:::info
	Either side may hold `nil`. `Either.right(nil)` is a `Right` that holds `nil`, as `Right(null)`
	is in Scala.
	:::

	:::warning
	[Either.left] and [Either.right] construct an either, and are called with a dot. [Either.Left]
	is a method that returns the [LeftProjection] of an either, and is called with a colon. Only
	the case of the first letter tells the two apart.
	:::

	:::info
	Where Scala takes an argument by name, [Either.cond] takes functions, and [Either.GetOrElse]
	and [Either.OrElse] have a second form that takes a function: [Either.GetOrElseLazy] and
	[Either.OrElseLazy]. [Either.fromOption] and [Either.FilterOrElse] take an ordinary value,
	which is always evaluated.
	:::

	:::info
	Scala's `toTry` builds a [Try], which is built on top of this class. Use [Try.fromEither].
	Scala's `Option.toRight` is [Either.fromOption].
	:::

	:::info
	An either is not a collection: unlike an [Option], a generic `for` loop does not read its
	value. The loop raises no error but runs over the private fields of the table, and `#` is
	always 0. Use [Either.ForEach], [Either.Fold] or [Either.ToOption] instead, and
	in place of Scala's `toSeq` use `either:ToOption():To(List)`. An either can be a generator of
	a [For] comprehension, though not one with a guard: as in Scala, it has no `WithFilter`.
	:::

	@class Either
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Option = require("Option")
local ScalaRunTime = require("ScalaRunTime")

local Either = {}
Either.ClassName = "Either"
Either.__index = Either

local LeftProjection = {}
LeftProjection.ClassName = "LeftProjection"
LeftProjection.__index = LeftProjection

export type Either<L, R> = typeof(setmetatable(
	{} :: {
		_isRight: boolean,
		_left: L,
		_right: R,
	},
	{} :: typeof({ __index = Either })
))

export type LeftProjection<L, R> = typeof(setmetatable(
	{} :: {
		_either: Either<L, R>,
	},
	{} :: typeof({ __index = LeftProjection })
))

--[=[
	Constructs a `Left` holding the value.

	```lua
	print(Either.left("not found")) --> Left(not found)
	```

	@param value L
	@return Either<L, R>
]=]
function Either.left<L, R>(value: L): Either<L, R>
	return table.freeze(setmetatable({
		_isRight = false,
		_left = value,
		_right = nil :: any,
	}, Either)) :: any
end

--[=[
	Constructs a `Right` holding the value.

	```lua
	print(Either.right(5)) --> Right(5)
	```

	@param value R
	@return Either<L, R>
]=]
function Either.right<L, R>(value: R): Either<L, R>
	return table.freeze(setmetatable({
		_isRight = true,
		_left = nil :: any,
		_right = value,
	}, Either)) :: any
end

--[=[
	Returns a `Right` holding the result of `right` when the test is true, and a `Left` holding the
	result of `left` otherwise. Only the function that is chosen is called.

	```lua
	local function checkName(name: string)
		return Either.cond(#name <= 20, function()
			return name
		end, function()
			return string.format("%q is longer than 20 characters", name)
		end)
	end

	print(checkName("Quenty")) --> Right(Quenty)
	```

	@param test boolean
	@param right () -> R
	@param left () -> L
	@return Either<L, R>
]=]
function Either.cond<L, R>(test: boolean, right: () -> R, left: () -> L): Either<L, R>
	assert(type(right) == "function", "Bad right")
	assert(type(left) == "function", "Bad left")

	if test then
		return Either.right(right())
	end

	return Either.left(left())
end

--[=[
	Constructs an either from an option: a `Right` holding the value of a `Some`, or a `Left`
	holding `left` when the option is `None`. This is Scala's `option.toRight(left)`.

	```lua
	print(Either.fromOption(Option.some(5), "missing")) --> Right(5)
	print(Either.fromOption(Option.none(), "missing")) --> Left(missing)
	```

	Scala's `option.toLeft(right)` is `Either.fromOption(option, right):Swap()`.

	@param option Option<R>
	@param left L -- The value of the `Left` that `None` becomes
	@return Either<L, R>
]=]
function Either.fromOption<L, R>(option: Option.Option<R>, left: L): Either<L, R>
	assert(Option.isOption(option), "Bad option")

	if option:IsDefined() then
		return Either.right(option:Get())
	end

	return Either.left(left)
end

--[=[
	Returns whether a value is an either.

	```lua
	print(Either.isEither(Either.right(5))) --> true
	print(Either.isEither(5)) --> false
	```

	@param value any
	@return boolean
]=]
function Either.isEither(value: any): boolean
	return DuckTypeUtils.isImplementation(Either, value)
end

--[=[
	Returns true when the either is a `Left`.

	```lua
	print(Either.left("oops"):IsLeft()) --> true
	print(Either.right(5):IsLeft()) --> false
	```

	@return boolean
]=]
function Either.IsLeft<L, R>(self: Either<L, R>): boolean
	return not self._isRight
end

--[=[
	Returns true when the either is a `Right`.

	```lua
	print(Either.right(5):IsRight()) --> true
	print(Either.left("oops"):IsRight()) --> false
	```

	@return boolean
]=]
function Either.IsRight<L, R>(self: Either<L, R>): boolean
	return self._isRight
end

--[=[
	Returns the result of applying `ifLeft` to the value held when the either is a `Left`, and the
	result of applying `ifRight` to it when the either is a `Right`.

	```lua
	local label = Either.right(3):Fold(function(problem: string)
		return "failed: " .. problem
	end, function(count: number)
		return string.format("%d items", count)
	end)

	print(label) --> 3 items
	```

	@param ifLeft (value: L) -> U
	@param ifRight (value: R) -> U
	@return U
]=]
function Either.Fold<L, R, U>(self: Either<L, R>, ifLeft: (value: L) -> U, ifRight: (value: R) -> U): U
	assert(type(ifLeft) == "function", "Bad ifLeft")
	assert(type(ifRight) == "function", "Bad ifRight")

	if self._isRight then
		return (ifRight(self._right))
	end

	return (ifLeft(self._left))
end

--[=[
	Returns the either with its sides exchanged: a `Left` becomes a `Right` holding the same value,
	and a `Right` becomes a `Left`.

	```lua
	print(Either.left("a"):Swap()) --> Right(a)
	print(Either.right(1):Swap()) --> Left(1)
	```

	@return Either<R, L>
]=]
function Either.Swap<L, R>(self: Either<L, R>): Either<R, L>
	if self._isRight then
		return Either.left(self._right)
	end

	return Either.right(self._left)
end

--[=[
	Returns a `Right` holding the result of applying `f` to the value held when the either is a
	`Right`, and this either when it is a `Left`.

	```lua
	local function double(value: number)
		return value * 2
	end

	print(Either.right(2):Map(double)) --> Right(4)
	print(Either.left("oops"):Map(double)) --> Left(oops)
	```

	@param f (value: R) -> U
	@return Either<L, U>
]=]
function Either.Map<L, R, U>(self: Either<L, R>, f: (value: R) -> U): Either<L, U>
	assert(type(f) == "function", "Bad f")

	if self._isRight then
		return Either.right(f(self._right))
	end

	return self :: any
end

--[=[
	Returns the either that `f` makes of the value held when the either is a `Right`, and this
	either when it is a `Left`. Use it to chain steps that may each fail: the chain stops at the
	first `Left`.

	```lua
	local function half(value: number)
		if value % 2 == 0 then
			return Either.right(value / 2)
		end

		return Either.left(string.format("%d is odd", value))
	end

	print(Either.right(8):FlatMap(half):FlatMap(half)) --> Right(2)
	print(Either.right(6):FlatMap(half):FlatMap(half)) --> Left(3 is odd)
	```

	@param f (value: R) -> Either<L, U>
	@return Either<L, U>
]=]
function Either.FlatMap<L, R, U>(self: Either<L, R>, f: (value: R) -> Either<L, U>): Either<L, U>
	assert(type(f) == "function", "Bad f")

	if self._isRight then
		local result = f(self._right)
		assert(Either.isEither(result), "Bad f result")

		return result
	end

	return self :: any
end

--[=[
	Removes one level of nesting from a `Right` that holds an either. A `Left` is returned
	unchanged.

	```lua
	print(Either.right(Either.right(1)):Flatten()) --> Right(1)
	print(Either.right(Either.left("oops")):Flatten()) --> Left(oops)
	print(Either.left("oops"):Flatten()) --> Left(oops)
	```

	@return Either<L, R>
]=]
function Either.Flatten<L, R>(self: Either<L, Either<L, R>>): Either<L, R>
	if self._isRight then
		local inner = self._right
		assert(Either.isEither(inner), "Bad nested either")

		return inner
	end

	return self :: any
end

--[=[
	The same as [Either.Flatten]: a `Right` that holds an either gives the either it holds, and a
	`Left` is returned unchanged.

	```lua
	print(Either.right(Either.left("oops")):JoinRight()) --> Left(oops)
	```

	@return Either<L, R>
]=]
function Either.JoinRight<L, R>(self: Either<L, Either<L, R>>): Either<L, R>
	return Either.Flatten(self)
end

--[=[
	Removes one level of nesting from a `Left` that holds an either. A `Right` is returned
	unchanged.

	```lua
	print(Either.left(Either.left("oops")):JoinLeft()) --> Left(oops)
	print(Either.left(Either.right(1)):JoinLeft()) --> Right(1)
	print(Either.right(1):JoinLeft()) --> Right(1)
	```

	@return Either<L, R>
]=]
function Either.JoinLeft<L, R>(self: Either<Either<L, R>, R>): Either<L, R>
	if self._isRight then
		return self :: any
	end

	local inner = self._left
	assert(Either.isEither(inner), "Bad nested either")

	return inner
end

--[=[
	Calls `f` with the value held when the either is a `Right`.

	```lua
	Either.right(5):ForEach(print) --> 5
	Either.left("oops"):ForEach(print) -- prints nothing
	```

	@param f (value: R) -> ()
]=]
function Either.ForEach<L, R>(self: Either<L, R>, f: (value: R) -> ()): ()
	assert(type(f) == "function", "Bad f")

	if self._isRight then
		f(self._right)
	end
end

--[=[
	Returns the value held when the either is a `Right`, and `default` when it is a `Left`.

	```lua
	print(Either.right(5):GetOrElse(0)) --> 5
	print(Either.left("oops"):GetOrElse(0)) --> 0
	```

	@param default R
	@return R
]=]
function Either.GetOrElse<L, R>(self: Either<L, R>, default: R): R
	if self._isRight then
		return self._right
	end

	return default
end

--[=[
	Returns the value held when the either is a `Right`, and the result of `default` when it is a
	`Left`. The default is only computed when it is needed.

	```lua
	local function defaultVolume()
		print("computing the default")
		return 0.5
	end

	print(Either.right(0.8):GetOrElseLazy(defaultVolume)) --> 0.8
	print(Either.left("no setting"):GetOrElseLazy(defaultVolume))
	--> computing the default
	--> 0.5
	```

	@param default () -> R
	@return R
]=]
function Either.GetOrElseLazy<L, R>(self: Either<L, R>, default: () -> R): R
	assert(type(default) == "function", "Bad default")

	if self._isRight then
		return self._right
	end

	return (default())
end

--[=[
	Returns this either when it is a `Right`, and `alternative` when it is a `Left`.

	```lua
	print(Either.left("oops"):OrElse(Either.right(1))) --> Right(1)
	print(Either.right(2):OrElse(Either.right(1))) --> Right(2)
	```

	@param alternative Either<L, R>
	@return Either<L, R>
]=]
function Either.OrElse<L, R>(self: Either<L, R>, alternative: Either<L, R>): Either<L, R>
	assert(Either.isEither(alternative), "Bad alternative")

	if self._isRight then
		return self
	end

	return alternative
end

--[=[
	Returns this either when it is a `Right`, and the result of `alternative` when it is a `Left`.
	The alternative is only computed when it is needed.

	```lua
	local function readBackup()
		print("reading the backup")
		return Either.right("backup save")
	end

	print(Either.right("save"):OrElseLazy(readBackup)) --> Right(save)
	print(Either.left("corrupt"):OrElseLazy(readBackup))
	--> reading the backup
	--> Right(backup save)
	```

	@param alternative () -> Either<L, R>
	@return Either<L, R>
]=]
function Either.OrElseLazy<L, R>(self: Either<L, R>, alternative: () -> Either<L, R>): Either<L, R>
	assert(type(alternative) == "function", "Bad alternative")

	if self._isRight then
		return self
	end

	local result = alternative()
	assert(Either.isEither(result), "Bad alternative result")

	return result
end

--[=[
	Returns true when the either is a `Right` whose value equals `value`.

	```lua
	print(Either.right(5):Contains(5)) --> true
	print(Either.left(5):Contains(5)) --> false
	```

	@param value R
	@return boolean
]=]
function Either.Contains<L, R>(self: Either<L, R>, value: R): boolean
	return self._isRight and self._right == value
end

--[=[
	Returns true when the either is a `Right` whose value passes the predicate. A `Left` gives
	false.

	```lua
	local function isPositive(value: number)
		return value > 0
	end

	print(Either.right(5):Exists(isPositive)) --> true
	print(Either.right(-5):Exists(isPositive)) --> false
	print(Either.left("oops"):Exists(isPositive)) --> false
	```

	@param predicate (value: R) -> boolean
	@return boolean
]=]
function Either.Exists<L, R>(self: Either<L, R>, predicate: (value: R) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	if self._isRight and predicate(self._right) then
		return true
	end

	return false
end

--[=[
	Returns true when the either is a `Left`, or a `Right` whose value passes the predicate.

	```lua
	local function isPositive(value: number)
		return value > 0
	end

	print(Either.right(5):ForAll(isPositive)) --> true
	print(Either.right(-5):ForAll(isPositive)) --> false
	print(Either.left("oops"):ForAll(isPositive)) --> true
	```

	@param predicate (value: R) -> boolean
	@return boolean
]=]
function Either.ForAll<L, R>(self: Either<L, R>, predicate: (value: R) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	if self._isRight and not predicate(self._right) then
		return false
	end

	return true
end

--[=[
	Turns a `Right` whose value fails the predicate into a `Left` holding `zero`. A `Right` whose
	value passes, and a `Left`, are returned unchanged.

	```lua
	local function isPositive(value: number)
		return value > 0
	end

	print(Either.right(5):FilterOrElse(isPositive, "not positive")) --> Right(5)
	print(Either.right(-5):FilterOrElse(isPositive, "not positive")) --> Left(not positive)
	print(Either.left("oops"):FilterOrElse(isPositive, "not positive")) --> Left(oops)
	```

	@param predicate (value: R) -> boolean
	@param zero L -- The value of the `Left` that a failing `Right` becomes
	@return Either<L, R>
]=]
function Either.FilterOrElse<L, R>(self: Either<L, R>, predicate: (value: R) -> boolean, zero: L): Either<L, R>
	assert(type(predicate) == "function", "Bad predicate")

	if not self._isRight or predicate(self._right) then
		return self
	end

	return Either.left(zero)
end

--[=[
	Returns a `Some` holding the value of a `Right`, and `None` for a `Left`. The value of the
	`Left` is dropped.

	```lua
	print(Either.right(5):ToOption()) --> Some(5)
	print(Either.left("oops"):ToOption()) --> None
	```

	@return Option<R>
]=]
function Either.ToOption<L, R>(self: Either<L, R>): Option.Option<R>
	if self._isRight then
		return Option.some(self._right)
	end

	return Option.none()
end

--[=[
	Returns the value held, whichever side it is on. This is useful once both sides have been
	brought to the same type.

	```lua
	print(Either.right(5):Merge()) --> 5
	print(Either.left("oops"):Merge()) --> oops
	```

	@return L | R
]=]
function Either.Merge<L, R>(self: Either<L, R>): L | R
	if self._isRight then
		return self._right
	end

	return self._left
end

--[=[
	Returns a view of the either whose methods work on the value of a `Left` instead of the value
	of a `Right`. This is Scala's `left`.

	```lua
	print(Either.left("oops"):Left():Map(string.upper)) --> Left(OOPS)
	print(Either.right(5):Left():Map(string.upper)) --> Right(5)
	```

	@return LeftProjection<L, R>
]=]
function Either.Left<L, R>(self: Either<L, R>): LeftProjection<L, R>
	return table.freeze(setmetatable({
		_either = self,
	}, LeftProjection))
end

function Either.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. Without this an either that holds NaN
	-- would not be equal to itself, which it is in Scala.
	if rawequal(self, other) then
		return true
	end

	if not Either.isEither(other) or self._isRight ~= other._isRight then
		return false
	end

	if self._isRight then
		return self._right == other._right
	end

	return self._left == other._left
end

function Either.__tostring(self: any): string
	if self._isRight then
		return string.format("Right(%s)", ScalaRunTime.stringOf(self._right))
	end

	return string.format("Left(%s)", ScalaRunTime.stringOf(self._left))
end

--[=[
	A view of an [Either] whose methods work on the value of a `Left`, where the methods of the
	either itself work on the value of a `Right`. This is Scala's `Either.LeftProjection`. A
	projection is what [Either.Left] returns, and that is the only way to get one.

	```lua
	local function explain(result: Either.Either<string, number>)
		return result:Left():Map(function(problem: string)
			return "Could not read the save: " .. problem
		end)
	end

	print(explain(Either.left("timeout"))) --> Left(Could not read the save: timeout)
	print(explain(Either.right(250))) --> Right(250)
	```

	Every method hands a `Right` back unchanged, or treats it as holding nothing. Projections are
	immutable, and two projections of equal eithers are equal.

	:::tip
	[Either.Swap] exchanges the sides of an either, which gives every method of [Either] on the
	value of a `Left`. A projection is the shorter way to map or read it.
	:::

	:::info
	Scala's `get` and `filter`, which Scala deprecated, are not ported: use
	[LeftProjection.GetOrElse] and [LeftProjection.FilterToOption]. In place of Scala's `toSeq` use
	`projection:ToOption():To(List)`.
	:::

	@class LeftProjection
]=]

--[=[
	Returns a `Left` holding the result of applying `f` to the value held when the either is a
	`Left`, and the either itself when it is a `Right`.

	```lua
	print(Either.left("oops"):Left():Map(string.upper)) --> Left(OOPS)
	print(Either.right(5):Left():Map(string.upper)) --> Right(5)
	```

	@within LeftProjection
	@param f (value: L) -> U
	@return Either<U, R>
]=]
function LeftProjection.Map<L, R, U>(self: LeftProjection<L, R>, f: (value: L) -> U): Either<U, R>
	assert(type(f) == "function", "Bad f")

	local either = self._either
	if either._isRight then
		return either :: any
	end

	return Either.left(f(either._left))
end

--[=[
	Returns the either that `f` makes of the value held when the either is a `Left`, and the either
	itself when it is a `Right`. Use it to recover from some failures.

	```lua
	local function useDefault(problem: string)
		if problem == "missing" then
			return Either.right(0)
		end

		return Either.left(problem)
	end

	print(Either.left("missing"):Left():FlatMap(useDefault)) --> Right(0)
	print(Either.left("corrupt"):Left():FlatMap(useDefault)) --> Left(corrupt)
	print(Either.right(5):Left():FlatMap(useDefault)) --> Right(5)
	```

	@within LeftProjection
	@param f (value: L) -> Either<U, R>
	@return Either<U, R>
]=]
function LeftProjection.FlatMap<L, R, U>(self: LeftProjection<L, R>, f: (value: L) -> Either<U, R>): Either<U, R>
	assert(type(f) == "function", "Bad f")

	local either = self._either
	if either._isRight then
		return either :: any
	end

	local result = f(either._left)
	assert(Either.isEither(result), "Bad f result")

	return result
end

--[=[
	Returns the value held when the either is a `Left`, and `default` when it is a `Right`.

	```lua
	print(Either.left("oops"):Left():GetOrElse("fine")) --> oops
	print(Either.right(5):Left():GetOrElse("fine")) --> fine
	```

	For a default that should only be computed when it is needed, use
	`either:Swap():GetOrElseLazy(default)`.

	@within LeftProjection
	@param default L
	@return L
]=]
function LeftProjection.GetOrElse<L, R>(self: LeftProjection<L, R>, default: L): L
	local either = self._either
	if either._isRight then
		return default
	end

	return either._left
end

--[=[
	Calls `f` with the value held when the either is a `Left`.

	```lua
	Either.left("oops"):Left():ForEach(warn) --> oops
	Either.right(5):Left():ForEach(warn) -- warns nothing
	```

	@within LeftProjection
	@param f (value: L) -> ()
]=]
function LeftProjection.ForEach<L, R>(self: LeftProjection<L, R>, f: (value: L) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local either = self._either
	if not either._isRight then
		f(either._left)
	end
end

--[=[
	Returns true when the either is a `Left` whose value passes the predicate. A `Right` gives
	false.

	```lua
	local function isTimeout(problem: string)
		return problem == "timeout"
	end

	print(Either.left("timeout"):Left():Exists(isTimeout)) --> true
	print(Either.left("denied"):Left():Exists(isTimeout)) --> false
	print(Either.right(5):Left():Exists(isTimeout)) --> false
	```

	@within LeftProjection
	@param predicate (value: L) -> boolean
	@return boolean
]=]
function LeftProjection.Exists<L, R>(self: LeftProjection<L, R>, predicate: (value: L) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local either = self._either
	if not either._isRight and predicate(either._left) then
		return true
	end

	return false
end

--[=[
	Returns true when the either is a `Right`, or a `Left` whose value passes the predicate.

	```lua
	local function isTimeout(problem: string)
		return problem == "timeout"
	end

	print(Either.left("timeout"):Left():ForAll(isTimeout)) --> true
	print(Either.left("denied"):Left():ForAll(isTimeout)) --> false
	print(Either.right(5):Left():ForAll(isTimeout)) --> true
	```

	@within LeftProjection
	@param predicate (value: L) -> boolean
	@return boolean
]=]
function LeftProjection.ForAll<L, R>(self: LeftProjection<L, R>, predicate: (value: L) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local either = self._either
	if not either._isRight and not predicate(either._left) then
		return false
	end

	return true
end

--[=[
	Returns a `Some` holding the value of a `Left`, and `None` for a `Right`. The value of the
	`Right` is dropped.

	```lua
	print(Either.left("oops"):Left():ToOption()) --> Some(oops)
	print(Either.right(5):Left():ToOption()) --> None
	```

	@within LeftProjection
	@return Option<L>
]=]
function LeftProjection.ToOption<L, R>(self: LeftProjection<L, R>): Option.Option<L>
	local either = self._either
	if either._isRight then
		return Option.none()
	end

	return Option.some(either._left)
end

--[=[
	Returns a `Some` holding the either itself when it is a `Left` whose value passes the predicate,
	and `None` otherwise, which includes every `Right`.

	```lua
	local function isTimeout(problem: string)
		return problem == "timeout"
	end

	print(Either.left("timeout"):Left():FilterToOption(isTimeout)) --> Some(Left(timeout))
	print(Either.left("denied"):Left():FilterToOption(isTimeout)) --> None
	print(Either.right(5):Left():FilterToOption(isTimeout)) --> None
	```

	@within LeftProjection
	@param predicate (value: L) -> boolean
	@return Option<Either<L, R>>
]=]
function LeftProjection.FilterToOption<L, R>(
	self: LeftProjection<L, R>,
	predicate: (value: L) -> boolean
): Option.Option<Either<L, R>>
	assert(type(predicate) == "function", "Bad predicate")

	local either = self._either
	if not either._isRight and predicate(either._left) then
		return Option.some(either)
	end

	return Option.none()
end

function LeftProjection.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too
	if rawequal(self, other) then
		return true
	end

	return getmetatable(other) == LeftProjection and self._either == other._either
end

function LeftProjection.__tostring(self: any): string
	return string.format("LeftProjection(%s)", ScalaRunTime.stringOf(self._either))
end

return Either
