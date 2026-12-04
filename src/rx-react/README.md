## RxReact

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

React hooks that follow Rx observables, and React trees mounted as observables

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/ReactRx">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/rx-react --save
```

## Usage

`ReactRx.useBinding` writes a binding on every emission without rendering the component again. `ReactRx.useObservable` keeps the newest value as state and renders again on each emission:

```lua
local React = require("React")
local ReactRx = require("ReactRx")
local Rx = require("Rx")

local function HealthLabel(props)
	local text = ReactRx.useBinding(React.useMemo(function()
		return props.Health:Pipe({
			Rx.map(function(health: number)
				return "HP " .. health
			end),
		})
	end, { props.Health }), "")
	return React.createElement("TextLabel", { Text = text })
end
```

Both hooks subscribe in a layout effect, so a value the observable emits when it is subscribed to is set before the frame is drawn. They subscribe again when given a different source, so make the source with `React.useMemo` or outside the component.

`ReactRx.mount` keeps a tree mounted under a parent for as long as its observable is subscribed. It renders through a portal, so the parent's other children are left alone (a React root on its own removes every child of its container):

```lua
maid:GiveTask(ReactRx.mount(React.createElement("ScreenGui", {}, {
	Health = React.createElement(HealthLabel, { Health = health:Observe() }),
}), playerGui, "HealthGui"):Subscribe())
```
