--!nonstrict
--[[
	@class ReactRx.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Observable = require("Observable")
local React = require("React")
local ReactRoblox = require("ReactRoblox")
local ReactRx = require("ReactRx")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

-- An observable that emits its current value to each new subscriber, and that the test sets by hand.
local function source(initial: any)
	local state = { Value = initial, Alive = 0, Total = 0, Subscribers = {} }
	state.Observable = Observable.new(function(sub)
		state.Alive += 1
		state.Total += 1
		state.Subscribers[sub] = true
		sub:Fire(state.Value)
		return function()
			state.Alive -= 1
			state.Subscribers[sub] = nil
		end
	end)
	function state.Set(value: any)
		state.Value = value
		for sub in state.Subscribers do
			sub:Fire(value)
		end
	end
	return state
end

local function render(element)
	local container = Instance.new("Folder")
	local root = ReactRoblox.createLegacyRoot(container)
	root:render(element)
	return container, root
end

describe("ReactRx.observe", function()
	it("returns an observable as it is and wraps any other value", function()
		local health = source(1)
		expect(ReactRx.observe(health.Observable)).toBe(health.Observable)

		local seen = {}
		ReactRx.observe("text"):Subscribe(function(value)
			table.insert(seen, value)
		end)
		expect(seen).toEqual({ "text" })
	end)
end)

describe("ReactRx.useBinding", function()
	it("draws each emission without rendering again and unsubscribes on unmount", function()
		local text = source("A")
		local renders = 0
		local function Label()
			renders += 1
			return React.createElement("TextLabel", { Text = ReactRx.useBinding(text.Observable, "") })
		end

		local container, root = render(React.createElement(Label))
		local label = container:FindFirstChildWhichIsA("TextLabel")
		expect(label.Text).toBe("A")

		text.Set("B")
		expect(label.Text).toBe("B")
		expect(renders).toBe(1)
		expect(text.Alive).toBe(1)

		root:unmount()
		expect(text.Alive).toBe(0)
		container:Destroy()
	end)
end)

describe("ReactRx.useObservable", function()
	it("renders each emission, the first one before render returns", function()
		local count = source(1)
		local function Counter()
			return React.createElement("TextLabel", { Text = tostring(ReactRx.useObservable(count.Observable, 0)) })
		end

		local container, root = render(React.createElement(Counter))
		local label = container:FindFirstChildWhichIsA("TextLabel")
		expect(label.Text).toBe("1")

		ReactRoblox.flushSync(function()
			count.Set(5)
		end)
		expect(label.Text).toBe("5")

		root:unmount()
		expect(count.Alive).toBe(0)
		container:Destroy()
	end)

	it("keeps a function value as the value", function()
		local function callback() end
		local held = source(callback)
		local seen
		local function Holder()
			seen = ReactRx.useObservable(held.Observable, nil)
			return nil
		end

		local container, root = render(React.createElement(Holder))
		expect(seen).toBe(callback)

		root:unmount()
		container:Destroy()
	end)

	it("returns a plain value as it is and switches to a new source", function()
		local first = source("first")
		local second = source("second")
		local function Show(props)
			return React.createElement("TextLabel", { Text = ReactRx.useObservable(props.Source, "") })
		end

		local container, root = render(React.createElement(Show, { Source = "plain" }))
		local label = container:FindFirstChildWhichIsA("TextLabel")
		expect(label.Text).toBe("plain")

		root:render(React.createElement(Show, { Source = first.Observable }))
		expect(label.Text).toBe("first")
		root:render(React.createElement(Show, { Source = second.Observable }))
		expect(label.Text).toBe("second")
		expect(first.Alive).toBe(0)
		expect(second.Alive).toBe(1)

		root:unmount()
		container:Destroy()
	end)
end)

describe("ReactRx.mount", function()
	it("mounts under the parent for as long as it is subscribed and leaves other children alone", function()
		local parent = Instance.new("Folder")
		local sibling = Instance.new("Folder")
		sibling.Name = "Sibling"
		sibling.Parent = parent

		local mounted
		local subscription = ReactRx.mount(React.createElement("Frame"), parent, "Panel"):Subscribe(function(instance)
			mounted = instance
		end)
		expect(mounted).toBe(parent:FindFirstChild("Panel"))
		expect(mounted:IsA("Frame")).toBe(true)
		expect(sibling.Parent).toBe(parent)

		subscription:Destroy()
		expect(parent:FindFirstChild("Panel")).toBeNil()
		expect(sibling.Parent).toBe(parent)
		parent:Destroy()
	end)
end)
