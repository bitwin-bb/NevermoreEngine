--!nonstrict
local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local React = require("React")
local ReactRoblox = require("ReactRoblox")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function label(text: string)
	return React.createElement("Frame", {}, {
		Label = React.createElement("TextLabel", { Text = text }),
	})
end

describe("ReactRoblox.createLegacyRoot", function()
	it("should render host elements into the container", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createLegacyRoot(container)

		root:render(label("hello"))

		local frame = container:FindFirstChildWhichIsA("Frame")
		expect(frame).never.toBeNil()
		expect(frame.Label.Text).toEqual("hello")

		root:unmount()
		container:Destroy()
	end)

	it("should update the same instances when rendered again", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createLegacyRoot(container)

		root:render(label("first"))
		local textLabel = container:FindFirstChildWhichIsA("Frame").Label
		root:render(label("second"))

		expect(container:FindFirstChildWhichIsA("Frame").Label).toBe(textLabel)
		expect(textLabel.Text).toEqual("second")

		root:unmount()
		container:Destroy()
	end)

	it("should re-render a function component when its state changes", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createLegacyRoot(container)
		local setCount

		local function Counter()
			local count, set = React.useState(0)
			setCount = set
			return React.createElement("TextLabel", { Text = tostring(count) })
		end

		root:render(React.createElement(Counter))
		ReactRoblox.flushSync(function()
			setCount(3)
		end)

		expect(container:FindFirstChildWhichIsA("TextLabel").Text).toEqual("3")

		root:unmount()
		container:Destroy()
	end)

	it("should update a bound property without rendering again", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createLegacyRoot(container)
		local binding, setBinding = React.createBinding("before")

		root:render(React.createElement("TextLabel", { Text = binding }))
		setBinding("after")

		expect(container:FindFirstChildWhichIsA("TextLabel").Text).toEqual("after")

		root:unmount()
		container:Destroy()
	end)

	it("should remove its instances when unmounted", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createLegacyRoot(container)

		root:render(label("gone"))
		root:unmount()

		expect(#container:GetChildren()).toEqual(0)

		container:Destroy()
	end)
end)

describe("ReactRoblox.createRoot", function()
	it("should render on a later frame", function()
		local container = Instance.new("Folder")
		local root = ReactRoblox.createRoot(container)

		root:render(label("later"))

		local deadline = os.clock() + 5
		while not container:FindFirstChildWhichIsA("Frame") and os.clock() < deadline do
			task.wait()
		end

		local frame = container:FindFirstChildWhichIsA("Frame")
		expect(frame).never.toBeNil()
		expect(frame.Label.Text).toEqual("later")

		root:unmount()
		container:Destroy()
	end)
end)
