## LuauPolyfill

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

JavaScript standard library for Luau (Array, Object, Map, Set, Promise, Symbol, timers and more), forked from jsdotlua's luau-polyfill

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/LuauPolyfill">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/luau-polyfill --save
```

Forked from [luau-polyfill](https://github.com/jsdotlua/luau-polyfill) 1.2.7, [symbol-luau](https://github.com/Roblox/symbol-luau) 1.0.1 and [roblox-lua-promise](https://github.com/jsdotlua/roblox-lua-promise) 3.5.0. Its code is unchanged except for comments (a docs header, and upstream doc comments made plain so they stay off the Nevermore docs site) and how the modules find each other: they load through the Nevermore loader. Each library is a module of its own, named so that it does not collide with a Nevermore module:

| Module | Upstream package |
| --- | --- |
| `LuauPolyfill` | `@jsdotlua/luau-polyfill` |
| `JsBoolean` | `@jsdotlua/boolean` |
| `JsCollections` | `@jsdotlua/collections` |
| `JsConsole` | `@jsdotlua/console` |
| `JsES7Types` | `@jsdotlua/es7-types` |
| `JsInstanceOf` | `@jsdotlua/instance-of` |
| `JsMath` | `@jsdotlua/math` |
| `JsNumber` | `@jsdotlua/number` |
| `JsPromise` | `@jsdotlua/promise` |
| `JsString` | `@jsdotlua/string` |
| `JsSymbol` | `symbol-luau` |
| `JsTimers` | `@jsdotlua/timers` |

## Usage

```lua
local LuauPolyfill = require("LuauPolyfill")

local Array = LuauPolyfill.Array
local Object = LuauPolyfill.Object

local doubled = Array.map({ 1, 2, 3 }, function(value)
	return value * 2
end) --> { 2, 4, 6 }

local merged = Object.assign({}, { a = 1 }, { b = 2 }) --> { a = 1, b = 2 }
```
