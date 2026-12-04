--!strict
--[[
	@class RoactRx.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Maid = require("Maid")
local Observable = require("Observable")
local Roact = require("Roact")
local RoactRx = require("RoactRx")
local Rx = require("Rx")
local ValueObject = require("ValueObject")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

-- An observable that counts how many subscriptions to it are alive.
local function counted(value: any)
	local counter = { Alive = 0, Total = 0 }
	counter.Observable = Observable.new(function(sub)
		counter.Alive += 1
		counter.Total += 1
		sub:Fire(value)
		return function()
			counter.Alive -= 1
		end
	end)
	return counter
end

describe("RoactRx.observe", function()
	it("returns an observable as it is and wraps any other value", function()
		local source = Rx.of(1)
		expect(RoactRx.observe(source)).toBe(source)

		local seen = {}
		RoactRx.observe("text"):Subscribe(function(value)
			table.insert(seen, value)
		end)
		expect(seen).toEqual({ "text" })
	end)
end)

describe("RoactRx.binding", function()
	it("follows the source until the maid is cleaned", function()
		local maid = Maid.new()
		local health = ValueObject.new(100)
		local binding = RoactRx.binding(maid, health:Observe(), 0)
		expect(binding:getValue()).toBe(100)

		health.Value = 40
		expect(binding:getValue()).toBe(40)

		maid:DoCleaning()
		health.Value = 10
		expect(binding:getValue()).toBe(40)
		health:Destroy()
	end)

	it("holds a plain value", function()
		local maid = Maid.new()
		expect(RoactRx.binding(maid, "ready", "waiting"):getValue()).toBe("ready")
		maid:DoCleaning()
	end)

	it("writes a mounted property without rendering the component again", function()
		local maid = Maid.new()
		local text = ValueObject.new("A")
		local renders = 0

		local Label = Roact.Component:extend("Label")
		function Label:init()
			self.text = RoactRx.binding(maid, text:Observe(), "")
		end
		function Label:render()
			renders += 1
			return Roact.createElement("TextLabel", { Text = self.text })
		end

		local folder = Instance.new("Folder")
		local handle = Roact.mount(Roact.createElement(Label), folder, "Label")
		local label = folder:FindFirstChild("Label") :: TextLabel
		expect(label.Text).toBe("A")

		text.Value = "B"
		expect(label.Text).toBe("B")
		expect(renders).toBe(1)

		Roact.unmount(handle)
		maid:DoCleaning()
		text:Destroy()
		folder:Destroy()
	end)
end)

describe("RoactRx.observeProp", function()
	it("gives the default for a missing prop and follows the observable in it", function()
		local props = ValueObject.new({} :: any)
		local seen = {}
		local subscription = RoactRx.observeProp(props, "Colour", "white"):Subscribe(function(value)
			table.insert(seen, value)
		end)
		expect(seen).toEqual({ "white" })

		local colour = ValueObject.new("red")
		props.Value = { Colour = colour:Observe() }
		colour.Value = "blue"
		props.Value = { Colour = "green" }
		expect(seen).toEqual({ "white", "red", "blue", "green" })

		subscription:Destroy()
		colour:Destroy()
		props:Destroy()
	end)

	it("keeps the subscription when the same observable comes again and drops the old one when it changes", function()
		local first = counted(1)
		local second = counted(2)
		local props = ValueObject.new({ Value = first.Observable } :: any)
		local subscription = RoactRx.observeProp(props, "Value"):Subscribe()

		props.Value = { Value = first.Observable, Other = true }
		expect(first.Total).toBe(1)

		props.Value = { Value = second.Observable }
		expect(first.Alive).toBe(0)
		expect(second.Alive).toBe(1)

		subscription:Destroy()
		expect(second.Alive).toBe(0)
		props:Destroy()
	end)
end)

describe("RoactRx.mount", function()
	it("mounts under the parent for as long as it is subscribed and leaves other children alone", function()
		local parent = Instance.new("Folder")
		local sibling = Instance.new("Folder")
		sibling.Name = "Sibling"
		sibling.Parent = parent

		local mounted: Instance? = nil
		local subscription = RoactRx.mount(Roact.createElement("Frame"), parent, "Panel"):Subscribe(function(instance)
			mounted = instance
		end)
		expect(mounted).toBe(parent:FindFirstChild("Panel"))
		expect((mounted :: Instance):IsA("Frame")).toBe(true)

		subscription:Destroy()
		expect(parent:FindFirstChild("Panel")).toBeNil()
		expect(sibling.Parent).toBe(parent)
		parent:Destroy()
	end)
end)
