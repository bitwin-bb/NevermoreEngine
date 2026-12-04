--!strict
--[=[
	The entry point of the package. It holds every class of the package under one name except the
	internal [ScalaKeyIndex] and [ScalaRunTime], Scala's case constructors (`Some`, `None`, `Left`,
	`Right`, `Success`, `Failure` and `Nil`), and the functions that Scala keeps in `Predef`,
	`scala.Function`, `PartialFunction` and `scala.util.chaining` to make, combine and apply
	functions. A script that requires `Scala` alone can use every public class, and annotate with
	its types.

	https://www.scala-lang.org/api/current/scala/Predef$.html

	```lua
	local Loot = Scala.CaseClass.define("Loot", { "item", "count" })
	local prices = Scala.HashMap.of("Gem", 50, "Bone", 2)

	local function sell(bag: Scala.List<any>): Scala.Either<string, number>
		-- for { loot <- bag; price <- prices.get(loot.item) } yield price * loot.count
		local earnings = Scala.For.new()
			:Bind(bag)
			:Bind(function(loot)
				return prices:Get(loot.item)
			end)
			:Yield(function(loot, price: number)
				return price * loot.count
			end)

		if earnings:IsEmpty() then
			return Scala.Left("nothing to sell")
		end

		return Scala.Right(earnings:Sum())
	end

	local receipt = Scala.Match.cases({
		Scala.Match.case(Scala.Pattern.right(Scala.Pattern.var()), function(gold: number)
			return string.format("sold for %d gold", gold)
		end),
		Scala.Match.case(Scala.Pattern.left(Scala.Pattern.var()), function(reason: string)
			return "cannot sell: " .. reason
		end),
	})

	local bag = Scala.List.of(Loot.new("Gem", 2), Loot.new("Stick", 5), Loot.new("Bone", 10))
	print(receipt:Apply(sell(bag))) --> sold for 120 gold
	print(receipt:Apply(sell(Scala.Nil))) --> cannot sell: nothing to sell
	```

	The loot without a price is skipped: [HashMap.Get] gives `None` for it, and a comprehension over
	a [List] reads an option as a collection of zero or one value.

	Each part of Scala that this module ports, and where it is:

	| Scala | Here |
	| --- | --- |
	| `Some(value)`, `None` | `Scala.Some(value)`, `Scala.None` |
	| `Left(value)`, `Right(value)` | `Scala.Left(value)`, `Scala.Right(value)` |
	| `Success(value)`, `Failure(error)` | `Scala.Success(value)`, `Scala.Failure(err)` |
	| `Nil` | `Scala.Nil` |
	| `identity(x)`, `Function.const(x)` | [Scala.identity], [Scala.constant] |
	| `f andThen g`, `f compose g` | [Scala.andThen], [Scala.compose] |
	| `Function.chain(fs)` | [Scala.chain] |
	| `f.curried`, `Function.uncurried(f)` | [Scala.curried], [Scala.uncurried] |
	| `f.tupled`, `Function.untupled(f)` | [Scala.tupled], [Scala.untupled] |
	| `x.pipe(f)`, `x.tap(f)` | [Scala.pipe], [Scala.tap] |
	| `pf.lift`, `Function.unlift(f)` | [Scala.lift], [Scala.unlift] |
	| `PartialFunction.condOpt(x)(pf)` | [Scala.condOpt] |

	The types of the classes are exported under the names that the modules that define them use, so
	a script that requires only `Scala` can annotate with them. Each is the same type as the one of
	its module, so values typed either way mix freely:

	| Type | Same type as |
	| --- | --- |
	| `Scala.Option<T>` | `Option.Option<T>` |
	| `Scala.Either<L, R>` | `Either.Either<L, R>` |
	| `Scala.LeftProjection<L, R>` | `Either.LeftProjection<L, R>` |
	| `Scala.Try<T>` | `Try.Try<T>` |
	| `Scala.Lazy<T>` | `Lazy.Lazy<T>` |
	| `Scala.PartialFunction<A, B>` | `PartialFunction.PartialFunction<A, B>` |
	| `Scala.Ordering<T>` | `Ordering.Ordering<T>` |
	| `Scala.List<T>` | `List.List<T>` |
	| `Scala.LazyList<T>` | `LazyList.LazyList<T>` |
	| `Scala.IArray<T>` | `IArray.IArray<T>` |
	| `Scala.HashMap<K, V>` | `HashMap.HashMap<K, V>` |
	| `Scala.HashSet<T>` | `HashSet.HashSet<T>` |
	| `Scala.Range` | `Range.Range` |
	| `Scala.Companion<T, Fields...>` | `CaseClass.Companion<T, Fields...>` |
	| `Scala.Product` | `CaseClass.Product` |
	| `Scala.Instance` | `CaseClass.Instance` |
	| `Scala.Case` | `ScalaEnum.Case` |
	| `Scala.Enum<T>` | `ScalaEnum.Enum<T>` |
	| `Scala.Pattern` | `Pattern.Pattern` |
	| `Scala.MatchCase<U>` | `Match.MatchCase<U>` |
	| `Scala.For` | `For.For` |
	| `Scala.Tuple<T...>` | `Tuple.Tuple<T...>` |

	`Fields...` of `Scala.Companion` and `U` of `Scala.MatchCase` may be left out, as they may be in
	their own modules.

	:::info
	Every class is the module itself, the same table that requiring it by name returns. Two of them
	have another name here than in the package: `Scala.Enum` is [ScalaEnum], which is named so to
	stay clear of Roblox's `Enum` global, and `Scala.ArrayOps` is [ScalaArrayOps]. [ScalaKeyIndex]
	and [ScalaRunTime], which the classes use inside, are not here: require them by name.
	:::

	:::info
	The case constructors keep Scala's names, which makes them the one place where this package names
	functions in PascalCase, as `Blend.New` does. `Scala.None` and `Scala.Nil` are values, as they are
	in Scala, not functions: write `Scala.None`, not `Scala.None()`.
	:::

	:::info
	Scala's `pf.lift`, `Function.unlift` and `PartialFunction.condOpt` go between a partial function
	and an [Option]. They live here because they make or read an [Option], which is built on top of
	[PartialFunction]. The rest of Scala's `Predef`, such as `println`, `require`, `assert` and its
	implicit conversions, has a Luau counterpart or no use in Luau, and is not ported.
	:::

	:::tip
	Code that uses only one or two classes can require them directly, as in `require("Option")`.
	Requiring `Scala` loads every module of the package.
	:::

	:::warning
	A function that [Scala.andThen], [Scala.compose], [Scala.chain], [Scala.curried],
	[Scala.uncurried], [Scala.tupled] or [Scala.untupled] makes costs one more call each time it
	runs, on top of the functions it calls. [Scala.chain] also makes a small table for each function
	in the chain on every call, [Scala.curried] a table and a function for each argument, and
	[Scala.uncurried] and [Scala.untupled] one table per call. That is cheap, but a direct call is
	cheaper in the innermost loop of a hot path.
	:::

	@class Scala
]=]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Lazy = require("Lazy")
local LazyList = require("LazyList")
local List = require("List")
local Match = require("Match")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local Pattern = require("Pattern")
local Range = require("Range")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaEnum = require("ScalaEnum")
local Try = require("Try")
local Tuple = require("Tuple")
local Using = require("Using")

