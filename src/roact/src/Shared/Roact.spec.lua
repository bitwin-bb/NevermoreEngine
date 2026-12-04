--!nonstrict
local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Roact = require("Roact")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function label(text: string)
	return Roact.createElement("Frame", {}, {
		Label = Roact.createElement("TextLabel", { Text = text }),
	})
end

describe("Roact", function()
	it("should mount host elements under the given key", function()
		local container = Instance.new("Folder")

		local tree = Roact.mount(label("hello"), container, "Root")

		expect(container.Root.Label.Text).toEqual("hello")

		Roact.unmount(tree)
		container:Destroy()
	end)

	it("should update the same instances", function()
		local container = Instance.new("Folder")
		local tree = Roact.mount(label("first"), container, "Root")
		local textLabel = container.Root.Label

		tree = Roact.update(tree, label("second"))

		expect(container.Root.Label).toBe(textLabel)
		expect(textLabel.Text).toEqual("second")

		Roact.unmount(tree)
		container:Destroy()
	end)

	it("should re-render a stateful component when its state changes", function()
		local container = Instance.new("Folder")
		local counter

		local Counter = Roact.Component:extend("Counter")
		function Counter:init()
			counter = self
			self:setState({ count = 0 })
		end
		function Counter:render()
			return Roact.createElement("TextLabel", { Text = tostring(self.state.count) })
		end

		local tree = Roact.mount(Roact.createElement(Counter), container, "Counter")
		counter:setState({ count = 3 })

		expect(container.Counter.Text).toEqual("3")

		Roact.unmount(tree)
		container:Destroy()
	end)

	it("should update a bound property and set refs", function()
		local container = Instance.new("Folder")
		local binding, setBinding = Roact.createBinding("before")
		local ref = Roact.createRef()

		local tree =
			Roact.mount(Roact.createElement("TextLabel", { Text = binding, [Roact.Ref] = ref }), container, "Bound")
		setBinding("after")

		expect(container.Bound.Text).toEqual("after")
		expect(ref:getValue()).toBe(container.Bound)

		Roact.unmount(tree)
		container:Destroy()
	end)

	it("should remove its instances when unmounted", function()
		local container = Instance.new("Folder")

		Roact.unmount(Roact.mount(label("gone"), container, "Root"))

		expect(#container:GetChildren()).toEqual(0)

		container:Destroy()
	end)
end)
