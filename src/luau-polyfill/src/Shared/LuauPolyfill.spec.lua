--!nonstrict
local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local JsPromise = require("JsPromise")
local JsSymbol = require("JsSymbol")
local LuauPolyfill = require("LuauPolyfill")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local Array = LuauPolyfill.Array
local Boolean = LuauPolyfill.Boolean
local Error = LuauPolyfill.Error
local Map = LuauPolyfill.Map
local Object = LuauPolyfill.Object
local Set = LuauPolyfill.Set
local String = LuauPolyfill.String

describe("LuauPolyfill.Array", function()
	it("should map, filter and reduce like JavaScript", function()
		local doubled = Array.map({ 1, 2, 3 }, function(value)
			return value * 2
		end)
		local even = Array.filter({ 1, 2, 3, 4 }, function(value)
			return value % 2 == 0
		end)
		local sum = Array.reduce({ 1, 2, 3, 4 }, function(total, value)
			return total + value
		end, 0)

		expect(doubled).toEqual({ 2, 4, 6 })
		expect(even).toEqual({ 2, 4 })
		expect(sum).toEqual(10)
	end)

	it("should find values with includes and indexOf", function()
		expect(Array.includes({ "a", "b" }, "b")).toEqual(true)
		expect(Array.indexOf({ "a", "b" }, "b")).toEqual(2)
		expect(Array.indexOf({ "a", "b" }, "c")).toEqual(-1)
	end)
end)

describe("LuauPolyfill.Object", function()
	it("should assign later sources over earlier ones", function()
		local merged = Object.assign({}, { a = 1, b = 1 }, { b = 2 })

		expect(merged).toEqual({ a = 1, b = 2 })
	end)

	it("should list the keys of a table", function()
		local keys = Object.keys({ a = 1, b = 2 })
		table.sort(keys)

		expect(keys).toEqual({ "a", "b" })
	end)
end)

describe("LuauPolyfill.Map and Set", function()
	it("should keep insertion order and size in a Map", function()
		local map = Map.new()
		map:set("first", 1)
		map:set("second", 2)
		map:set("first", 3)

		expect(map.size).toEqual(2)
		expect(map:get("first")).toEqual(3)
		expect(map:keys()).toEqual({ "first", "second" })
	end)

	it("should drop repeated values in a Set", function()
		local set = Set.new({ 1, 2, 2, 3 })

		expect(set.size).toEqual(3)
		expect(set:has(2)).toEqual(true)
		expect(set:has(4)).toEqual(false)
	end)
end)

describe("LuauPolyfill.String and Boolean", function()
	it("should split and trim strings", function()
		expect(String.split("a,b,c", ",")).toEqual({ "a", "b", "c" })
		expect(String.trim("  padded  ")).toEqual("padded")
	end)

	it("should treat 0, empty strings and nil as false, as JavaScript does", function()
		expect(Boolean.toJSBoolean(0)).toEqual(false)
		expect(Boolean.toJSBoolean("")).toEqual(false)
		expect(Boolean.toJSBoolean(nil)).toEqual(false)
		expect(Boolean.toJSBoolean({})).toEqual(true)
	end)
end)

describe("LuauPolyfill.Error", function()
	it("should make errors that are instances of Error", function()
		local err = Error.new("broken")

		expect(err.message).toEqual("broken")
		expect(LuauPolyfill.instanceof(err, Error)).toEqual(true)
	end)
end)

describe("JsSymbol", function()
	it("should make a new symbol on every call and a shared one per key", function()
		expect(JsSymbol("token") == JsSymbol("token")).toEqual(false)
		expect(JsSymbol.for_("shared") == JsSymbol.for_("shared")).toEqual(true)
		expect(tostring(JsSymbol("token"))).toEqual("Symbol(token)")
	end)
end)

describe("JsPromise", function()
	it("should chain resolved values", function()
		local result = JsPromise.resolve(5)
			:andThen(function(value)
				return value * 2
			end)
			:expect()

		expect(result).toEqual(10)
	end)

	it("should report rejections", function()
		local ok, err = JsPromise.reject("failed"):await()

		expect(ok).toEqual(false)
		expect(err).toEqual("failed")
	end)
end)
