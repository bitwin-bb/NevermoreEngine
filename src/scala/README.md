## Scala

<div align="center">
  <a href="http://quenty.github.io/NevermoreEngine/">
    <img src="https://github.com/Quenty/NevermoreEngine/actions/workflows/docs.yml/badge.svg" alt="Documentation status" />
  </a>
  <a href="https://discord.gg/mhtGUS8">
    <img src="https://img.shields.io/discord/385151591524597761?color=5865F2&label=discord&logo=discord&logoColor=white" alt="Discord" />
  </a>
  <a href="https://github.com/Quenty/NevermoreEngine/actions">
    <img src="https://github.com/Quenty/NevermoreEngine/actions/workflows/build.yml/badge.svg" alt="Build and release status" />
  </a>
</div>

Scala 3 concepts for Roblox: Option, Either, Try, immutable collections, pattern matching, case classes, enums and for comprehensions

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/Scala">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/scala --save
```

## Usage

Every class is its own module. Require the ones you use by name:

```lua
local Option = require("Option")

local nickname = Option.of(nil)
print(nickname:GetOrElse("Guest")) --> Guest
print(Option.some("ada"):Map(string.upper)) --> Some(ADA)
```

An `Option` holds a value that may be missing, an `Either` a result or the reason there is none, and a `Try` a result or the error that code threw. Each is a value that can be passed on and transformed:

```lua
local function parseAmount(text: string): Either.Either<string, number>
	local amount = tonumber(text)
	if amount == nil then
		return Either.left(text .. " is not a number")
	end

	return Either.right(amount)
end

print(parseAmount("250")) --> Right(250)
print(parseAmount("lots")) --> Left(lots is not a number)

local function readCoins(save: { coins: number? }): number
	return save.coins or error("the save has no coins", 0)
end

print(Try.of(function()
	return readCoins({ coins = 40 })
end)) --> Success(40)

local loaded = Try.of(function()
	return readCoins({})
end)
print(loaded) --> Failure(the save has no coins)
print(loaded:GetOrElse(0)) --> 0
```

A case class is an immutable record that compares by value. `Match` takes a value apart by its shape:

```lua
local Point = CaseClass.define("Point", { "x", "y" })

local point = Point.new(1, 2)
print(point, point == Point.new(1, 2)) --> Point(1, 2) true
print(point:Copy({ y = 5 })) --> Point(1, 5)

local describePoint = Match.cases({
	Match.case(Pattern.caseClass(Point, 0, 0), function()
		return "origin"
	end),
	Match.case(Pattern.caseClass(Point, 0, Pattern.var()), function(y: number)
		return "on the y axis at " .. y
	end),
	Match.case(Pattern.caseClass(Point, Pattern.var(), Pattern.var()), function(x: number, y: number)
		return string.format("at %d, %d", x, y)
	end),
})

print(describePoint:Apply(Point.new(0, 7))) --> on the y axis at 7
print(describePoint:Apply(point)) --> at 1, 2
```

Collections are immutable, and every step returns a new one. (The cast gives the case class a type that strict mode can check; see the `CaseClass` docs.)

```lua
type Kill = CaseClass.Instance & { player: string, points: number }
local Kill = CaseClass.define("Kill", { "player", "points" }) :: CaseClass.Companion<Kill, (string, number)>

local kills = List.of(Kill.new("Ada", 10), Kill.new("Bo", 5), Kill.new("Ada", 7), Kill.new("Cy", 12))

local totals = kills:GroupMapReduce(function(kill: Kill)
	return kill.player
end, function(kill: Kill)
	return kill.points
end, function(a: number, b: number)
	return a + b
end)
print(totals) --> HashMap(Ada -> 17, Bo -> 5, Cy -> 12)

local leaders = totals
	:To(List)
	:SortBy(function(entry)
		return -entry[2]
	end)
	:Take(2)
	:Map(function(entry)
		return entry[1]
	end)
print(leaders:MkString(", ")) --> Ada, Cy
```

`For` writes nested `FlatMap` and `Map` calls as one flat comprehension. It works on options, tries, eithers, every collection, and any class of your own that has those methods:

```lua
local prices = HashMap.of("Gem", 50, "Bone", 2)