local FALLBACK = table.freeze({})

-- One argument that a curried function has collected, and the ones collected before it
type Argument = {
	value: any,
	previous: Argument?,
}

local function returnFallback(): any
	return FALLBACK
end

local function isArity(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

--[[
	A plain array of functions, read the way ScalaArrayOps reads an array: a table without a
	metatable whose positions hold functions up to its length, with no element after a hole. Keys
	that are not positions are ignored, and a table that has keys but a length of 0 is a dictionary.
]]
local function isArrayOfFunctions(value: any): boolean
	if type(value) ~= "table" or getmetatable(value) ~= nil then
		return false
	end

	local count = #value
	if count == 0 then
		return next(value) == nil
	end

	for index = 1, count do
		if type(value[index]) ~= "function" then
			return false
		end
	end

	if table.maxn(value) > count then
		for key in value do
			if type(key) == "number" and key > count and key % 1 == 0 then
				return false
			end
		end
	end

	return true
end

--[[
	Applies a partial function to a value in one step, as Scala's lift does: a Some of the result
	where it is defined, and None elsewhere.
]]
local function applyLifted<A, B>(partialFunction: PartialFunction.PartialFunction<A, B>, value: A): Option.Option<B>
	local result: any = partialFunction:ApplyOrElse(value, returnFallback)
	if rawequal(result, FALLBACK) then
		return Option.none()
	end

	return Option.some(result)
end

local Scala = {}

export type Option<T> = Option.Option<T>
export type Either<L, R> = Either.Either<L, R>
export type LeftProjection<L, R> = Either.LeftProjection<L, R>
export type Try<T> = Try.Try<T>
export type Lazy<T> = Lazy.Lazy<T>
export type PartialFunction<A, B> = PartialFunction.PartialFunction<A, B>
export type Ordering<T> = Ordering.Ordering<T>
export type List<T> = List.List<T>
export type LazyList<T> = LazyList.LazyList<T>
export type IArray<T> = IArray.IArray<T>
export type HashMap<K, V> = HashMap.HashMap<K, V>
export type HashSet<T> = HashSet.HashSet<T>
export type Range = Range.Range
export type Companion<T, Fields... = ...any> = CaseClass.Companion<T, Fields...>
export type Product = CaseClass.Product
export type Instance = CaseClass.Instance
export type Case = ScalaEnum.Case
export type Enum<T> = ScalaEnum.Enum<T>
export type Pattern = Pattern.Pattern
export type MatchCase<U = any> = Match.MatchCase<U>
export type For = For.For
export type Tuple<T...> = Tuple.Tuple<T...>

--[=[
	The [Option] class: a value that may be missing, either `Some(value)` or `None`.

	```lua
	print(Scala.Option.of(nil)) --> None
	print(rawequal(Scala.Option, Option)) --> true
	```

	@prop Option Option
	@readonly
	@within Scala
]=]
Scala.Option = Option

--[=[
	The [Either] class: one of two values, a `Left`, which usually describes what went wrong, or a
	`Right`, which usually holds a result.

	```lua
	print(Scala.Either.fromOption(Scala.Some(1), "missing")) --> Right(1)
	print(rawequal(Scala.Either, Either)) --> true
	```

	@prop Either Either
	@readonly
	@within Scala
]=]
Scala.Either = Either

--[=[
	The [Try] class: the outcome of code that may throw, either `Success(value)` or
	`Failure(error)`.

	```lua
	print(Scala.Try.fromEither(Scala.Left("broken"))) --> Failure(broken)
	print(rawequal(Scala.Try, Try)) --> true
	```

	@prop Try Try
	@readonly
	@within Scala
]=]
Scala.Try = Try

--[=[
	The [Lazy] class: a value that is computed the first time it is read, and then remembered.
	This is Scala's `lazy val`.

	```lua
	local answer = Scala.Lazy.new(function()
		print("computing")
		return 42
	end)

	print(answer:Get(), answer:Get())
	--> computing
	--> 42 42
	print(rawequal(Scala.Lazy, Lazy)) --> true
	```

	@prop Lazy Lazy
	@readonly
	@within Scala
]=]
Scala.Lazy = Lazy

--[=[
	The [PartialFunction] class: a function that is only defined for some of its inputs.

	```lua
	local root = Scala.PartialFunction.new(function(value: number)
		return value >= 0
	end, math.sqrt)

	print(root:IsDefinedAt(-4), root:Apply(16)) --> false 4
	print(rawequal(Scala.PartialFunction, PartialFunction)) --> true
	```

	@prop PartialFunction PartialFunction
	@readonly
	@within Scala
]=]
Scala.PartialFunction = PartialFunction

--[=[
	The [Ordering] class: a way to compare two values, which sorts collections and finds their
	smallest and largest elements.

	```lua
	print(Scala.Ordering.natural():Max(3, 7)) --> 7
	print(rawequal(Scala.Ordering, Ordering)) --> true
	```

	@prop Ordering Ordering
	@readonly
	@within Scala
]=]
Scala.Ordering = Ordering

--[=[
	The [Using] module: runs code with a resource and releases the resource afterwards, also when
	the code throws. This is Scala's `scala.util.Using`.

	```lua
	print(Scala.Using.resource(5, function(value: number)
		return value * 2
	end, function()
		print("released")
	end))
	--> released
	--> 10
	print(rawequal(Scala.Using, Using)) --> true
	```

	@prop Using Using
	@readonly
	@within Scala
]=]
Scala.Using = Using

--[=[
	The [List] class: an immutable linked list, which adds and removes its first element in
	constant time.

	```lua
	print(Scala.List.of(1, 2, 3):Reverse()) --> List(3, 2, 1)
	print(rawequal(Scala.List, List)) --> true
	```

	@prop List List
	@readonly
	@within Scala
]=]
Scala.List = List

--[=[
	The [LazyList] class: an immutable list whose elements are computed when they are first read,
	which can be infinite.

	```lua
	print(Scala.LazyList.from(1):Take(3):Force()) --> LazyList(1, 2, 3)
	print(rawequal(Scala.LazyList, LazyList)) --> true
	```

	@prop LazyList LazyList
	@readonly
	@within Scala
]=]
Scala.LazyList = LazyList

--[=[
	The [IArray] class: an immutable array, which reads any element in constant time.

	```lua
	print(Scala.IArray.of("a", "b", "c"):Apply(2)) --> b
	print(rawequal(Scala.IArray, IArray)) --> true
	```

	@prop IArray IArray
	@readonly
	@within Scala
]=]
Scala.IArray = IArray

--[=[
	The [HashMap] class: an immutable map from keys to values, which keeps the order in which the
	keys were added.

	```lua
	print(Scala.HashMap.of("gold", 10):Get("gold")) --> Some(10)
	print(rawequal(Scala.HashMap, HashMap)) --> true
	```

	@prop HashMap HashMap
	@readonly
	@within Scala
]=]
Scala.HashMap = HashMap

--[=[
	The [HashSet] class: an immutable set of distinct elements, which keeps the order in which they
	were added.

	```lua
	print(Scala.HashSet.of(1, 2, 2, 3)) --> HashSet(1, 2, 3)
	print(rawequal(Scala.HashSet, HashSet)) --> true
	```

	@prop HashSet HashSet
	@readonly
	@within Scala
]=]
Scala.HashSet = HashSet

--[=[
	The [Range] class: the whole numbers from a start to an end with a fixed step, which holds only
	its bounds.

	```lua
	print(Scala.Range.inclusive(1, 10):Sum()) --> 55
	print(rawequal(Scala.Range, Range)) --> true
	```

	@prop Range Range
	@readonly
	@within Scala
]=]
Scala.Range = Range

--[=[
	The [CaseClass] module: defines classes of immutable records that compare by value, which is
	Scala's `case class`.

	```lua
	local Point = Scala.CaseClass.define("Point", { "x", "y" })

	print(Point.new(1, 2), Point.new(1, 2) == Point.new(1, 2)) --> Point(1, 2) true
	print(rawequal(Scala.CaseClass, CaseClass)) --> true
	```

	@prop CaseClass CaseClass
	@readonly
	@within Scala
]=]
Scala.CaseClass = CaseClass

--[=[
	The [ScalaEnum] module, which defines enums: Scala's `enum`. It keeps Scala's name here, while
	the package calls it `ScalaEnum` to stay clear of Roblox's `Enum` global.

	```lua
	local Weather = Scala.Enum.define("Weather", { "Clear", "Rain", "Storm" })

	print(Weather.Rain, Weather.Rain:Ordinal()) --> Rain 2
	print(rawequal(Scala.Enum, ScalaEnum)) --> true
	```

	It takes the same arguments as [ScalaEnum.define], also class cases and singleton cases in one
	list.

	```lua
	local Shape = Scala.Enum.define("Shape", { { "Circle", "radius" }, { "Rectangle", "width", "height" }, "Empty" })

	print(Shape.Rectangle.new(2, 3), Shape.Empty:Ordinal()) --> Rectangle(2, 3) 3
	```

	@prop Enum ScalaEnum
	@readonly
	@within Scala
]=]
Scala.Enum = ScalaEnum

--[=[
	The [Pattern] class: the patterns of a match, which test the shape of a value and capture parts
	of it.

	```lua
	print(Scala.Pattern.some(Scala.Pattern.var()):Match(Scala.Some(5))) --> true 5
	print(rawequal(Scala.Pattern, Pattern)) --> true
	```

	@prop Pattern Pattern
	@readonly
	@within Scala
]=]
Scala.Pattern = Pattern

--[=[
	The [Match] module, which is Scala's `match`: it runs the first case whose [Pattern] fits a
	value.

	```lua
	print(Scala.Match.of(Scala.None, {
		Scala.Match.case(Scala.Pattern.none(), function()
			return "nothing"
		end),
	})) --> nothing
	print(rawequal(Scala.Match, Match)) --> true
	```

	@prop Match Match
	@readonly
	@within Scala
]=]
Scala.Match = Match

--[=[
	The [For] class, which is Scala's for comprehension: steps that each depend on the values of the
	steps before them.

	```lua
	print(Scala.For.new():Bind(Scala.Some(2)):Yield(function(value: number)
		return value * 10
	end)) --> Some(20)
	print(rawequal(Scala.For, For)) --> true
	```

	@prop For For
	@readonly
	@within Scala
]=]
Scala.For = For

--[=[
	Nevermore's [Tuple] class, which stands for Scala's tuples in this package: the pairs of
	[List.Zip], the entries of a [HashMap] and the pair of [Option.Zip] are tuples of two.

	```lua
	print(Scala.Tuple.new(1, "a") == Scala.Tuple.new(1, "a")) --> true
	print(rawequal(Scala.Tuple, Tuple)) --> true
	```

	@prop Tuple Tuple
	@readonly
	@within Scala
]=]
Scala.Tuple = Tuple

--[=[
	The [ScalaArrayOps] module: Scala's collection operations for plain Luau arrays, which is
	Scala's `ArrayOps`.

	```lua
	print(Scala.ArrayOps.mkString(Scala.ArrayOps.reverse({ 1, 2, 3 }), ", ")) --> 3, 2, 1
	print(rawequal(Scala.ArrayOps, ScalaArrayOps)) --> true
	```

	@prop ArrayOps ScalaArrayOps
	@readonly
	@within Scala
]=]
Scala.ArrayOps = ScalaArrayOps

--[=[
	Constructs a `Some` holding the value. This is [Option.some], so `Scala.Some(nil)` is a `Some`
	that holds `nil`, as `Some(null)` is in Scala. [Option.of] turns `nil` into `None`.

	```lua
	print(Scala.Some(5)) --> Some(5)
	print(Scala.Some(nil)) --> Some(nil)
	```

	@function Some
	@within Scala
	@param value T
	@return Option<T>
]=]
Scala.Some = Option.some

--[=[
	`None`, the option that holds nothing. It is the one object that [Option.none] returns.

	```lua
	local function findBoss(): Scala.Option<string>
		return Scala.None
	end

	print(findBoss()) --> None
	print(findBoss() == Scala.None) --> true
	print(rawequal(Scala.None, Option.none())) --> true
	```

	:::info
	A value cannot have the type of every option at once, so `Scala.None` is typed `any`. It fits
	wherever an option is expected, also in a local annotated as `Scala.Option<number>`, and the
	type checker does not check what is done with it directly. [Option.none] returns the same
	object typed as the option that the code around it expects.
	:::

	@prop None Option<T>
	@readonly
	@within Scala
]=]
Scala.None = Option.none() :: any

--[=[
	Constructs a `Left` holding the value. This is [Either.left].

	```lua
	print(Scala.Left("not found")) --> Left(not found)
	```

	@function Left
	@within Scala
	@param value L
	@return Either<L, R>
]=]
Scala.Left = Either.left

--[=[
	Constructs a `Right` holding the value. This is [Either.right].

	```lua
	print(Scala.Right(5)) --> Right(5)
	```

	@function Right
	@within Scala
	@param value R
	@return Either<L, R>
]=]
Scala.Right = Either.right

--[=[
	Constructs a `Success` holding the value. This is [Try.success].

	```lua
	print(Scala.Success(5)) --> Success(5)
	```

	@function Success
	@within Scala
	@param value T
	@return Try<T>
]=]
Scala.Success = Try.success

--[=[
	Constructs a `Failure` holding the error, without throwing it. This is [Try.failure].

	```lua
	print(Scala.Failure("out of stock")) --> Failure(out of stock)
	```

	@function Failure
	@within Scala
	@param err any -- The error, which is usually a string
	@return Try<T>
]=]
Scala.Failure = Try.failure

--[=[
	The empty [List], which is Scala's `Nil`. It is the one object that [List.empty] returns.

	```lua
	print(Scala.Nil) --> List()
	print(Scala.Nil:Prepended(1)) --> List(1)
	print(rawequal(Scala.Nil, List.empty())) --> true
	```

	:::info
	Like [Scala.None], `Scala.Nil` is typed `any`, so that it fits wherever a list of any element
	type is expected. [List.empty] returns the same object typed as the list that the code around
	it expects.
	:::

	@prop Nil List<T>
	@readonly
	@within Scala
]=]
Scala.Nil = List.empty() :: any

--[=[
	Returns its arguments unchanged: all of them, `nil` included. Use it where a function is
	expected and values should pass through as they are. This is Scala's `identity`.

	```lua
	print(Scala.identity(1, "a")) --> 1 a
	print(select("#", Scala.identity(nil, nil))) --> 2
	```

	@param ... T... -- The values to return
	@return T...
]=]
function Scala.identity<T...>(...: T...): T...
	return ...
end

--[=[
	Returns a function that ignores its arguments and always returns `value`. This is Scala's
	`Function.const`.

	```lua
	local alwaysZero = Scala.constant(0)

	print(alwaysZero(), alwaysZero("ignored", 5)) --> 0 0
	```

	@param value T
	@return (...any) -> T
]=]
function Scala.constant<T>(value: T): (...any) -> T
	return function(): T
		return value
	end
end

--[=[
	Returns a function that calls `f` with its arguments, then `g` with everything that `f`
	returned, and returns everything that `g` returns: `Scala.andThen(f, g)(x)` is `g(f(x))`. This
	is Scala's `f andThen g`.

	```lua
	local function addOne(value: number): number
		return value + 1
	end

	local function double(value: number): number
		return value * 2
	end

	print(Scala.andThen(addOne, double)(5)) --> 12

	local function divide(dividend: number, divisor: number): (number, number)
		return dividend // divisor, dividend % divisor
	end

	local function describe(quotient: number, remainder: number): string
		return string.format("%d remainder %d", quotient, remainder)
	end

	print(Scala.andThen(divide, describe)(7, 2)) --> 3 remainder 1
	```

	@param f (A...) -> B... -- Called first, with the arguments
	@param g (B...) -> C... -- Called second, with what `f` returned
	@return (A...) -> C...
]=]
function Scala.andThen<A..., B..., C...>(f: (A...) -> B..., g: (B...) -> C...): (A...) -> C...
	assert(type(f) == "function", "Bad f")
	assert(type(g) == "function", "Bad g")

	return function(...: A...): C...
		return g(f(...))
	end
end

--[=[
	Returns a function that calls `g` with its arguments, then `f` with everything that `g`
	returned, and returns everything that `f` returns: `Scala.compose(f, g)(x)` is `f(g(x))`. This
	is Scala's `f compose g`. [Scala.andThen] takes the same functions in the order in which they
	run.

	```lua
	local function addOne(value: number): number
		return value + 1
	end

	local function double(value: number): number
		return value * 2
	end

	print(Scala.compose(addOne, double)(5)) --> 11
	```

	@param f (B...) -> C... -- Called second, with what `g` returned
	@param g (A...) -> B... -- Called first, with the arguments
	@return (A...) -> C...
]=]
function Scala.compose<A..., B..., C...>(f: (B...) -> C..., g: (A...) -> B...): (A...) -> C...
	assert(type(f) == "function", "Bad f")
	assert(type(g) == "function", "Bad g")

	return function(...: A...): C...
		return f(g(...))
	end
end

--[=[
	Returns a function that passes a value through the functions of an array, from the first to the
	last: the first function receives the arguments, each next one receives everything that the one
	before it returned, and everything that the last one returns is returned. An empty array gives
	a function that returns its arguments, as [Scala.identity] does. This is Scala's
	`Function.chain`.

	```lua
	local function addOne(value: number): number
		return value + 1
	end

	local function double(value: number): number
		return value * 2
	end

	print(Scala.chain({ addOne, double, addOne })(5)) --> 13
	print(Scala.chain({})(5)) --> 5
	```

	The array is read when `chain` is called, so changing it afterwards does not change the
	function. It has to be a plain array, read as [ScalaArrayOps] reads one, that holds only
	functions. Anything else is `Bad functions`, such as a collection (convert it with its `ToArray`
	first), a dictionary or an array with a hole. Keys that are not positions are ignored.

	@param functions { (value: T) -> T }
	@return (value: T) -> T
]=]
function Scala.chain<T>(functions: { (value: T) -> T }): (value: T) -> T
	assert(isArrayOfFunctions(functions), "Bad functions")

	local count = #functions
	local chained = table.move(functions, 1, count, 1, table.create(count))

	return function(...: any): ...any
		local results = table.pack(...)
		for index = 1, count do
			results = table.pack(chained[index](table.unpack(results, 1, results.n)))
		end

		return table.unpack(results, 1, results.n)
	end
end

--[=[
	Turns a function of `arity` arguments into a chain of functions of one argument each:
	`Scala.curried(f, 3)(a)(b)(c)` is `f(a, b, c)`. Each function of the chain takes the first
	argument it is given, and a missing one counts as `nil`. The last one calls `f` and returns
	everything that `f` returns. This is Scala's `curried`.

	Every function of the chain can be called again with another argument, and the calls do not
	affect each other, so a partly applied function can be kept and reused.

	```lua
	local function damage(base: number, multiplier: number, armor: number): number
		return base * multiplier - armor
	end

	local sword = Scala.curried(damage, 3)(10)
	local criticalSword = sword(3)

	print(criticalSword(5), criticalSword(12), sword(1)(5)) --> 25 18 5
	```

	A Luau function can be called with any number of arguments, whatever parameters it declares, so
	`arity` says how many to collect before `f` is called. It has to be a whole number of at least 1.

	@param f (...any) -> ...any
	@param arity number -- How many arguments to collect before `f` is called
	@return (value: any) -> ...any
]=]
function Scala.curried(f: (...any) -> ...any, arity: number): (value: any) -> ...any
	assert(type(f) == "function", "Bad f")
	assert(isArity(arity), "Bad arity")

	local function collect(previous: Argument?, count: number): (value: any) -> ...any
		return function(value: any): ...any
			local argument: Argument = {
				value = value,
				previous = previous,
			}

			if count + 1 < arity then
				return collect(argument, count + 1)
			end

			local arguments = table.create(arity)
			local current: Argument? = argument
			for index = arity, 1, -1 do
				local collected = current :: Argument
				arguments[index] = collected.value
				current = collected.previous
			end

			return f(table.unpack(arguments, 1, arity))
		end
	end

	return collect(nil, 0)
end

--[=[
	Turns a chain of functions of one argument each into one function of `arity` arguments, which is
	the inverse of [Scala.curried]: `Scala.uncurried(f, 3)(a, b, c)` is `f(a)(b)(c)`. It returns
	everything that the last call returns. Arguments after the first `arity` are ignored, and missing
	ones are `nil`. This is Scala's `Function.uncurried`.

	```lua
	local function add(a: number)
		return function(b: number)
			return a + b
		end
	end

	print(Scala.uncurried(add, 2)(1, 2)) --> 3
	```

	Errors with `Bad f result` when a function of the chain returns something other than a function
	before `arity` arguments are used. `arity` has to be a whole number of at least 1.

	@param f (value: any) -> ...any
	@param arity number -- How many arguments the result takes
	@return (...any) -> ...any
]=]
function Scala.uncurried(f: (value: any) -> ...any, arity: number): (...any) -> ...any
	assert(type(f) == "function", "Bad f")
	assert(isArity(arity), "Bad arity")

	return function(...: any): ...any
		local arguments = table.pack(...)
		local current: any = f
		for index = 1, arity - 1 do
			current = current(arguments[index])
			assert(type(current) == "function", "Bad f result")
		end

		return current(arguments[arity])
	end
end

--[=[
	Turns a function of several arguments into a function of one [Tuple], whose fields it passes as
	the arguments. It returns everything that `f` returns. This is Scala's `tupled`.

	```lua
	local function area(width: number, height: number): number
		return width * height
	end

	print(Scala.tupled(area)(Scala.Tuple.new(3, 4))) --> 12
	```

	The function that this returns errors with `Bad tuple` when it is called with anything other
	than a [Tuple].

	@param f (A...) -> R...
	@return (tuple: Tuple<A...>) -> R...
]=]
function Scala.tupled<A..., R...>(f: (A...) -> R...): (tuple: Tuple.Tuple<A...>) -> R...
	assert(type(f) == "function", "Bad f")

	return function(tuple: Tuple.Tuple<A...>): R...
		assert(Tuple.isTuple(tuple), "Bad tuple")

		return f(tuple:Unpack())
	end
end

--[=[
	Turns a function of one [Tuple] into a function of several arguments, which it packs into a
	tuple, `nil` arguments included. It returns everything that `f` returns. This is the inverse of
	[Scala.tupled], and Scala's `Function.untupled`.

	```lua
	local function count(tuple: Scala.Tuple<...any>): number
		return tuple.n
	end

	print(Scala.untupled(count)(1, nil, 3)) --> 3
	```

	@param f (tuple: Tuple<A...>) -> R...
	@return (A...) -> R...
]=]
function Scala.untupled<A..., R...>(f: (tuple: Tuple.Tuple<A...>) -> R...): (A...) -> R...
	assert(type(f) == "function", "Bad f")

	return function(...: A...): R...
		return f(Tuple.new(...))
	end
end

--[=[
	Calls `f` with the value and returns everything that `f` returns. `Scala.pipe(value, f)` is
	`f(value)`, written in the order in which it happens. This is Scala's `value.pipe(f)`, from
	`scala.util.chaining`.

	```lua
	print(Scala.pipe(5, function(value: number)
		return value * 2
	end)) --> 10
	```

	@param value T
	@param f (value: T) -> R...
	@return R...
]=]
function Scala.pipe<T, R...>(value: T, f: (value: T) -> R...): R...
	assert(type(f) == "function", "Bad f")

	return f(value)
end

--[=[
	Calls `f` with the value for what it does, and returns the value. Use it to look at a value in
	the middle of an expression, such as to log it. This is Scala's `value.tap(f)`, from
	`scala.util.chaining`.

	```lua
	print(Scala.tap(5, function(value: number)
		print("got", value)
	end))
	--> got 5
	--> 5
	```

	@param value T
	@param f (value: T) -> ()
	@return T
]=]
function Scala.tap<T>(value: T, f: (value: T) -> ()): T
	assert(type(f) == "function", "Bad f")

	f(value)
	return value
end

--[=[
	Turns a partial function into a function that returns an [Option]: `Some(result)` for a value
	that the partial function is defined for, and `None` for any other value. The partial function
	decides and applies in one step (see [PartialFunction.ApplyOrElse]), so it is evaluated once
	for each call. This is Scala's `pf.lift`.

	```lua
	local half = Scala.PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	local halfIfEven = Scala.lift(half)

	print(halfIfEven(8), halfIfEven(3)) --> Some(4) None
	```

	@param partialFunction PartialFunction<A, B>
	@return (value: A) -> Option<B>
]=]
function Scala.lift<A, B>(partialFunction: PartialFunction.PartialFunction<A, B>): (value: A) -> Option.Option<B>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return function(value: A): Option.Option<B>
		return applyLifted(partialFunction, value)
	end
end

--[=[
	Turns a function that returns an [Option] into a [PartialFunction], which is the inverse of
	[Scala.lift]. The partial function is defined for a value when `f` returns a `Some` for it, and
	gives the value of that `Some`. `f` is called once for each `Apply`, `ApplyOrElse` or
	`IsDefinedAt`. This is Scala's `Function.unlift`.

	```lua
	local function parse(text: string): Scala.Option<number>
		return Scala.Option.of(tonumber(text))
	end

	local asNumber = Scala.unlift(parse)

	print(asNumber:IsDefinedAt("12"), asNumber:IsDefinedAt("twelve")) --> true false
	print(Scala.List.of("1", "two", "3"):Collect(asNumber)) --> List(1, 3)
	```

	The partial function errors with `Bad f result` when `f` returns something other than an
	[Option].

	@param f (value: A) -> Option<B>
	@return PartialFunction<A, B>
]=]
function Scala.unlift<A, B>(f: (value: A) -> Option.Option<B>): PartialFunction.PartialFunction<A, B>
	assert(type(f) == "function", "Bad f")

	local function evaluate(value: A): Option.Option<B>
		local result = f(value)
		assert(Option.isOption(result), "Bad f result")

		return result
	end

	return PartialFunction.new(function(value: A): boolean
		return evaluate(value):IsDefined()
	end, function(value: A): B
		return evaluate(value):Get()
	end, function(value: A, default: (value: A) -> B): B
		local result = evaluate(value)
		if result:IsDefined() then
			return result:Get()
		end

		return (default(value))
	end)
end

--[=[
	Applies a partial function to a value: returns `Some(result)` when the partial function is
	defined for the value, and `None` otherwise. It is `Scala.lift(partialFunction)(value)`, and
	Scala's `PartialFunction.condOpt`.

	```lua
	local half = Scala.PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(Scala.condOpt(8, half), Scala.condOpt(3, half)) --> Some(4) None
	```

	@param value A
	@param partialFunction PartialFunction<A, B>
	@return Option<B>
]=]
function Scala.condOpt<A, B>(value: A, partialFunction: PartialFunction.PartialFunction<A, B>): Option.Option<B>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	return applyLifted(partialFunction, value)
end

return Scala
