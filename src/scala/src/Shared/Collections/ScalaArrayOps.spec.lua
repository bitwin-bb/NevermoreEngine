--!strict
--[[
	@class ScalaArrayOps.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0

local Bag = {}
Bag.ClassName = "Bag"
Bag.__index = Bag

function Bag.new(...: any): any
	return setmetatable({ _elements = { ... } }, Bag)
end

function Bag.ToArray(self: any): { any }
	return table.clone(self._elements)
end

function Bag.Size(self: any): number
	return #self._elements
end

local Holey = {}
Holey.ClassName = "Holey"
Holey.__index = Holey

function Holey.new(): any
	return setmetatable({}, Holey)
end

function Holey.ToArray(_self: any): { any }
	return { 1, nil, 3 }
end

function Holey.Size(_self: any): number
	return 3
end

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function isSmall(value: number): boolean
	return value < 3
end

local function double(value: number): number
	return value * 2
end

local function add(a: number, b: number): number
	return a + b
end

local function ascending(a: number, b: number): number
	return a - b
end

local function descending(a: number, b: number): number
	return b - a
end

local function firstLetter(word: string): string
	return string.sub(word, 1, 1)
end

local function byRank(a: any, b: any): number
	return a.rank - b.rank
end

local function toArrays(tuples: { any }): { { any } }
	local result = {}
	for index, tuple in tuples do
		result[index] = tuple:ToArray()
	end

	return result
end

local function pair(first: any, second: any): { any }
	return { first, second }
end

local function sameObjects(a: { any }, b: { any }): boolean
	if #a ~= #b then
		return false
	end

	for index = 1, #a do
		if not rawequal(a[index], b[index]) then
			return false
		end
	end

	return true
end

local function newRandom(seed: number): () -> number
	local state = seed

	return function(): number
		state = (state * 48271) % 2147483647
		return state
	end
end

local function insertionSorted(array: { any }, compare: (a: any, b: any) -> number): { any }
	local result = table.clone(array)
	for index = 2, #result do
		local element = result[index]
		local position = index - 1
		while position >= 1 and compare(result[position], element) > 0 do
			result[position + 1] = result[position]
			position -= 1
		end

		result[position + 1] = element
	end

	return result
end

local function newCountedValues(count: number): ({ any }, () -> number)
	local comparisons = 0
	local metatable = {
		__eq = function(a: any, b: any): boolean
			comparisons += 1
			return a.value == b.value
		end,
	}

	local values = table.create(count)
	for index = 1, count do
		values[index] = setmetatable({ value = index }, metatable)
	end

	return values, function(): number
		return comparisons
	end
end

local half = PartialFunction.new(isEven, function(value: number)
	return value / 2
end)

local function expectBadArray(message: string, call: (bad: any) -> ())
	local notArrays: { any } = { Option.some(1), Tuple.new(1, 2), 5, "abc" }
	for _, bad in notArrays do
		expect(function()
			call(bad)
		end).toThrow(message)
	end

	expect(function()
		call(nil)
	end).toThrow(message)
end

local function expectBadCallback(message: string, call: (bad: any) -> ())
	local notCallbacks: { any } = { 5, "abc", {} }
	for _, bad in notCallbacks do
		expect(function()
			call(bad)
		end).toThrow(message)
	end

	expect(function()
		call(nil)
	end).toThrow(message)
end

describe("ScalaArrayOps.isIterable(source)", function()
	it("should accept plain arrays", function()
		expect(ScalaArrayOps.isIterable({ 1, 2, 3 })).toBe(true)
		expect(ScalaArrayOps.isIterable({})).toBe(true)
		expect(ScalaArrayOps.isIterable(table.freeze({ "a" }))).toBe(true)
	end)

	it("should accept an array that also has other keys", function()
		expect(ScalaArrayOps.isIterable({ 1, 2, name = "a" })).toBe(true)
	end)

	it("should accept objects whose class has ToArray and Size", function()
		expect(ScalaArrayOps.isIterable(Bag.new(1, 2))).toBe(true)
		expect(ScalaArrayOps.isIterable(Option.some(1))).toBe(true)
		expect(ScalaArrayOps.isIterable(Option.none())).toBe(true)
		expect(ScalaArrayOps.isIterable(Option.some(nil))).toBe(true)
	end)

	it("should reject values that are not tables", function()
		expect(ScalaArrayOps.isIterable(nil)).toBe(false)
		expect(ScalaArrayOps.isIterable(1)).toBe(false)
		expect(ScalaArrayOps.isIterable("abc")).toBe(false)
		expect(ScalaArrayOps.isIterable(true)).toBe(false)
		expect(ScalaArrayOps.isIterable(print)).toBe(false)
	end)

	it("should reject dictionaries", function()
		expect(ScalaArrayOps.isIterable({ name = "a" })).toBe(false)
		expect(ScalaArrayOps.isIterable({ [2] = "b" })).toBe(false)
	end)

	it("should reject objects without both methods", function()
		local OnlyToArray = {}
		OnlyToArray.__index = OnlyToArray
		OnlyToArray.ToArray = Bag.ToArray
		local OnlySize = {}
		OnlySize.__index = OnlySize
		OnlySize.Size = Bag.Size

		expect(ScalaArrayOps.isIterable(Tuple.new(1, 2))).toBe(false)
		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, OnlyToArray))).toBe(false)
		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, OnlySize))).toBe(false)
		expect(ScalaArrayOps.isIterable(setmetatable({}, {}))).toBe(false)
	end)

	it("should only look for the methods on the class itself", function()
		local Derived = setmetatable({}, Bag)
		Derived.__index = Derived
		local DerivedWithSize = setmetatable({}, Bag)
		DerivedWithSize.__index = DerivedWithSize
		DerivedWithSize.Size = Bag.Size
		local DerivedWithToArray = setmetatable({}, Bag)
		DerivedWithToArray.__index = DerivedWithToArray
		DerivedWithToArray.ToArray = Bag.ToArray
		local withFields = setmetatable({ ToArray = Bag.ToArray, Size = Bag.Size, _elements = {} }, {})

		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, Derived))).toBe(false)
		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, DerivedWithSize))).toBe(false)
		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, DerivedWithToArray))).toBe(false)
		expect(ScalaArrayOps.isIterable(withFields)).toBe(false)
	end)

	it("should reject an object whose metatable is hidden", function()
		local Locked = { __metatable = "locked", ToArray = Bag.ToArray, Size = Bag.Size }

		expect(ScalaArrayOps.isIterable(setmetatable({ _elements = {} }, Locked))).toBe(false)
	end)

	it("should not read the elements", function()
		local calls = 0
		local Counted = {}
		Counted.__index = Counted
		function Counted.ToArray(_self: any): { any }
			calls += 1
			return {}
		end
		function Counted.Size(_self: any): number
			calls += 1
			return 0
		end

		expect(ScalaArrayOps.isIterable(setmetatable({}, Counted))).toBe(true)
		expect(calls).toBe(0)
	end)
end)

