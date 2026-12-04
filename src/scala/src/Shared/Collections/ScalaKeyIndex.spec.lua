--!strict
--[[
	@class ScalaKeyIndex.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Option = require("Option")
local ScalaKeyIndex = require("ScalaKeyIndex")
local Try = require("Try")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0

local function newIndex(): ScalaKeyIndex.ScalaKeyIndex<any, any>
	return ScalaKeyIndex.new()
end

local Named = {}
Named.__index = Named
Named.__eq = function(first: any, second: any): boolean
	return first.name == second.name
end

local function newNamed(name: string): any
	return setmetatable({ name = name }, Named)
end

local function alwaysEqual(): boolean
	return true
end

local LockedNamed = {}
LockedNamed.__index = LockedNamed
LockedNamed.__metatable = "The metatable is locked"
LockedNamed.__eq = function(first: any, second: any): boolean
	return first.name == second.name
end

local function newLockedNamed(name: string): any
	return setmetatable({ name = name }, LockedNamed)
end

local function newCountingClass(): (any, () -> number)
	local comparisons = 0
	local Class = {}
	Class.__index = Class
	Class.__eq = function(first: any, second: any): boolean
		comparisons += 1
		return first.name == second.name
	end

	return Class, function()
		return comparisons
	end
end

local function newFragileClass(): (any, (raises: boolean) -> ())
	local raising = false
	local Class = {}
	Class.__index = Class
	Class.__eq = function(first: any, second: any): boolean
		if raising and not rawequal(first, second) then
			error("comparison failed")
		end

		return first.name == second.name
	end

	return Class, function(raises: boolean)
		raising = raises
	end
end

describe("ScalaKeyIndex.ClassName", function()
	it("should name the class", function()
		expect(ScalaKeyIndex.ClassName).toBe("ScalaKeyIndex")
		expect(newIndex().ClassName).toBe("ScalaKeyIndex")
	end)
end)

describe("ScalaKeyIndex.new()", function()
	it("should start empty", function()
		local index = newIndex()

		expect(index:Size()).toBe(0)
		expect(index:Has("a")).toBe(false)
		expect(index:Get("a")).toBeNil()
	end)

	it("should return a new index each time", function()
		local first = newIndex()
		local second = newIndex()
		first:Set("a", 1)

		expect(rawequal(first, second)).toBe(false)
		expect(second:Has("a")).toBe(false)
		expect(second:Size()).toBe(0)
	end)

	it("should infer its key and value types from use", function()
		local index = ScalaKeyIndex.new()
		index:Set("a", 1)

		expect(index:Get("a")).toBe(1)
	end)
end)

describe("ScalaKeyIndex.fromDistinct(keys, values)", function()
	it("should store the value at the same position for every key", function()
		local index = ScalaKeyIndex.fromDistinct({ "a", Tuple.new(1, 2), 3, newNamed("x") } :: { any }, { 1, 2, 3, 4 })

		expect(index:Size()).toBe(4)
		expect(index:Get("a")).toBe(1)
		expect(index:Get(Tuple.new(1, 2))).toBe(2)
		expect(index:Get(3)).toBe(3)
		expect(index:Get(newNamed("x"))).toBe(4)
		expect(index:Has(Tuple.new(2, 1))).toBe(false)
		expect(index:Has("b")).toBe(false)
	end)

	it("should build an empty index from empty arrays", function()
		local index = ScalaKeyIndex.fromDistinct({}, {})

		expect(index:Size()).toBe(0)
		expect(index:Has("a")).toBe(false)
	end)

	it("should accept false as a key and as a value", function()
		local index = ScalaKeyIndex.fromDistinct({ false, Option.some(1) } :: { any }, { false, false })

		expect(index:Get(false)).toBe(false)
		expect(index:Get(Option.some(1))).toBe(false)
		expect(index:Size()).toBe(2)
	end)

	it("should never compare two different keys", function()
		local Fragile, setRaising = newFragileClass()
		local keys = {}
		local values = {}
		for number = 1, 50 do
			keys[number] = setmetatable({ name = tostring(number) }, Fragile)
			values[number] = number
		end

		setRaising(true)
		local index = ScalaKeyIndex.fromDistinct(keys, values)
		setRaising(false)

		expect(index:Size()).toBe(50)
		expect(index:Get(setmetatable({ name = "1" }, Fragile))).toBe(1)
		expect(index:Get(setmetatable({ name = "50" }, Fragile))).toBe(50)
	end)

	it("should compare each key only with itself", function()
		local Counted, comparisons = newCountingClass()
		local keys = {}
		local values = {}
		for number = 1, 50 do
			keys[number] = setmetatable({ name = tostring(number) }, Counted)
			values[number] = number
		end
		local before = comparisons()

		ScalaKeyIndex.fromDistinct(keys, values)

		expect(comparisons() - before).toBeLessThanOrEqual(50)
	end)

	it("should give an index that can be changed like any other", function()
		local index = ScalaKeyIndex.fromDistinct({ "a", Tuple.new(1, 2), Tuple.new(3, 4) } :: { any }, { 1, 2, 3 })

		expect(index:Set(Tuple.new(1, 2), 20)).toBe(false)
		expect(index:Set("b", 4)).toBe(true)
		expect(index:Remove(Tuple.new(1, 2))).toBe(true)
		expect(index:Remove("a")).toBe(true)
		expect(index:Get(Tuple.new(3, 4))).toBe(3)
		expect(index:Get(Tuple.new(1, 2))).toBeNil()
		expect(index:Size()).toBe(2)
	end)

	it("should leave the arrays as they were when the index changes", function()
		local first = Tuple.new(1, 2)
		local keys = table.freeze({ "a", first } :: { any })
		local values = table.freeze({ 1, 2 })
		local index = ScalaKeyIndex.fromDistinct(keys, values)

		index:Set(Tuple.new(5, 6), 3)
		index:Remove(first)
		index:Set("a", 10)

		expect(#keys).toBe(2)
		expect(rawequal(keys[2], first)).toBe(true)
		expect(values).toEqual({ 1, 2 })
	end)

	it("should hold 100,000 keys", function()
		local keys = table.create(100000)
		local values = table.create(100000)
		for number = 1, 100000 do
			keys[number] = number
			values[number] = -number
		end

		local index = ScalaKeyIndex.fromDistinct(keys, values)

		expect(index:Size()).toBe(100000)
		expect(index:Get(1)).toBe(-1)
		expect(index:Get(100000)).toBe(-100000)
		expect(index:Get(100001)).toBeNil()
	end)

	it("should hold 30,000 value objects", function()
		local keys = table.create(30000)
		local values = table.create(30000)
		for number = 1, 30000 do
			keys[number] = Tuple.new(number, "key")
			values[number] = number
		end

		local index = ScalaKeyIndex.fromDistinct(keys, values)

		expect(index:Size()).toBe(30000)
		expect(index:Get(Tuple.new(1, "key"))).toBe(1)
	end)

	it("should accept an option that holds NaN as a key", function()
		local option = Option.some(NAN)
		local index = ScalaKeyIndex.fromDistinct({ option }, { 1 })

		expect(index:Get(option)).toBe(1)
		expect(index:Get(Option.some(NAN))).toBeNil()
	end)

	it("should reject a NaN key", function()
		expect(function()
			ScalaKeyIndex.fromDistinct({ "a", NAN } :: { any }, { 1, 2 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - NaN cannot be a key")
		expect(function()
			ScalaKeyIndex.fromDistinct({ vector.create(NAN, 0, 0) }, { 1 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - NaN cannot be a key")
		expect(function()
			ScalaKeyIndex.fromDistinct({ Tuple.new(1, NAN) }, { 1 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - NaN cannot be a key")
	end)

	it("should reject a nil key", function()
		expect(function()
			ScalaKeyIndex.fromDistinct({ nil :: any, "b" }, { 1, 2 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - nil cannot be a key")
	end)

	it("should reject a nil value", function()
		expect(function()
			ScalaKeyIndex.fromDistinct({ "a", "b" }, { nil :: any, 2 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - nil cannot be a value")
	end)

	it("should reject arrays that differ in length", function()
		expect(function()
			ScalaKeyIndex.fromDistinct({ "a", "b" }, { 1 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - keys and values differ in length")
		expect(function()
			ScalaKeyIndex.fromDistinct({ "a" }, { 1, 2 })
		end).toThrow("[ScalaKeyIndex.fromDistinct] - keys and values differ in length")
	end)

	it("should reject arguments that are not tables", function()
		expect(function()
			ScalaKeyIndex.fromDistinct(nil :: any, {})
		end).toThrow("Bad keys")
		expect(function()
			ScalaKeyIndex.fromDistinct({}, "values" :: any)
		end).toThrow("Bad values")
	end)
end)

describe("ScalaKeyIndex.isStructuralKey(key)", function()
	it("should accept objects with an __eq metamethod", function()
		expect(ScalaKeyIndex.isStructuralKey(Tuple.new(1, 2))).toBe(true)
		expect(ScalaKeyIndex.isStructuralKey(Option.some(1))).toBe(true)
		expect(ScalaKeyIndex.isStructuralKey(Option.none())).toBe(true)
	end)

	it("should reject values that can only equal themselves", function()
		expect(ScalaKeyIndex.isStructuralKey(1)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(NAN)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey("a")).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(true)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(false)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(nil)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(print)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(coroutine.create(print))).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(buffer.create(1))).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(vector.create(1, 2, 3))).toBe(false)
	end)

	it("should reject tables without a metatable", function()
		expect(ScalaKeyIndex.isStructuralKey({})).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey({ 1, 2 })).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(table.freeze({ name = "a" }))).toBe(false)
	end)

	it("should reject an object whose metatable has no __eq", function()
		local Class = {}
		Class.__index = Class

		expect(ScalaKeyIndex.isStructuralKey(setmetatable({}, Class))).toBe(false)
	end)

	it("should ignore an __eq that the metatable only inherits", function()
		local Base = {}
		Base.__index = Base
		Base.__eq = alwaysEqual
		local Derived = setmetatable({}, Base)
		Derived.__index = Derived
		local first: any = setmetatable({}, Derived)
		local second: any = setmetatable({}, Derived)

		expect(first == second).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(first)).toBe(false)
	end)

	it("should accept a table whose metatable is hidden", function()
		local lockedWithText: any = setmetatable({}, { __metatable = "The metatable is locked" })
		local lockedWithFalse: any = setmetatable({}, { __metatable = false })

		expect(ScalaKeyIndex.isStructuralKey(lockedWithText)).toBe(true)
		expect(ScalaKeyIndex.isStructuralKey(lockedWithFalse)).toBe(true)
	end)

	it("should inspect the table that a hidden metatable shows instead", function()
		local withoutEq: any = setmetatable({}, { __metatable = {} })
		local withEq: any = setmetatable({}, { __metatable = { __eq = alwaysEqual } })

		expect(ScalaKeyIndex.isStructuralKey(withoutEq)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(withEq)).toBe(true)
	end)

	it("should look for __eq on a userdata whose metatable is visible", function()
		local withoutEq = newproxy(true)
		local withEq = newproxy(true)
		getmetatable(withEq).__eq = alwaysEqual

		expect(ScalaKeyIndex.isStructuralKey(newproxy(false))).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(withoutEq)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(withEq)).toBe(true)
	end)

	it("should accept Roblox datatypes that compare by value", function()
		expect(ScalaKeyIndex.isStructuralKey(Color3.new(1, 0, 0))).toBe(true)
		expect(ScalaKeyIndex.isStructuralKey(UDim2.fromScale(1, 1))).toBe(true)
		expect(ScalaKeyIndex.isStructuralKey(CFrame.new(1, 2, 3))).toBe(true)
	end)

	it("should reject instances, enum items and enums", function()
		local folder = Instance.new("Folder")

		expect(ScalaKeyIndex.isStructuralKey(folder)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(Enum.KeyCode.A)).toBe(false)
		expect(ScalaKeyIndex.isStructuralKey(Enum.KeyCode)).toBe(false)

		folder:Destroy()
	end)
end)

describe("ScalaKeyIndex.isNaN(value)", function()
	it("should be true for NaN", function()
		expect(ScalaKeyIndex.isNaN(NAN)).toBe(true)
		expect(ScalaKeyIndex.isNaN(-NAN)).toBe(true)
	end)

	it("should be false for other values", function()
		expect(ScalaKeyIndex.isNaN(0)).toBe(false)
		expect(ScalaKeyIndex.isNaN(-0)).toBe(false)
		expect(ScalaKeyIndex.isNaN(math.huge)).toBe(false)
		expect(ScalaKeyIndex.isNaN(-math.huge)).toBe(false)
		expect(ScalaKeyIndex.isNaN(nil)).toBe(false)
		expect(ScalaKeyIndex.isNaN("nan")).toBe(false)
		expect(ScalaKeyIndex.isNaN(false)).toBe(false)
		expect(ScalaKeyIndex.isNaN({})).toBe(false)
		expect(ScalaKeyIndex.isNaN(Tuple.new(1, 2))).toBe(false)
		expect(ScalaKeyIndex.isNaN(Option.none())).toBe(false)
	end)

	it("should be true for a vector with a NaN component", function()
		expect(ScalaKeyIndex.isNaN(vector.create(NAN, 0, 0))).toBe(true)
		expect(ScalaKeyIndex.isNaN(vector.create(1, 2, 3))).toBe(false)
	end)

	it("should be true for an object that is not equal to itself", function()
		local tuple = Tuple.new(NAN)

		expect(ScalaKeyIndex.isNaN(tuple)).toBe(true)
		expect(ScalaKeyIndex.isNaN(Tuple.new(1, NAN))).toBe(true)
		expect(ScalaKeyIndex.isNaN(Tuple.new(Tuple.new(NAN)))).toBe(true)
	end)

	it("should be false for an option that holds NaN, because it is equal to itself", function()
		local option = Option.some(NAN)

		expect(ScalaKeyIndex.isNaN(option)).toBe(false)
		expect(ScalaKeyIndex.isNaN(Option.some(option))).toBe(false)
		expect(ScalaKeyIndex.isNaN(Option.some(Tuple.new(NAN)))).toBe(false)
	end)

	it("should be false for a tuple that holds an option that holds NaN", function()
		expect(ScalaKeyIndex.isNaN(Tuple.new(Option.some(NAN)))).toBe(false)
	end)
end)

describe("ScalaKeyIndex:Get(key)", function()
	it("should return nil for a key that is absent", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Get("b")).toBeNil()
		expect(index:Get(1)).toBeNil()
		expect(index:Get(Tuple.new(2, 1))).toBeNil()
		expect(index:Get({})).toBeNil()
	end)

	it("should find numbers", function()
		local index = newIndex()
		index:Set(1, "one")
		index:Set(2.5, "two and a half")
		index:Set(-7, "minus seven")
		index:Set(math.huge, "infinity")

		expect(index:Get(1)).toBe("one")
		expect(index:Get(2.5)).toBe("two and a half")
		expect(index:Get(-7)).toBe("minus seven")
		expect(index:Get(math.huge)).toBe("infinity")
		expect(index:Get(2)).toBeNil()
	end)

	it("should treat 0 and -0 as the same key", function()
		local index = newIndex()
		index:Set(0, "zero")

		expect(index:Get(-0)).toBe("zero")
		expect(index:Set(-0, "negative zero")).toBe(false)
		expect(index:Get(0)).toBe("negative zero")
		expect(index:Size()).toBe(1)
	end)

	it("should find strings", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set("", 2)

		expect(index:Get("a")).toBe(1)
		expect(index:Get("")).toBe(2)
		expect(index:Get("A")).toBeNil()
	end)

	it("should keep a number and the string that spells it apart", function()
		local index = newIndex()
		index:Set(1, "number")
		index:Set("1", "string")

		expect(index:Get(1)).toBe("number")
		expect(index:Get("1")).toBe("string")
		expect(index:Size()).toBe(2)
	end)

	it("should find booleans", function()
		local index = newIndex()
		index:Set(true, "yes")
		index:Set(false, "no")

		expect(index:Get(true)).toBe("yes")
		expect(index:Get(false)).toBe("no")
		expect(index:Size()).toBe(2)
	end)

	it("should return a value that is false", function()
		local index = newIndex()
		index:Set("ordinary", false)
		index:Set(Tuple.new(1, 2), false)

		expect(index:Get("ordinary")).toBe(false)
		expect(index:Get(Tuple.new(1, 2))).toBe(false)
	end)

	it("should find tables by identity", function()
		local index = newIndex()
		local first = { 1, 2 }
		local second = { 1, 2 }
		index:Set(first, "first")

		expect(index:Get(first)).toBe("first")
		expect(index:Get(second)).toBeNil()
	end)

	it("should find functions by identity", function()
		local index = newIndex()
		local function callback() end
		index:Set(callback, "callback")

		expect(index:Get(callback)).toBe("callback")
		expect(index:Get(function() end)).toBeNil()
	end)

	it("should find tuples by value", function()
		local index = newIndex()
		index:Set(Tuple.new(1, 2), "pair")

		expect(index:Get(Tuple.new(1, 2))).toBe("pair")
		expect(index:Get(Tuple.new(1, 3))).toBeNil()
		expect(index:Get(Tuple.new(1, 2, 3))).toBeNil()
		expect(index:Get(Tuple.new(1))).toBeNil()
	end)

	it("should find options by value", function()
		local index = newIndex()
		index:Set(Option.some(1), "some")
		index:Set(Option.none(), "none")

		expect(index:Get(Option.some(1))).toBe("some")
		expect(index:Get(Option.none())).toBe("none")
		expect(index:Get(Option.some(2))).toBeNil()
	end)

	it("should find nested value objects by value", function()
		local index = newIndex()
		index:Set(Tuple.new(Option.some("a"), Tuple.new(1, 2)), "nested")

		expect(index:Get(Tuple.new(Option.some("a"), Tuple.new(1, 2)))).toBe("nested")
		expect(index:Get(Tuple.new(Option.some("b"), Tuple.new(1, 2)))).toBeNil()
	end)

	it("should keep equal looking objects of different classes apart", function()
		local index = newIndex()
		index:Set(Tuple.new(1), "tuple")
		index:Set(Option.some(1), "option")

		expect(index:Get(Tuple.new(1))).toBe("tuple")
		expect(index:Get(Option.some(1))).toBe("option")
		expect(index:Size()).toBe(2)
	end)

	it("should never match a value object with the value it holds", function()
		local index = newIndex()
		index:Set(1, "number")
		index:Set(Option.some(1), "option")

		expect(index:Get(1)).toBe("number")
		expect(index:Get(Option.some(1))).toBe("option")
	end)

	it("should find Roblox datatypes by value", function()
		local index = newIndex()
		index:Set(Color3.new(1, 0, 0), "red")
		index:Set(Vector3.new(1, 2, 3), "position")
		index:Set(UDim2.fromScale(0.5, 1), "size")

		expect(index:Get(Color3.new(1, 0, 0))).toBe("red")
		expect(index:Get(Color3.new(0, 1, 0))).toBeNil()
		expect(index:Get(Vector3.new(1, 2, 3))).toBe("position")
		expect(index:Get(Vector3.new(3, 2, 1))).toBeNil()
		expect(index:Get(UDim2.fromScale(0.5, 1))).toBe("size")
		expect(index:Size()).toBe(3)
	end)

	it("should find userdata by identity unless it defines __eq", function()
		local index = newIndex()
		local first = newproxy(true)
		local second = newproxy(true)
		local equalFirst = newproxy(true)
		local equalSecond = newproxy(true)
		getmetatable(equalFirst).__eq = alwaysEqual
		getmetatable(equalSecond).__eq = alwaysEqual
		index:Set(first, "identity")
		index:Set(equalFirst, "value")

		expect(index:Get(first)).toBe("identity")
		expect(index:Get(second)).toBeNil()
		expect(index:Get(equalSecond)).toBe("value")
		expect(index:Size()).toBe(2)
	end)

	it("should find vectors by value", function()
		local index = newIndex()
		index:Set(vector.create(1, 2, 3), "vector")

		expect(index:Get(vector.create(1, 2, 3))).toBe("vector")
		expect(index:Get(vector.create(1, 2, 4))).toBeNil()
	end)

	it("should find instances and enum items by identity", function()
		local index = newIndex()
		local folder = Instance.new("Folder")
		local other = Instance.new("Folder")
		local keyCode = Enum.KeyCode.A
		index:Set(folder, "folder")
		index:Set(keyCode, "key")

		expect(index:Get(folder)).toBe("folder")
		expect(index:Get(other)).toBeNil()
		expect(index:Get(keyCode)).toBe("key")

		folder:Destroy()
		other:Destroy()
	end)

	it("should find frozen tables by identity", function()
		local index = newIndex()
		local frozen = table.freeze({ 1, 2 })
		index:Set(frozen, "frozen")

		expect(index:Get(frozen)).toBe("frozen")
		expect(index:Get(table.freeze({ 1, 2 }))).toBeNil()
	end)

	it("should find threads and buffers by identity", function()
		local index = newIndex()
		local thread = coroutine.create(print)
		local data = buffer.create(1)
		index:Set(thread, "thread")
		index:Set(data, "buffer")

		expect(index:Get(thread)).toBe("thread")
		expect(index:Get(coroutine.create(print))).toBeNil()
		expect(index:Get(data)).toBe("buffer")
		expect(index:Get(buffer.create(1))).toBeNil()
		expect(index:Size()).toBe(2)
	end)

	it("should find userdata without a metatable by identity", function()
		local index = newIndex()
		local first = newproxy(false)
		local second = newproxy(false)
		index:Set(first, "first")

		expect(index:Get(first)).toBe("first")
		expect(index:Get(second)).toBeNil()
	end)

	it("should find an object by identity when its class only inherits __eq", function()
		local Base = {}
		Base.__index = Base
		Base.__eq = alwaysEqual
		local Derived = setmetatable({}, Base)
		Derived.__index = Derived
		local first: any = setmetatable({}, Derived)
		local second: any = setmetatable({}, Derived)
		local index = newIndex()
		index:Set(first, "first")

		expect(index:Get(first)).toBe("first")
		expect(index:Get(second)).toBeNil()
		expect(index:Set(second, "second")).toBe(true)
		expect(index:Size()).toBe(2)
	end)

	it("should find an object whose metatable is hidden by identity when it has no __eq", function()
		local Locked = { __metatable = "The metatable is locked" }
		local first: any = setmetatable({}, Locked)
		local second: any = setmetatable({}, Locked)
		local index = newIndex()
		index:Set(first, "first")

		expect(index:Get(first)).toBe("first")
		expect(index:Get(second)).toBeNil()
		expect(index:Set(second, "second")).toBe(true)
		expect(index:Get(first)).toBe("first")
		expect(index:Get(second)).toBe("second")
		expect(index:Size()).toBe(2)
	end)

	it("should find an object whose metatable is hidden by value when it has __eq", function()
		local index = newIndex()
		index:Set(newLockedNamed("a"), 1)

		expect(index:Get(newLockedNamed("a"))).toBe(1)
		expect(index:Get(newLockedNamed("b"))).toBeNil()
		expect(index:Set(newLockedNamed("a"), 2)).toBe(false)
		expect(index:Get(newLockedNamed("a"))).toBe(2)
		expect(index:Size()).toBe(1)
	end)

	it("should return nil for a value object when no value object is stored", function()
		local index = newIndex()
		index:Set("a", 1)

		expect(index:Get(Tuple.new(1, 2))).toBeNil()
		expect(index:Get(Option.none())).toBeNil()
		expect(index:Get(Color3.new(1, 0, 0))).toBeNil()
	end)

	it("should compare an absent value object once with each value object it holds", function()
		local Counted, comparisons = newCountingClass()
		local index = newIndex()
		for _, name in { "a", "b", "c" } do
			index:Set(setmetatable({ name = name }, Counted), name)
		end
		local before = comparisons()

		expect(index:Get(setmetatable({ name = "d" }, Counted))).toBeNil()
		expect(comparisons() - before).toBe(3)
	end)

	it("should return nil for a nil key", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Get(nil)).toBeNil()
	end)

	it("should return nil for a NaN key", function()
		local index = newIndex()
		index:Set(1, "one")
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Get(NAN)).toBeNil()
		expect(index:Get(vector.create(NAN, 0, 0))).toBeNil()
		expect(index:Get(Tuple.new(NAN))).toBeNil()
	end)

	it("should find an option that holds NaN by identity", function()
		local index = newIndex()
		local option = Option.some(NAN)
		index:Set(option, 1)

		expect(index:Get(option)).toBe(1)
		expect(index:Get(Option.some(NAN))).toBeNil()
	end)
end)

describe("ScalaKeyIndex:Has(key)", function()
	it("should report whether a key is stored", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Has("a")).toBe(true)
		expect(index:Has(Tuple.new(1, 2))).toBe(true)
		expect(index:Has("b")).toBe(false)
		expect(index:Has(Tuple.new(2, 1))).toBe(false)
	end)

	it("should be true for a key whose value is false", function()
		local index = newIndex()
		index:Set("ordinary", false)
		index:Set(Option.some(1), false)

		expect(index:Has("ordinary")).toBe(true)
		expect(index:Has(Option.some(1))).toBe(true)
	end)

	it("should be true for the key false", function()
		local index = newIndex()
		index:Set(false, "no")

		expect(index:Has(false)).toBe(true)
		expect(index:Has(true)).toBe(false)
	end)

	it("should be false for nil and NaN", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Has(nil)).toBe(false)
		expect(index:Has(NAN)).toBe(false)
		expect(index:Has(Tuple.new(NAN))).toBe(false)
	end)

	it("should be true for an option that holds NaN and false for another one", function()
		local index = newIndex()
		local option = Option.some(NAN)
		index:Set(option, 1)

		expect(index:Has(option)).toBe(true)
		expect(index:Has(Option.some(NAN))).toBe(false)
	end)
end)

describe("ScalaKeyIndex:Set(key, value)", function()
	it("should return true for a new key", function()
		local index = newIndex()

		expect(index:Set("a", 1)).toBe(true)
		expect(index:Set("b", 1)).toBe(true)
		expect(index:Set(Tuple.new(1, 2), 1)).toBe(true)
		expect(index:Set(Tuple.new(2, 1), 1)).toBe(true)
		expect(index:Size()).toBe(4)
	end)

	it("should return false and replace the value of a key it already has", function()
		local index = newIndex()
		index:Set("a", 1)

		expect(index:Set("a", 2)).toBe(false)
		expect(index:Get("a")).toBe(2)
		expect(index:Size()).toBe(1)
	end)

	it("should collapse two equal value objects into one entry", function()
		local index = newIndex()

		expect(index:Set(Tuple.new(1, 2), "first")).toBe(true)
		expect(index:Set(Tuple.new(1, 2), "second")).toBe(false)
		expect(index:Get(Tuple.new(1, 2))).toBe("second")
		expect(index:Size()).toBe(1)
	end)

	it("should collapse equal objects of a class that defines __eq", function()
		local index = newIndex()

		expect(index:Set(newNamed("a"), 1)).toBe(true)
		expect(index:Set(newNamed("b"), 2)).toBe(true)
		expect(index:Set(newNamed("a"), 3)).toBe(false)
		expect(index:Get(newNamed("a"))).toBe(3)
		expect(index:Get(newNamed("b"))).toBe(2)
		expect(index:Has(newNamed("c"))).toBe(false)
		expect(index:Size()).toBe(2)
	end)

	it("should replace a value that is false", function()
		local index = newIndex()
		index:Set("a", false)
		index:Set(Option.some(1), false)

		expect(index:Set("a", true)).toBe(false)
		expect(index:Set(Option.some(1), true)).toBe(false)
		expect(index:Get("a")).toBe(true)
		expect(index:Get(Option.some(1))).toBe(true)
		expect(index:Size()).toBe(2)
	end)

	it("should hold many keys of both kinds", function()
		local index = newIndex()
		for number = 1, 500 do
			index:Set(number, number * 2)
			index:Set(Tuple.new(number, "key"), number * 3)
		end

		expect(index:Size()).toBe(1000)
		expect(index:Get(1)).toBe(2)
		expect(index:Get(500)).toBe(1000)
		expect(index:Get(Tuple.new(1, "key"))).toBe(3)
		expect(index:Get(Tuple.new(250, "key"))).toBe(750)
		expect(index:Get(Tuple.new(500, "key"))).toBe(1500)
		expect(index:Get(Tuple.new(501, "key"))).toBeNil()
	end)

	it("should hold 100,000 keys", function()
		local index = newIndex()
		for number = 1, 100000 do
			index:Set(number, -number)
		end

		expect(index:Size()).toBe(100000)
		expect(index:Get(1)).toBe(-1)
		expect(index:Get(50000)).toBe(-50000)
		expect(index:Get(100000)).toBe(-100000)
		expect(index:Get(100001)).toBeNil()

		for number = 1, 100000, 2 do
			index:Remove(number)
		end

		expect(index:Size()).toBe(50000)
		expect(index:Has(1)).toBe(false)
		expect(index:Has(99999)).toBe(false)
		expect(index:Get(2)).toBe(-2)
		expect(index:Get(100000)).toBe(-100000)
	end)

	it("should store a value object as an ordinary value", function()
		local index = newIndex()
		local value = Tuple.new(NAN)
		index:Set("a", value)
		index:Set(Tuple.new(1, 2), value)

		expect(rawequal(index:Get("a"), value)).toBe(true)
		expect(rawequal(index:Get(Tuple.new(1, 2)), value)).toBe(true)
	end)

	it("should compare a new value object at most once with each value object it holds", function()
		local Counted, comparisons = newCountingClass()
		local index = newIndex()
		for _, name in { "a", "b", "c" } do
			index:Set(setmetatable({ name = name }, Counted), name)
		end
		local before = comparisons()

		expect(index:Set(setmetatable({ name = "d" }, Counted), "d")).toBe(true)
		expect(comparisons() - before).toBeLessThanOrEqual(4)
	end)

	it("should stay as it was when comparing a new key raises", function()
		local Fragile, setRaising = newFragileClass()
		local index = newIndex()
		index:Set(setmetatable({ name = "a" }, Fragile), 1)
		index:Set(setmetatable({ name = "b" }, Fragile), 2)

		setRaising(true)
		expect(function()
			index:Set(setmetatable({ name = "c" }, Fragile), 3)
		end).toThrow("comparison failed")
		expect(function()
			index:Set(setmetatable({ name = "b" }, Fragile), 4)
		end).toThrow("comparison failed")
		setRaising(false)

		expect(index:Size()).toBe(2)
		expect(index:Get(setmetatable({ name = "a" }, Fragile))).toBe(1)
		expect(index:Get(setmetatable({ name = "b" }, Fragile))).toBe(2)
		expect(index:Has(setmetatable({ name = "c" }, Fragile))).toBe(false)
		expect(index:Set(setmetatable({ name = "c" }, Fragile), 3)).toBe(true)
		expect(index:Size()).toBe(3)
	end)

	it("should reject a nil key", function()
		local index = newIndex()

		expect(function()
			index:Set(nil, 1)
		end).toThrow("[ScalaKeyIndex.Set] - nil cannot be a key")
		expect(index:Size()).toBe(0)
	end)

	it("should reject a NaN key", function()
		local index = newIndex()

		expect(function()
			index:Set(NAN, 1)
		end).toThrow("[ScalaKeyIndex.Set] - NaN cannot be a key")
		expect(function()
			index:Set(vector.create(NAN, 0, 0), 1)
		end).toThrow("[ScalaKeyIndex.Set] - NaN cannot be a key")
		expect(index:Size()).toBe(0)
	end)

	it("should reject a value object that is not equal to itself", function()
		local index = newIndex()

		expect(function()
			index:Set(Tuple.new(1, NAN), 1)
		end).toThrow("[ScalaKeyIndex.Set] - NaN cannot be a key")
		expect(function()
			index:Set(Tuple.new(NAN), 1)
		end).toThrow("[ScalaKeyIndex.Set] - NaN cannot be a key")
		expect(index:Size()).toBe(0)
	end)

	it("should accept an option that holds NaN as a key that only it is equal to", function()
		local index = newIndex()
		local option = Option.some(NAN)

		expect(index:Set(option, 1)).toBe(true)
		expect(index:Get(option)).toBe(1)
		expect(index:Has(option)).toBe(true)
		expect(index:Size()).toBe(1)
		expect(index:Set(option, 2)).toBe(false)
		expect(index:Get(option)).toBe(2)
		expect(index:Size()).toBe(1)
		expect(index:Set(Option.some(NAN), 3)).toBe(true)
		expect(index:Get(option)).toBe(2)
		expect(index:Size()).toBe(2)
	end)

	it("should accept a try that holds NaN as a key that only it is equal to", function()
		local index = newIndex()
		local success = Try.success(NAN)
		local failure = Try.failure(NAN)

		expect(index:Set(success, 1)).toBe(true)
		expect(index:Set(failure, 2)).toBe(true)
		expect(index:Get(success)).toBe(1)
		expect(index:Get(failure)).toBe(2)
		expect(index:Get(Try.success(NAN))).toBeNil()
		expect(index:Get(Try.failure(NAN))).toBeNil()
		expect(index:Size()).toBe(2)
	end)

	it("should find a key that holds an option that holds NaN by another key that holds the same option", function()
		local index = newIndex()
		local option = Option.some(NAN)

		expect(index:Set(Option.some(option), 1)).toBe(true)
		expect(index:Get(Option.some(option))).toBe(1)
		expect(index:Set(Option.some(option), 2)).toBe(false)
		expect(index:Get(Option.some(Option.some(NAN)))).toBeNil()
		expect(index:Size()).toBe(1)
	end)

	it("should reject a nil value", function()
		local index = newIndex()
		index:Set("a", 1)

		expect(function()
			index:Set("a", nil)
		end).toThrow("[ScalaKeyIndex.Set] - nil cannot be a value")
		expect(function()
			index:Set(Tuple.new(1, 2), nil)
		end).toThrow("[ScalaKeyIndex.Set] - nil cannot be a value")
		expect(index:Get("a")).toBe(1)
		expect(index:Size()).toBe(1)
	end)

	it("should accept NaN as a value", function()
		local index = newIndex()
		index:Set("a", NAN)

		expect(index:Has("a")).toBe(true)
		expect(ScalaKeyIndex.isNaN(index:Get("a"))).toBe(true)
	end)
end)

describe("ScalaKeyIndex:GetOrSet(key, value)", function()
	it("should store the value and return it with true when the key is new", function()
		local index = newIndex()

		local value, isNew = index:GetOrSet("a", 1)
		expect(value).toBe(1)
		expect(isNew).toBe(true)

		local tupleValue, tupleIsNew = index:GetOrSet(Tuple.new(1, 2), 2)
		expect(tupleValue).toBe(2)
		expect(tupleIsNew).toBe(true)

		expect(index:Get("a")).toBe(1)
		expect(index:Get(Tuple.new(1, 2))).toBe(2)
		expect(index:Size()).toBe(2)
	end)

	it("should return the value it already has with false and keep it", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		local value, isNew = index:GetOrSet("a", 10)
		expect(value).toBe(1)
		expect(isNew).toBe(false)

		local tupleValue, tupleIsNew = index:GetOrSet(Tuple.new(1, 2), 20)
		expect(tupleValue).toBe(2)
		expect(tupleIsNew).toBe(false)

		expect(index:Get("a")).toBe(1)
		expect(index:Get(Tuple.new(1, 2))).toBe(2)
		expect(index:Size()).toBe(2)
	end)

	it("should return a value that is false", function()
		local index = newIndex()
		index:Set(false, false)
		index:Set(Option.some(1), false)

		local value, isNew = index:GetOrSet(false, true)
		expect(value).toBe(false)
		expect(isNew).toBe(false)

		local optionValue, optionIsNew = index:GetOrSet(Option.some(1), true)
		expect(optionValue).toBe(false)
		expect(optionIsNew).toBe(false)
		expect(index:Size()).toBe(2)
	end)

	it("should return exactly two values", function()
		local index = newIndex()

		expect(select("#", index:GetOrSet("a", 1))).toBe(2)
		expect(select("#", index:GetOrSet("a", 2))).toBe(2)
	end)

	it("should compare a new value object at most once with each value object it holds", function()
		local Counted, comparisons = newCountingClass()
		local index = newIndex()
		for _, name in { "a", "b", "c" } do
			index:Set(setmetatable({ name = name }, Counted), name)
		end
		local before = comparisons()

		local value, isNew = index:GetOrSet(setmetatable({ name = "d" }, Counted), "d")
		expect(value).toBe("d")
		expect(isNew).toBe(true)
		expect(comparisons() - before).toBeLessThanOrEqual(4)
	end)

	it("should compare a held value object at most once with each value object it holds", function()
		local Counted, comparisons = newCountingClass()
		local index = newIndex()
		for _, name in { "a", "b", "c" } do
			index:Set(setmetatable({ name = name }, Counted), name)
		end
		local before = comparisons()

		local value, isNew = index:GetOrSet(setmetatable({ name = "c" }, Counted), "x")
		expect(value).toBe("c")
		expect(isNew).toBe(false)
		expect(comparisons() - before).toBeLessThanOrEqual(4)
	end)

	it("should hold 100,000 keys", function()
		local index = newIndex()
		for number = 1, 100000 do
			index:GetOrSet(number, -number)
		end

		expect(index:Size()).toBe(100000)
		expect(index:Get(1)).toBe(-1)
		expect(index:Get(100000)).toBe(-100000)
		expect(index:Get(100001)).toBeNil()
	end)

	it("should stay as it was when comparing a new key raises", function()
		local Fragile, setRaising = newFragileClass()
		local index = newIndex()
		index:Set(setmetatable({ name = "a" }, Fragile), 1)

		setRaising(true)
		expect(function()
			index:GetOrSet(setmetatable({ name = "b" }, Fragile), 2)
		end).toThrow("comparison failed")
		setRaising(false)

		expect(index:Size()).toBe(1)
		expect(index:Has(setmetatable({ name = "b" }, Fragile))).toBe(false)
	end)

	it("should reject a nil key", function()
		local index = newIndex()

		expect(function()
			index:GetOrSet(nil, 1)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - nil cannot be a key")
		expect(index:Size()).toBe(0)
	end)

	it("should reject a NaN key", function()
		local index = newIndex()

		expect(function()
			index:GetOrSet(NAN, 1)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - NaN cannot be a key")
		expect(function()
			index:GetOrSet(vector.create(NAN, 0, 0), 1)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - NaN cannot be a key")
		expect(function()
			index:GetOrSet(Tuple.new(NAN), 1)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - NaN cannot be a key")
		expect(index:Size()).toBe(0)
	end)

	it("should reject a nil value also for a key it already has", function()
		local index = newIndex()
		index:Set("a", 1)

		expect(function()
			index:GetOrSet("b", nil)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - nil cannot be a value")
		expect(function()
			index:GetOrSet("a", nil)
		end).toThrow("[ScalaKeyIndex.GetOrSet] - nil cannot be a value")
		expect(index:Get("a")).toBe(1)
		expect(index:Size()).toBe(1)
	end)

	it("should accept an option that holds NaN as a key that only it is equal to", function()
		local index = newIndex()
		local option = Option.some(NAN)

		local _, isNew = index:GetOrSet(option, 1)
		expect(isNew).toBe(true)

		local value, isNewAgain = index:GetOrSet(option, 2)
		expect(value).toBe(1)
		expect(isNewAgain).toBe(false)

		local _, otherIsNew = index:GetOrSet(Option.some(NAN), 3)
		expect(otherIsNew).toBe(true)
		expect(index:Size()).toBe(2)
	end)
end)

describe("ScalaKeyIndex:Remove(key)", function()
	it("should remove an ordinary key", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set("b", 2)

		expect(index:Remove("a")).toBe(true)
		expect(index:Has("a")).toBe(false)
		expect(index:Get("b")).toBe(2)
		expect(index:Size()).toBe(1)
	end)

	it("should remove a value object found by value", function()
		local index = newIndex()
		index:Set(Tuple.new(1, 2), "pair")

		expect(index:Remove(Tuple.new(1, 2))).toBe(true)
		expect(index:Has(Tuple.new(1, 2))).toBe(false)
		expect(index:Size()).toBe(0)
	end)

	it("should return false for a key that is absent", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Remove("b")).toBe(false)
		expect(index:Remove(Tuple.new(2, 1))).toBe(false)
		expect(index:Remove({})).toBe(false)
		expect(index:Size()).toBe(2)
	end)

	it("should return false for nil and NaN", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Remove(nil)).toBe(false)
		expect(index:Remove(NAN)).toBe(false)
		expect(index:Remove(Tuple.new(NAN))).toBe(false)
		expect(index:Size()).toBe(2)
	end)

	it("should remove only the option that holds NaN that it is given", function()
		local index = newIndex()
		local option = Option.some(NAN)
		local other = Option.some(NAN)
		index:Set(option, 1)
		index:Set(other, 2)

		expect(index:Remove(Option.some(NAN))).toBe(false)
		expect(index:Size()).toBe(2)
		expect(index:Remove(option)).toBe(true)
		expect(index:Has(option)).toBe(false)
		expect(index:Get(other)).toBe(2)
		expect(index:Size()).toBe(1)
		expect(index:Remove(option)).toBe(false)
		expect(index:Size()).toBe(1)
	end)

	it("should return false the second time", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Option.some(1), 2)

		expect(index:Remove("a")).toBe(true)
		expect(index:Remove("a")).toBe(false)
		expect(index:Remove(Option.some(1))).toBe(true)
		expect(index:Remove(Option.some(1))).toBe(false)
		expect(index:Size()).toBe(0)
	end)

	it("should remove a key whose value is false", function()
		local index = newIndex()
		index:Set("a", false)
		index:Set(Tuple.new(1, 2), false)

		expect(index:Remove("a")).toBe(true)
		expect(index:Remove(Tuple.new(1, 2))).toBe(true)
		expect(index:Size()).toBe(0)
	end)

	it("should keep the other value objects when one is removed from the middle", function()
		local index = newIndex()
		for number = 1, 5 do
			index:Set(Tuple.new(number, "key"), number * 10)
		end

		expect(index:Remove(Tuple.new(3, "key"))).toBe(true)
		expect(index:Size()).toBe(4)
		expect(index:Has(Tuple.new(3, "key"))).toBe(false)
		expect(index:Get(Tuple.new(1, "key"))).toBe(10)
		expect(index:Get(Tuple.new(2, "key"))).toBe(20)
		expect(index:Get(Tuple.new(4, "key"))).toBe(40)
		expect(index:Get(Tuple.new(5, "key"))).toBe(50)
	end)

	it("should keep the other value objects when the first or the last is removed", function()
		local index = newIndex()
		for number = 1, 4 do
			index:Set(Tuple.new(number), number)
		end

		expect(index:Remove(Tuple.new(1))).toBe(true)
		expect(index:Remove(Tuple.new(4))).toBe(true)
		expect(index:Size()).toBe(2)
		expect(index:Get(Tuple.new(2))).toBe(2)
		expect(index:Get(Tuple.new(3))).toBe(3)
		expect(index:Has(Tuple.new(1))).toBe(false)
		expect(index:Has(Tuple.new(4))).toBe(false)
	end)

	it("should remove every value object one by one in any order", function()
		local index = newIndex()
		for number = 1, 6 do
			index:Set(Tuple.new(number), number)
		end

		for _, number in { 2, 6, 1, 4, 5, 3 } do
			expect(index:Remove(Tuple.new(number))).toBe(true)
			expect(index:Has(Tuple.new(number))).toBe(false)
		end

		expect(index:Size()).toBe(0)
		for number = 1, 6 do
			expect(index:Has(Tuple.new(number))).toBe(false)
		end
	end)

	it("should let a removed key be stored again", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 1)
		index:Remove("a")
		index:Remove(Tuple.new(1, 2))

		expect(index:Set("a", 2)).toBe(true)
		expect(index:Set(Tuple.new(1, 2), 2)).toBe(true)
		expect(index:Get("a")).toBe(2)
		expect(index:Get(Tuple.new(1, 2))).toBe(2)
		expect(index:Size()).toBe(2)
	end)

	it("should keep every other key and value while value objects come and go", function()
		local index = newIndex()
		local stored: { [number]: boolean } = {}

		local function expectStored()
			local count = 0
			for number = 1, 12 do
				if stored[number] then
					count += 1
					expect(index:Get(Tuple.new(number))).toBe(number * 10)
				else
					expect(index:Has(Tuple.new(number))).toBe(false)
				end
			end

			expect(index:Size()).toBe(count)
		end

		local function add(number: number)
			expect(index:Set(Tuple.new(number), number * 10)).toBe(true)
			stored[number] = true
			expectStored()
		end

		local function remove(number: number)
			expect(index:Remove(Tuple.new(number))).toBe(true)
			stored[number] = false
			expectStored()
		end

		for number = 1, 8 do
			add(number)
		end

		for _, number in { 3, 8, 1 } do
			remove(number)
		end

		for _, number in { 9, 10 } do
			add(number)
		end

		for _, number in { 5, 9, 2 } do
			remove(number)
		end

		for _, number in { 3, 11, 12 } do
			add(number)
		end

		for _, number in { 10, 4, 12, 6, 7, 3, 11 } do
			remove(number)
		end

		expect(index:Size()).toBe(0)
	end)

	it("should leave the ordinary keys alone when a value object is removed", function()
		local index = newIndex()
		index:Set(1, "number")
		index:Set("1", "string")
		index:Set(Tuple.new(1), "tuple")
		index:Set(Option.some(1), "option")

		expect(index:Remove(Tuple.new(1))).toBe(true)
		expect(index:Get(1)).toBe("number")
		expect(index:Get("1")).toBe("string")
		expect(index:Get(Option.some(1))).toBe("option")
		expect(index:Remove(1)).toBe(true)
		expect(index:Get("1")).toBe("string")
		expect(index:Get(Option.some(1))).toBe("option")
		expect(index:Size()).toBe(2)
	end)

	it("should compare a value object it cannot remove once with each value object it holds", function()
		local Counted, comparisons = newCountingClass()
		local index = newIndex()
		for _, name in { "a", "b", "c" } do
			index:Set(setmetatable({ name = name }, Counted), name)
		end
		local before = comparisons()

		expect(index:Remove(setmetatable({ name = "d" }, Counted))).toBe(false)
		expect(comparisons() - before).toBe(3)
		expect(index:Size()).toBe(3)
	end)

	it("should stay as it was when comparing the key to remove raises", function()
		local Fragile, setRaising = newFragileClass()
		local index = newIndex()
		index:Set(setmetatable({ name = "a" }, Fragile), 1)
		index:Set(setmetatable({ name = "b" }, Fragile), 2)

		setRaising(true)
		expect(function()
			index:Remove(setmetatable({ name = "b" }, Fragile))
		end).toThrow("comparison failed")
		setRaising(false)

		expect(index:Size()).toBe(2)
		expect(index:Get(setmetatable({ name = "a" }, Fragile))).toBe(1)
		expect(index:Get(setmetatable({ name = "b" }, Fragile))).toBe(2)
		expect(index:Remove(setmetatable({ name = "b" }, Fragile))).toBe(true)
		expect(index:Size()).toBe(1)
	end)
end)

describe("ScalaKeyIndex:Size()", function()
	it("should count the keys of both kinds", function()
		local index = newIndex()

		expect(index:Size()).toBe(0)

		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)
		index:Set(Option.some(1), 3)

		expect(index:Size()).toBe(3)
	end)

	it("should not count a key twice", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set("a", 2)
		index:Set(Tuple.new(1, 2), 1)
		index:Set(Tuple.new(1, 2), 2)

		expect(index:Size()).toBe(2)
	end)

	it("should not change when nothing is removed", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Remove("b")
		index:Remove(Tuple.new(1, 2))

		expect(index:Size()).toBe(1)
	end)

	it("should go down by one for each key that is removed", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)
		index:Set(Option.some(1), 3)

		index:Remove("a")
		expect(index:Size()).toBe(2)

		index:Remove(Tuple.new(1, 2))
		expect(index:Size()).toBe(1)

		index:Remove(Option.some(1))
		expect(index:Size()).toBe(0)
	end)

	it("should not change when a key or a value is rejected", function()
		local index = newIndex()
		index:Set("a", 1)

		expect(function()
			index:Set(nil, 1)
		end).toThrow("[ScalaKeyIndex.Set]")
		expect(function()
			index:Set(NAN, 1)
		end).toThrow("[ScalaKeyIndex.Set]")
		expect(function()
			index:Set("b", nil)
		end).toThrow("[ScalaKeyIndex.Set]")
		expect(index:Size()).toBe(1)
	end)
end)

describe("ScalaKeyIndex:Clone()", function()
	it("should hold the same keys and values", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(false, 2)
		index:Set(Tuple.new(1, 2), 3)
		local copy = index:Clone()

		expect(rawequal(copy, index)).toBe(false)
		expect(copy:Size()).toBe(3)
		expect(copy:Get("a")).toBe(1)
		expect(copy:Get(false)).toBe(2)
		expect(copy:Get(Tuple.new(1, 2))).toBe(3)
	end)

	it("should not change the original when the copy changes", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 1)
		local copy = index:Clone()
		copy:Set("a", 2)
		copy:Set("b", 2)
		copy:Set(Tuple.new(1, 2), 2)
		copy:Set(Tuple.new(3, 4), 2)

		expect(index:Size()).toBe(2)
		expect(index:Get("a")).toBe(1)
		expect(index:Has("b")).toBe(false)
		expect(index:Get(Tuple.new(1, 2))).toBe(1)
		expect(index:Has(Tuple.new(3, 4))).toBe(false)
		expect(copy:Size()).toBe(4)
	end)

	it("should not change the copy when the original changes", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 1)
		local copy = index:Clone()
		index:Remove("a")
		index:Remove(Tuple.new(1, 2))
		index:Set("c", 3)

		expect(copy:Size()).toBe(2)
		expect(copy:Get("a")).toBe(1)
		expect(copy:Get(Tuple.new(1, 2))).toBe(1)
		expect(copy:Has("c")).toBe(false)
		expect(index:Size()).toBe(1)
	end)

	it("should not change the original when the copy removes keys", function()
		local index = newIndex()
		index:Set("a", 1)
		index:Set(Tuple.new(1, 2), 2)
		index:Set(Tuple.new(3, 4), 3)
		local copy = index:Clone()

		expect(copy:Remove("a")).toBe(true)
		expect(copy:Remove(Tuple.new(1, 2))).toBe(true)
		expect(copy:Size()).toBe(1)
		expect(copy:Get(Tuple.new(3, 4))).toBe(3)
		expect(index:Size()).toBe(3)
		expect(index:Get("a")).toBe(1)
		expect(index:Get(Tuple.new(1, 2))).toBe(2)
		expect(index:Get(Tuple.new(3, 4))).toBe(3)
	end)

	it("should return a copy that can be copied again", function()
		local index = newIndex()
		index:Set(Tuple.new(1, 2), 1)
		local first = index:Clone()
		local second = first:Clone()
		first:Set(Tuple.new(1, 2), 2)
		second:Remove(Tuple.new(1, 2))

		expect(index:Get(Tuple.new(1, 2))).toBe(1)
		expect(first:Get(Tuple.new(1, 2))).toBe(2)
		expect(second:Has(Tuple.new(1, 2))).toBe(false)
	end)

	it("should share the values instead of copying them", function()
		local index = newIndex()
		local value = { 1, 2 }
		index:Set("a", value)
		index:Set(Tuple.new(1, 2), value)
		local copy = index:Clone()

		expect(rawequal(copy:Get("a"), value)).toBe(true)
		expect(rawequal(copy:Get(Tuple.new(1, 2)), value)).toBe(true)
	end)

	it("should find an option that holds NaN in the copy by identity", function()
		local index = newIndex()
		local option = Option.some(NAN)
		index:Set(option, 1)
		local copy = index:Clone()

		expect(copy:Get(option)).toBe(1)
		expect(copy:Has(Option.some(NAN))).toBe(false)
		expect(copy:Size()).toBe(1)
	end)

	it("should copy an empty index", function()
		local copy = newIndex():Clone()
		copy:Set("a", 1)

		expect(copy:Size()).toBe(1)
	end)
end)
