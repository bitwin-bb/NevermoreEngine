## ScalaRoact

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

Roact children from Scala collections, and Roact bindings fed by For comprehensions

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/RoactScala">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/scala-roact --save
```

## Usage

Scala values need nothing to be props: `PureComponent` compares props with `~=`, which compares case classes, options and collections by their contents, so a component given an equal value again is not rendered again.

`RoactScala.children` makes children from any collection, keyed so that Roact keeps each child's Instance while the collection changes:

```lua
local CaseClass = require("CaseClass")
local List = require("List")
local Roact = require("Roact")
local RoactScala = require("RoactScala")

local Item = CaseClass.define("Item", { "name", "count" })
local inventory = List.of(Item.new("Rope", 2), Item.new("Torch", 5))

Roact.createElement("Frame", {}, RoactScala.children(inventory, function(item)
	return item.name
end, function(item)
	return Roact.createElement("TextLabel", { Text = item.name .. " x" .. item.count })
end))
```

`RoactScala.binding` is `RoactRx.binding` that also takes an `ObservableMonad`, such as the result of a `For` comprehension over observables.
