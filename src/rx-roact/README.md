## RxRoact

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

Feeds Rx observables into Roact bindings and props, and mounts Roact trees as observables

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/RoactRx">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/rx-roact --save
```

## Usage

State stays in observables. A component turns the observables it draws into bindings, which write their property on every emission without rendering the component again:

```lua
local Maid = require("Maid")
local Roact = require("Roact")
local RoactRx = require("RoactRx")
local Rx = require("Rx")

local HealthLabel = Roact.Component:extend("HealthLabel")

function HealthLabel:init()
	self.maid = Maid.new()
	self.text = RoactRx.binding(self.maid, self.props.Health:Pipe({
		Rx.map(function(health: number)
			return "HP " .. health
		end),
	}), "")
end

function HealthLabel:render()
	return Roact.createElement("TextLabel", { Text = self.text })
end

function HealthLabel:willUnmount()
	self.maid:DoCleaning()
end
```

`RoactRx.observeProp` follows a prop that may be a value or an observable across re-renders, and `RoactRx.mount` keeps a tree mounted for as long as its observable is subscribed:

```lua
maid:GiveTask(RoactRx.mount(Roact.createElement("ScreenGui", {}, {
	Health = Roact.createElement(HealthLabel, { Health = health:Observe() }),
}), playerGui, "HealthGui"):Subscribe())
```