describe("ScalaArrayOps.toArray(source)", function()
	it("should return a plain array as it is", function()
		local array = { 1, 2, 3 }
		local empty = {}
		local frozen = table.freeze({ "a" })

		expect(rawequal(ScalaArrayOps.toArray(array), array)).toBe(true)
		expect(rawequal(ScalaArrayOps.toArray(empty), empty)).toBe(true)
		expect(rawequal(ScalaArrayOps.toArray(frozen), frozen)).toBe(true)
	end)

	it("should return an array that also has other keys as it is", function()
		local mixed = { 1, 2, name = "a" }

		expect(rawequal(ScalaArrayOps.toArray(mixed), mixed)).toBe(true)
	end)

	it("should return an array without holes as it is, whatever it holds and however long it is", function()
		local literal = { 1, 2, n = 2 }
		local packed = table.pack(1, 2)
		local falses = { false, true, false }
		local large = table.create(100000)
		for index = 1, 100000 do
			large[index] = index
		end

		expect(rawequal(ScalaArrayOps.toArray(literal), literal)).toBe(true)
		expect(rawequal(ScalaArrayOps.toArray(packed), packed)).toBe(true)
		expect(rawequal(ScalaArrayOps.toArray(falses), falses)).toBe(true)
		expect(rawequal(ScalaArrayOps.toArray(large), large)).toBe(true)
	end)

	it("should only look for holes among the positions", function()
		local withOtherKeys: { [any]: any } =
			{ 1, 2, [2.5] = "a", [0] = "b", [-1] = "c", [math.huge] = "d", name = "e", [true] = "f" }

		expect(rawequal(ScalaArrayOps.toArray(withOtherKeys), withOtherKeys)).toBe(true)
	end)

	it("should read the elements of a collection", function()
		expect(ScalaArrayOps.toArray(Bag.new(1, 2, 3))).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.toArray(Bag.new())).toEqual({})
	end)

	it("should read the value of an option", function()
		expect(ScalaArrayOps.toArray(Option.some(5))).toEqual({ 5 })
		expect(ScalaArrayOps.toArray(Option.some(false))).toEqual({ false })
		expect(ScalaArrayOps.toArray(Option.none())).toEqual({})
	end)

	it("should call ToArray and Size once each", function()
		local toArrayCalls = 0
		local sizeCalls = 0
		local Counted = {}
		Counted.__index = Counted
		function Counted.ToArray(_self: any): { any }
			toArrayCalls += 1
			return { 1, 2 }
		end
		function Counted.Size(_self: any): number
			sizeCalls += 1
			return 2
		end

		expect(ScalaArrayOps.toArray(setmetatable({}, Counted))).toEqual({ 1, 2 })
		expect(toArrayCalls).toBe(1)
		expect(sizeCalls).toBe(1)
	end)

	it("should reject a collection that holds nil", function()
		expect(function()
			ScalaArrayOps.toArray(Option.some(nil))
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject a collection whose array has a hole that its size does not show", function()
		local Trailing = {}
		Trailing.__index = Trailing
		function Trailing.ToArray(_self: any): { any }
			local array: { any } = { 1, 2 }
			array[10] = "x"
			return array
		end
		function Trailing.Size(_self: any): number
			return 2
		end

		expect(function()
			ScalaArrayOps.toArray(Holey.new())
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.toArray(setmetatable({}, Trailing))
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject a plain array with a nil before an element", function()
		local holeInTheMiddle: { any } = { 1, nil, 3 }
		local holeAtTheStart: { any } = { nil, 3 }
		local removed: { any } = { 1, 2, 3, 4, 5 }
		removed[2] = nil

		expect(#holeInTheMiddle).toBe(3)
		expect(#holeAtTheStart).toBe(2)
		expect(#removed).toBe(5)
		expect(function()
			ScalaArrayOps.toArray(holeInTheMiddle)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.toArray(holeAtTheStart)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.toArray(removed)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject a plain array with an element behind the position its length stops at", function()
		local sparse: { any } = { 1, 2 }
		sparse[10] = "x"
		local trailing: { any } = { 1, 2, nil, nil, nil, 6, nil, nil }

		expect(#sparse).toBe(2)
		expect(#trailing).toBe(2)
		expect(function()
			ScalaArrayOps.toArray(sparse)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.toArray(trailing)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject values that are not tables", function()
		expect(function()
			ScalaArrayOps.toArray(5)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got number")
		expect(function()
			ScalaArrayOps.toArray("abc")
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got string")
		expect(function()
			ScalaArrayOps.toArray(nil)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got nil")
		expect(function()
			ScalaArrayOps.toArray(true)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got boolean")
		expect(function()
			ScalaArrayOps.toArray(print)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got function")
	end)

	it("should reject a dictionary", function()
		expect(function()
			ScalaArrayOps.toArray({ name = "a" })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
		expect(function()
			ScalaArrayOps.toArray({ [2] = "b" })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
	end)

	it("should reject an object that is not a collection", function()
		expect(function()
			ScalaArrayOps.toArray(Tuple.new(1, 2))
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
		expect(function()
			ScalaArrayOps.toArray(setmetatable({}, {}))
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
	end)

	it("should not index the object for its methods", function()
		local withFields = setmetatable({ ToArray = Bag.ToArray, Size = Bag.Size, _elements = { 1 } }, {})

		expect(function()
			ScalaArrayOps.toArray(withFields)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
	end)

	it("should reject a ToArray that does not return an array", function()
		local returned: any = "abc"
		local Broken = {}
		Broken.__index = Broken
		function Broken.ToArray(_self: any): any
			return returned
		end
		function Broken.Size(_self: any): number
			return 3
		end

		expect(function()
			ScalaArrayOps.toArray(setmetatable({}, Broken))
		end).toThrow("[ScalaArrayOps.toArray] - ToArray did not return an array")

		returned = Bag.new(1, 2, 3)

		expect(function()
			ScalaArrayOps.toArray(setmetatable({}, Broken))
		end).toThrow("[ScalaArrayOps.toArray] - ToArray did not return an array")

		returned = nil

		expect(function()
			ScalaArrayOps.toArray(setmetatable({}, Broken))
		end).toThrow("[ScalaArrayOps.toArray] - ToArray did not return an array")
	end)
end)

describe("ScalaArrayOps.copyOf(source)", function()
	it("should copy a plain array", function()
		local array = { 1, 2, 3 }
		local copy = ScalaArrayOps.copyOf(array)

		expect(copy).toEqual({ 1, 2, 3 })
		expect(rawequal(copy, array)).toBe(false)
	end)

	it("should return an array that can be changed without changing the source", function()
		local array = table.freeze({ 1, 2, 3 })
		local copy = ScalaArrayOps.copyOf(array)
		copy[1] = 10
		table.insert(copy, 4)

		expect(table.isfrozen(copy)).toBe(false)
		expect(copy).toEqual({ 10, 2, 3, 4 })
		expect(array).toEqual({ 1, 2, 3 })
	end)

	it("should copy an empty array", function()
		local empty = {}
		local copy = ScalaArrayOps.copyOf(empty)

		expect(copy).toEqual({})
		expect(rawequal(copy, empty)).toBe(false)
	end)

	it("should leave out keys that are not positions", function()
		local copy: any = ScalaArrayOps.copyOf({ 1, 2, name = "a" })

		expect(copy).toEqual({ 1, 2 })
		expect(copy.name).toBeNil()
	end)

	it("should copy the elements of a collection", function()
		expect(ScalaArrayOps.copyOf(Bag.new(1, 2))).toEqual({ 1, 2 })
		expect(ScalaArrayOps.copyOf(Option.some(5))).toEqual({ 5 })
		expect(ScalaArrayOps.copyOf(Option.none())).toEqual({})
	end)

	it("should not hand out the array a collection returned", function()
		local internal = table.freeze({ 1, 2 })
		local Leaky = {}
		Leaky.__index = Leaky
		function Leaky.ToArray(_self: any): { any }
			return internal
		end
		function Leaky.Size(_self: any): number
			return 2
		end
		local copy = ScalaArrayOps.copyOf(setmetatable({}, Leaky))

		expect(copy).toEqual({ 1, 2 })
		expect(rawequal(copy, internal)).toBe(false)
		expect(table.isfrozen(copy)).toBe(false)
	end)

	it("should reject a plain array with a hole", function()
		local holeInTheMiddle: { any } = { 1, nil, 3 }
		local holeAtTheStart: { any } = { nil, 2 }

		expect(#holeInTheMiddle).toBe(3)
		expect(#holeAtTheStart).toBe(2)
		expect(function()
			ScalaArrayOps.copyOf(holeInTheMiddle)
		end).toThrow("[ScalaArrayOps.copyOf] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.copyOf(holeAtTheStart)
		end).toThrow("[ScalaArrayOps.copyOf] - nil cannot be an element")
	end)

	it("should reject a plain array with an element after a hole that its length stops at", function()
		local sparse: { any } = { 1, 2, [10] = "x" }
		local trailing: { any } = { 1, 2, nil, nil, nil, 6, nil, nil }

		expect(function()
			ScalaArrayOps.copyOf(sparse)
		end).toThrow("[ScalaArrayOps.copyOf] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.copyOf(trailing)
		end).toThrow("[ScalaArrayOps.copyOf] - nil cannot be an element")
	end)

	it("should reject a collection whose array has a hole that its size does not show", function()
		expect(function()
			ScalaArrayOps.copyOf(Holey.new())
		end).toThrow("[ScalaArrayOps.copyOf] - nil cannot be an element")
	end)

	it("should only look for holes among the positions", function()
		local withOtherKeys: { [any]: any } =
			{ 1, 2, [2.5] = "a", [0] = "b", [-1] = "c", [math.huge] = "d", name = "e", [true] = "f" }

		expect(ScalaArrayOps.copyOf(withOtherKeys)).toEqual({ 1, 2 })
		expect(ScalaArrayOps.copyOf(table.pack(1, 2))).toEqual({ 1, 2 })
	end)

	it("should reject what toArray rejects", function()
		expect(function()
			ScalaArrayOps.copyOf(5)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got number")
		expect(function()
			ScalaArrayOps.copyOf({ name = "a" })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
		expect(function()
			ScalaArrayOps.copyOf(Option.some(nil))
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)
end)

describe("ScalaArrayOps.mkString(array, separator, prefix, suffix)", function()
	local numbers = table.freeze({ 1, 2, 3 })

	it("should join with nothing by default", function()
		expect(ScalaArrayOps.mkString(numbers)).toBe("123")
	end)

	it("should put the separator between the elements", function()
		expect(ScalaArrayOps.mkString(numbers, ", ")).toBe("1, 2, 3")
		expect(ScalaArrayOps.mkString({ 1 }, ", ")).toBe("1")
	end)

	it("should put the prefix and the suffix around the elements", function()
		expect(ScalaArrayOps.mkString(numbers, ", ", "List(", ")")).toBe("List(1, 2, 3)")
		expect(ScalaArrayOps.mkString(numbers, nil, "[", "]")).toBe("[123]")
		expect(ScalaArrayOps.mkString(numbers, "-", "<")).toBe("<1-2-3")
		expect(ScalaArrayOps.mkString(numbers, "-", nil, ">")).toBe("1-2-3>")
	end)

	it("should return only the prefix and the suffix for an empty array", function()
		expect(ScalaArrayOps.mkString({})).toBe("")
		expect(ScalaArrayOps.mkString({}, ", ")).toBe("")
		expect(ScalaArrayOps.mkString({}, ", ", "List(", ")")).toBe("List()")
	end)

	it("should show each element with ScalaRunTime.stringOf", function()
		local elements: { any } = { Tuple.new(1, "a"), "b", true, Option.none(), 1.5 }
		local nested: { any } = { Tuple.new(1, Tuple.new(2, 3)), Tuple.new(), Tuple.new(Tuple.new("a")) }

		expect(ScalaArrayOps.mkString(elements, ", ")).toBe("(1, a), b, true, None, 1.5")
		expect(ScalaArrayOps.mkString(nested, ", ")).toBe("(1, (2, 3)), (), ((a))")
		for _, element in elements do
			expect(ScalaArrayOps.mkString({ element })).toBe(ScalaRunTime.stringOf(element))
		end
	end)

	it("should not quote strings", function()
		expect(ScalaArrayOps.mkString({ "a", "", "b c" }, "|")).toBe("a||b c")
	end)

	it("should leave the rendering rule to ScalaRunTime", function()
		expect((ScalaArrayOps :: any).stringOf).toBeNil()
	end)

	it("should reject bad arguments", function()
		expect(function()
			ScalaArrayOps.mkString(numbers, 5 :: any)
		end).toThrow("Bad separator")
		expect(function()
			ScalaArrayOps.mkString(numbers, ", ", 5 :: any)
		end).toThrow("Bad prefix")
		expect(function()
			ScalaArrayOps.mkString(numbers, ", ", "(", 5 :: any)
		end).toThrow("Bad suffix")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.mkString(bad)
		end)
	end)
end)

describe("ScalaArrayOps.equals(a, b)", function()
	it("should be true for the same elements in the same order", function()
		expect(ScalaArrayOps.equals(table.freeze({ 1, 2, 3 }), table.freeze({ 1, 2, 3 }))).toBe(true)
		expect(ScalaArrayOps.equals({ "a" }, { "a" })).toBe(true)
		expect(ScalaArrayOps.equals({}, {})).toBe(true)
	end)

	it("should be false for different lengths", function()
		expect(ScalaArrayOps.equals({ 1, 2 }, { 1, 2, 3 })).toBe(false)
		expect(ScalaArrayOps.equals({ 1, 2, 3 }, { 1, 2 })).toBe(false)
		expect(ScalaArrayOps.equals({}, { 1 })).toBe(false)
	end)

	it("should be false for different elements or a different order", function()
		expect(ScalaArrayOps.equals({ 1, 2, 3 }, { 1, 2, 4 })).toBe(false)
		expect(ScalaArrayOps.equals({ 1, 2 }, { 2, 1 })).toBe(false)
		expect(ScalaArrayOps.equals({ 1 }, { "1" })).toBe(false)
	end)

	it("should compare value objects by value and tables by identity", function()
		local inner = { 1 }

		expect(ScalaArrayOps.equals({ Tuple.new(1, 2) }, { Tuple.new(1, 2) })).toBe(true)
		expect(ScalaArrayOps.equals({ Option.some(1) }, { Option.some(2) })).toBe(false)
		expect(ScalaArrayOps.equals({ inner }, { inner })).toBe(true)
		expect(ScalaArrayOps.equals({ { 1 } }, { { 1 } })).toBe(false)
	end)

	it("should never find NaN equal", function()
		local array = { NAN }

		expect(ScalaArrayOps.equals({ NAN }, { NAN })).toBe(false)
		expect(ScalaArrayOps.equals(array, array)).toBe(false)
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.equals(bad, { 1 })
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.equals({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.map(array, f)", function()
	it("should apply f to every element", function()
		expect(ScalaArrayOps.map(table.freeze({ 1, 2, 3 }), double)).toEqual({ 2, 4, 6 })
	end)

	it("should return a new empty array for an empty array", function()
		local empty = {}
		local result = ScalaArrayOps.map(empty, double)

		expect(result).toEqual({})
		expect(rawequal(result, empty)).toBe(false)
	end)

	it("should call f once for each element, in order", function()
		local seen = {}
		ScalaArrayOps.map({ "a", "b", "c" }, function(value: string)
			table.insert(seen, value)
			return value
		end)

		expect(seen).toEqual({ "a", "b", "c" })
	end)

	it("should pass only the element to f", function()
		local argumentCounts = {}
		ScalaArrayOps.map({ "a", "b" }, function(...: any)
			table.insert(argumentCounts, select("#", ...))
			return true
		end)

		expect(argumentCounts).toEqual({ 1, 1 })
	end)

	it("should keep false as an element", function()
		local result = ScalaArrayOps.map({ 1, 2 }, isEven)

		expect(result).toEqual({ false, true })
	end)

	it("should reject a nil result", function()
		expect(function()
			ScalaArrayOps.map({ 1, 2 }, function(value: number): number?
				return if value == 2 then nil else value
			end)
		end).toThrow("[ScalaArrayOps.map] - nil cannot be an element")
	end)

	it("should let an error of f propagate and leave the array unchanged", function()
		local array = { 1, 2, 3 }

		expect(function()
			ScalaArrayOps.map(array, function(value: number): number
				if value == 2 then
					error("f failed")
				end

				return value
			end)
		end).toThrow("f failed")
		expect(array).toEqual({ 1, 2, 3 })
	end)

	it("should satisfy the functor laws", function()
		local array = table.freeze({ 1, 2, 3 })
		local identity = ScalaArrayOps.map(array, function(value: number)
			return value
		end)
		local composed = ScalaArrayOps.map(array, function(value: number)
			return double(value) + 1
		end)
		local chained = ScalaArrayOps.map(ScalaArrayOps.map(array, double), function(value: number)
			return value + 1
		end)

		expect(identity).toEqual({ 1, 2, 3 })
		expect(rawequal(identity, array)).toBe(false)
		expect(chained).toEqual(composed)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.map(bad, double)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.map({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.flatMap(array, f)", function()
	it("should join the arrays f returns", function()
		local result = ScalaArrayOps.flatMap(table.freeze({ 1, 2 }), function(value: number)
			return { value, value * 10 }
		end)

		expect(result).toEqual({ 1, 10, 2, 20 })
	end)

	it("should skip empty results", function()
		local result = ScalaArrayOps.flatMap({ 1, 2, 3 }, function(value: number)
			return if isEven(value) then {} else { value }
		end)

		expect(result).toEqual({ 1, 3 })
	end)

	it("should accept any iterable from f", function()
		local result = ScalaArrayOps.flatMap({ 1, 2, 3, 4 }, function(value: number): any
			if value == 1 then
				return Option.some("some")
			elseif value == 2 then
				return Option.none()
			elseif value == 3 then
				return Bag.new("bag", "of")
			end

			return table.freeze({ "array" })
		end)

		expect(result).toEqual({ "some", "bag", "of", "array" })
	end)

	it("should return an empty array for an empty array", function()
		local calls = 0
		local result = ScalaArrayOps.flatMap({}, function(value: number)
			calls += 1
			return { value }
		end)

		expect(result).toEqual({})
		expect(calls).toBe(0)
	end)

	it("should not hand out an array f returned", function()
		local inner = { 1, 2 }
		local result = ScalaArrayOps.flatMap({ "a" }, function(_value: string)
			return inner
		end)

		expect(result).toEqual({ 1, 2 })
		expect(rawequal(result, inner)).toBe(false)
	end)

	it("should reject a result that is not iterable", function()
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(value: number)
				return value
			end)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got number")
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(_value: number)
				return nil
			end)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got nil")
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(value: number)
				return Tuple.new(value, value)
			end)
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
	end)

	it("should reject a nil element", function()
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(_value: number)
				return Option.some(nil)
			end)
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject a nil element in an array f returns", function()
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(value: number): { any }
				return { value, nil, value }
			end)
		end).toThrow("[ScalaArrayOps.flatMap] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.flatMap({ 1, 2 }, function(value: number): { any }
				return { nil, value }
			end)
		end).toThrow("[ScalaArrayOps.flatMap] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(value: number): { any }
				return { value, [5] = value }
			end)
		end).toThrow("[ScalaArrayOps.flatMap] - nil cannot be an element")
	end)

	it("should reject a collection from f whose array has a hole that its size does not show", function()
		expect(function()
			ScalaArrayOps.flatMap({ 1 }, function(_value: number)
				return Holey.new()
			end)
		end).toThrow("[ScalaArrayOps.flatMap] - nil cannot be an element")
	end)

	it("should keep false as an element", function()
		local result = ScalaArrayOps.flatMap({ 1, 2 }, function(value: number)
			return { isEven(value), false }
		end)

		expect(result).toEqual({ false, false, true, false })
	end)

	it("should call f once for each element, in order, and use only its first result", function()
		local seen = {}
		local result = ScalaArrayOps.flatMap({ "a", "b", "c" }, function(value: string): ...any
			table.insert(seen, value)
			return { value }, { "ignored" }
		end)

		expect(seen).toEqual({ "a", "b", "c" })
		expect(result).toEqual({ "a", "b", "c" })
	end)

	it("should satisfy the monad laws", function()
		local function unit(value: number)
			return { value }
		end
		local function f(value: number)
			return { value, value + 1 }
		end
		local function g(value: number)
			return { value * 10 }
		end
		local array = table.freeze({ 1, 2, 3 })

		expect(ScalaArrayOps.flatMap(unit(5), f)).toEqual(f(5))
		expect(ScalaArrayOps.flatMap(array, unit)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.flatMap(ScalaArrayOps.flatMap(array, f), g)).toEqual(
			ScalaArrayOps.flatMap(array, function(value: number)
				return ScalaArrayOps.flatMap(f(value), g)
			end)
		)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.flatMap(bad, double)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.flatMap({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.flatten(array)", function()
	it("should join arrays", function()
		local nested = table.freeze({ table.freeze({ 1, 2 }), table.freeze({}), table.freeze({ 3 }) })

		expect(ScalaArrayOps.flatten(nested)).toEqual({ 1, 2, 3 })
	end)

	it("should join any iterable", function()
		local nested: { any } = { Option.some(1), Option.none(), Bag.new(2, 3), { 4 } }

		expect(ScalaArrayOps.flatten(nested)).toEqual({ 1, 2, 3, 4 })
	end)

	it("should remove only one level of nesting", function()
		local inner = { 2 }
		local outer: { any } = { 1, inner }
		local result = ScalaArrayOps.flatten({ outer })

		expect(result).toHaveLength(2)
		expect(result[1]).toBe(1)
		expect(rawequal(result[2], inner)).toBe(true)
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.flatten({})).toEqual({})
		expect(ScalaArrayOps.flatten({ {}, {} })).toEqual({})
	end)

	it("should not hand out an inner array", function()
		local inner = { 1, 2 }
		local result = ScalaArrayOps.flatten({ inner })

		expect(result).toEqual({ 1, 2 })
		expect(rawequal(result, inner)).toBe(false)
	end)

	it("should reject an element that is not iterable", function()
		expect(function()
			ScalaArrayOps.flatten({ { 1 }, 2 } :: { any })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got number")
		expect(function()
			ScalaArrayOps.flatten({ "ab" })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got string")
		expect(function()
			ScalaArrayOps.flatten({ Tuple.new(1, 2) })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
		expect(function()
			ScalaArrayOps.flatten({ { name = "a" } })
		end).toThrow("[ScalaArrayOps.toArray] - expected an array or a collection, got table")
	end)

	it("should reject a nil element in an inner array", function()
		local holeInTheMiddle: { any } = { 1, nil, 3 }
		local holeAtTheStart: { any } = { nil, 2 }
		local sparse: { any } = { 1, [5] = 2 }

		expect(function()
			ScalaArrayOps.flatten({ { 0 }, holeInTheMiddle })
		end).toThrow("[ScalaArrayOps.flatten] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.flatten({ holeAtTheStart })
		end).toThrow("[ScalaArrayOps.flatten] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.flatten({ sparse })
		end).toThrow("[ScalaArrayOps.flatten] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.flatten({ Option.some(nil) })
		end).toThrow("[ScalaArrayOps.toArray] - nil cannot be an element")
	end)

	it("should reject a collection whose array has a hole that its size does not show", function()
		expect(function()
			ScalaArrayOps.flatten({ { 0 }, Holey.new() })
		end).toThrow("[ScalaArrayOps.flatten] - nil cannot be an element")
	end)

	it("should keep false as an element", function()
		expect(ScalaArrayOps.flatten({ { false }, { true, false } })).toEqual({ false, true, false })
	end)

	it("should agree with flatMap", function()
		local nested = table.freeze({ table.freeze({ 1, 2 }), table.freeze({}), table.freeze({ 3 }) })
		local viaFlatMap = ScalaArrayOps.flatMap(nested, function(inner: { number })
			return inner
		end)

		expect(ScalaArrayOps.flatten(nested)).toEqual(viaFlatMap)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.flatten(bad)
		end)
	end)
end)

describe("ScalaArrayOps.filter(array, predicate)", function()
	it("should keep the elements that pass", function()
		expect(ScalaArrayOps.filter(table.freeze({ 1, 2, 3, 4 }), isEven)).toEqual({ 2, 4 })
	end)

	it("should return an empty array when nothing passes", function()
		expect(ScalaArrayOps.filter({ 1, 3 }, isEven)).toEqual({})
		expect(ScalaArrayOps.filter({}, isEven)).toEqual({})
	end)

	it("should return a new array when everything passes", function()
		local array = { 2, 4 }
		local result = ScalaArrayOps.filter(array, isEven)

		expect(result).toEqual({ 2, 4 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should call the predicate once for each element", function()
		local seen = {}
		ScalaArrayOps.filter({ 1, 2, 3 }, function(value: number)
			table.insert(seen, value)
			return true
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should treat any truthy result as passing", function()
		local result = ScalaArrayOps.filter({ "a1", "b", "c3" }, function(value: string): any
			return string.match(value, "%d")
		end)

		expect(result).toEqual({ "a1", "c3" })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.filter(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.filter({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.filterNot(array, predicate)", function()
	it("should keep the elements that fail", function()
		expect(ScalaArrayOps.filterNot(table.freeze({ 1, 2, 3, 4 }), isEven)).toEqual({ 1, 3 })
	end)

	it("should return an empty array when everything passes", function()
		expect(ScalaArrayOps.filterNot({ 2, 4 }, isEven)).toEqual({})
		expect(ScalaArrayOps.filterNot({}, isEven)).toEqual({})
	end)

	it("should return a new array when nothing passes", function()
		local array = { 1, 3 }
		local result = ScalaArrayOps.filterNot(array, isEven)

		expect(result).toEqual({ 1, 3 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should complement filter", function()
		local array = table.freeze({ 5, 2, 8, 1, 4 })
		local kept = ScalaArrayOps.filter(array, isEven)
		local dropped = ScalaArrayOps.filterNot(array, isEven)

		expect(kept).toEqual({ 2, 8, 4 })
		expect(dropped).toEqual({ 5, 1 })
		expect(#kept + #dropped).toBe(#array)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.filterNot(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.filterNot({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.collect(array, partialFunction)", function()
	it("should map the elements the partial function is defined for", function()
		expect(ScalaArrayOps.collect(table.freeze({ 1, 2, 3, 4 }), half)).toEqual({ 1, 2 })
	end)

	it("should return an empty array when it is defined for none", function()
		expect(ScalaArrayOps.collect({ 1, 3 }, half)).toEqual({})
		expect(ScalaArrayOps.collect({}, half)).toEqual({})
	end)

	it("should check the domain once for each element", function()
		local checks = 0
		local applications = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, function(value: number)
			applications += 1
			return value
		end)

		expect(ScalaArrayOps.collect({ 1, 2, 3, 4 }, counted)).toEqual({ 2, 4 })
		expect(checks).toBe(4)
		expect(applications).toBe(2)
	end)

	it("should keep false as an element", function()
		local negate = PartialFunction.fromFunction(function(value: boolean)
			return not value
		end)

		expect(ScalaArrayOps.collect({ true, false }, negate)).toEqual({ false, true })
	end)

	it("should reject a nil result", function()
		local toNil = PartialFunction.fromFunction(function(_value: number)
			return nil
		end)

		expect(function()
			ScalaArrayOps.collect({ 1 }, toNil)
		end).toThrow("[ScalaArrayOps.collect] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.collect(bad, half)
		end)
	end)

	it("should reject a value that is not a partial function", function()
		expectBadCallback("Bad partialFunction", function(bad: any)
			ScalaArrayOps.collect({ 1 }, bad)
		end)
		expect(function()
			ScalaArrayOps.collect({ 1 }, double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("ScalaArrayOps.reverse(array)", function()
	it("should reverse the order", function()
		expect(ScalaArrayOps.reverse(table.freeze({ 1, 2, 3 }))).toEqual({ 3, 2, 1 })
		expect(ScalaArrayOps.reverse({ 1, 2, 3, 4 })).toEqual({ 4, 3, 2, 1 })
	end)

	it("should return a new array for an empty or a single element array", function()
		local empty = {}
		local single = { "a" }

		expect(ScalaArrayOps.reverse(empty)).toEqual({})
		expect(rawequal(ScalaArrayOps.reverse(empty), empty)).toBe(false)
		expect(ScalaArrayOps.reverse(single)).toEqual({ "a" })
		expect(rawequal(ScalaArrayOps.reverse(single), single)).toBe(false)
	end)

	it("should give the original when applied twice", function()
		local array = table.freeze({ 3, 1, 2 })

		expect(ScalaArrayOps.reverse(ScalaArrayOps.reverse(array))).toEqual({ 3, 1, 2 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.reverse(bad)
		end)
	end)
end)

describe("ScalaArrayOps.distinct(array)", function()
	it("should keep the first of equal elements", function()
		expect(ScalaArrayOps.distinct(table.freeze({ 1, 2, 1, 3, 2 }))).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.distinct({ "b", "a", "b" })).toEqual({ "b", "a" })
	end)

	it("should return a new array when there are no duplicates", function()
		local array = { 1, 2, 3 }
		local result = ScalaArrayOps.distinct(array)

		expect(result).toEqual({ 1, 2, 3 })
		expect(rawequal(result, array)).toBe(false)
		expect(ScalaArrayOps.distinct({})).toEqual({})
	end)

	it("should tell false, 0 and an empty string apart", function()
		local mixed: { any } = { false, 0, "", false, 0, "", true, 1, "1" }
		local expected: { any } = { false, 0, "", true, 1, "1" }

		expect(ScalaArrayOps.distinct(mixed)).toEqual(expected)
	end)

	it("should treat 0 and -0 as equal", function()
		expect(ScalaArrayOps.distinct({ 0, -0 })).toHaveLength(1)
	end)

	it("should compare value objects by value", function()
		local first = Tuple.new(1, 2)
		local result = ScalaArrayOps.distinct({ first, Tuple.new(3, 4), Tuple.new(1, 2) })

		expect(result).toHaveLength(2)
		expect(rawequal(result[1], first)).toBe(true)
		expect(result[2] == Tuple.new(3, 4)).toBe(true)
	end)

	it("should compare tables by identity", function()
		local shared = { 1 }
		local other = { 1 }
		local result = ScalaArrayOps.distinct({ shared, other, shared })

		expect(sameObjects(result, { shared, other })).toBe(true)
	end)

	it("should keep every NaN", function()
		local result = ScalaArrayOps.distinct({ NAN, 1, NAN, 1 })

		expect(result).toHaveLength(3)
		expect(result[1] ~= result[1]).toBe(true)
		expect(result[2]).toBe(1)
		expect(result[3] ~= result[3]).toBe(true)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.distinct(bad)
		end)
	end)
end)

describe("ScalaArrayOps.distinctBy(array, f)", function()
	it("should keep the first element of each key", function()
		local words = table.freeze({ "apple", "avocado", "banana", "blueberry", "cherry" })

		expect(ScalaArrayOps.distinctBy(words, firstLetter)).toEqual({ "apple", "banana", "cherry" })
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.distinctBy({}, firstLetter)).toEqual({})
	end)

	it("should return a new array when every key is different", function()
		local words = { "apple", "banana" }
		local result = ScalaArrayOps.distinctBy(words, firstLetter)

		expect(result).toEqual({ "apple", "banana" })
		expect(rawequal(result, words)).toBe(false)
	end)

	it("should call f once for each element", function()
		local calls = 0
		ScalaArrayOps.distinctBy({ 1, 2, 3, 4 }, function(value: number)
			calls += 1
			return value % 2
		end)

		expect(calls).toBe(4)
	end)

	it("should compare keys by value", function()
		local result = ScalaArrayOps.distinctBy({ 1, 2, 3, 4, 5 }, function(value: number)
			return Tuple.new(value % 2, "key")
		end)

		expect(result).toEqual({ 1, 2 })
	end)

	it("should treat a key of false like any other key", function()
		expect(ScalaArrayOps.distinctBy({ 1, 2, 3, 4 }, isEven)).toEqual({ 1, 2 })
	end)

	it("should treat nil keys as equal to each other", function()
		local result = ScalaArrayOps.distinctBy({ 1, 2, 3, 4 }, function(value: number): string?
			return if isEven(value) then "even" else nil
		end)

		expect(result).toEqual({ 1, 2 })
	end)

	it("should never treat NaN keys as equal", function()
		local result = ScalaArrayOps.distinctBy({ 1, 2, 3 }, function(_value: number)
			return NAN
		end)

		expect(result).toEqual({ 1, 2, 3 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.distinctBy(bad, double)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.distinctBy({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.sorted(array, compare)", function()
	it("should sort with the comparison function", function()
		local array = table.freeze({ 3, 1, 2 })

		expect(ScalaArrayOps.sorted(array, ascending)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.sorted(array, descending)).toEqual({ 3, 2, 1 })
	end)

	it("should return a new array for an empty or a single element array", function()
		local empty = {}
		local single = { 1 }

		expect(ScalaArrayOps.sorted(empty, ascending)).toEqual({})
		expect(rawequal(ScalaArrayOps.sorted(empty, ascending), empty)).toBe(false)
		expect(ScalaArrayOps.sorted(single, ascending)).toEqual({ 1 })
		expect(rawequal(ScalaArrayOps.sorted(single, ascending), single)).toBe(false)
	end)

	it("should not call the comparison function for fewer than two elements", function()
		local calls = 0
		local function counting(a: number, b: number): number
			calls += 1
			return a - b
		end
		ScalaArrayOps.sorted({}, counting)
		ScalaArrayOps.sorted({ 1 }, counting)

		expect(calls).toBe(0)
	end)

	it("should return a new array for an array that is already sorted", function()
		local array = { 1, 2, 3, 4, 5 }
		local result = ScalaArrayOps.sorted(array, ascending)

		expect(result).toEqual({ 1, 2, 3, 4, 5 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should sort an array in reverse order", function()
		expect(ScalaArrayOps.sorted({ 7, 6, 5, 4, 3, 2, 1 }, ascending)).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
	end)

	it("should keep duplicates", function()
		expect(ScalaArrayOps.sorted({ 2, 1, 2, 1, 2 }, ascending)).toEqual({ 1, 1, 2, 2, 2 })
	end)

	it("should sort strings with a comparison function for strings", function()
		local function alphabetical(a: string, b: string): number
			return if a < b then -1 elseif a > b then 1 else 0
		end

		expect(ScalaArrayOps.sorted({ "pear", "apple", "fig" }, alphabetical)).toEqual({ "apple", "fig", "pear" })
	end)

	it("should keep the order of elements that compare as equal", function()
		local a1 = { rank = 1, name = "a1" }
		local a2 = { rank = 1, name = "a2" }
		local b1 = { rank = 2, name = "b1" }
		local b2 = { rank = 2, name = "b2" }
		local c1 = { rank = 3, name = "c1" }
		local result = ScalaArrayOps.sorted({ b1, c1, a1, b2, a2 }, byRank)

		expect(sameObjects(result, { a1, a2, b1, b2, c1 })).toBe(true)
	end)

	it("should keep the order of an array in which everything compares as equal", function()
		local elements = {}
		for index = 1, 37 do
			elements[index] = { rank = 0, position = index }
		end
		local result = ScalaArrayOps.sorted(elements, byRank)

		expect(sameObjects(result, elements)).toBe(true)
	end)

	it("should agree with a stable reference sort for every size up to 70", function()
		local random = newRandom(20261203)
		for size = 0, 70 do
			local elements = {}
			for index = 1, size do
				elements[index] = { rank = random() % 7, position = index }
			end
			local snapshot = table.clone(elements)
			local result = ScalaArrayOps.sorted(elements, byRank)

			expect(sameObjects(result, insertionSorted(elements, byRank))).toBe(true)
			expect(sameObjects(elements, snapshot)).toBe(true)
		end
	end)

	it("should agree with a stable reference sort for runs that are partly sorted", function()
		local random = newRandom(7)
		for size = 60, 67 do
			local elements = {}
			for index = 1, size do
				local rank = if index <= 40 then index // 3 else random() % 20
				elements[index] = { rank = rank, position = index }
			end

			expect(sameObjects(ScalaArrayOps.sorted(elements, byRank), insertionSorted(elements, byRank))).toBe(true)
		end
	end)

	it("should sort 30,000 elements", function()
		local random = newRandom(99)
		local elements = table.create(30000)
		for index = 1, 30000 do
			elements[index] = random() % 1000
		end
		local result = ScalaArrayOps.sorted(elements, ascending)
		local ordered = true
		for index = 2, #result do
			if result[index - 1] > result[index] then
				ordered = false
				break
			end
		end

		expect(result).toHaveLength(30000)
		expect(ordered).toBe(true)
		expect(ScalaArrayOps.sum(result)).toBe(ScalaArrayOps.sum(elements))
	end)

	it("should read a NaN result as a tie", function()
		local first = { rank = math.huge, name = "first" }
		local second = { rank = math.huge, name = "second" }
		local third = { rank = math.huge, name = "third" }
		local low = { rank = 1, name = "low" }

		expect(sameObjects(ScalaArrayOps.sorted({ first, second }, byRank), { first, second })).toBe(true)
		expect(sameObjects(ScalaArrayOps.sorted({ first, second, low, third }, byRank), { low, first, second, third })).toBe(
			true
		)
	end)

	it("should keep the order of an array for a comparison function that only returns NaN", function()
		local calls = 0
		local elements = {}
		for index = 1, 37 do
			elements[index] = { position = index }
		end
		local result = ScalaArrayOps.sorted(elements, function(_a: any, _b: any): number
			calls += 1
			return NAN
		end)

		expect(sameObjects(result, elements)).toBe(true)
		expect(calls > 0).toBe(true)
	end)

	it("should read a NaN result exactly as zero, also for a comparison function that is not consistent", function()
		type Ranked = { rank: number }

		local ranks = { 1, math.huge, -math.huge, NAN }
		local base = #ranks
		local function subtract(a: Ranked, b: Ranked): number
			return a.rank - b.rank
		end
		local function zeroForNaN(a: Ranked, b: Ranked): number
			local order = a.rank - b.rank
			return if order ~= order then 0 else order
		end
		local sorts = 0
		local differences = 0

		for size = 0, 5 do
			for code = 0, base ^ size - 1 do
				local array: { Ranked } = table.create(size)
				local rest = code
				for index = 1, size do
					array[index] = { rank = ranks[rest % base + 1] }
					rest //= base
				end

				sorts += 1
				if not sameObjects(ScalaArrayOps.sorted(array, subtract), ScalaArrayOps.sorted(array, zeroForNaN)) then
					differences += 1
				end
			end
		end

		expect(sorts).toBe(1365)
		expect(differences).toBe(0)
	end)

	it("should sort numbers that include both infinities by subtraction", function()
		local numbers = { math.huge, 3, -math.huge, math.huge, 1, -math.huge }

		expect(ScalaArrayOps.sorted(numbers, ascending)).toEqual({ -math.huge, -math.huge, 1, 3, math.huge, math.huge })
		expect(ScalaArrayOps.sorted(numbers, descending)).toEqual({ math.huge, math.huge, 3, 1, -math.huge, -math.huge })
	end)

	it("should use only the first result of the comparison function", function()
		local result = ScalaArrayOps.sorted({ 3, 1, 2 }, function(a: number, b: number): ...number
			return a - b, 100
		end)

		expect(result).toEqual({ 1, 2, 3 })
	end)

	it("should let an error of the comparison function propagate and leave the array unchanged", function()
		local array = { 3, 1, 2 }

		expect(function()
			ScalaArrayOps.sorted(array, function(_a: number, _b: number): number
				error("compare failed")
			end)
		end).toThrow("compare failed")
		expect(array).toEqual({ 3, 1, 2 })
	end)

	it("should let the comparison function yield", function()
		local resumes = 0
		local thread = coroutine.create(function(): { number }
			return ScalaArrayOps.sorted({ 3, 1, 2 }, function(a: number, b: number): number
				coroutine.yield()
				return a - b
			end)
		end)
		local ok, result = coroutine.resume(thread)
		while ok and coroutine.status(thread) == "suspended" do
			resumes += 1
			ok, result = coroutine.resume(thread)
		end

		expect(ok).toBe(true)
		expect(resumes > 0).toBe(true)
		expect(result).toEqual({ 1, 2, 3 })
	end)

	it("should reject a comparison function that does not return a number", function()
		expect(function()
			ScalaArrayOps.sorted({ 2, 1 }, function(a: number, b: number): any
				return a < b
			end)
		end).toThrow("[ScalaArrayOps.sorted] - compare must return a number")
	end)

	it("should reject a comparison function that stops returning a number", function()
		local calls = 0

		expect(function()
			ScalaArrayOps.sorted({ 1, 2, 3, 4 }, function(a: number, b: number): any
				calls += 1
				return if calls <= 2 then a - b else nil
			end)
		end).toThrow("[ScalaArrayOps.sorted] - compare must return a number")
		expect(calls).toBe(3)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.sorted(bad, ascending)
		end)
	end)

	it("should reject a comparison function that is not a function", function()
		expectBadCallback("Bad compare", function(bad: any)
			ScalaArrayOps.sorted({ 2, 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.take(array, n)", function()
	local array = table.freeze({ 1, 2, 3 })

	it("should return the first n elements", function()
		expect(ScalaArrayOps.take(array, 1)).toEqual({ 1 })
		expect(ScalaArrayOps.take(array, 2)).toEqual({ 1, 2 })
	end)

	it("should return nothing for a count of zero or less", function()
		expect(ScalaArrayOps.take(array, 0)).toEqual({})
		expect(ScalaArrayOps.take(array, -1)).toEqual({})
		expect(ScalaArrayOps.take(array, -math.huge)).toEqual({})
	end)

	it("should return a new array of everything for a count of the size or more", function()
		local all = ScalaArrayOps.take(array, 3)

		expect(all).toEqual({ 1, 2, 3 })
		expect(rawequal(all, array)).toBe(false)
		expect(ScalaArrayOps.take(array, 4)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.take(array, math.huge)).toEqual({ 1, 2, 3 })
	end)

	it("should round a count that is not whole down", function()
		expect(ScalaArrayOps.take(array, 2.9)).toEqual({ 1, 2 })
		expect(ScalaArrayOps.take(array, 0.5)).toEqual({})
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.take({}, 2)).toEqual({})
	end)

	it("should reject a count that is not a number", function()
		expect(function()
			ScalaArrayOps.take(array, "2" :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.take(array, nil :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.take(array, NAN)
		end).toThrow("Bad n")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.take(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.takeRight(array, n)", function()
	local array = table.freeze({ 1, 2, 3 })

	it("should return the last n elements", function()
		expect(ScalaArrayOps.takeRight(array, 1)).toEqual({ 3 })
		expect(ScalaArrayOps.takeRight(array, 2)).toEqual({ 2, 3 })
	end)

	it("should return nothing for a count of zero or less", function()
		expect(ScalaArrayOps.takeRight(array, 0)).toEqual({})
		expect(ScalaArrayOps.takeRight(array, -1)).toEqual({})
		expect(ScalaArrayOps.takeRight(array, -math.huge)).toEqual({})
	end)

	it("should return a new array of everything for a count of the size or more", function()
		local all = ScalaArrayOps.takeRight(array, 3)

		expect(all).toEqual({ 1, 2, 3 })
		expect(rawequal(all, array)).toBe(false)
		expect(ScalaArrayOps.takeRight(array, 4)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.takeRight(array, math.huge)).toEqual({ 1, 2, 3 })
	end)

	it("should round a count that is not whole down", function()
		expect(ScalaArrayOps.takeRight(array, 2.9)).toEqual({ 2, 3 })
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.takeRight({}, 2)).toEqual({})
	end)

	it("should reject a count that is not a number", function()
		expect(function()
			ScalaArrayOps.takeRight(array, "2" :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.takeRight(array, NAN)
		end).toThrow("Bad n")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.takeRight(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.drop(array, n)", function()
	local array = table.freeze({ 1, 2, 3 })

	it("should leave out the first n elements", function()
		expect(ScalaArrayOps.drop(array, 1)).toEqual({ 2, 3 })
		expect(ScalaArrayOps.drop(array, 2)).toEqual({ 3 })
	end)

	it("should return a new array of everything for a count of zero or less", function()
		local all = ScalaArrayOps.drop(array, 0)

		expect(all).toEqual({ 1, 2, 3 })
		expect(rawequal(all, array)).toBe(false)
		expect(ScalaArrayOps.drop(array, -1)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.drop(array, -math.huge)).toEqual({ 1, 2, 3 })
	end)

	it("should return nothing for a count of the size or more", function()
		expect(ScalaArrayOps.drop(array, 3)).toEqual({})
		expect(ScalaArrayOps.drop(array, 4)).toEqual({})
		expect(ScalaArrayOps.drop(array, math.huge)).toEqual({})
	end)

	it("should round a count that is not whole down", function()
		expect(ScalaArrayOps.drop(array, 1.9)).toEqual({ 2, 3 })
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.drop({}, 2)).toEqual({})
	end)

	it("should give the original together with take", function()
		for _, n in { -1, 0, 1, 2, 3, 4, 1.5 } do
			local joined = ScalaArrayOps.concat(ScalaArrayOps.take(array, n), ScalaArrayOps.drop(array, n))

			expect(joined).toEqual({ 1, 2, 3 })
		end
	end)

	it("should reject a count that is not a number", function()
		expect(function()
			ScalaArrayOps.drop(array, "2" :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.drop(array, NAN)
		end).toThrow("Bad n")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.drop(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.dropRight(array, n)", function()
	local array = table.freeze({ 1, 2, 3 })

	it("should leave out the last n elements", function()
		expect(ScalaArrayOps.dropRight(array, 1)).toEqual({ 1, 2 })
		expect(ScalaArrayOps.dropRight(array, 2)).toEqual({ 1 })
	end)

	it("should return a new array of everything for a count of zero or less", function()
		local all = ScalaArrayOps.dropRight(array, 0)

		expect(all).toEqual({ 1, 2, 3 })
		expect(rawequal(all, array)).toBe(false)
		expect(ScalaArrayOps.dropRight(array, -1)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.dropRight(array, -math.huge)).toEqual({ 1, 2, 3 })
	end)

	it("should return nothing for a count of the size or more", function()
		expect(ScalaArrayOps.dropRight(array, 3)).toEqual({})
		expect(ScalaArrayOps.dropRight(array, 4)).toEqual({})
		expect(ScalaArrayOps.dropRight(array, math.huge)).toEqual({})
	end)

	it("should round a count that is not whole down", function()
		expect(ScalaArrayOps.dropRight(array, 1.9)).toEqual({ 1, 2 })
	end)

	it("should return an empty array for an empty array", function()
		expect(ScalaArrayOps.dropRight({}, 2)).toEqual({})
	end)

	it("should give the original together with takeRight", function()
		for _, n in { -1, 0, 1, 2, 3, 4, 1.5 } do
			local joined = ScalaArrayOps.concat(ScalaArrayOps.dropRight(array, n), ScalaArrayOps.takeRight(array, n))

			expect(joined).toEqual({ 1, 2, 3 })
		end
	end)

	it("should reject a count that is not a number", function()
		expect(function()
			ScalaArrayOps.dropRight(array, "2" :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.dropRight(array, NAN)
		end).toThrow("Bad n")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.dropRight(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.takeWhile(array, predicate)", function()
	it("should return the elements before the first one that fails", function()
		expect(ScalaArrayOps.takeWhile(table.freeze({ 1, 2, 5, 1 }), isSmall)).toEqual({ 1, 2 })
	end)

	it("should return nothing when the first element fails", function()
		expect(ScalaArrayOps.takeWhile({ 5, 1, 2 }, isSmall)).toEqual({})
		expect(ScalaArrayOps.takeWhile({}, isSmall)).toEqual({})
	end)

	it("should return a new array of everything when every element passes", function()
		local array = { 1, 2 }
		local result = ScalaArrayOps.takeWhile(array, isSmall)

		expect(result).toEqual({ 1, 2 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local seen = {}
		ScalaArrayOps.takeWhile({ 1, 2, 5, 1, 2 }, function(value: number)
			table.insert(seen, value)
			return isSmall(value)
		end)

		expect(seen).toEqual({ 1, 2, 5 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.takeWhile(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.takeWhile({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.dropWhile(array, predicate)", function()
	it("should return the elements from the first one that fails", function()
		expect(ScalaArrayOps.dropWhile(table.freeze({ 1, 2, 5, 1 }), isSmall)).toEqual({ 5, 1 })
	end)

	it("should return a new array of everything when the first element fails", function()
		local array = { 5, 1, 2 }
		local result = ScalaArrayOps.dropWhile(array, isSmall)

		expect(result).toEqual({ 5, 1, 2 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should return nothing when every element passes", function()
		expect(ScalaArrayOps.dropWhile({ 1, 2 }, isSmall)).toEqual({})
		expect(ScalaArrayOps.dropWhile({}, isSmall)).toEqual({})
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local seen = {}
		ScalaArrayOps.dropWhile({ 1, 2, 5, 1, 2 }, function(value: number)
			table.insert(seen, value)
			return isSmall(value)
		end)

		expect(seen).toEqual({ 1, 2, 5 })
	end)

	it("should give the original together with takeWhile", function()
		local array = table.freeze({ 1, 2, 5, 1 })
		local joined =
			ScalaArrayOps.concat(ScalaArrayOps.takeWhile(array, isSmall), ScalaArrayOps.dropWhile(array, isSmall))

		expect(joined).toEqual({ 1, 2, 5, 1 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.dropWhile(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.dropWhile({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.slice(array, from, to)", function()
	local letters = table.freeze({ "a", "b", "c", "d" })

	it("should include both ends", function()
		expect(ScalaArrayOps.slice(letters, 2, 3)).toEqual({ "b", "c" })
		expect(ScalaArrayOps.slice(letters, 1, 1)).toEqual({ "a" })
		expect(ScalaArrayOps.slice(letters, 4, 4)).toEqual({ "d" })
	end)

	it("should return a new array for the whole range", function()
		local all = ScalaArrayOps.slice(letters, 1, 4)

		expect(all).toEqual({ "a", "b", "c", "d" })
		expect(rawequal(all, letters)).toBe(false)
	end)

	it("should be empty when from is greater than to", function()
		expect(ScalaArrayOps.slice(letters, 3, 2)).toEqual({})
		expect(ScalaArrayOps.slice(letters, 4, 1)).toEqual({})
	end)

	it("should stop at the ends of the array", function()
		expect(ScalaArrayOps.slice(letters, 0, 2)).toEqual({ "a", "b" })
		expect(ScalaArrayOps.slice(letters, -5, 2)).toEqual({ "a", "b" })
		expect(ScalaArrayOps.slice(letters, 3, 10)).toEqual({ "c", "d" })
		expect(ScalaArrayOps.slice(letters, -math.huge, math.huge)).toEqual({ "a", "b", "c", "d" })
	end)

	it("should be empty for a range outside the array", function()
		expect(ScalaArrayOps.slice(letters, 5, 9)).toEqual({})
		expect(ScalaArrayOps.slice(letters, -3, 0)).toEqual({})
		expect(ScalaArrayOps.slice(letters, math.huge, math.huge)).toEqual({})
		expect(ScalaArrayOps.slice({}, 1, 3)).toEqual({})
	end)

	it("should round positions that are not whole down", function()
		expect(ScalaArrayOps.slice(letters, 1.9, 3.9)).toEqual({ "a", "b", "c" })
		expect(ScalaArrayOps.slice(letters, 1.7, 1.2)).toEqual({ "a" })
		expect(ScalaArrayOps.slice(letters, 0.5, 0.9)).toEqual({})
	end)

	it("should reject positions that are not numbers", function()
		expect(function()
			ScalaArrayOps.slice(letters, "1" :: any, 2)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.slice(letters, NAN, 2)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.slice(letters, 1, nil :: any)
		end).toThrow("Bad to")
		expect(function()
			ScalaArrayOps.slice(letters, 1, NAN)
		end).toThrow("Bad to")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.slice(bad, 1, 1)
		end)
	end)
end)

describe("ScalaArrayOps.updated(array, index, element)", function()
	local letters = table.freeze({ "a", "b", "c" })

	it("should replace the element at the position", function()
		expect(ScalaArrayOps.updated(letters, 2, "x")).toEqual({ "a", "x", "c" })
		expect(ScalaArrayOps.updated(letters, 1, "x")).toEqual({ "x", "b", "c" })
		expect(ScalaArrayOps.updated(letters, 3, "x")).toEqual({ "a", "b", "x" })
	end)

	it("should leave the original unchanged", function()
		local array = { 1, 2, 3 }
		local result = ScalaArrayOps.updated(array, 1, 10)

		expect(array).toEqual({ 1, 2, 3 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should reject a position outside the array", function()
		expect(function()
			ScalaArrayOps.updated(letters, 0, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: 0")
		expect(function()
			ScalaArrayOps.updated(letters, 4, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: 4")
		expect(function()
			ScalaArrayOps.updated(letters, -1, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: -1")
		expect(function()
			ScalaArrayOps.updated({}, 1, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: 1")
	end)

	it("should reject a position that is not whole", function()
		expect(function()
			ScalaArrayOps.updated(letters, 1.5, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: 1.5")
		expect(function()
			ScalaArrayOps.updated(letters, NAN, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds")
		expect(function()
			ScalaArrayOps.updated(letters, math.huge, "x")
		end).toThrow("[ScalaArrayOps.updated] - index out of bounds: inf")
	end)

	it("should reject a position that is not a number", function()
		expect(function()
			ScalaArrayOps.updated(letters, "1" :: any, "x")
		end).toThrow("Bad index")
	end)

	it("should reject a nil element", function()
		expect(function()
			ScalaArrayOps.updated(letters, 1, nil :: any)
		end).toThrow("[ScalaArrayOps.updated] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.updated(bad, 1, 1)
		end)
	end)
end)

describe("ScalaArrayOps.patch(array, from, other, replaced)", function()
	local numbers = table.freeze({ 1, 2, 3, 4, 5 })

	it("should replace elements with the other array", function()
		expect(ScalaArrayOps.patch(numbers, 2, table.freeze({ 9, 9 }), 2)).toEqual({ 1, 9, 9, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, 2, { 9, 9 }, 3)).toEqual({ 1, 9, 9, 5 })
		expect(ScalaArrayOps.patch(numbers, 1, { 9 }, 1)).toEqual({ 9, 2, 3, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, 5, { 9 }, 1)).toEqual({ 1, 2, 3, 4, 9 })
	end)

	it("should insert when nothing is replaced", function()
		expect(ScalaArrayOps.patch(numbers, 2, { 9 }, 0)).toEqual({ 1, 9, 2, 3, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, 1, { 9 }, 0)).toEqual({ 9, 1, 2, 3, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, 6, { 9 }, 0)).toEqual({ 1, 2, 3, 4, 5, 9 })
	end)

	it("should remove when the other array is empty", function()
		expect(ScalaArrayOps.patch(numbers, 2, {}, 3)).toEqual({ 1, 5 })
		expect(ScalaArrayOps.patch(numbers, 1, {}, 5)).toEqual({})
	end)

	it("should return a new array when nothing changes", function()
		local result = ScalaArrayOps.patch(numbers, 3, {}, 0)

		expect(result).toEqual({ 1, 2, 3, 4, 5 })
		expect(rawequal(result, numbers)).toBe(false)
	end)

	it("should treat a position before the start as the start", function()
		expect(ScalaArrayOps.patch(numbers, 0, { 9 }, 1)).toEqual({ 9, 2, 3, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, -3, { 9 }, 0)).toEqual({ 9, 1, 2, 3, 4, 5 })
		expect(ScalaArrayOps.patch(numbers, -math.huge, { 9 }, 2)).toEqual({ 9, 3, 4, 5 })
	end)

	it("should append for a position past the end", function()
		expect(ScalaArrayOps.patch(numbers, 6, { 9 }, 3)).toEqual({ 1, 2, 3, 4, 5, 9 })
		expect(ScalaArrayOps.patch(numbers, 10, { 9 }, 3)).toEqual({ 1, 2, 3, 4, 5, 9 })
		expect(ScalaArrayOps.patch(numbers, math.huge, { 9 }, 0)).toEqual({ 1, 2, 3, 4, 5, 9 })
	end)

	it("should replace only what exists", function()
		expect(ScalaArrayOps.patch(numbers, 4, { 9 }, 10)).toEqual({ 1, 2, 3, 9 })
		expect(ScalaArrayOps.patch(numbers, 4, { 9 }, math.huge)).toEqual({ 1, 2, 3, 9 })
		expect(ScalaArrayOps.patch(numbers, 2, { 9 }, -1)).toEqual({ 1, 9, 2, 3, 4, 5 })
	end)

	it("should patch an empty array", function()
		expect(ScalaArrayOps.patch({}, 1, { 1, 2 }, 0)).toEqual({ 1, 2 })
		expect(ScalaArrayOps.patch({}, 5, { 1, 2 }, 3)).toEqual({ 1, 2 })
		expect(ScalaArrayOps.patch({}, 1, {}, 0)).toEqual({})
	end)

	it("should patch an array with itself", function()
		local array = { 1, 2, 3 }

		expect(ScalaArrayOps.patch(array, 2, array, 1)).toEqual({ 1, 1, 2, 3, 3 })
		expect(array).toEqual({ 1, 2, 3 })
	end)

	it("should round numbers that are not whole down", function()
		expect(ScalaArrayOps.patch(numbers, 2.9, { 9 }, 1.9)).toEqual({ 1, 9, 3, 4, 5 })
	end)

	it("should reject bad arguments", function()
		expect(function()
			ScalaArrayOps.patch(numbers, "1" :: any, { 9 }, 1)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.patch(numbers, NAN, { 9 }, 1)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.patch(numbers, 1, { 9 }, nil :: any)
		end).toThrow("Bad replaced")
		expect(function()
			ScalaArrayOps.patch(numbers, 1, { 9 }, NAN)
		end).toThrow("Bad replaced")
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.patch(bad, 1, { 9 }, 0)
		end)
		expectBadArray("Bad other", function(bad: any)
			ScalaArrayOps.patch({ 1 }, 1, bad, 0)
		end)
	end)
end)

describe("ScalaArrayOps.padTo(array, length, element)", function()
	it("should append the element until the array is long enough", function()
		expect(ScalaArrayOps.padTo(table.freeze({ 1, 2 }), 4, 0)).toEqual({ 1, 2, 0, 0 })
		expect(ScalaArrayOps.padTo({}, 2, "x")).toEqual({ "x", "x" })
	end)

	it("should return a new array of the same elements when it is long enough", function()
		local array = { 1, 2, 3 }
		local result = ScalaArrayOps.padTo(array, 3, 0)

		expect(result).toEqual({ 1, 2, 3 })
		expect(rawequal(result, array)).toBe(false)
		expect(ScalaArrayOps.padTo(array, 2, 0)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.padTo(array, 0, 0)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.padTo(array, -5, 0)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.padTo(array, -math.huge, 0)).toEqual({ 1, 2, 3 })
	end)

	it("should round a length that is not whole down", function()
		expect(ScalaArrayOps.padTo({ 1 }, 2.9, 0)).toEqual({ 1, 0 })
	end)

	it("should reject a nil element", function()
		expect(function()
			ScalaArrayOps.padTo({ 1 }, 3, nil :: any)
		end).toThrow("[ScalaArrayOps.padTo] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.padTo({ 1 }, 0, nil :: any)
		end).toThrow("[ScalaArrayOps.padTo] - nil cannot be an element")
	end)

	it("should reject a length that is not a finite number", function()
		expect(function()
			ScalaArrayOps.padTo({ 1 }, "3" :: any, 0)
		end).toThrow("Bad length")
		expect(function()
			ScalaArrayOps.padTo({ 1 }, NAN, 0)
		end).toThrow("Bad length")
		expect(function()
			ScalaArrayOps.padTo({ 1 }, math.huge, 0)
		end).toThrow("Bad length")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.padTo(bad, 1, 0)
		end)
	end)
end)

describe("ScalaArrayOps.prepended(array, element)", function()
	it("should add the element in front", function()
		expect(ScalaArrayOps.prepended(table.freeze({ 2, 3 }), 1)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.prepended({}, 1)).toEqual({ 1 })
	end)

	it("should leave the original unchanged", function()
		local array = { 2, 3 }
		ScalaArrayOps.prepended(array, 1)

		expect(array).toEqual({ 2, 3 })
	end)

	it("should accept false as an element", function()
		expect(ScalaArrayOps.prepended({ true }, false)).toEqual({ false, true })
	end)

	it("should reject a nil element", function()
		expect(function()
			ScalaArrayOps.prepended({ 1 }, nil :: any)
		end).toThrow("[ScalaArrayOps.prepended] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.prepended(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.appended(array, element)", function()
	it("should add the element at the end", function()
		expect(ScalaArrayOps.appended(table.freeze({ 1, 2 }), 3)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.appended({}, 1)).toEqual({ 1 })
	end)

	it("should leave the original unchanged", function()
		local array = { 1, 2 }
		ScalaArrayOps.appended(array, 3)

		expect(array).toEqual({ 1, 2 })
	end)

	it("should accept false as an element", function()
		expect(ScalaArrayOps.appended({ true }, false)).toEqual({ true, false })
	end)

	it("should reject a nil element", function()
		expect(function()
			ScalaArrayOps.appended({ 1 }, nil :: any)
		end).toThrow("[ScalaArrayOps.appended] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.appended(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.concat(a, b)", function()
	it("should put the elements of b after the elements of a", function()
		expect(ScalaArrayOps.concat(table.freeze({ 1, 2 }), table.freeze({ 3 }))).toEqual({ 1, 2, 3 })
	end)

	it("should return a new array when either side is empty", function()
		local array = { 1, 2 }
		local empty = {}
		local left = ScalaArrayOps.concat(array, empty)
		local right = ScalaArrayOps.concat(empty, array)
		local both = ScalaArrayOps.concat(empty, empty)

		expect(left).toEqual({ 1, 2 })
		expect(rawequal(left, array)).toBe(false)
		expect(right).toEqual({ 1, 2 })
		expect(rawequal(right, array)).toBe(false)
		expect(both).toEqual({})
		expect(rawequal(both, empty)).toBe(false)
	end)

	it("should join an array with itself", function()
		local array = { 1, 2 }

		expect(ScalaArrayOps.concat(array, array)).toEqual({ 1, 2, 1, 2 })
		expect(array).toEqual({ 1, 2 })
	end)

	it("should be associative", function()
		local a, b, c = { 1 }, { 2, 3 }, { 4 }

		expect(ScalaArrayOps.concat(ScalaArrayOps.concat(a, b), c)).toEqual(
			ScalaArrayOps.concat(a, ScalaArrayOps.concat(b, c))
		)
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.concat(bad, { 1 })
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.concat({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.zip(a, b)", function()
	it("should pair the elements by position", function()
		local zipped = ScalaArrayOps.zip(table.freeze({ 1, 2 }), table.freeze({ "a", "b" }))

		expect(toArrays(zipped)).toEqual({ pair(1, "a"), pair(2, "b") })
	end)

	it("should make tuples of two", function()
		local zipped: { any } = ScalaArrayOps.zip({ 1 }, { "a" })

		expect(Tuple.isTuple(zipped[1])).toBe(true)
		expect(zipped[1].n).toBe(2)
		expect(zipped[1] == Tuple.new(1, "a")).toBe(true)
	end)

	it("should be as long as the shorter array", function()
		expect(toArrays(ScalaArrayOps.zip({ 1, 2, 3 }, { "a" }))).toEqual({ pair(1, "a") })
		expect(toArrays(ScalaArrayOps.zip({ 1 }, { "a", "b", "c" }))).toEqual({ pair(1, "a") })
	end)

	it("should be empty when either array is empty", function()
		expect(ScalaArrayOps.zip({}, { 1, 2 })).toEqual({})
		expect(ScalaArrayOps.zip({ 1, 2 }, {})).toEqual({})
		expect(ScalaArrayOps.zip({}, {})).toEqual({})
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.zip(bad, { 1 })
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.zip({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.zipAll(a, b, thisElement, thatElement)", function()
	it("should fill in for the shorter second array", function()
		local zipped = ScalaArrayOps.zipAll(table.freeze({ 1, 2, 3 }), table.freeze({ "a" }), 0, "-")

		expect(toArrays(zipped)).toEqual({ pair(1, "a"), pair(2, "-"), pair(3, "-") })
	end)

	it("should fill in for the shorter first array", function()
		local zipped = ScalaArrayOps.zipAll({ 1 }, { "a", "b", "c" }, 0, "-")

		expect(toArrays(zipped)).toEqual({ pair(1, "a"), pair(0, "b"), pair(0, "c") })
	end)

	it("should behave like zip for arrays of the same length", function()
		local zipped = ScalaArrayOps.zipAll({ 1, 2 }, { "a", "b" }, 0, "-")

		expect(toArrays(zipped)).toEqual({ pair(1, "a"), pair(2, "b") })
	end)

	it("should fill in everything for an empty array", function()
		expect(toArrays(ScalaArrayOps.zipAll({}, { "a", "b" }, 0, "-"))).toEqual({ pair(0, "a"), pair(0, "b") })
		expect(toArrays(ScalaArrayOps.zipAll({ 1, 2 }, {}, 0, "-"))).toEqual({ pair(1, "-"), pair(2, "-") })
		expect(ScalaArrayOps.zipAll({}, {}, 0, "-")).toEqual({})
	end)

	it("should accept false as a stand in", function()
		local zipped = ScalaArrayOps.zipAll({ true }, { "a", "b" }, false, "-")

		expect(toArrays(zipped)).toEqual({ pair(true, "a"), pair(false, "b") })
	end)

	it("should reject a nil stand in even when it is not needed", function()
		expect(function()
			ScalaArrayOps.zipAll({ 1 }, { "a" }, nil :: any, "-")
		end).toThrow("[ScalaArrayOps.zipAll] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.zipAll({ 1 }, { "a" }, 0, nil :: any)
		end).toThrow("[ScalaArrayOps.zipAll] - nil cannot be an element")
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.zipAll(bad, { 1 }, 0, 0)
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.zipAll({ 1 }, bad, 0, 0)
		end)
	end)
end)

describe("ScalaArrayOps.zipWithIndex(array)", function()
	it("should pair every element with its position, starting at 1", function()
		local zipped = ScalaArrayOps.zipWithIndex(table.freeze({ "a", "b", "c" }))

		expect(toArrays(zipped)).toEqual({ pair("a", 1), pair("b", 2), pair("c", 3) })
	end)

	it("should make tuples of two", function()
		local zipped: { any } = ScalaArrayOps.zipWithIndex({ "a" })

		expect(Tuple.isTuple(zipped[1])).toBe(true)
		expect(zipped[1].n).toBe(2)
	end)

	it("should be empty for an empty array", function()
		expect(ScalaArrayOps.zipWithIndex({})).toEqual({})
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.zipWithIndex(bad)
		end)
	end)
end)

describe("ScalaArrayOps.grouped(array, size)", function()
	local numbers = table.freeze({ 1, 2, 3, 4, 5 })

	it("should split into arrays of the size", function()
		expect(ScalaArrayOps.grouped(numbers, 2)).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(ScalaArrayOps.grouped({ 1, 2, 3, 4 }, 2)).toEqual({ { 1, 2 }, { 3, 4 } })
		expect(ScalaArrayOps.grouped(numbers, 1)).toEqual({ { 1 }, { 2 }, { 3 }, { 4 }, { 5 } })
	end)

	it("should return one group for a size of the length or more", function()
		local groups = ScalaArrayOps.grouped(numbers, 5)

		expect(groups).toEqual({ { 1, 2, 3, 4, 5 } })
		expect(rawequal(groups[1], numbers)).toBe(false)
		expect(ScalaArrayOps.grouped(numbers, 9)).toEqual({ { 1, 2, 3, 4, 5 } })
	end)

	it("should return no groups for an empty array", function()
		expect(ScalaArrayOps.grouped({}, 2)).toEqual({})
	end)

	it("should give the original when flattened", function()
		for size = 1, 6 do
			expect(ScalaArrayOps.flatten(ScalaArrayOps.grouped(numbers, size))).toEqual({ 1, 2, 3, 4, 5 })
		end
	end)

	it("should reject a size that is not a positive whole number", function()
		local badSizes: { any } = { 0, -1, 1.5, NAN, math.huge, "2" }
		for _, size in badSizes do
			expect(function()
				ScalaArrayOps.grouped(numbers, size)
			end).toThrow("Bad size")
		end
		expect(function()
			ScalaArrayOps.grouped(numbers, nil :: any)
		end).toThrow("Bad size")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.grouped(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.sliding(array, size, step)", function()
	it("should move one position at a time by default", function()
		expect(ScalaArrayOps.sliding(table.freeze({ 1, 2, 3, 4 }), 2)).toEqual({ { 1, 2 }, { 2, 3 }, { 3, 4 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5 }, 3)).toEqual({ { 1, 2, 3 }, { 2, 3, 4 }, { 3, 4, 5 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3 }, 1)).toEqual({ { 1 }, { 2 }, { 3 } })
	end)

	it("should move by the step", function()
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5 }, 3, 2)).toEqual({ { 1, 2, 3 }, { 3, 4, 5 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5, 6 }, 2, 2)).toEqual({ { 1, 2 }, { 3, 4 }, { 5, 6 } })
	end)

	it("should cut the last window off at the end", function()
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5 }, 2, 2)).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4 }, 3, 2)).toEqual({ { 1, 2, 3 }, { 3, 4 } })
	end)

	it("should skip elements when the step is greater than the size", function()
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5, 6 }, 2, 3)).toEqual({ { 1, 2 }, { 4, 5 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5, 6, 7 }, 2, 3)).toEqual({ { 1, 2 }, { 4, 5 }, { 7 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4, 5 }, 1, 3)).toEqual({ { 1 }, { 4 } })
	end)

	it("should not start a window after one that reached the end", function()
		expect(ScalaArrayOps.sliding({ 1, 2, 3 }, 3)).toEqual({ { 1, 2, 3 } })
		expect(ScalaArrayOps.sliding({ 1, 2, 3, 4 }, 3)).toEqual({ { 1, 2, 3 }, { 2, 3, 4 } })
	end)

	it("should return one window for an array shorter than the size", function()
		local array = { 1, 2, 3 }
		local result = ScalaArrayOps.sliding(array, 5)

		expect(result).toEqual({ { 1, 2, 3 } })
		expect(rawequal(result[1], array)).toBe(false)
		expect(ScalaArrayOps.sliding(array, 5, 2)).toEqual({ { 1, 2, 3 } })
	end)

	it("should return no windows for an empty array", function()
		expect(ScalaArrayOps.sliding({}, 2)).toEqual({})
		expect(ScalaArrayOps.sliding({}, 2, 3)).toEqual({})
	end)

	it("should behave like grouped when the step is the size", function()
		local numbers = table.freeze({ 1, 2, 3, 4, 5, 6, 7 })
		for size = 1, 8 do
			expect(ScalaArrayOps.sliding(numbers, size, size)).toEqual(ScalaArrayOps.grouped(numbers, size))
		end
	end)

	it("should reject a size or a step that is not a positive whole number", function()
		local badNumbers: { any } = { 0, -1, 1.5, NAN, math.huge, "2" }
		for _, bad in badNumbers do
			expect(function()
				ScalaArrayOps.sliding({ 1, 2, 3 }, bad)
			end).toThrow("Bad size")
			expect(function()
				ScalaArrayOps.sliding({ 1, 2, 3 }, 2, bad)
			end).toThrow("Bad step")
		end
		expect(function()
			ScalaArrayOps.sliding({ 1, 2, 3 }, nil :: any)
		end).toThrow("Bad size")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.sliding(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.scanLeft(array, zero, f)", function()
	it("should return every intermediate result, starting with zero", function()
		expect(ScalaArrayOps.scanLeft(table.freeze({ 1, 2, 3 }), 0, add)).toEqual({ 0, 1, 3, 6 })
	end)

	it("should pass the accumulator first", function()
		local result = ScalaArrayOps.scanLeft({ "a", "b" }, "", function(text: string, letter: string)
			return text .. letter
		end)

		expect(result).toEqual({ "", "a", "ab" })
	end)

	it("should return only zero for an empty array", function()
		local calls = 0
		local result = ScalaArrayOps.scanLeft({}, 5, function(total: number, value: number)
			calls += 1
			return total + value
		end)

		expect(result).toEqual({ 5 })
		expect(calls).toBe(0)
	end)

	it("should end with the result of foldLeft", function()
		local array = table.freeze({ 4, 5, 6 })
		local scanned = ScalaArrayOps.scanLeft(array, 1, add)

		expect(scanned).toHaveLength(4)
		expect(scanned[4]).toBe(ScalaArrayOps.foldLeft(array, 1, add))
	end)

	it("should reject a nil zero or result", function()
		expect(function()
			ScalaArrayOps.scanLeft({ 1 }, nil :: any, add)
		end).toThrow("[ScalaArrayOps.scanLeft] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.scanLeft({ 1 }, 0, function(_total: number, _value: number): any
				return nil
			end)
		end).toThrow("[ScalaArrayOps.scanLeft] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.scanLeft(bad, 0, add)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.scanLeft({ 1 }, 0, bad)
		end)
	end)
end)

describe("ScalaArrayOps.scanRight(array, zero, f)", function()
	it("should return every intermediate result, ending with zero", function()
		expect(ScalaArrayOps.scanRight(table.freeze({ 1, 2, 3 }), 0, add)).toEqual({ 6, 5, 3, 0 })
	end)

	it("should pass the element first and start from the last element", function()
		local result = ScalaArrayOps.scanRight({ "a", "b" }, "", function(letter: string, text: string)
			return text .. letter
		end)

		expect(result).toEqual({ "ba", "b", "" })
	end)

	it("should return only zero for an empty array", function()
		local calls = 0
		local result = ScalaArrayOps.scanRight({}, 5, function(value: number, total: number)
			calls += 1
			return total + value
		end)

		expect(result).toEqual({ 5 })
		expect(calls).toBe(0)
	end)

	it("should start with the result of foldRight", function()
		local array = table.freeze({ 4, 5, 6 })
		local scanned = ScalaArrayOps.scanRight(array, 1, add)

		expect(scanned).toHaveLength(4)
		expect(scanned[1]).toBe(ScalaArrayOps.foldRight(array, 1, add))
	end)

	it("should reject a nil zero or result", function()
		expect(function()
			ScalaArrayOps.scanRight({ 1 }, nil :: any, add)
		end).toThrow("[ScalaArrayOps.scanRight] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.scanRight({ 1 }, 0, function(_value: number, _total: number): any
				return nil
			end)
		end).toThrow("[ScalaArrayOps.scanRight] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.scanRight(bad, 0, add)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.scanRight({ 1 }, 0, bad)
		end)
	end)
end)

describe("ScalaArrayOps.tails(array)", function()
	it("should return every ending, from the whole array to the empty one", function()
		expect(ScalaArrayOps.tails(table.freeze({ 1, 2, 3 }))).toEqual({ { 1, 2, 3 }, { 2, 3 }, { 3 }, {} })
	end)

	it("should return one empty array for an empty array", function()
		expect(ScalaArrayOps.tails({})).toEqual({ {} })
	end)

	it("should return new arrays", function()
		local array = { 1, 2 }
		local result = ScalaArrayOps.tails(array)

		expect(result).toHaveLength(3)
		expect(rawequal(result[1], array)).toBe(false)
		expect(rawequal(result[2], result[3])).toBe(false)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.tails(bad)
		end)
	end)
end)

describe("ScalaArrayOps.inits(array)", function()
	it("should return every beginning, from the whole array to the empty one", function()
		expect(ScalaArrayOps.inits(table.freeze({ 1, 2, 3 }))).toEqual({ { 1, 2, 3 }, { 1, 2 }, { 1 }, {} })
	end)

	it("should return one empty array for an empty array", function()
		expect(ScalaArrayOps.inits({})).toEqual({ {} })
	end)

	it("should return new arrays", function()
		local array = { 1, 2 }
		local result = ScalaArrayOps.inits(array)

		expect(result).toHaveLength(3)
		expect(rawequal(result[1], array)).toBe(false)
		expect(rawequal(result[2], result[3])).toBe(false)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.inits(bad)
		end)
	end)
end)

describe("ScalaArrayOps.diff(a, b)", function()
	it("should remove one element of a for each equal element of b", function()
		expect(ScalaArrayOps.diff(table.freeze({ 1, 2, 2, 3 }), table.freeze({ 2, 3, 4 }))).toEqual({ 1, 2 })
		expect(ScalaArrayOps.diff({ 1, 2, 1, 2, 1 }, { 1, 1 })).toEqual({ 2, 2, 1 })
		expect(ScalaArrayOps.diff({ 1, 1, 1 }, { 1, 1, 1, 1 })).toEqual({})
	end)

	it("should return a new array of everything when b removes nothing", function()
		local array = { 1, 2, 3 }
		local result = ScalaArrayOps.diff(array, {})

		expect(result).toEqual({ 1, 2, 3 })
		expect(rawequal(result, array)).toBe(false)
		expect(ScalaArrayOps.diff(array, { 4, 5 })).toEqual({ 1, 2, 3 })
	end)

	it("should be empty for an empty array", function()
		expect(ScalaArrayOps.diff({}, { 1, 2 })).toEqual({})
		expect(ScalaArrayOps.diff({}, {})).toEqual({})
	end)

	it("should be empty for an array and itself", function()
		local array = { 1, 2, 2 }

		expect(ScalaArrayOps.diff(array, array)).toEqual({})
		expect(array).toEqual({ 1, 2, 2 })
	end)

	it("should compare value objects by value", function()
		local kept = Tuple.new(3, 4)
		local result = ScalaArrayOps.diff({ Tuple.new(1, 2), kept, Tuple.new(1, 2) }, { Tuple.new(1, 2) })

		expect(result).toHaveLength(2)
		expect(rawequal(result[1], kept)).toBe(true)
		expect(result[2] == Tuple.new(1, 2)).toBe(true)
	end)

	it("should compare tables by identity", function()
		local shared = { 1 }
		local other = { 1 }

		expect(sameObjects(ScalaArrayOps.diff({ shared, other }, { shared }), { other })).toBe(true)
	end)

	it("should tell false apart from the other elements", function()
		local elements: { any } = { false, 0, false, true }
		local expected: { any } = { 0, false, true }

		expect(ScalaArrayOps.diff(elements, { false })).toEqual(expected)
	end)

	it("should never remove NaN", function()
		local result = ScalaArrayOps.diff({ NAN, 1 }, { NAN, 1 })

		expect(result).toHaveLength(1)
		expect(result[1] ~= result[1]).toBe(true)
	end)

	it("should compare nothing when a is empty", function()
		local values, comparisons = newCountedValues(200)

		expect(ScalaArrayOps.diff({}, values)).toEqual({})
		expect(comparisons()).toBe(0)
	end)

	it("should compare each element of b only with the different elements of a", function()
		local values, comparisons = newCountedValues(200)
		local result = ScalaArrayOps.diff({ values[1], values[2], values[1] }, values)

		expect(sameObjects(result, { values[1] })).toBe(true)
		expect(comparisons()).toBeLessThan(3 * 200)
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.diff(bad, { 1 })
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.diff({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.intersect(a, b)", function()
	it("should keep one element of a for each equal element of b", function()
		expect(ScalaArrayOps.intersect(table.freeze({ 1, 2, 2, 3 }), table.freeze({ 2, 3, 4 }))).toEqual({ 2, 3 })
		expect(ScalaArrayOps.intersect({ 1, 2, 1, 2, 1 }, { 1, 1, 2 })).toEqual({ 1, 2, 1 })
		expect(ScalaArrayOps.intersect({ 1, 1 }, { 1, 1, 1 })).toEqual({ 1, 1 })
	end)

	it("should keep the order of a", function()
		expect(ScalaArrayOps.intersect({ 3, 1, 2 }, { 1, 2, 3 })).toEqual({ 3, 1, 2 })
	end)

	it("should be empty when the arrays share nothing", function()
		expect(ScalaArrayOps.intersect({ 1, 2 }, { 3, 4 })).toEqual({})
		expect(ScalaArrayOps.intersect({ 1, 2 }, {})).toEqual({})
		expect(ScalaArrayOps.intersect({}, { 1, 2 })).toEqual({})
	end)

	it("should return a new array when everything is shared", function()
		local array = { 1, 2 }
		local result = ScalaArrayOps.intersect(array, { 2, 1 })

		expect(result).toEqual({ 1, 2 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should keep everything for an array and itself", function()
		local array = { 1, 2, 2 }
		local result = ScalaArrayOps.intersect(array, array)

		expect(result).toEqual({ 1, 2, 2 })
		expect(rawequal(result, array)).toBe(false)
	end)

	it("should compare value objects by value", function()
		local first = Tuple.new(1, 2)
		local result = ScalaArrayOps.intersect({ first, Tuple.new(3, 4), Tuple.new(1, 2) }, { Tuple.new(1, 2) })

		expect(result).toHaveLength(1)
		expect(rawequal(result[1], first)).toBe(true)
	end)

	it("should never keep NaN", function()
		expect(ScalaArrayOps.intersect({ NAN, 1 }, { NAN, 1 })).toEqual({ 1 })
	end)

	it("should compare nothing when a is empty", function()
		local values, comparisons = newCountedValues(200)

		expect(ScalaArrayOps.intersect({}, values)).toEqual({})
		expect(comparisons()).toBe(0)
	end)

	it("should compare each element of b only with the different elements of a", function()
		local values, comparisons = newCountedValues(200)
		local result = ScalaArrayOps.intersect({ values[1], values[2], values[1] }, values)

		expect(sameObjects(result, { values[1], values[2] })).toBe(true)
		expect(comparisons()).toBeLessThan(3 * 200)
	end)

	it("should split a together with diff", function()
		local a = table.freeze({ 1, 2, 2, 3, 3, 3, 4 })
		local b = table.freeze({ 2, 3, 3, 5 })
		local shared = ScalaArrayOps.intersect(a, b)
		local rest = ScalaArrayOps.diff(a, b)

		expect(shared).toEqual({ 2, 3, 3 })
		expect(rest).toEqual({ 1, 2, 3, 4 })
		expect(#shared + #rest).toBe(#a)
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.intersect(bad, { 1 })
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.intersect({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.partition(array, predicate)", function()
	it("should return the elements that pass and the elements that fail", function()
		local evens, odds = ScalaArrayOps.partition(table.freeze({ 1, 2, 3, 4, 5 }), isEven)

		expect(evens).toEqual({ 2, 4 })
		expect(odds).toEqual({ 1, 3, 5 })
	end)

	it("should return an empty array for the side nothing falls on", function()
		local allEven = { 2, 4 }
		local allOdd = { 1, 3 }
		local evens, odds = ScalaArrayOps.partition(allEven, isEven)
		local noEvens, allOdds = ScalaArrayOps.partition(allOdd, isEven)
		local emptyPassing, emptyFailing = ScalaArrayOps.partition({}, isEven)

		expect(evens).toEqual({ 2, 4 })
		expect(rawequal(evens, allEven)).toBe(false)
		expect(odds).toEqual({})
		expect(noEvens).toEqual({})
		expect(allOdds).toEqual({ 1, 3 })
		expect(rawequal(allOdds, allOdd)).toBe(false)
		expect(emptyPassing).toEqual({})
		expect(emptyFailing).toEqual({})
		expect(rawequal(emptyPassing, emptyFailing)).toBe(false)
	end)

	it("should call the predicate once for each element", function()
		local seen = {}
		ScalaArrayOps.partition({ 1, 2, 3 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should agree with filter and filterNot", function()
		local array = table.freeze({ 5, 2, 8, 1, 4 })
		local passing, failing = ScalaArrayOps.partition(array, isEven)

		expect(passing).toEqual(ScalaArrayOps.filter(array, isEven))
		expect(failing).toEqual(ScalaArrayOps.filterNot(array, isEven))
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.partition(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.partition({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.span(array, predicate)", function()
	it("should split at the first element that fails", function()
		local prefix, rest = ScalaArrayOps.span(table.freeze({ 1, 2, 5, 1 }), isSmall)

		expect(prefix).toEqual({ 1, 2 })
		expect(rest).toEqual({ 5, 1 })
	end)

	it("should return an empty prefix when the first element fails", function()
		local prefix, rest = ScalaArrayOps.span({ 5, 1 }, isSmall)

		expect(prefix).toEqual({})
		expect(rest).toEqual({ 5, 1 })
	end)

	it("should return an empty rest when every element passes", function()
		local array = { 1, 2 }
		local prefix, rest = ScalaArrayOps.span(array, isSmall)

		expect(prefix).toEqual({ 1, 2 })
		expect(rawequal(prefix, array)).toBe(false)
		expect(rest).toEqual({})
	end)

	it("should return two empty arrays for an empty array", function()
		local prefix, rest = ScalaArrayOps.span({}, isSmall)

		expect(prefix).toEqual({})
		expect(rest).toEqual({})
		expect(rawequal(prefix, rest)).toBe(false)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local seen = {}
		ScalaArrayOps.span({ 1, 2, 5, 1, 2 }, function(value: number)
			table.insert(seen, value)
			return isSmall(value)
		end)

		expect(seen).toEqual({ 1, 2, 5 })
	end)

	it("should agree with takeWhile and dropWhile", function()
		local array = table.freeze({ 1, 2, 5, 1 })
		local prefix, rest = ScalaArrayOps.span(array, isSmall)

		expect(prefix).toEqual(ScalaArrayOps.takeWhile(array, isSmall))
		expect(rest).toEqual(ScalaArrayOps.dropWhile(array, isSmall))
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.span(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.span({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.splitAt(array, n)", function()
	local array = table.freeze({ 1, 2, 3 })

	it("should split after n elements", function()
		local first, rest = ScalaArrayOps.splitAt(array, 1)
		local firstTwo, last = ScalaArrayOps.splitAt(array, 2)

		expect(first).toEqual({ 1 })
		expect(rest).toEqual({ 2, 3 })
		expect(firstTwo).toEqual({ 1, 2 })
		expect(last).toEqual({ 3 })
	end)

	it("should put everything in the rest for a count of zero or less", function()
		local first, rest = ScalaArrayOps.splitAt(array, 0)
		local negativeFirst, negativeRest = ScalaArrayOps.splitAt(array, -2)

		expect(first).toEqual({})
		expect(rest).toEqual({ 1, 2, 3 })
		expect(rawequal(rest, array)).toBe(false)
		expect(negativeFirst).toEqual({})
		expect(negativeRest).toEqual({ 1, 2, 3 })
	end)

	it("should put everything in the first for a count of the size or more", function()
		local first, rest = ScalaArrayOps.splitAt(array, 3)
		local hugeFirst, hugeRest = ScalaArrayOps.splitAt(array, math.huge)

		expect(first).toEqual({ 1, 2, 3 })
		expect(rawequal(first, array)).toBe(false)
		expect(rest).toEqual({})
		expect(hugeFirst).toEqual({ 1, 2, 3 })
		expect(hugeRest).toEqual({})
	end)

	it("should round a count that is not whole down", function()
		local first, rest = ScalaArrayOps.splitAt(array, 1.9)

		expect(first).toEqual({ 1 })
		expect(rest).toEqual({ 2, 3 })
	end)

	it("should return two empty arrays for an empty array", function()
		local first, rest = ScalaArrayOps.splitAt({}, 2)

		expect(first).toEqual({})
		expect(rest).toEqual({})
		expect(rawequal(first, rest)).toBe(false)
	end)

	it("should agree with take and drop", function()
		for _, n in { -1, 0, 1, 2, 3, 4 } do
			local first, rest = ScalaArrayOps.splitAt(array, n)

			expect(first).toEqual(ScalaArrayOps.take(array, n))
			expect(rest).toEqual(ScalaArrayOps.drop(array, n))
		end
	end)

	it("should reject a count that is not a number", function()
		expect(function()
			ScalaArrayOps.splitAt(array, "1" :: any)
		end).toThrow("Bad n")
		expect(function()
			ScalaArrayOps.splitAt(array, NAN)
		end).toThrow("Bad n")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.splitAt(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.unzip(array)", function()
	it("should split tuples into two arrays", function()
		local numbers, letters = ScalaArrayOps.unzip(table.freeze({ Tuple.new(1, "a"), Tuple.new(2, "b") }))

		expect(numbers).toEqual({ 1, 2 })
		expect(letters).toEqual({ "a", "b" })
	end)

	it("should return two empty arrays for an empty array", function()
		local firsts, seconds = ScalaArrayOps.unzip({})

		expect(firsts).toEqual({})
		expect(seconds).toEqual({})
		expect(rawequal(firsts, seconds)).toBe(false)
	end)

	it("should undo zip", function()
		local numbers, letters = ScalaArrayOps.unzip(ScalaArrayOps.zip({ 1, 2, 3 }, { "a", "b", "c" }))

		expect(numbers).toEqual({ 1, 2, 3 })
		expect(letters).toEqual({ "a", "b", "c" })
	end)

	it("should keep false", function()
		local firsts, seconds = ScalaArrayOps.unzip({ Tuple.new(false, true) })

		expect(firsts).toEqual({ false })
		expect(seconds).toEqual({ true })
	end)

	it("should reject an element that is not a tuple of two", function()
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new(1, "a"), 5 } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got 5")
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new(1, 2, 3) } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got (1, 2, 3)")
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new(1) } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got (1)")
		expect(function()
			ScalaArrayOps.unzip({ { 1, 2 } } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got table")
	end)

	it("should show the rejected element with ScalaRunTime.stringOf", function()
		local nested = Tuple.new(1, Tuple.new(2, 3), 4)

		expect(function()
			ScalaArrayOps.unzip({ nested } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got (1, (2, 3), 4)")
		expect(function()
			ScalaArrayOps.unzip({ nested } :: { any })
		end).toThrow(ScalaRunTime.stringOf(nested))
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new() } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - expected a Tuple of 2, got ()")
	end)

	it("should reject a tuple that holds nil", function()
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new(1, nil) } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - nil cannot be an element")
		expect(function()
			ScalaArrayOps.unzip({ Tuple.new(nil, 1) } :: { any })
		end).toThrow("[ScalaArrayOps.unzip] - nil cannot be an element")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.unzip(bad)
		end)
	end)
end)

describe("ScalaArrayOps.groupBy(array, f)", function()
	it("should group the elements by key", function()
		local keys, groups =
			ScalaArrayOps.groupBy(table.freeze({ "apple", "banana", "avocado", "cherry", "blueberry" }), firstLetter)

		expect(keys).toEqual({ "a", "b", "c" })
		expect(groups).toEqual({ { "apple", "avocado" }, { "banana", "blueberry" }, { "cherry" } })
	end)

	it("should list the keys in the order they were first seen", function()
		local keys, groups = ScalaArrayOps.groupBy({ 3, 1, 2, 4, 6, 5 }, function(value: number)
			return value % 3
		end)

		expect(keys).toEqual({ 0, 1, 2 })
		expect(groups).toEqual({ { 3, 6 }, { 1, 4 }, { 2, 5 } })
	end)

	it("should return no keys and no groups for an empty array", function()
		local keys, groups = ScalaArrayOps.groupBy({}, firstLetter)

		expect(keys).toEqual({})
		expect(groups).toEqual({})
	end)

	it("should accept false as a key", function()
		local keys, groups = ScalaArrayOps.groupBy({ 1, 2, 3, 4 }, isEven)

		expect(keys).toEqual({ false, true })
		expect(groups).toEqual({ { 1, 3 }, { 2, 4 } })
	end)

	it("should compare each new key with the keys before it only once", function()
		local values, comparisons = newCountedValues(100)
		local keys, groups = ScalaArrayOps.groupBy(values, function(value: any)
			return value
		end)

		expect(sameObjects(keys, values)).toBe(true)
		expect(#groups).toBe(100)
		expect(comparisons()).toBeLessThanOrEqual(100 * 99 / 2 + 3 * 100)
	end)

	it("should compare keys by value", function()
		local keys: { any }, groups = ScalaArrayOps.groupBy({ 1, 2, 3, 4, 5 }, function(value: number)
			return Tuple.new(value % 2, "key")
		end)

		expect(keys).toHaveLength(2)
		expect(keys[1] == Tuple.new(1, "key")).toBe(true)
		expect(keys[2] == Tuple.new(0, "key")).toBe(true)
		expect(groups).toEqual({ { 1, 3, 5 }, { 2, 4 } })
	end)

	it("should call f once for each element", function()
		local calls = 0
		ScalaArrayOps.groupBy({ 1, 2, 3 }, function(value: number)
			calls += 1
			return value
		end)

		expect(calls).toBe(3)
	end)

	it("should reject a nil key", function()
		expect(function()
			ScalaArrayOps.groupBy({ 1 }, function(_value: number)
				return nil
			end)
		end).toThrow("[ScalaArrayOps.groupBy] - nil cannot be a key")
	end)

	it("should reject a NaN key", function()
		expect(function()
			ScalaArrayOps.groupBy({ 1 }, function(_value: number)
				return NAN
			end)
		end).toThrow("[ScalaArrayOps.groupBy] - NaN cannot be a key")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.groupBy(bad, double)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.groupBy({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.collectFirst(array, partialFunction)", function()
	it("should apply the partial function to the first element it is defined for", function()
		local found, result = ScalaArrayOps.collectFirst(table.freeze({ 1, 3, 4, 6 }), half)

		expect(found).toBe(true)
		expect(result).toBe(2)
	end)

	it("should look at every element", function()
		local foundFirst, first = ScalaArrayOps.collectFirst({ 4, 1, 3 }, half)
		local foundLast, last = ScalaArrayOps.collectFirst({ 1, 3, 8 }, half)

		expect(foundFirst).toBe(true)
		expect(first).toBe(2)
		expect(foundLast).toBe(true)
		expect(last).toBe(4)
	end)

	it("should return false when it is defined for no element", function()
		local found, result = ScalaArrayOps.collectFirst({ 1, 3 }, half)
		local foundInEmpty, resultInEmpty = ScalaArrayOps.collectFirst({}, half)

		expect(found).toBe(false)
		expect(result).toBeNil()
		expect(foundInEmpty).toBe(false)
		expect(resultInEmpty).toBeNil()
	end)

	it("should stop at the first element it is defined for", function()
		local checked = {}
		local applications = 0
		local counted = PartialFunction.new(function(value: number)
			table.insert(checked, value)
			return isEven(value)
		end, function(value: number)
			applications += 1
			return value
		end)
		local found, result = ScalaArrayOps.collectFirst({ 1, 2, 3, 4 }, counted)

		expect(found).toBe(true)
		expect(result).toBe(2)
		expect(checked).toEqual({ 1, 2 })
		expect(applications).toBe(1)
	end)

	it("should report a nil result as found", function()
		local toNil = PartialFunction.fromFunction(function(_value: number)
			return nil
		end)
		local found, result = ScalaArrayOps.collectFirst({ 1 }, toNil)

		expect(found).toBe(true)
		expect(result).toBeNil()
	end)

	it("should report a false result as found", function()
		local found, result = ScalaArrayOps.collectFirst({ 3 }, PartialFunction.fromFunction(isEven))

		expect(found).toBe(true)
		expect(result).toBe(false)
	end)

	it("should return exactly two values, whatever the partial function returns", function()
		local function halveAndMore(value: number): (number, string)
			return value / 2, "extra"
		end
		local function nothing() end
		local several = PartialFunction.new(isEven, halveAndMore :: any)
		local silent = PartialFunction.new(isEven, nothing :: any)
		local found, result = ScalaArrayOps.collectFirst({ 1, 4 }, several)

		expect(select("#", ScalaArrayOps.collectFirst({ 1, 4 }, several))).toBe(2)
		expect(select("#", ScalaArrayOps.collectFirst({ 1, 4 }, silent))).toBe(2)
		expect(select("#", ScalaArrayOps.collectFirst({ 1, 3 }, several))).toBe(2)
		expect(select("#", ScalaArrayOps.collectFirst({}, half))).toBe(2)
		expect(found).toBe(true)
		expect(result).toBe(2)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.collectFirst(bad, half)
		end)
	end)

	it("should reject a value that is not a partial function", function()
		expectBadCallback("Bad partialFunction", function(bad: any)
			ScalaArrayOps.collectFirst({ 1 }, bad)
		end)
		expect(function()
			ScalaArrayOps.collectFirst({ 1 }, double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("ScalaArrayOps.contains(array, element)", function()
	it("should find an equal element", function()
		local array = table.freeze({ 1, 2, 3 })

		expect(ScalaArrayOps.contains(array, 1)).toBe(true)
		expect(ScalaArrayOps.contains(array, 3)).toBe(true)
		expect(ScalaArrayOps.contains(array, 4)).toBe(false)
		expect(ScalaArrayOps.contains({}, 1)).toBe(false)
	end)

	it("should find false", function()
		expect(ScalaArrayOps.contains({ true, false }, false)).toBe(true)
		expect(ScalaArrayOps.contains({ true }, false)).toBe(false)
	end)

	it("should compare value objects by value and tables by identity", function()
		local inner = { 1 }
		local elements: { any } = { Tuple.new(1, 2), inner }

		expect(ScalaArrayOps.contains(elements, Tuple.new(1, 2))).toBe(true)
		expect(ScalaArrayOps.contains(elements, Tuple.new(2, 1))).toBe(false)
		expect(ScalaArrayOps.contains(elements, inner)).toBe(true)
		expect(ScalaArrayOps.contains(elements, { 1 })).toBe(false)
	end)

	it("should never find NaN or nil", function()
		expect(ScalaArrayOps.contains({ NAN }, NAN)).toBe(false)
		expect(ScalaArrayOps.contains({ 1, 2 }, nil :: any)).toBe(false)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.contains(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.exists(array, predicate)", function()
	it("should be true when an element passes", function()
		expect(ScalaArrayOps.exists(table.freeze({ 1, 2, 3 }), isEven)).toBe(true)
		expect(ScalaArrayOps.exists({ 2, 1, 3 }, isEven)).toBe(true)
		expect(ScalaArrayOps.exists({ 1, 3, 4 }, isEven)).toBe(true)
		expect(ScalaArrayOps.exists({ 1, 3 }, isEven)).toBe(false)
	end)

	it("should be false for an empty array", function()
		expect(ScalaArrayOps.exists({}, isEven)).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local seen = {}
		ScalaArrayOps.exists({ 1, 2, 3, 4 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.exists(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.exists({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.forAll(array, predicate)", function()
	it("should be true when every element passes", function()
		expect(ScalaArrayOps.forAll(table.freeze({ 2, 4 }), isEven)).toBe(true)
		expect(ScalaArrayOps.forAll({ 2, 3, 4 }, isEven)).toBe(false)
		expect(ScalaArrayOps.forAll({ 1, 2, 4 }, isEven)).toBe(false)
		expect(ScalaArrayOps.forAll({ 2, 4, 5 }, isEven)).toBe(false)
	end)

	it("should be true for an empty array", function()
		expect(ScalaArrayOps.forAll({}, isEven)).toBe(true)
	end)

	it("should stop at the first element that fails", function()
		local seen = {}
		ScalaArrayOps.forAll({ 2, 3, 4 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 2, 3 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.forAll(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.forAll({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.count(array, predicate)", function()
	it("should count the elements that pass", function()
		expect(ScalaArrayOps.count(table.freeze({ 1, 2, 3, 4 }), isEven)).toBe(2)
		expect(ScalaArrayOps.count({ 1, 3 }, isEven)).toBe(0)
		expect(ScalaArrayOps.count({ 2, 4 }, isEven)).toBe(2)
	end)

	it("should be zero for an empty array", function()
		expect(ScalaArrayOps.count({}, isEven)).toBe(0)
	end)

	it("should call the predicate once for each element", function()
		local calls = 0
		ScalaArrayOps.count({ 1, 2, 3 }, function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(3)
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.count(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.count({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.find(array, predicate)", function()
	it("should return the first element that passes", function()
		expect(ScalaArrayOps.find(table.freeze({ 1, 2, 3, 4 }), isEven)).toBe(2)
		expect(ScalaArrayOps.find({ 6, 1, 4 }, isEven)).toBe(6)
		expect(ScalaArrayOps.find({ 1, 3, 4 }, isEven)).toBe(4)
	end)

	it("should return nil when no element passes", function()
		expect(ScalaArrayOps.find({ 1, 3 }, isEven)).toBeNil()
		expect(ScalaArrayOps.find({}, isEven)).toBeNil()
	end)

	it("should return false when that is the element found", function()
		local found = ScalaArrayOps.find({ true, false }, function(value: boolean)
			return not value
		end)

		expect(found).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local seen = {}
		ScalaArrayOps.find({ 1, 2, 3, 4 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.find(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.find({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.findLast(array, predicate)", function()
	it("should return the last element that passes", function()
		expect(ScalaArrayOps.findLast(table.freeze({ 1, 2, 3, 4, 5 }), isEven)).toBe(4)
		expect(ScalaArrayOps.findLast({ 4, 1, 6 }, isEven)).toBe(6)
		expect(ScalaArrayOps.findLast({ 4, 1, 3 }, isEven)).toBe(4)
	end)

	it("should return false when that is the element found", function()
		local found = ScalaArrayOps.findLast({ false, true }, function(value: boolean)
			return not value
		end)

		expect(found).toBe(false)
	end)

	it("should return nil when no element passes", function()
		expect(ScalaArrayOps.findLast({ 1, 3 }, isEven)).toBeNil()
		expect(ScalaArrayOps.findLast({}, isEven)).toBeNil()
	end)

	it("should search from the end and stop at the first element that passes", function()
		local seen = {}
		ScalaArrayOps.findLast({ 1, 2, 3, 4, 5 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 5, 4 })
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.findLast(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.findLast({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.indexOf(array, element, from)", function()
	local letters = table.freeze({ "a", "b", "a", "c" })

	it("should return the first position of the element", function()
		expect(ScalaArrayOps.indexOf(letters, "a")).toBe(1)
		expect(ScalaArrayOps.indexOf(letters, "b")).toBe(2)
		expect(ScalaArrayOps.indexOf(letters, "c")).toBe(4)
	end)

	it("should return nil when the element is absent", function()
		expect(ScalaArrayOps.indexOf(letters, "z")).toBeNil()
		expect(ScalaArrayOps.indexOf({}, "a")).toBeNil()
	end)

	it("should start searching at from", function()
		expect(ScalaArrayOps.indexOf(letters, "a", 1)).toBe(1)
		expect(ScalaArrayOps.indexOf(letters, "a", 2)).toBe(3)
		expect(ScalaArrayOps.indexOf(letters, "a", 3)).toBe(3)
		expect(ScalaArrayOps.indexOf(letters, "a", 4)).toBeNil()
	end)

	it("should search the whole array for a from before the start", function()
		expect(ScalaArrayOps.indexOf(letters, "a", 0)).toBe(1)
		expect(ScalaArrayOps.indexOf(letters, "a", -5)).toBe(1)
		expect(ScalaArrayOps.indexOf(letters, "a", -math.huge)).toBe(1)
	end)

	it("should return nil for a from past the end", function()
		expect(ScalaArrayOps.indexOf(letters, "c", 5)).toBeNil()
		expect(ScalaArrayOps.indexOf(letters, "c", math.huge)).toBeNil()
	end)

	it("should round a from that is not whole down", function()
		expect(ScalaArrayOps.indexOf(letters, "a", 1.9)).toBe(1)
		expect(ScalaArrayOps.indexOf(letters, "a", 2.5)).toBe(3)
	end)

	it("should compare value objects by value", function()
		local elements = { Tuple.new(1, 2), Tuple.new(3, 4) }

		expect(ScalaArrayOps.indexOf(elements, Tuple.new(3, 4))).toBe(2)
		expect(ScalaArrayOps.indexOf(elements, Tuple.new(4, 3))).toBeNil()
	end)

	it("should never find NaN", function()
		expect(ScalaArrayOps.indexOf({ NAN }, NAN)).toBeNil()
	end)

	it("should reject a from that is not a number", function()
		expect(function()
			ScalaArrayOps.indexOf(letters, "a", "1" :: any)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.indexOf(letters, "a", NAN)
		end).toThrow("Bad from")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.indexOf(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.lastIndexOf(array, element, endIndex)", function()
	local letters = table.freeze({ "a", "b", "a", "c" })

	it("should return the last position of the element", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "a")).toBe(3)
		expect(ScalaArrayOps.lastIndexOf(letters, "b")).toBe(2)
		expect(ScalaArrayOps.lastIndexOf(letters, "c")).toBe(4)
	end)

	it("should return nil when the element is absent", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "z")).toBeNil()
		expect(ScalaArrayOps.lastIndexOf({}, "a")).toBeNil()
	end)

	it("should search backwards from endIndex", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 4)).toBe(3)
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 3)).toBe(3)
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 2)).toBe(1)
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 1)).toBe(1)
		expect(ScalaArrayOps.lastIndexOf(letters, "c", 3)).toBeNil()
	end)

	it("should search the whole array for an endIndex past the end", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "c", 9)).toBe(4)
		expect(ScalaArrayOps.lastIndexOf(letters, "c", math.huge)).toBe(4)
	end)

	it("should return nil for an endIndex before the start", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 0)).toBeNil()
		expect(ScalaArrayOps.lastIndexOf(letters, "a", -3)).toBeNil()
		expect(ScalaArrayOps.lastIndexOf(letters, "a", -math.huge)).toBeNil()
	end)

	it("should round an endIndex that is not whole down", function()
		expect(ScalaArrayOps.lastIndexOf(letters, "a", 2.9)).toBe(1)
	end)

	it("should compare value objects by value", function()
		local elements = { Tuple.new(1, 2), Tuple.new(3, 4), Tuple.new(1, 2) }

		expect(ScalaArrayOps.lastIndexOf(elements, Tuple.new(1, 2))).toBe(3)
		expect(ScalaArrayOps.lastIndexOf(elements, Tuple.new(1, 2), 2)).toBe(1)
		expect(ScalaArrayOps.lastIndexOf(elements, Tuple.new(2, 1))).toBeNil()
	end)

	it("should never find NaN", function()
		expect(ScalaArrayOps.lastIndexOf({ NAN }, NAN)).toBeNil()
	end)

	it("should reject an endIndex that is not a number", function()
		expect(function()
			ScalaArrayOps.lastIndexOf(letters, "a", "1" :: any)
		end).toThrow("Bad endIndex")
		expect(function()
			ScalaArrayOps.lastIndexOf(letters, "a", NAN)
		end).toThrow("Bad endIndex")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.lastIndexOf(bad, 1)
		end)
	end)
end)

describe("ScalaArrayOps.indexWhere(array, predicate, from)", function()
	local numbers = table.freeze({ 1, 2, 3, 4 })

	it("should return the position of the first element that passes", function()
		expect(ScalaArrayOps.indexWhere(numbers, isEven)).toBe(2)
		expect(ScalaArrayOps.indexWhere({ 2, 3, 4 }, isEven)).toBe(1)
		expect(ScalaArrayOps.indexWhere({ 1, 3, 4 }, isEven)).toBe(3)
	end)

	it("should return nil when no element passes", function()
		expect(ScalaArrayOps.indexWhere({ 1, 3 }, isEven)).toBeNil()
		expect(ScalaArrayOps.indexWhere({}, isEven)).toBeNil()
	end)

	it("should start searching at from", function()
		expect(ScalaArrayOps.indexWhere(numbers, isEven, 2)).toBe(2)
		expect(ScalaArrayOps.indexWhere(numbers, isEven, 3)).toBe(4)
		expect(ScalaArrayOps.indexWhere(numbers, isEven, 5)).toBeNil()
		expect(ScalaArrayOps.indexWhere(numbers, isEven, math.huge)).toBeNil()
		expect(ScalaArrayOps.indexWhere(numbers, isEven, -2)).toBe(2)
		expect(ScalaArrayOps.indexWhere(numbers, isEven, 2.9)).toBe(2)
		expect(ScalaArrayOps.indexWhere({ 2, 3, 4 }, isEven, 1)).toBe(1)
		expect(ScalaArrayOps.indexWhere({ 2, 3, 4 }, isEven, 0)).toBe(1)
		expect(ScalaArrayOps.indexWhere({ 2, 3, 4 }, isEven, -math.huge)).toBe(1)
		expect(ScalaArrayOps.indexWhere({ 2, 3, 4 }, isEven, 2)).toBe(3)
	end)

	it("should only call the predicate from that position up to the first match", function()
		local seen = {}
		ScalaArrayOps.indexWhere({ 2, 1, 3, 4, 6 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end, 2)

		expect(seen).toEqual({ 1, 3, 4 })
	end)

	it("should reject a from that is not a number", function()
		expect(function()
			ScalaArrayOps.indexWhere(numbers, isEven, "1" :: any)
		end).toThrow("Bad from")
		expect(function()
			ScalaArrayOps.indexWhere(numbers, isEven, NAN)
		end).toThrow("Bad from")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.indexWhere(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.indexWhere({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.lastIndexWhere(array, predicate, endIndex)", function()
	local numbers = table.freeze({ 1, 2, 3, 4, 5 })

	it("should return the position of the last element that passes", function()
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven)).toBe(4)
		expect(ScalaArrayOps.lastIndexWhere({ 2, 3, 4 }, isEven)).toBe(3)
		expect(ScalaArrayOps.lastIndexWhere({ 2, 3, 5 }, isEven)).toBe(1)
	end)

	it("should return nil when no element passes", function()
		expect(ScalaArrayOps.lastIndexWhere({ 1, 3 }, isEven)).toBeNil()
		expect(ScalaArrayOps.lastIndexWhere({}, isEven)).toBeNil()
	end)

	it("should search backwards from endIndex", function()
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 4)).toBe(4)
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 3)).toBe(2)
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 1)).toBeNil()
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 0)).toBeNil()
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 99)).toBe(4)
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, math.huge)).toBe(4)
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, 3.9)).toBe(2)
		expect(ScalaArrayOps.lastIndexWhere(numbers, isEven, -math.huge)).toBeNil()
		expect(ScalaArrayOps.lastIndexWhere({ 2, 3, 4 }, isEven, 2)).toBe(1)
		expect(ScalaArrayOps.lastIndexWhere({ 2, 3, 4 }, isEven, 1)).toBe(1)
	end)

	it("should only call the predicate from that position down to the first match", function()
		local seen = {}
		ScalaArrayOps.lastIndexWhere({ 2, 4, 3, 1, 6 }, function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end, 4)

		expect(seen).toEqual({ 1, 3, 4 })
	end)

	it("should reject an endIndex that is not a number", function()
		expect(function()
			ScalaArrayOps.lastIndexWhere(numbers, isEven, "1" :: any)
		end).toThrow("Bad endIndex")
		expect(function()
			ScalaArrayOps.lastIndexWhere(numbers, isEven, NAN)
		end).toThrow("Bad endIndex")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.lastIndexWhere(bad, isEven)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.lastIndexWhere({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.startsWith(array, other, offset)", function()
	local numbers = table.freeze({ 1, 2, 3 })

	it("should be true when the array begins with the other array", function()
		expect(ScalaArrayOps.startsWith(numbers, table.freeze({ 1 }))).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 })).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2, 3 })).toBe(true)
	end)

	it("should be false when it does not", function()
		expect(ScalaArrayOps.startsWith(numbers, { 2 })).toBe(false)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 3 })).toBe(false)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2, 3, 4 })).toBe(false)
		expect(ScalaArrayOps.startsWith({}, { 1 })).toBe(false)
	end)

	it("should be true for an empty other array", function()
		expect(ScalaArrayOps.startsWith(numbers, {})).toBe(true)
		expect(ScalaArrayOps.startsWith({}, {})).toBe(true)
	end)

	it("should start comparing at the offset", function()
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 }, 1)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 2, 3 }, 2)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 3 }, 3)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 }, 2)).toBe(false)
		expect(ScalaArrayOps.startsWith(numbers, { 2, 3, 4 }, 2)).toBe(false)
	end)

	it("should treat an offset before the start as the start", function()
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 }, 0)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 }, -4)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 1, 2 }, -math.huge)).toBe(true)
	end)

	it("should only start with the empty array at an offset past the end", function()
		expect(ScalaArrayOps.startsWith(numbers, {}, 4)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, {}, 99)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, {}, math.huge)).toBe(true)
		expect(ScalaArrayOps.startsWith(numbers, { 3 }, 4)).toBe(false)
		expect(ScalaArrayOps.startsWith(numbers, { 1 }, math.huge)).toBe(false)
	end)

	it("should round an offset that is not whole down", function()
		expect(ScalaArrayOps.startsWith(numbers, { 2, 3 }, 2.9)).toBe(true)
	end)

	it("should compare value objects by value", function()
		expect(ScalaArrayOps.startsWith({ Tuple.new(1, 2), Tuple.new(3, 4) }, { Tuple.new(1, 2) })).toBe(true)
	end)

	it("should reject an offset that is not a number", function()
		expect(function()
			ScalaArrayOps.startsWith(numbers, { 1 }, "1" :: any)
		end).toThrow("Bad offset")
		expect(function()
			ScalaArrayOps.startsWith(numbers, { 1 }, NAN)
		end).toThrow("Bad offset")
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.startsWith(bad, { 1 })
		end)
		expectBadArray("Bad other", function(bad: any)
			ScalaArrayOps.startsWith({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.endsWith(array, other)", function()
	local numbers = table.freeze({ 1, 2, 3 })

	it("should be true when the array ends with the other array", function()
		expect(ScalaArrayOps.endsWith(numbers, table.freeze({ 3 }))).toBe(true)
		expect(ScalaArrayOps.endsWith(numbers, { 2, 3 })).toBe(true)
		expect(ScalaArrayOps.endsWith(numbers, { 1, 2, 3 })).toBe(true)
	end)

	it("should be false when it does not", function()
		expect(ScalaArrayOps.endsWith(numbers, { 2 })).toBe(false)
		expect(ScalaArrayOps.endsWith(numbers, { 1, 3 })).toBe(false)
		expect(ScalaArrayOps.endsWith(numbers, { 2, 4 })).toBe(false)
		expect(ScalaArrayOps.endsWith(numbers, { 0, 1, 2, 3 })).toBe(false)
		expect(ScalaArrayOps.endsWith(numbers, { 1, 1, 2, 3 })).toBe(false)
		expect(ScalaArrayOps.endsWith({}, { 1 })).toBe(false)
	end)

	it("should be true for an empty other array", function()
		expect(ScalaArrayOps.endsWith(numbers, {})).toBe(true)
		expect(ScalaArrayOps.endsWith({}, {})).toBe(true)
	end)

	it("should compare value objects by value", function()
		expect(ScalaArrayOps.endsWith({ Tuple.new(1, 2), Tuple.new(3, 4) }, { Tuple.new(3, 4) })).toBe(true)
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.endsWith(bad, { 1 })
		end)
		expectBadArray("Bad other", function(bad: any)
			ScalaArrayOps.endsWith({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.corresponds(a, b, predicate)", function()
	local function isDouble(x: number, y: number): boolean
		return y == x * 2
	end

	it("should be true when the predicate holds for every pair", function()
		expect(ScalaArrayOps.corresponds(table.freeze({ 1, 2, 3 }), table.freeze({ 2, 4, 6 }), isDouble)).toBe(true)
	end)

	it("should be false when a pair fails", function()
		expect(ScalaArrayOps.corresponds({ 1, 2, 3 }, { 2, 5, 6 }, isDouble)).toBe(false)
		expect(ScalaArrayOps.corresponds({ 1, 2, 3 }, { 3, 4, 6 }, isDouble)).toBe(false)
		expect(ScalaArrayOps.corresponds({ 1, 2, 3 }, { 2, 4, 7 }, isDouble)).toBe(false)
	end)

	it("should be true for two empty arrays", function()
		expect(ScalaArrayOps.corresponds({}, {}, isDouble)).toBe(true)
	end)

	it("should be false for different lengths without calling the predicate", function()
		local calls = 0
		local function counting(x: number, y: number): boolean
			calls += 1
			return isDouble(x, y)
		end

		expect(ScalaArrayOps.corresponds({ 1, 2 }, { 2, 4, 6 }, counting)).toBe(false)
		expect(ScalaArrayOps.corresponds({ 1, 2, 3 }, { 2, 4 }, counting)).toBe(false)
		expect(ScalaArrayOps.corresponds({}, { 2 }, counting)).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should pass the element of a first and stop at the first pair that fails", function()
		local seen = {}
		ScalaArrayOps.corresponds({ 1, 2, 3 }, { "a", "b", "c" }, function(x: number, y: string)
			table.insert(seen, y .. tostring(x))
			return x < 2
		end)

		expect(seen).toEqual({ "a1", "b2" })
	end)

	it("should reject arrays that are not plain tables", function()
		expectBadArray("Bad a", function(bad: any)
			ScalaArrayOps.corresponds(bad, { 1 }, isDouble)
		end)
		expectBadArray("Bad b", function(bad: any)
			ScalaArrayOps.corresponds({ 1 }, bad, isDouble)
		end)
	end)

	it("should reject a predicate that is not a function", function()
		expectBadCallback("Bad predicate", function(bad: any)
			ScalaArrayOps.corresponds({ 1 }, { 2 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.foldLeft(array, zero, f)", function()
	it("should combine the elements from the first to the last", function()
		local result = ScalaArrayOps.foldLeft(
			table.freeze({ "a", "b", "c" }),
			"",
			function(text: string, letter: string)
				return text .. letter
			end
		)

		expect(result).toBe("abc")
		expect(ScalaArrayOps.foldLeft({ 1, 2, 3 }, 10, add)).toBe(16)
	end)

	it("should pass the accumulator first", function()
		local result = ScalaArrayOps.foldLeft({ 1, 2, 3 }, 0, function(total: number, value: number)
			return total * 10 + value
		end)

		expect(result).toBe(123)
	end)

	it("should return zero for an empty array without calling f", function()
		local calls = 0
		local result = ScalaArrayOps.foldLeft({}, 5, function(total: number, value: number)
			calls += 1
			return total + value
		end)

		expect(result).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should accept nil as the zero and as a result", function()
		local seen: { any } = {}
		local expected: { any } = { true, 1, true, 2 }
		local result = ScalaArrayOps.foldLeft({ 1, 2 }, nil, function(accumulator: any, value: number)
			table.insert(seen, accumulator == nil)
			table.insert(seen, value)
			return nil
		end)

		expect(result).toBeNil()
		expect(seen).toEqual(expected)
		expect(ScalaArrayOps.foldLeft({}, nil, add :: any)).toBeNil()
	end)

	it("should return exactly one value, the first result of the last call of f", function()
		local function addAndMore(total: number, value: number): (number, string)
			return total + value, "extra"
		end
		local function nothing() end

		expect(select("#", ScalaArrayOps.foldLeft({ 1, 2 }, 0, addAndMore :: any))).toBe(1)
		expect(select("#", ScalaArrayOps.foldLeft({ 1, 2 }, 0, nothing :: any))).toBe(1)
		expect(ScalaArrayOps.foldLeft({ 1, 2 }, 0, addAndMore :: any)).toBe(3)
		expect(ScalaArrayOps.foldLeft({ 1, 2 }, 0, nothing :: any)).toBeNil()
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.foldLeft(bad, 0, add)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.foldLeft({ 1 }, 0, bad)
		end)
	end)
end)

describe("ScalaArrayOps.foldRight(array, zero, f)", function()
	it("should combine the elements from the last to the first", function()
		local result = ScalaArrayOps.foldRight(
			table.freeze({ "a", "b", "c" }),
			"",
			function(letter: string, text: string)
				return text .. letter
			end
		)

		expect(result).toBe("cba")
		expect(ScalaArrayOps.foldRight({ 1, 2, 3 }, 10, add)).toBe(16)
	end)

	it("should pass the element first", function()
		local result = ScalaArrayOps.foldRight({ 1, 2, 3 }, 0, function(value: number, total: number)
			return total * 10 + value
		end)

		expect(result).toBe(321)
	end)

	it("should return zero for an empty array without calling f", function()
		local calls = 0
		local result = ScalaArrayOps.foldRight({}, 5, function(value: number, total: number)
			calls += 1
			return total + value
		end)

		expect(result).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value, the first result of the last call of f", function()
		local function addAndMore(value: number, total: number): (number, string)
			return total * 10 + value, "extra"
		end
		local function nothing() end

		expect(select("#", ScalaArrayOps.foldRight({ 1, 2 }, 0, addAndMore :: any))).toBe(1)
		expect(select("#", ScalaArrayOps.foldRight({ 1, 2 }, 0, nothing :: any))).toBe(1)
		expect(ScalaArrayOps.foldRight({ 1, 2 }, 0, addAndMore :: any)).toBe(21)
		expect(ScalaArrayOps.foldRight({ 1, 2 }, 0, nothing :: any)).toBeNil()
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.foldRight(bad, 0, add)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.foldRight({ 1 }, 0, bad)
		end)
	end)
end)

describe("ScalaArrayOps.reduceLeft(array, f)", function()
	local function subtract(a: number, b: number): number
		return a - b
	end

	it("should combine the elements from the first to the last", function()
		expect(ScalaArrayOps.reduceLeft(table.freeze({ 1, 2, 3 }), subtract)).toBe(-4)
		expect(ScalaArrayOps.reduceLeft({ 10, 3 }, subtract)).toBe(7)
	end)

	it("should return a single element without calling f", function()
		local calls = 0
		local result = ScalaArrayOps.reduceLeft({ 7 }, function(a: number, b: number)
			calls += 1
			return a + b
		end)

		expect(result).toBe(7)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value, the first result of the last call of f", function()
		local function subtractAndMore(a: number, b: number): (number, string)
			return a - b, "extra"
		end
		local function nothing() end

		expect(select("#", ScalaArrayOps.reduceLeft({ 1, 2, 3 }, subtractAndMore :: any))).toBe(1)
		expect(select("#", ScalaArrayOps.reduceLeft({ 1, 2, 3 }, nothing :: any))).toBe(1)
		expect(ScalaArrayOps.reduceLeft({ 1, 2, 3 }, subtractAndMore :: any)).toBe(-4)
		expect(ScalaArrayOps.reduceLeft({ 1, 2, 3 }, nothing :: any)).toBeNil()
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.reduceLeft({}, subtract)
		end).toThrow("[ScalaArrayOps.reduceLeft] - empty collection")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.reduceLeft(bad, subtract)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.reduceLeft({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.reduceRight(array, f)", function()
	local function subtract(a: number, b: number): number
		return a - b
	end

	it("should combine the elements from the last to the first", function()
		expect(ScalaArrayOps.reduceRight(table.freeze({ 1, 2, 3 }), subtract)).toBe(2)
		expect(ScalaArrayOps.reduceRight({ 10, 3 }, subtract)).toBe(7)
		expect(ScalaArrayOps.reduceRight({ 1, 2, 3, 4 }, subtract)).toBe(-2)
	end)

	it("should return a single element without calling f", function()
		local calls = 0
		local result = ScalaArrayOps.reduceRight({ 7 }, function(a: number, b: number)
			calls += 1
			return a + b
		end)

		expect(result).toBe(7)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value, the first result of the last call of f", function()
		local function subtractAndMore(a: number, b: number): (number, string)
			return a - b, "extra"
		end
		local function nothing() end

		expect(select("#", ScalaArrayOps.reduceRight({ 1, 2, 3 }, subtractAndMore :: any))).toBe(1)
		expect(select("#", ScalaArrayOps.reduceRight({ 1, 2, 3 }, nothing :: any))).toBe(1)
		expect(ScalaArrayOps.reduceRight({ 1, 2, 3 }, subtractAndMore :: any)).toBe(2)
		expect(ScalaArrayOps.reduceRight({ 1, 2, 3 }, nothing :: any)).toBeNil()
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.reduceRight({}, subtract)
		end).toThrow("[ScalaArrayOps.reduceRight] - empty collection")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.reduceRight(bad, subtract)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.reduceRight({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.sum(array)", function()
	it("should add the elements", function()
		expect(ScalaArrayOps.sum(table.freeze({ 1, 2, 3 }))).toBe(6)
		expect(ScalaArrayOps.sum({ 1.5, 2.5 })).toBe(4)
		expect(ScalaArrayOps.sum({ -1, 1 })).toBe(0)
		expect(ScalaArrayOps.sum({ 7 })).toBe(7)
	end)

	it("should be 0 for an empty array", function()
		expect(ScalaArrayOps.sum({})).toBe(0)
	end)

	it("should let the error of Luau propagate for an element that cannot be added", function()
		expect(function()
			ScalaArrayOps.sum({ 1, {} } :: { any })
		end).toThrow("attempt to perform arithmetic (add)")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.sum(bad)
		end)
	end)
end)

describe("ScalaArrayOps.product(array)", function()
	it("should multiply the elements", function()
		expect(ScalaArrayOps.product(table.freeze({ 2, 3, 4 }))).toBe(24)
		expect(ScalaArrayOps.product({ 0.5, 4 })).toBe(2)
		expect(ScalaArrayOps.product({ 5, 0, 3 })).toBe(0)
		expect(ScalaArrayOps.product({ 7 })).toBe(7)
	end)

	it("should be 1 for an empty array", function()
		expect(ScalaArrayOps.product({})).toBe(1)
	end)

	it("should let the error of Luau propagate for an element that cannot be multiplied", function()
		expect(function()
			ScalaArrayOps.product({ 2, {} } :: { any })
		end).toThrow("attempt to perform arithmetic (mul)")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.product(bad)
		end)
	end)
end)

describe("ScalaArrayOps.min(array, compare)", function()
	it("should return the smallest element", function()
		expect(ScalaArrayOps.min(table.freeze({ 3, 1, 2 }), ascending)).toBe(1)
		expect(ScalaArrayOps.min({ 3, 1, 2 }, descending)).toBe(3)
		expect(ScalaArrayOps.min({ 7 }, ascending)).toBe(7)
	end)

	it("should return the first of several smallest elements", function()
		local first = { rank = 1 }
		local second = { rank = 1 }
		local result = ScalaArrayOps.min({ { rank = 2 }, first, second, { rank = 3 } }, byRank)

		expect(rawequal(result, first)).toBe(true)
	end)

	it("should read a NaN result as a tie", function()
		local first = { rank = -math.huge }
		local second = { rank = -math.huge }
		local result = ScalaArrayOps.min({ { rank = 1 }, first, second }, byRank)
		local alwaysNaN = ScalaArrayOps.min({ "a", "b", "c" }, function(_a: string, _b: string): number
			return NAN
		end)

		expect(rawequal(result, first)).toBe(true)
		expect(alwaysNaN).toBe("a")
	end)

	it("should not call the comparison function for a single element", function()
		local calls = 0
		ScalaArrayOps.min({ 7 }, function(a: number, b: number)
			calls += 1
			return a - b
		end)

		expect(calls).toBe(0)
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.min({}, ascending)
		end).toThrow("[ScalaArrayOps.min] - empty collection")
	end)

	it("should reject a comparison function that does not return a number", function()
		expect(function()
			ScalaArrayOps.min({ 2, 1 }, function(a: number, b: number): any
				return a < b
			end)
		end).toThrow("[ScalaArrayOps.min] - compare must return a number")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.min(bad, ascending)
		end)
	end)

	it("should reject a comparison function that is not a function", function()
		expectBadCallback("Bad compare", function(bad: any)
			ScalaArrayOps.min({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.max(array, compare)", function()
	it("should return the largest element", function()
		expect(ScalaArrayOps.max(table.freeze({ 1, 3, 2 }), ascending)).toBe(3)
		expect(ScalaArrayOps.max({ 1, 3, 2 }, descending)).toBe(1)
		expect(ScalaArrayOps.max({ 7 }, ascending)).toBe(7)
	end)

	it("should return the first of several largest elements", function()
		local first = { rank = 3 }
		local second = { rank = 3 }
		local result = ScalaArrayOps.max({ { rank = 2 }, first, second, { rank = 1 } }, byRank)

		expect(rawequal(result, first)).toBe(true)
	end)

	it("should read a NaN result as a tie", function()
		local first = { rank = math.huge }
		local second = { rank = math.huge }
		local result = ScalaArrayOps.max({ { rank = 1 }, first, second }, byRank)
		local alwaysNaN = ScalaArrayOps.max({ "a", "b", "c" }, function(_a: string, _b: string): number
			return NAN
		end)

		expect(rawequal(result, first)).toBe(true)
		expect(alwaysNaN).toBe("a")
	end)

	it("should not call the comparison function for a single element", function()
		local calls = 0
		ScalaArrayOps.max({ 7 }, function(a: number, b: number)
			calls += 1
			return a - b
		end)

		expect(calls).toBe(0)
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.max({}, ascending)
		end).toThrow("[ScalaArrayOps.max] - empty collection")
	end)

	it("should reject a comparison function that does not return a number", function()
		expect(function()
			ScalaArrayOps.max({ 2, 1 }, function(a: number, b: number): any
				return a < b
			end)
		end).toThrow("[ScalaArrayOps.max] - compare must return a number")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.max(bad, ascending)
		end)
	end)

	it("should reject a comparison function that is not a function", function()
		expectBadCallback("Bad compare", function(bad: any)
			ScalaArrayOps.max({ 1 }, bad)
		end)
	end)
end)

describe("ScalaArrayOps.minBy(array, f, compare)", function()
	local words = table.freeze({ "pear", "fig", "apple", "kiwi", "yam" })

	local function length(word: string): number
		return #word
	end

	it("should return the element with the smallest result", function()
		expect(ScalaArrayOps.minBy({ "pear", "apple", "fig" }, length, ascending)).toBe("fig")
		expect(ScalaArrayOps.minBy({ "pear" }, length, ascending)).toBe("pear")
	end)

	it("should return the first of several elements with the smallest result", function()
		expect(ScalaArrayOps.minBy(words, length, ascending)).toBe("fig")
	end)

	it("should read a NaN result as a tie", function()
		local function weight(word: string): number
			return if word == "pear" then 4 else -math.huge
		end

		expect(ScalaArrayOps.minBy({ "pear", "fig", "yam" }, weight, ascending)).toBe("fig")
	end)

	it("should call f once for each element", function()
		local seen = {}
		ScalaArrayOps.minBy(words, function(word: string)
			table.insert(seen, word)
			return #word
		end, ascending)

		expect(seen).toEqual({ "pear", "fig", "apple", "kiwi", "yam" })
	end)

	it("should compare the results and not the elements", function()
		local compared: { any } = {}
		ScalaArrayOps.minBy({ "pear", "fig" }, length, function(a: number, b: number)
			table.insert(compared, a)
			table.insert(compared, b)
			return a - b
		end)

		expect(compared).toEqual({ 3, 4 })
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.minBy({}, length, ascending)
		end).toThrow("[ScalaArrayOps.minBy] - empty collection")
	end)

	it("should reject a comparison function that does not return a number", function()
		expect(function()
			ScalaArrayOps.minBy({ "pear", "fig" }, length, function(a: number, b: number): any
				return a < b
			end)
		end).toThrow("[ScalaArrayOps.minBy] - compare must return a number")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.minBy(bad, length, ascending)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.minBy({ "pear" }, bad, ascending)
		end)
	end)

	it("should reject a comparison function that is not a function", function()
		expectBadCallback("Bad compare", function(bad: any)
			ScalaArrayOps.minBy({ "pear" }, length, bad)
		end)
	end)
end)

describe("ScalaArrayOps.maxBy(array, f, compare)", function()
	local words = table.freeze({ "fig", "pear", "yam", "kiwi", "apple", "mango" })

	local function length(word: string): number
		return #word
	end

	it("should return the element with the largest result", function()
		expect(ScalaArrayOps.maxBy({ "pear", "apple", "fig" }, length, ascending)).toBe("apple")
		expect(ScalaArrayOps.maxBy({ "pear" }, length, ascending)).toBe("pear")
	end)

	it("should return the first of several elements with the largest result", function()
		expect(ScalaArrayOps.maxBy(words, length, ascending)).toBe("apple")
	end)

	it("should read a NaN result as a tie", function()
		local function weight(word: string): number
			return if word == "pear" then 4 else math.huge
		end

		expect(ScalaArrayOps.maxBy({ "pear", "fig", "yam" }, weight, ascending)).toBe("fig")
	end)

	it("should call f once for each element", function()
		local seen = {}
		ScalaArrayOps.maxBy(words, function(word: string)
			table.insert(seen, word)
			return #word
		end, ascending)

		expect(seen).toEqual({ "fig", "pear", "yam", "kiwi", "apple", "mango" })
	end)

	it("should reject an empty array", function()
		expect(function()
			ScalaArrayOps.maxBy({}, length, ascending)
		end).toThrow("[ScalaArrayOps.maxBy] - empty collection")
	end)

	it("should reject a comparison function that does not return a number", function()
		expect(function()
			ScalaArrayOps.maxBy({ "pear", "fig" }, length, function(a: number, b: number): any
				return a < b
			end)
		end).toThrow("[ScalaArrayOps.maxBy] - compare must return a number")
	end)

	it("should reject an array that is not a plain table", function()
		expectBadArray("Bad array", function(bad: any)
			ScalaArrayOps.maxBy(bad, length, ascending)
		end)
	end)

	it("should reject an f that is not a function", function()
		expectBadCallback("Bad f", function(bad: any)
			ScalaArrayOps.maxBy({ "pear" }, bad, ascending)
		end)
	end)

	it("should reject a comparison function that is not a function", function()
		expectBadCallback("Bad compare", function(bad: any)
			ScalaArrayOps.maxBy({ "pear" }, length, bad)
		end)
	end)
end)

describe("ScalaArrayOps with 100,000 elements", function()
	local size = 100000
	local numbers = table.create(size)
	for index = 1, size do
		numbers[index] = index
	end
	table.freeze(numbers)

	it("should transform without running out of stack", function()
		local doubled = ScalaArrayOps.map(numbers, double)
		local evens = ScalaArrayOps.filter(numbers, isEven)
		local reversed = ScalaArrayOps.reverse(numbers)

		expect(doubled).toHaveLength(size)
		expect(doubled[size]).toBe(2 * size)
		expect(evens).toHaveLength(size / 2)
		expect(reversed[1]).toBe(size)
		expect(reversed[size]).toBe(1)
		expect(ScalaArrayOps.equals(ScalaArrayOps.reverse(reversed), numbers)).toBe(true)
	end)

	it("should fold without running out of stack", function()
		expect(ScalaArrayOps.foldLeft(numbers, 0, add)).toBe(size * (size + 1) / 2)
		expect(ScalaArrayOps.foldRight(numbers, 0, add)).toBe(size * (size + 1) / 2)
		expect(ScalaArrayOps.sum(numbers)).toBe(size * (size + 1) / 2)
		expect(ScalaArrayOps.max(numbers, ascending)).toBe(size)
	end)

	it("should split and join without losing elements", function()
		local groups = ScalaArrayOps.grouped(numbers, 7)

		expect(groups).toHaveLength(math.ceil(size / 7))
		expect(ScalaArrayOps.equals(ScalaArrayOps.flatten(groups), numbers)).toBe(true)
		expect(ScalaArrayOps.sliding(numbers, 2)).toHaveLength(size - 1)
	end)
end)

describe("ScalaArrayOps with 30,000 elements", function()
	local size = 30000
	local numbers = table.create(size)
	for index = 1, size do
		numbers[index] = index
	end
	table.freeze(numbers)

	it("should find duplicates among ordinary elements in linear time", function()
		local repeated = ScalaArrayOps.concat(numbers, numbers)
		local keys, groups = ScalaArrayOps.groupBy(numbers, function(value: number)
			return value % 10
		end)

		expect(ScalaArrayOps.distinct(repeated)).toHaveLength(size)
		expect(ScalaArrayOps.diff(repeated, numbers)).toHaveLength(size)
		expect(ScalaArrayOps.intersect(numbers, repeated)).toHaveLength(size)
		expect(keys).toHaveLength(10)
		expect(groups[1]).toHaveLength(size / 10)
	end)

	it("should join one small array for each element", function()
		local singles = ScalaArrayOps.map(numbers, function(value: number)
			return { value }
		end)
		local joined = ScalaArrayOps.flatMap(numbers, function(value: number)
			return { value, -value }
		end)

		expect(ScalaArrayOps.equals(ScalaArrayOps.flatten(singles), numbers)).toBe(true)
		expect(joined).toHaveLength(2 * size)
		expect(joined[2 * size - 1]).toBe(size)
		expect(joined[2 * size]).toBe(-size)
	end)
end)

describe("ScalaArrayOps with an array that has other keys", function()
	local keyed: { [any]: any } = { 3, 1, 2, name = "a", [0] = "b", [7.5] = "c" }
	local mixed: any = table.freeze(keyed)

	local function always(_value: any): boolean
		return true
	end

	it("should copy only the positions", function()
		expect(ScalaArrayOps.copyOf(mixed)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.filter(mixed, always)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.reverse(mixed)).toEqual({ 2, 1, 3 })
		expect(ScalaArrayOps.distinct(mixed)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.sorted(mixed, ascending)).toEqual({ 1, 2, 3 })
		expect(ScalaArrayOps.take(mixed, 9)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.takeRight(mixed, 9)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.drop(mixed, 0)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.dropRight(mixed, 0)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.takeWhile(mixed, always)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.dropWhile(mixed, isEven)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.slice(mixed, 0, 9)).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.updated(mixed, 1, 9)).toEqual({ 9, 1, 2 })
		expect(ScalaArrayOps.patch(mixed, 4, mixed, 0)).toEqual({ 3, 1, 2, 3, 1, 2 })
		expect(ScalaArrayOps.padTo(mixed, 4, 0)).toEqual({ 3, 1, 2, 0 })
		expect(ScalaArrayOps.prepended(mixed, 0)).toEqual({ 0, 3, 1, 2 })
		expect(ScalaArrayOps.appended(mixed, 0)).toEqual({ 3, 1, 2, 0 })
		expect(ScalaArrayOps.concat(mixed, mixed)).toEqual({ 3, 1, 2, 3, 1, 2 })
		expect(ScalaArrayOps.flatten({ mixed, mixed })).toEqual({ 3, 1, 2, 3, 1, 2 })
		expect(ScalaArrayOps.grouped(mixed, 9)).toEqual({ { 3, 1, 2 } })
		expect(ScalaArrayOps.tails(mixed)[1]).toEqual({ 3, 1, 2 })
		expect(ScalaArrayOps.inits(mixed)[1]).toEqual({ 3, 1, 2 })
	end)

	it("should read only the positions", function()
		expect(ScalaArrayOps.mkString(mixed, ", ")).toBe("3, 1, 2")
		expect(ScalaArrayOps.equals(mixed, { 3, 1, 2 })).toBe(true)
		expect(ScalaArrayOps.contains(mixed, "a")).toBe(false)
		expect(ScalaArrayOps.indexOf(mixed, "b")).toBeNil()
		expect(ScalaArrayOps.lastIndexOf(mixed, "c")).toBeNil()
		expect(ScalaArrayOps.count(mixed, always)).toBe(3)
		expect(ScalaArrayOps.sum(mixed)).toBe(6)
		expect(ScalaArrayOps.endsWith(mixed, { "b", 3, 1, 2 })).toBe(false)
	end)
end)
