--!nonstrict
--[[
	@class ReactScala.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local For = require("For")
local HashSet = require("HashSet")
local Jest = require("Jest")
local List = require("List")
local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local React = require("React")
local ReactRoblox = require("ReactRoblox")
local ReactScala = require("ReactScala")
local Rx = require("Rx")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local Item = CaseClass.define("Item", { "name", "count" })

local function render(element)
	local container = Instance.new("Folder")
	local root = ReactRoblox.createLegacyRoot(container)
	root:render(element)
	return container, root
end

describe("ReactScala.children", function()
	it("keys the elements of a collection, passing where each one is", function()
		local function seen(element, position)
			return { Element = element, Position = position }
		end
		local fromList = ReactScala.children(List.of("a", "b"), function(element)
			return element
		end, seen)
		expect(fromList).toEqual({ a = { Element = "a", Position = 1 }, b = { Element = "b", Position = 2 } })

		local fromSet = ReactScala.children(HashSet.of("x"), function(element)
			return element
		end, seen)
		expect(fromSet).toEqual({ x = { Element = "x", Position = "x" } })

		expect(function()
			ReactScala.children(List.of("a", "a"), function(element)
				return element
			end, seen)
		end).toThrow("two elements have the key a")
	end)

	it("keeps the Instance of a child whose key stays while the collection changes", function()
		local function Inventory(props)
			return React.createElement(
				"Frame",
				{},
				ReactScala.children(props.Items, function(item)
					return item.name
				end, function(item)
					return React.createElement("TextLabel", { Text = tostring(item.count) })
				end)
			)
		end

		local container, root =
			render(React.createElement(Inventory, { Items = List.of(Item.new("Rope", 2), Item.new("Torch", 5)) }))
		local frame = container:FindFirstChildWhichIsA("Frame")
		local rope = frame.Rope

		root:render(React.createElement(Inventory, { Items = List.of(Item.new("Torch", 4), Item.new("Rope", 3)) }))
		expect(frame.Rope).toBe(rope)
		expect(rope.Text).toBe("3")
		expect(frame.Torch.Text).toBe("4")

		root:unmount()
		container:Destroy()
	end)
end)

describe("case classes in React", function()
	it("do not render a memoized component again when an equal value comes", function()
		local renders = 0
		local Slot = React.memo(function(props)
			renders += 1
			return React.createElement("TextLabel", { Text = props.Item.name })
		end)

		local container, root = render(React.createElement(Slot, { Item = Item.new("Rope", 2) }))
		root:render(React.createElement(Slot, { Item = Item.new("Rope", 2) }))
		expect(renders).toBe(1)

		root:render(React.createElement(Slot, { Item = Item.new("Rope", 3) }))
		expect(renders).toBe(2)

		root:unmount()
		container:Destroy()
	end)

	it("do not recompute a memo whose dependency is an equal value", function()
		local computed = 0
		local function Total(props)
			local total = React.useMemo(function()
				computed += 1
				return props.Item.count * 10
			end, { props.Item })
			return React.createElement("TextLabel", { Text = tostring(total) })
		end

		local container, root = render(React.createElement(Total, { Item = Item.new("Rope", 2) }))
		root:render(React.createElement(Total, { Item = Item.new("Rope", 2), Other = true }))
		expect(computed).toBe(1)
		expect(container:FindFirstChildWhichIsA("TextLabel").Text).toBe("20")

		root:unmount()
		container:Destroy()
	end)
end)

describe("ReactScala hooks", function()
	it("follow a For comprehension and subscribe once while it stays the same", function()
		local subscriptions = 0
		local names = ObservableMonad.new(Observable.new(function(sub)
			subscriptions += 1
			sub:Fire("Ada")
			return function() end
		end))
		local label = For.new()
			:Bind(names)
			:Bind(function(name: string)
				return ObservableMonad.new(Rx.of(name .. "!"))
			end)
			:Yield(function(_, shout: string)
				return shout
			end)

		local function Shout(props)
			local text = ReactScala.useObservable(props.Label, "")
			local bound = ReactScala.useBinding(props.Label, "")
			return React.createElement("TextBox", { Text = text, PlaceholderText = bound })
		end

		local container, root = render(React.createElement(Shout, { Label = label }))
		local textBox = container:FindFirstChildWhichIsA("TextBox")
		expect(textBox.Text).toBe("Ada!")
		expect(textBox.PlaceholderText).toBe("Ada!")
		expect(subscriptions).toBe(2)

		root:render(React.createElement(Shout, { Label = label, Other = true }))
		expect(subscriptions).toBe(2)

		root:unmount()
		container:Destroy()
	end)
end)
