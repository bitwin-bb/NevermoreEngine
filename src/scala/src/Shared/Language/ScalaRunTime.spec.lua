--!strict
--[[
	@class ScalaRunTime.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Option = require("Option")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

describe("ScalaRunTime.stringOf(value)", function()
	it("should show a value that is not a tuple as tostring does", function()
		expect(ScalaRunTime.stringOf(5)).toBe("5")
		expect(ScalaRunTime.stringOf(1.5)).toBe("1.5")
		expect(ScalaRunTime.stringOf(-3)).toBe("-3")
		expect(ScalaRunTime.stringOf(true)).toBe("true")
		expect(ScalaRunTime.stringOf(false)).toBe("false")
		expect(ScalaRunTime.stringOf(nil)).toBe("nil")
		expect(ScalaRunTime.stringOf(math.huge)).toBe("inf")
	end)

	it("should not quote a string", function()
		expect(ScalaRunTime.stringOf("abc")).toBe("abc")
		expect(ScalaRunTime.stringOf("")).toBe("")
		expect(ScalaRunTime.stringOf("a, b")).toBe("a, b")
		expect(ScalaRunTime.stringOf("(1, 2)")).toBe("(1, 2)")
	end)

	it("should use the __tostring of an object", function()
		local named = setmetatable({}, {
			__tostring = function()
				return "Named"
			end,
		})

		expect(ScalaRunTime.stringOf(named)).toBe("Named")
		expect(ScalaRunTime.stringOf(Option.some(1))).toBe("Some(1)")
		expect(ScalaRunTime.stringOf(Option.none())).toBe("None")
	end)

	it("should show a table and a function the way tostring does", function()
		local plain = {}
		local callback = function() end

		expect(ScalaRunTime.stringOf(plain)).toBe(tostring(plain))
		expect(ScalaRunTime.stringOf(callback)).toBe(tostring(callback))
	end)

	it("should put a tuple in parentheses", function()
		expect(ScalaRunTime.stringOf(Tuple.new(1, "a"))).toBe("(1, a)")
		expect(ScalaRunTime.stringOf(Tuple.new(1, 2, 3))).toBe("(1, 2, 3)")
	end)

	it("should show a tuple of one field and an empty tuple", function()
		expect(ScalaRunTime.stringOf(Tuple.new(1))).toBe("(1)")
		expect(ScalaRunTime.stringOf(Tuple.new())).toBe("()")
	end)

	it("should show the nil fields of a tuple", function()
		expect(ScalaRunTime.stringOf(Tuple.new(1, nil, 3))).toBe("(1, nil, 3)")
		expect(ScalaRunTime.stringOf(Tuple.new(nil))).toBe("(nil)")
		expect(ScalaRunTime.stringOf(Tuple.new(nil, nil))).toBe("(nil, nil)")
		expect(ScalaRunTime.stringOf(Tuple.new(1, nil))).toBe("(1, nil)")
	end)

	it("should keep the parentheses of a tuple inside a tuple", function()
		expect(ScalaRunTime.stringOf(Tuple.new(1, Tuple.new(2, 3)))).toBe("(1, (2, 3))")
		expect(ScalaRunTime.stringOf(Tuple.new(Tuple.new(1, 2), 3))).toBe("((1, 2), 3)")
		expect(ScalaRunTime.stringOf(Tuple.new(Tuple.new(1, 2), Tuple.new(3, 4)))).toBe("((1, 2), (3, 4))")
		expect(ScalaRunTime.stringOf(Tuple.new(Tuple.new()))).toBe("(())")
	end)

	it("should keep the parentheses at every depth", function()
		local nested = Tuple.new(1, Tuple.new(2, Tuple.new(3, Tuple.new(4, 5))))

		expect(ScalaRunTime.stringOf(nested)).toBe("(1, (2, (3, (4, 5))))")
	end)

	it("should show a tuple that is nested 1,000 deep", function()
		local nested: any = Tuple.new(0)
		for _ = 1, 1000 do
			nested = Tuple.new(nested)
		end

		local text = ScalaRunTime.stringOf(nested)

		expect(#text).toBe(2 * 1001 + 1)
		expect(string.sub(text, 1001, 1003)).toBe("(0)")
	end)

	it("should show the objects that a tuple holds with their own tostring", function()
		local pair = Tuple.new(Option.some(Tuple.new(1, 2)), Option.none())

		expect(ScalaRunTime.stringOf(pair)).toBe("(Some((1, 2)), None)")
	end)

	it("should leave tostring of a tuple as it is", function()
		local pair = Tuple.new(1, Tuple.new(2, 3))

		expect(tostring(pair)).toBe("1, 2, 3")
		expect(ScalaRunTime.stringOf(pair)).toBe("(1, (2, 3))")
	end)

	it("should not change the tuple", function()
		local pair = Tuple.new(1, "a")

		ScalaRunTime.stringOf(pair)

		expect(pair.n).toBe(2)
		expect(pair[1]).toBe(1)
		expect(pair[2]).toBe("a")
	end)

	it("should always return a string", function()
		expect(type(ScalaRunTime.stringOf(nil))).toBe("string")
		expect(type(ScalaRunTime.stringOf(Tuple.new()))).toBe("string")
		expect(type(ScalaRunTime.stringOf(5))).toBe("string")
	end)
end)
