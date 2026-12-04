--!strict
--[=[
	An optional value. An option is either `Some`, which holds a value, or `None`, which holds
	nothing. Use it in place of `nil` when the absence of a value should be handled explicitly and
	composed rather than checked by hand.

	https://www.scala-lang.org/api/current/scala/Option.html

	```lua
	local function findSpawn(player: Player): Option.Option<SpawnLocation>
		return Option.of(player.RespawnLocation)
	end

	local height = findSpawn(Players.LocalPlayer)
		:Map(function(spawn)
			return spawn.Position.Y
		end)
		:Filter(function(y)
			return y > 0
		end)
		:GetOrElse(0)

	print(height)
	```

	Options are immutable and compare by value, so `Option.some(1) == Option.some(1)`. Two options
	are equal when both are `None`, or both are a `Some` and their values are `==`. An option is
	also always equal to itself, even when it holds NaN, as it is in Scala.

	An option can be read with a generic `for` loop, which runs once for `Some` and never for
	`None`.

	```lua
	for _, value in Option.some(5) do
		print(value) --> 5
	end
	```

	:::info
	`Option.some(nil)` is a `Some` that holds `nil`, as `Some(null)` is in Scala. Use [Option.of]
	to turn a value that may be `nil` into an option.
	:::

	:::info
	Scala's `toRight` and `toLeft` build an [Either], which is built on top of this class. Use
	[Either.fromOption]. To turn an option into a collection use [Option.To].
	:::

	@class Option
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local PartialFunction = require("PartialFunction")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local Option = {}
Option.ClassName = "Option"
Option.__index = Option

export type Option<T> = typeof(setmetatable(
	{} :: {
		_defined: boolean,
		_value: T,
	},
	{} :: typeof({
		__index = Option,
		__iter = (nil :: any) :: (self: any) -> () -> (number?, any),
	})
))

local NONE: Option<any> = table.freeze(setmetatable({
	_defined = false,
	_value = nil :: any,
}, Option)) :: any

local FALLBACK = table.freeze({})

local function returnFallback(): any
	return FALLBACK
end

--[=[
	Constructs a `Some` holding the value.

	```lua
	print(Option.some(5)) --> Some(5)
	```

	@param value T
	@return Option<T>
]=]
function Option.some<T>(value: T): Option<T>
	return table.freeze(setmetatable({
		_defined = true,
		_value = value,
	}, Option)) :: any
end

--[=[
	Returns `None`, the option that holds nothing. Every call returns the same object.

	```lua
	print(Option.none()) --> None
	```

	@return Option<T>
]=]
function Option.none<T>(): Option<T>
	return NONE
end

--[=[
	Returns `None`. This is the same as [Option.none], and is what generic code that builds
	collections calls.

	@return Option<T>
]=]
function Option.empty<T>(): Option<T>
	return NONE
end

--[=[
	Constructs an option from a value that may be `nil`. Returns `None` for `nil` and a `Some`
	holding the value otherwise. This is Scala's `Option(value)`.

	```lua
	print(Option.of(workspace:FindFirstChild("Baseplate"))) --> Some(Baseplate)
	print(Option.of(nil)) --> None
	```

	@param value T?
	@return Option<T>
]=]
function Option.of<T>(value: T?): Option<T>
	if value == nil then
		return NONE
	end

	return Option.some(value :: any)
end

--[=[
	Returns a `Some` holding the result of `value` when the condition is true, and `None`
	otherwise. The value is only computed when the condition is true.

	```lua
	local function openChest()
		print("opening the chest")
		return "gold"
	end

	print(Option.when(false, openChest)) --> None
	print(Option.when(true, openChest))
	--> opening the chest
	--> Some(gold)
	```

	@param condition boolean
	@param value () -> T
	@return Option<T>
]=]
function Option.when<T>(condition: boolean, value: () -> T): Option<T>
	assert(type(value) == "function", "Bad value")

	if condition then
		return Option.some(value())
	end

	return NONE
end

--[=[
	Returns a `Some` holding the result of `value` when the condition is false, and `None`
	otherwise. The value is only computed when the condition is false.

	```lua
	local function rollReward()
		print("rolling a reward")
		return "sword"
	end

	print(Option.unless(true, rollReward)) --> None
	print(Option.unless(false, rollReward))
	--> rolling a reward
	--> Some(sword)
	```

	@param condition boolean
	@param value () -> T
	@return Option<T>
]=]
function Option.unless<T>(condition: boolean, value: () -> T): Option<T>
	return Option.when(not condition, value)
end

--[=[
	Returns whether a value is an option.

	@param value any
	@return boolean
]=]
function Option.isOption(value: any): boolean
	return DuckTypeUtils.isImplementation(Option, value)
end

--[=[
	Returns true when the option is `None`.

	@return boolean
]=]
function Option.IsEmpty<T>(self: Option<T>): boolean
	return not self._defined
end

--[=[
	Returns true when the option is a `Some`.

	@return boolean
]=]
function Option.IsDefined<T>(self: Option<T>): boolean
	return self._defined
end

--[=[
	Returns true when the option is a `Some`. This is the same as [Option.IsDefined].

	@return boolean
]=]
function Option.NonEmpty<T>(self: Option<T>): boolean
	return self._defined
end

--[=[
	Returns the number of values held, which is 1 for `Some` and 0 for `None`.

	@return number
]=]
function Option.Size<T>(self: Option<T>): number
	return if self._defined then 1 else 0
end

--[=[
	Returns the value held. Errors when the option is `None`.

	Prefer [Option.GetOrElse], [Option.Fold] or [Option.Map], which handle `None`.

	```lua
	print(Option.some(5):Get()) --> 5
	Option.none():Get() --> error
	```

	@return T
]=]
function Option.Get<T>(self: Option<T>): T
	if not self._defined then
		error("[Option.Get] - None has no value")
	end

	return self._value
end

--[=[
	Returns the value held, or `default` when the option is `None`.

	```lua
	print(Option.some(5):GetOrElse(0)) --> 5
	print(Option.none():GetOrElse(0)) --> 0
	```

	@param default T
	@return T
]=]
function Option.GetOrElse<T>(self: Option<T>, default: T): T
	if self._defined then
		return self._value
	end

	return default
end

--[=[
	Returns the value held, or the result of `default` when the option is `None`. The default is
	only computed when it is needed.

	```lua
	local function loadData()
		print("loading the data")
		return "loaded data"
	end

	print(Option.some("cached data"):GetOrElseLazy(loadData)) --> cached data
	print(Option.none():GetOrElseLazy(loadData))
	--> loading the data
	--> loaded data
	```

	@param default () -> T
	@return T
]=]
function Option.GetOrElseLazy<T>(self: Option<T>, default: () -> T): T
	assert(type(default) == "function", "Bad default")

	if self._defined then
		return self._value
	end

	return (default())
end

--[=[
	Returns the value held, or `nil` when the option is `None`. This is Scala's `orNull`.

	```lua
	print(Option.some(5):OrNil()) --> 5
	print(Option.none():OrNil()) --> nil
	```

	@return T?
]=]
function Option.OrNil<T>(self: Option<T>): T?
	if self._defined then
		return self._value
	end

	return nil
end

--[=[
	Returns this option when it is a `Some`, and `alternative` otherwise.

	```lua
	print(Option.none():OrElse(Option.some(1))) --> Some(1)
	```

	@param alternative Option<T>
	@return Option<T>
]=]
function Option.OrElse<T>(self: Option<T>, alternative: Option<T>): Option<T>
	assert(Option.isOption(alternative), "Bad alternative")

	if self._defined then
		return self
	end

	return alternative
end

--[=[
	Returns this option when it is a `Some`, and the result of `alternative` otherwise. The
	alternative is only computed when it is needed.

	```lua
	local function readDefault()
		print("reading the default")
		return Option.some("medium")
	end

	print(Option.some("high"):OrElseLazy(readDefault)) --> Some(high)
	print(Option.none():OrElseLazy(readDefault))
	--> reading the default
	--> Some(medium)
	```

	@param alternative () -> Option<T>
	@return Option<T>
]=]
function Option.OrElseLazy<T>(self: Option<T>, alternative: () -> Option<T>): Option<T>
	assert(type(alternative) == "function", "Bad alternative")

	if self._defined then
		return self
	end

	local result = alternative()
	assert(Option.isOption(result), "Bad alternative result")

	return result
end

--[=[
	Returns a `Some` holding the result of applying `f` to the value held, or `None` when the
	option is `None`.

	```lua
	print(Option.some(2):Map(function(value: number)
		return value * 10
	end)) --> Some(20)
	```

	@param f (value: T) -> U
	@return Option<U>
]=]
function Option.Map<T, U>(self: Option<T>, f: (value: T) -> U): Option<U>
	assert(type(f) == "function", "Bad f")

	if self._defined then
		return Option.some(f(self._value))
	end

	return NONE
end

--[=[
	Returns the option that `f` makes of the value held, or `None` when the option is `None`. Use
	it to chain steps that may each find nothing.

	```lua
	local humanoid = Option.of(player.Character):FlatMap(function(character)
		return Option.of(character:FindFirstChildOfClass("Humanoid"))
	end)

	print(humanoid)
	```

	@param f (value: T) -> Option<U>
	@return Option<U>
]=]
function Option.FlatMap<T, U>(self: Option<T>, f: (value: T) -> Option<U>): Option<U>
	assert(type(f) == "function", "Bad f")

	if self._defined then
		local result = f(self._value)
		assert(Option.isOption(result), "Bad f result")

		return result
	end

	return NONE
end

--[=[
	Removes one level of nesting from an option that holds an option.

	```lua
	print(Option.some(Option.some(1)):Flatten()) --> Some(1)
	print(Option.some(Option.none()):Flatten()) --> None
	```

	@return Option<T>
]=]
function Option.Flatten<T>(self: Option<Option<T>>): Option<T>
	if self._defined then
		local inner = self._value
		assert(Option.isOption(inner), "Bad nested option")

		return inner
	end

	return NONE
end

--[=[
	Returns this option when it is a `Some` whose value passes the predicate, and `None`
	otherwise.

	```lua
	print(Option.some(5):Filter(function(value)
		return value > 3
	end)) --> Some(5)
	```

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function Option.Filter<T>(self: Option<T>, predicate: (value: T) -> boolean): Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	if self._defined and predicate(self._value) then
		return self
	end

	return NONE
end

--[=[
	Returns this option when it is a `Some` whose value fails the predicate, and `None` otherwise.

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function Option.FilterNot<T>(self: Option<T>, predicate: (value: T) -> boolean): Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	if self._defined and not predicate(self._value) then
		return self
	end

	return NONE
end

--[=[
	The same as [Option.Filter]. This is what a guard in a [For] comprehension calls.

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function Option.WithFilter<T>(self: Option<T>, predicate: (value: T) -> boolean): Option<T>
	return Option.Filter(self, predicate)
end

--[=[
	Returns a `Some` holding the result of the partial function when the option is a `Some` whose
	value the partial function is defined for, and `None` otherwise.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(Option.some(8):Collect(half)) --> Some(4)
	print(Option.some(3):Collect(half)) --> None
	```

	@param partialFunction PartialFunction<T, U>
	@return Option<U>
]=]
function Option.Collect<T, U>(self: Option<T>, partialFunction: PartialFunction.PartialFunction<T, U>): Option<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	if self._defined then
		local result: any = partialFunction:ApplyOrElse(self._value, returnFallback)
		if result ~= FALLBACK then
			return Option.some(result)
		end
	end

	return NONE
end

--[=[
	Returns true when the option is a `Some` whose value equals `value`.

	```lua
	print(Option.some(5):Contains(5)) --> true
	```

	@param value T
	@return boolean
]=]
function Option.Contains<T>(self: Option<T>, value: T): boolean
	return self._defined and self._value == value
end

--[=[
	Returns true when the option is a `Some` whose value passes the predicate.

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function Option.Exists<T>(self: Option<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	if self._defined and predicate(self._value) then
		return true
	end

	return false
end

--[=[
	Returns true when the option is `None`, or a `Some` whose value passes the predicate.

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function Option.ForAll<T>(self: Option<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	if self._defined and not predicate(self._value) then
		return false
	end

	return true
end

--[=[
	Calls `f` with the value held when the option is a `Some`.

	```lua
	Option.of(player.Character):ForEach(function(character)
		character:PivotTo(spawnCFrame)
	end)
	```

	@param f (value: T) -> ()
]=]
function Option.ForEach<T>(self: Option<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	if self._defined then
		f(self._value)
	end
end

--[=[
	Returns the result of `ifEmpty` when the option is `None`, and the result of applying `f` to
	the value held otherwise.

	```lua
	local label = Option.some(3):Fold(function()
		return "nothing"
	end, function(count)
		return string.format("%d items", count)
	end)

	print(label) --> 3 items
	```

	@param ifEmpty () -> U
	@param f (value: T) -> U
	@return U
]=]
function Option.Fold<T, U>(self: Option<T>, ifEmpty: () -> U, f: (value: T) -> U): U
	assert(type(ifEmpty) == "function", "Bad ifEmpty")
	assert(type(f) == "function", "Bad f")

	if self._defined then
		return (f(self._value))
	end

	return (ifEmpty())
end

--[=[
	Returns a `Some` holding a [Tuple] of both values when this option and `other` are both
	`Some`, and `None` otherwise.

	```lua
	print(Option.some(1):Zip(Option.some("a"))) --> Some((1, a))
	```

	@param other Option<U>
	@return Option<Tuple<T, U>>
]=]
function Option.Zip<T, U>(self: Option<T>, other: Option<U>): Option<Tuple.Tuple<T, U>>
	assert(Option.isOption(other), "Bad other")

	if self._defined and other._defined then
		return Option.some(Tuple.new(self._value, other._value))
	end

	return NONE
end

--[=[
	Splits an option that holds a [Tuple] of two values into two options.

	```lua
	local number, letter = Option.some(Tuple.new(1, "a")):Unzip()

	print(number, letter) --> Some(1) Some(a)
	```

	@return Option<A>
	@return Option<B>
]=]
function Option.Unzip<A, B>(self: Option<Tuple.Tuple<A, B>>): (Option<A>, Option<B>)
	if self._defined then
		local pair: any = self._value
		assert(Tuple.isTuple(pair) and pair.n == 2, "Bad pair")

		return Option.some(pair[1]), Option.some(pair[2])
	end

	return NONE, NONE
end

--[=[
	Returns a new array holding the value when the option is a `Some`, and an empty array
	otherwise.

	@return { T }
]=]
function Option.ToArray<T>(self: Option<T>): { T }
	if self._defined then
		return { self._value }
	end

	return {}
end

--[=[
	Converts the option into a collection by handing it to the collection's `from`. This is
	Scala's `to`.

	```lua
	print(Option.some(1):To(List)) --> List(1)
	print(Option.none():To(List)) --> List()
	```

	@param factory { from: (source: Option<T>) -> C } -- A collection class, such as [List]
	@return C
]=]
function Option.To<T, C>(self: Option<T>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function Option.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. Without this an option that holds NaN
	-- would not be equal to itself, which it is in Scala.
	if rawequal(self, other) then
		return true
	end

	if not Option.isOption(other) or self._defined ~= other._defined then
		return false
	end

	return not self._defined or self._value == other._value
end

function Option.__tostring(self: any): string
	if not self._defined then
		return "None"
	end

	return string.format("Some(%s)", ScalaRunTime.stringOf(self._value))
end

function Option.__len(self: any): number
	return if self._defined then 1 else 0
end

function Option.__iter(self: any): () -> (number?, any)
	local done = not self._defined

	return function()
		if done then
			return nil, nil
		end

		done = true
		return 1, self._value
	end
end

return Option
