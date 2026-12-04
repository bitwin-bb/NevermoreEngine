## ScalaReact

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

React children from Scala collections, and React hooks fed by For comprehensions

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/ReactScala">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/scala-react --save
```

## Usage

Scala values need nothing to be props or hook dependencies: `React.memo` and the dependency lists of the hooks compare with `==`, which compares case classes, options and collections by their contents.

`ReactScala.children` makes children from any collection, keyed so that React keeps each child's Instance while the collection changes:

```lua
local CaseClass = require("CaseClass")
local List = require("List")
local React = require("React")
local ReactScala = require("ReactScala")

local Item = CaseClass.define("Item", { "name", "count" })
local inventory = List.of(Item.new("Rope", 2), Item.new("Torch", 5))

React.createElement("Frame", {}, ReactScala.children(inventory, function(item)
	return item.name
end, function(item)
	return React.createElement("TextLabel", { Text = item.name .. " x" .. item.count })
end))
```

`ReactScala.useBinding` and `ReactScala.useObservable` are the hooks of `ReactRx` that also take an `ObservableMonad`, such as the result of a `For` comprehension over observables. Build the comprehension with `React.useMemo`, so the hook sees the same one in every render.
