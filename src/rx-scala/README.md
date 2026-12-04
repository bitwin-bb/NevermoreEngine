## RxScala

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

Bridges Scala types and collections with Rx observables

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/RxScalaUtils">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/rx-scala --save
```

## Usage

`ObservableMonad` wraps an observable so that it can be a generator of a `For` comprehension, in place of nested `Rx.switchMap` calls:

```lua
local For = require("For")
local ObservableMonad = require("ObservableMonad")
local Rx = require("Rx")

local weapons = ObservableMonad.new(Rx.of("Pistol", "Rifle"))

local function observeAmmo(weapon: string)
	return ObservableMonad.new(Rx.of(if weapon == "Pistol" then 12 else 30))
end

-- for { weapon <- weapons; ammo <- observeAmmo(weapon) } yield s"$weapon: $ammo"
local labels = For.new()
	:Bind(weapons)
	:Bind(observeAmmo)
	:Yield(function(weapon: string, ammo: number)
		return string.format("%s: %d", weapon, ammo)
	end)

labels:Subscribe(print)
--> Pistol: 12
--> Rifle: 30
```

Each step subscribes to nothing until the result is subscribed to. By default the observables a generator makes are combined with `Rx.switchMap`, so only the one made for the newest value is followed. Pass `Rx.flatMap` as the second argument of `ObservableMonad.new` to follow all of them.

`RxScalaUtils` makes observables of options, eithers, tries and collections, and has operators for `:Pipe({ ... })` that convert values to and from them:

```lua
local RxScalaUtils = require("RxScalaUtils")

local saves = Rx.of(Try.success(12), Try.failure("timed out"), Try.success(30))
saves:Pipe({
	RxScalaUtils.flattenTry(),
}):Subscribe(print, function(err)
	print("failed:", err)
end)
--> 12
--> failed: timed out

Rx.of(3, 8, 3, 12):Pipe({
	RxScalaUtils.to(HashSet),
}):Subscribe(print)
--> HashSet(3, 8, 12)

Rx.of(Either.right(5), Either.left("missed"), Either.right(7)):Pipe({
	RxScalaUtils.matching({
		Match.case(Pattern.right(Pattern.var()), function(damage: number)
			return "hit for " .. damage
		end),
	}),
}):Subscribe(print)
--> hit for 5
--> hit for 7

RxScalaUtils.fromOption(Option.none()):Pipe({
	RxScalaUtils.headOption(),
}):Subscribe(print)
--> None
```

`For:ForEach`, a comprehension without `yield`, calls `ObservableMonad:ForEach`. It subscribes at once and returns the subscription, which you have to clean up, as with any `Subscribe`. The subscription owns what the function returns: a subscription, a function, an `Instance` or anything else a `Maid` can clean up is cleaned up when the next value arrives and when the subscription is cleaned up. That is why a comprehension without `yield` over several observables leaves nothing subscribed once its subscription is destroyed. Return nothing unless the subscription should own the result.

```lua
local subscription = ObservableMonad.new(Rx.of("Sword", "Bow")):ForEach(function(weapon: string)
	print("equip", weapon)
	return function()
		print("unequip", weapon)
	end
end)
--> equip Sword
--> unequip Sword
--> equip Bow

subscription:Destroy() --> unequip Bow
```

In a game, give the subscription to the maid of the object that owns it:

```lua
maid:GiveTask(For.new()
	:Bind(ObservableMonad.new(Rx.fromSignal(player.CharacterAdded)))
	:Bind(function(character: Model)
		return ObservableMonad.new(Rx.fromSignal(character.ChildAdded))
	end)
	:ForEach(function(_character, child: Instance)
		print(child.Name)
	end))
```

When `ObservableMonad.new` is given `Rx.flatMap` instead of the default, what the function returns is kept until the subscription is cleaned up. A failure of the observable ends the subscription without a report; to see failures, use `Yield` and subscribe with a fail callback.