-- for { price <- prices.get(item); count <- text.toIntOption if count > 0 } yield price * count
local function cost(item: string, text: string): Option.Option<number>
	return For.new()
		:Bind(prices:Get(item))
		:Bind(function()
			return Option.of(tonumber(text))
		end)
		:If(function(_price, count: number)
			return count > 0
		end)
		:Yield(function(price: number, count: number)
			return price * count
		end)
end

print(cost("Gem", "3")) --> Some(150)
print(cost("Gem", "-1")) --> None
print(cost("Stick", "3")) --> None
```

A `LazyList` computes its elements when they are first read, so it can go on forever:

```lua
local waveHealth = LazyList.iterate(100, function(health: number)
	return math.floor(health * 1.25)
end)

print(waveHealth:Take(5):MkString(", ")) --> 100, 125, 156, 195, 243
print(waveHealth) --> LazyList(100, 125, 156, 195, 243, <not computed>)
```

`require("Scala")` gives every public class of the package under one name (all but the internal `ScalaKeyIndex` and `ScalaRunTime`), with Scala's case constructors (`Some`, `None`, `Left`, `Right`, `Success`, `Failure`, `Nil`), functions from `Predef` and `scala.Function` such as `identity`, `andThen` and `curried`, and every type for annotations. Requiring it loads every module of the package, where `require("Option")` loads only `Option` and the few modules it is built on. That cost is paid once, the first time it is required: the classes are the same tables either way, so calls cost the same.

```lua
local Scala = require("Scala")

print(Scala.Some(5), Scala.Left("missing"), Scala.Nil) --> Some(5) Left(missing) List()
print(rawequal(Scala.List, require("List"))) --> true
```

## Differences from Scala

The vocabulary and the behaviour are Scala's. These are the differences a Scala user has to know.

* **Indexes start at 1.** `list:Apply(1)` is the first element, `ZipWithIndex` and enum ordinals count from 1, and `Slice(from, to)` includes both ends, as `string.sub` does. A search that finds nothing returns `nil`, not `-1`.
* **Collections never hold `nil`.** A `nil` element, key or value is an error. `Option`, `Either`, `Try` and `Lazy` may hold `nil`: `Option.some(nil)` is `Some(nil)`, and `Option.of(nil)` is `None`.
* **Equality is `==`.** Every value class defines `__eq`, and lookups, sets, map keys and pattern literals all use `==`. Values of two different classes are never equal, so a `List` is never `==` to an `IArray`. NaN is not equal to NaN, but a value is always equal to itself, as in Scala; sets and maps refuse NaN.
* **Methods are PascalCase, with Scala's names**: `map` is `Map`, `foldLeft` is `FoldLeft`, and Scala's operators have names (`++` is `Concat`, `:+` is `Appended`, `list(i)` is `Apply(i)`, `head :: tail` is `List.cons(head, tail)`). Constructors and static functions are lowerCamel (`Option.some`, `List.of`, `Range.inclusive`). The case constructors of the `Scala` module (`Scala.Some`, `Scala.Left`, ...) are the one exception and keep Scala's names.
* **Arguments by name are functions.** `Option.when`, `Either.cond` and `Try.of` take a function. `GetOrElse(default)` takes a value, which is always computed; `GetOrElseLazy(function() ... end)` computes it only when it is needed.
* **No implicit conversions.** Convert explicitly: `list:To(HashSet)`, `IArray.from(list)`, `Either.fromOption(option, left)`. A plain Luau array becomes a collection with `List.from(array)`.
* **Types are checked by Luau's old type solver**, which cannot see the fields of a case class or the cases of an enum defined while the game runs: `ScalaEnum.define` returns `any`, and `CaseClass.define` a companion whose instances are `any`, until you cast them to a type you describe. Annotate the parameters of a callback that does arithmetic, as in `function(value: number)`. Pattern matching is checked when it runs, not when it is compiled: a value that no case matches is an error then.

## Working on this package

Read this before changing the package:

- [`docs/design.md`](docs/design.md) — why the modules follow the same rules (1-based indexes, no
  `nil` in collections, `==` equality, one rendering rule), their dependency order, and how they
  are typed and tested.
