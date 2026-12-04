--!nonstrict
--[[
	@class RoactScala.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local List = require("List")
local Maid = require("Maid")
local ObservableMonad = require("ObservableMonad")
local Range = require("Range")
local Roact = require("Roact")
local RoactScala = require("RoactScala")
local Rx = require("Rx")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local Item = CaseClass.define("Item", { "name", "count" })

-- Each child rendered as its element and position, so a test can read what render received.
local function seen(element, position)
	return { Element = element, Position = position }
end

describe("RoactScala.children", function()
	it("keys the elements of sequences, maps, sets and tables, passing where each one is", function()
		local fromList = RoactScala.children(List.of("a", "b"), function(element)
			return element
		end, seen)
		expect(fromList).toEqual({ a = { Element = "a", Position = 1 }, b = { Element = "b", Position = 2 } })

		local fromArray = RoactScala.children(IArray.of(Item.new("Rope", 2)), function(item)
			return item.name
		end, seen)
		expect(fromArray.Rope.Element == Item.new("Rope", 2)).toBe(true)

		local fromMap = RoactScala.children(HashMap.of("left", 1, "right", 2), function(_, key)
			return key
		end, seen)
		expect(fromMap).toEqual({
			left = { Element = 1, Position = "left" },
			right = { Element = 2, Position = "right" },
		})

		local fromSet = RoactScala.children(HashSet.of("x"), function(element)
			return element
		end, seen)
		expect(fromSet).toEqual({ x = { Element = "x", Position = "x" } })

		local fromRange = RoactScala.children(Range.inclusive(1, 3), function(element)
			return "Row" .. element
		end, seen)
		expect(fromRange.Row3).toEqual({ Element = 3, Position = 3 })

		local fromTable = RoactScala.children({ "p", "q" }, function(_, index)
			return index
		end, seen)
		expect(fromTable).toEqual({ { Element = "p", Position = 1 }, { Element = "q", Position = 2 } })
	end)

	it("refuses two elements with one key", function()
		expect(function()
			RoactScala.children(List.of("a", "a"), function(element)
				return element
			end, seen)
		end).toThrow("two elements have the key a")
	end)

	it("keeps the Instance of a child whose key stays while the collection changes", function()
		local function render(items)
			return Roact.createElement(
				"Frame",
				{},
				RoactScala.children(items, function(item)
					return item.name
				end, function(item)
					return Roact.createElement("TextLabel", { Text = tostring(item.count) })
				end)
			)
		end

		local folder = Instance.new("Folder")
		local handle = Roact.mount(render(List.of(Item.new("Rope", 2), Item.new("Torch", 5))), folder, "Inventory")
		local rope = folder.Inventory.Rope

		handle = Roact.update(handle, render(List.of(Item.new("Torch", 4), Item.new("Rope", 3))))
		expect(folder.Inventory.Rope).toBe(rope)
		expect(rope.Text).toBe("3")
		expect(folder.Inventory.Torch.Text).toBe("4")

		Roact.unmount(handle)
		folder:Destroy()
	end)
end)

describe("case classes as props", function()
	it("do not render a PureComponent again when an equal value comes", function()
		local renders = 0
		local Slot = Roact.PureComponent:extend("Slot")
		function Slot:render()
			renders += 1
			return Roact.createElement("TextLabel", { Text = self.props.Item.name })
		end

		local folder = Instance.new("Folder")
		local handle = Roact.mount(Roact.createElement(Slot, { Item = Item.new("Rope", 2) }), folder, "Slot")
		handle = Roact.update(handle, Roact.createElement(Slot, { Item = Item.new("Rope", 2) }))
		expect(renders).toBe(1)

		handle = Roact.update(handle, Roact.createElement(Slot, { Item = Item.new("Rope", 3) }))
		expect(renders).toBe(2)

		Roact.unmount(handle)
		folder:Destroy()
	end)
end)

describe("RoactScala.binding", function()
	it("follows a For comprehension over observables until the maid is cleaned", function()
		local maid = Maid.new()
		local names = ObservableMonad.new(Rx.of("Ada"))
		local label = For.new()
			:Bind(names)
			:Bind(function(name: string)
				return ObservableMonad.new(Rx.of(name .. "!"))
			end)
			:Yield(function(_, shout: string)
				return shout
			end)
		expect(RoactScala.binding(maid, label, ""):getValue()).toBe("Ada!")
		maid:DoCleaning()
	end)

	it("takes an observable or a plain value too", function()
		local maid = Maid.new()
		expect(RoactScala.binding(maid, Rx.of(7), 0):getValue()).toBe(7)
		expect(RoactScala.binding(maid, "plain", ""):getValue()).toBe("plain")
		maid:DoCleaning()
	end)
end)
