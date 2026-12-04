## React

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

React 17 for Roblox (React and ReactRoblox), forked from jsdotlua's react-lua

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/React">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/react --save
```

Forked from [react-lua](https://github.com/jsdotlua/react-lua) 17.2.1, Roblox's translation of React 17. Its code is unchanged except for comments (a docs header, and upstream doc comments made plain so they stay off the Nevermore docs site) and how the modules find each other: they load through the Nevermore loader, and their JavaScript standard library comes from `@bitwin-bb/luau-polyfill`.

| Module | Upstream package |
| --- | --- |
| `React` | `@jsdotlua/react` |
| `ReactRoblox` | `@jsdotlua/react-roblox` |
| `ReactReconciler` | `@jsdotlua/react-reconciler` |
| `ReactScheduler` | `@jsdotlua/scheduler` |
| `ReactShared` | `@jsdotlua/shared` |

The upstream test-only host config, `forks/ReactFiberHostConfig.test`, is left out: it needs `react-test-renderer`, which is not part of this fork.

## Usage

```lua
local Players = game:GetService("Players")

local React = require("React")
local ReactRoblox = require("ReactRoblox")

local function Counter(props: { start: number })
	local count, setCount = React.useState(props.start)

	return React.createElement("TextButton", {
		Size = UDim2.fromOffset(200, 50),
		Text = "Clicked " .. count .. " times",
		[React.Event.Activated] = function()
			setCount(count + 1)
		end,
	})
end

-- The root's own container is a stand-in; the portal puts the UI in the player's PlayerGui
local root = ReactRoblox.createRoot(Instance.new("Folder"))
root:render(ReactRoblox.createPortal({
	Counter = React.createElement("ScreenGui", {}, {
		Button = React.createElement(Counter, { start = 0 }),
	}),
}, Players.LocalPlayer.PlayerGui))

-- Later
root:unmount()
```

See the [React-Lua documentation](https://jsdotlua.github.io/react-lua/) for the full API.
