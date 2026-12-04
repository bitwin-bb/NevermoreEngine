## Roact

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

Roact, Roblox's original declarative UI library, forked from Roblox's roact

<div align="center"><a href="https://quenty.github.io/NevermoreEngine/api/Roact">View docs →</a></div>

## Installation

```
npm install @bitwin-bb/roact --save
```

Forked from [Roact](https://github.com/Roblox/roact) 1.4.4. Its code is unchanged except for a docs header comment. Roblox no longer develops Roact; new code should use `@bitwin-bb/react`, whose API is close to Roact's. Roact's TestEZ specs are left out, since Nevermore runs its tests with Jest.

## Usage

```lua
local Players = game:GetService("Players")

local Roact = require("Roact")

local playerGui = Players.LocalPlayer.PlayerGui
local tree = Roact.mount(Roact.createElement("ScreenGui", {}, {
	Label = Roact.createElement("TextLabel", {
		Size = UDim2.fromOffset(200, 50),
		Text = "Hello, Roact!",
	}),
}), playerGui, "Hello")

-- Later
Roact.unmount(tree)
```

See the [Roact documentation](https://roblox.github.io/roact/) for the full API.
