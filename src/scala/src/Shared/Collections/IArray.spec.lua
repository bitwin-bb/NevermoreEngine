--!strict
--[[
	@class IArray.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

local function add(a: number, b: number): number
	return a + b
end

local function subtract(a: number, b: number): number
	return a - b
end

local function difference(a: number, b: number): number
	return a - b
end

local function length(text: string): number
	return #text
end

local function firstLetter(word: string): string
	return string.sub(word, 1, 1)
end

local function weigh(thing: string): number
	return if thing == "feather" then 1 else math.huge
end

local function incomparable(_a: any, _b: any): number
	return NAN
end

local function countResults(...: any): number
	return select("#", ...)
end

local function isSome(option: any, value: any): boolean
	return Option.isOption(option) and option == Option.some(value)
end

local function sameValue(first: any, second: any): boolean
	return first == second
end

local function sequence(count: number): { number }
	local values = table.create(count)
	for index = 1, count do
		values[index] = index
	end

	return values
end

local function countedKeys(count: number): ({ any }, () -> number)
	local comparisons = 0
	local metatable = {}
	function metatable.__eq(a: any, b: any): boolean
		if rawequal(a, b) then
			return true
		end

		comparisons += 1
		return rawget(a, "id") == rawget(b, "id")
	end

	local keys = table.create(count)
	for index = 1, count do
		keys[index] = setmetatable({ id = index }, metatable)
	end

	return keys, function()
		return comparisons
	end
end

local function arrayOf(...: any): IArray.IArray<any>
	return IArray.of(...)
end

local function pairOf(x: any, y: any): any
	return Tuple.new(x, y)
end

local function contentsOf(nested: any): { { any } }
	local result = {}
	for index, inner in nested do
		result[index] = inner:ToArray()
	end

	return result
end

local Bag = {}
Bag.__index = Bag

function Bag.ToArray(self: any): { any }
	return table.clone(self._items)
end

function Bag.Size(self: any): number
	return #self._items
end

local function bagOf(...: any): any
	return setmetatable({ _items = { ... } }, Bag)
end

local function newCounted(): ((name: string) -> any, () -> number)
	local comparisons = 0
	local Class = {}
	Class.__index = Class
	Class.__eq = function(first: any, second: any): boolean
		comparisons += 1
		return first.name == second.name
	end

	return function(name: string): any
		return setmetatable({ name = name }, Class)
	end, function(): number
		return comparisons
	end
end

local half = PartialFunction.new(isEven, function(value: number)
	return value / 2
end)

describe("IArray.of(...)", function()
	it("should hold the values in the order in which they are given", function()
		local iarray = IArray.of(3, 1, 2)

		expect(iarray:ToArray()).toEqual({ 3, 1, 2 })
		expect(iarray:Size()).toBe(3)
	end)

	it("should keep duplicates", function()
		expect(IArray.of(1, 1, 2, 1):ToArray()).toEqual({ 1, 1, 2, 1 })
	end)

	it("should return an empty IArray without values", function()
		local iarray = IArray.of()

		expect(iarray:IsEmpty()).toBe(true)
		expect(iarray == IArray.empty()).toBe(true)
	end)

	it("should hold false and values of different types", function()
		expect(arrayOf(false, "a", 1, true):ToArray()).toEqual({ false, "a", 1, true } :: { any })
	end)

	it("should reject nil in any position", function()
		expect(function()
			arrayOf(nil)
		end).toThrow("nil cannot be an element")
		expect(function()
			arrayOf(nil, 1)
		end).toThrow("nil cannot be an element")
		expect(function()
			arrayOf(1, nil, 3)
		end).toThrow("nil cannot be an element")
		expect(function()
			arrayOf(1, 2, nil)
		end).toThrow("nil cannot be an element")
	end)

	it("should be immutable", function()
		local iarray: any = IArray.of(1, 2)

		expect(table.isfrozen(iarray)).toBe(true)
		expect(function()
			iarray._size = 5
		end).toThrow()
		expect(function()
			iarray[1] = 5
		end).toThrow()
		expect(table.isfrozen(iarray._array)).toBe(true)
	end)
end)

describe("IArray.empty()", function()
	it("should hold nothing", function()
		local iarray = IArray.empty()

		expect(iarray:IsEmpty()).toBe(true)
		expect(iarray:Size()).toBe(0)
		expect(iarray:ToArray()).toEqual({})
	end)

	it("should always return the same object", function()
		expect(rawequal(IArray.empty(), IArray.empty())).toBe(true)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(IArray.empty() :: any)).toBe(true)
	end)
end)

describe("IArray.from(source)", function()
	it("should copy the elements of a plain array", function()
		local source = { 1, 2, 3 }
		local iarray = IArray.from(source)
		source[1] = 10
		table.insert(source, 4)

		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should return an IArray as it is", function()
		local iarray = IArray.of(1, 2)

		expect(rawequal(IArray.from(iarray), iarray)).toBe(true)
	end)

	it("should read the elements of any collection", function()
		expect(IArray.from(HashSet.of(3, 1)):ToArray()).toEqual({ 3, 1 })
		expect(IArray.from(Option.some(5)):ToArray()).toEqual({ 5 })
		expect(IArray.from(Option.none()):ToArray()).toEqual({})
		expect(IArray.from(bagOf("a", "b")):ToArray()).toEqual({ "a", "b" })

		local entries = IArray.from(HashMap.of("a", 1))
		expect(entries:Size()).toBe(1)
		expect(sameValue(entries:Head(), Tuple.new("a", 1))).toBe(true)
	end)

	it("should return an empty IArray for an empty source", function()
		expect(IArray.from({}):IsEmpty()).toBe(true)
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			IArray.from(5 :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.from(nil :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.from("abc" :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.from({ name = "a" } :: any)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.from(Tuple.new(1, 2) :: any)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject a plain array with a hole", function()
		local holey: { any } = { 1, nil, 3 }
		local trailing: { any } = { 1, 2, nil, nil, nil, 6 }

		expect(function()
			IArray.from(holey)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.from(trailing)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an option that holds nil", function()
		expect(function()
			IArray.from(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray.fill(count, element)", function()
	it("should hold the element count times", function()
		expect(IArray.fill(3, "x"):ToArray()).toEqual({ "x", "x", "x" })
		expect(IArray.fill(1, false):ToArray()).toEqual({ false })
	end)

	it("should hold the very same element in every position", function()
		local shared = {}
		local filled = IArray.fill(2, shared)

		expect(rawequal(filled:Apply(1), shared)).toBe(true)
		expect(rawequal(filled:Apply(2), shared)).toBe(true)
	end)

	it("should round a fraction down", function()
		expect(IArray.fill(2.9, 0):ToArray()).toEqual({ 0, 0 })
		expect(IArray.fill(0.5, 0):IsEmpty()).toBe(true)
	end)

	it("should be empty for a count below 1", function()
		expect(IArray.fill(0, 1):IsEmpty()).toBe(true)
		expect(IArray.fill(-3, 1):IsEmpty()).toBe(true)
		expect(IArray.fill(-math.huge, 1):IsEmpty()).toBe(true)
	end)

	it("should reject a count that is NaN, math.huge or not a number", function()
		expect(function()
			IArray.fill(NAN, 1)
		end).toThrow("Bad count")
		expect(function()
			IArray.fill(math.huge, 1)
		end).toThrow("Bad count")
		expect(function()
			IArray.fill("3" :: any, 1)
		end).toThrow("Bad count")
	end)

	it("should reject nil, also for a count of 0", function()
		expect(function()
			IArray.fill(2, nil)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.fill(0, nil)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray.tabulate(count, f)", function()
	it("should hold the result of f for each position", function()
		expect(IArray.tabulate(4, function(index: number)
			return index * index
		end):ToArray()).toEqual({ 1, 4, 9, 16 })
	end)

	it("should call f once for each position, in order", function()
		local seen: { number } = {}
		IArray.tabulate(3, function(index: number)
			table.insert(seen, index)
			return index
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should round a fraction down", function()
		local function identity(index: number): number
			return index
		end

		expect(IArray.tabulate(2.5, identity):ToArray()).toEqual({ 1, 2 })
		expect(IArray.tabulate(1, identity):ToArray()).toEqual({ 1 })
		expect(IArray.tabulate(1.9, identity):ToArray()).toEqual({ 1 })
	end)

	it("should be empty for a count below 1, without calling f", function()
		local calls = 0
		local function count(index: number): number
			calls += 1
			return index
		end

		expect(IArray.tabulate(0, count):IsEmpty()).toBe(true)
		expect(IArray.tabulate(-2, count):IsEmpty()).toBe(true)
		expect(IArray.tabulate(-math.huge, count):IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of f", function()
		local function both(index: number)
			return index * 10, "extra"
		end

		expect(IArray.tabulate(2, both :: any):ToArray()).toEqual({ 10, 20 })
	end)

	it("should reject a result of nil", function()
		expect(function()
			IArray.tabulate(3, function(index: number)
				return if index == 2 then nil else index
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a bad count or f", function()
		expect(function()
			IArray.tabulate(NAN, double)
		end).toThrow("Bad count")
		expect(function()
			IArray.tabulate(math.huge, double)
		end).toThrow("Bad count")
		expect(function()
			IArray.tabulate(nil :: any, double)
		end).toThrow("Bad count")
		expect(function()
			IArray.tabulate(2, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray.range(start, stop, step)", function()
	it("should count up to stop, leaving stop out", function()
		expect(IArray.range(1, 5):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(IArray.range(-2, 1):ToArray()).toEqual({ -2, -1, 0 })
	end)

	it("should take a step that does not land on stop", function()
		expect(IArray.range(1, 10, 4):ToArray()).toEqual({ 1, 5, 9 })
		expect(IArray.range(1, 9, 4):ToArray()).toEqual({ 1, 5 })
	end)

	it("should count down with a negative step", function()
		expect(IArray.range(10, 0, -3):ToArray()).toEqual({ 10, 7, 4, 1 })
		expect(IArray.range(3, 0, -1):ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should be empty when start is already at or past stop", function()
		expect(IArray.range(3, 3):IsEmpty()).toBe(true)
		expect(IArray.range(5, 1):IsEmpty()).toBe(true)
		expect(IArray.range(1, 5, -1):IsEmpty()).toBe(true)
		expect(IArray.range(1, 1, -1):IsEmpty()).toBe(true)
	end)

	it("should hold one element when stop is one step away", function()
		expect(IArray.range(7, 8):ToArray()).toEqual({ 7 })
		expect(IArray.range(7, 6, -1):ToArray()).toEqual({ 7 })
	end)

	it("should take fractions, computing every element by multiplying", function()
		local tenths = IArray.range(0, 1, 0.1)

		expect(tenths:Size()).toBe(10)
		for index, value in tenths do
			expect(value).toBe((index - 1) * 0.1)
		end

		expect(IArray.range(0, 1, 0.25):ToArray()).toEqual({ 0, 0.25, 0.5, 0.75 })
		expect(IArray.range(0.5, 3):ToArray()).toEqual({ 0.5, 1.5, 2.5 })
	end)

	it("should reject a start, stop or step that is NaN, infinite or not a number", function()
		expect(function()
			IArray.range(NAN, 5)
		end).toThrow("Bad start")
		expect(function()
			IArray.range(-math.huge, 5)
		end).toThrow("Bad start")
		expect(function()
			IArray.range("1" :: any, 5)
		end).toThrow("Bad start")
		expect(function()
			IArray.range(1, NAN)
		end).toThrow("Bad stop")
		expect(function()
			IArray.range(1, math.huge)
		end).toThrow("Bad stop")
		expect(function()
			IArray.range(1, nil :: any)
		end).toThrow("Bad stop")
		expect(function()
			IArray.range(1, 5, NAN)
		end).toThrow("Bad step")
		expect(function()
			IArray.range(1, 5, math.huge)
		end).toThrow("Bad step")
		expect(function()
			IArray.range(1, 5, "1" :: any)
		end).toThrow("Bad step")
	end)

	it("should reject a step of 0", function()
		expect(function()
			IArray.range(1, 5, 0)
		end).toThrow("Bad step")
	end)
end)

describe("IArray.iterate(start, length, f)", function()
	it("should apply f to the element before", function()
		expect(IArray.iterate(1, 5, double):ToArray()).toEqual({ 1, 2, 4, 8, 16 })
	end)

	it("should call f length - 1 times", function()
		local calls = 0
		local function count(value: number): number
			calls += 1
			return value + 1
		end

		expect(IArray.iterate(0, 4, count):ToArray()).toEqual({ 0, 1, 2, 3 })
		expect(calls).toBe(3)
	end)

	it("should not call f for a length below 2", function()
		local calls = 0
		local function count(value: number): number
			calls += 1
			return value
		end

		expect(IArray.iterate(7, 1, count):ToArray()).toEqual({ 7 })
		expect(IArray.iterate(7, 0, count):IsEmpty()).toBe(true)
		expect(IArray.iterate(7, -5, count):IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should round a fraction down", function()
		expect(IArray.iterate(1, 3.9, double):ToArray()).toEqual({ 1, 2, 4 })
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value + 1, "extra"
		end

		expect(IArray.iterate(1, 3, both :: any):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should reject a start of nil, also for a length of 0", function()
		expect(function()
			IArray.iterate(nil :: any, 3, double)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.iterate(nil :: any, 0, double)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a result of nil", function()
		expect(function()
			IArray.iterate(1, 3, function(_value: number)
				return nil :: any
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a bad length or f", function()
		expect(function()
			IArray.iterate(1, NAN, double)
		end).toThrow("Bad length")
		expect(function()
			IArray.iterate(1, math.huge, double)
		end).toThrow("Bad length")
		expect(function()
			IArray.iterate(1, "3" :: any, double)
		end).toThrow("Bad length")
		expect(function()
			IArray.iterate(1, 3, nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray.unfold(initial, f)", function()
	it("should make elements until f returns nil", function()
		local countdown = IArray.unfold(3, function(remaining: number)
			if remaining == 0 then
				return nil, nil
			end

			return remaining, remaining - 1
		end)

		expect(countdown:ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should pass each state on to the next call", function()
		local fibonacci = IArray.unfold(Tuple.new(0, 1), function(state: any)
			local a, b = state[1], state[2]
			if a > 20 then
				return nil, nil
			end

			return a, Tuple.new(b, a + b)
		end)

		expect(fibonacci:ToArray()).toEqual({ 0, 1, 1, 2, 3, 5, 8, 13 })
	end)

	it("should be empty when f returns nil at once", function()
		expect(IArray.unfold(1, function(_state: number)
			return nil, nil
		end):IsEmpty()).toBe(true)
	end)

	it("should accept nil as a state", function()
		local states: { any } = {}
		local result = IArray.unfold(nil :: any, function(state: any): (any, any)
			table.insert(states, state == nil)
			if state == nil then
				return "first", false
			end

			return nil, nil
		end)

		expect(result:ToArray()).toEqual({ "first" })
		expect(states).toEqual({ true, false })
	end)

	it("should keep false as an element", function()
		local result = IArray.unfold(0, function(count: number)
			if count == 2 then
				return nil, nil
			end

			return false, count + 1
		end)

		expect(result:ToArray()).toEqual({ false, false })
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.unfold(1, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray.concat(...)", function()
	it("should join the elements of every iterable in order", function()
		local joined = IArray.concat({ 1, 2 }, IArray.of(3), HashSet.of(4, 5), Option.some(6), bagOf(7))

		expect(joined:ToArray()).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
	end)

	it("should return an empty IArray without arguments or with empty ones", function()
		expect(IArray.concat():IsEmpty()).toBe(true)
		expect(IArray.concat({}, IArray.empty(), Option.none()):IsEmpty()).toBe(true)
	end)

	it("should not share an array with its arguments", function()
		local source = { 1, 2 }
		local joined = IArray.concat(source)
		source[1] = 10

		expect(joined:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject an argument that is not iterable, nil included", function()
		expect(function()
			IArray.concat({ 1 }, 5)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.concat({ 1 }, nil, { 2 })
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.concat({ 1 }, nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.concat(nil)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject a plain array with a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			IArray.concat({ 1 }, holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray.isIArray(value)", function()
	it("should accept IArrays", function()
		expect(IArray.isIArray(IArray.of(1))).toBe(true)
		expect(IArray.isIArray(IArray.empty())).toBe(true)
	end)

	it("should reject other values", function()
		expect(IArray.isIArray(nil)).toBe(false)
		expect(IArray.isIArray(1)).toBe(false)
		expect(IArray.isIArray({ 1, 2 })).toBe(false)
		expect(IArray.isIArray(HashSet.of(1))).toBe(false)
		expect(IArray.isIArray(Option.some(1))).toBe(false)
		expect(IArray.isIArray({ _array = { 1 }, _size = 1 })).toBe(false)
	end)
end)

describe("IArray.ClassName", function()
	it("should name the class", function()
		expect(IArray.ClassName).toBe("IArray")
		expect((IArray.of(1) :: any).ClassName).toBe("IArray")
		expect((IArray.empty() :: any).ClassName).toBe("IArray")
	end)
end)

describe("IArray:Apply(index)", function()
	local letters = IArray.of("a", "b", "c")

	it("should return the element at every position", function()
		expect(letters:Apply(1)).toBe("a")
		expect(letters:Apply(2)).toBe("b")
		expect(letters:Apply(3)).toBe("c")
	end)

	it("should return false when that is the element", function()
		expect(IArray.of(false):Apply(1)).toBe(false)
	end)

	it("should reject a position below 1 or above the size", function()
		expect(function()
			letters:Apply(0)
		end).toThrow("[IArray.Apply] - index out of bounds: 0")
		expect(function()
			letters:Apply(-1)
		end).toThrow("[IArray.Apply] - index out of bounds: -1")
		expect(function()
			letters:Apply(4)
		end).toThrow("[IArray.Apply] - index out of bounds: 4")
		expect(function()
			IArray.empty():Apply(1)
		end).toThrow("[IArray.Apply] - index out of bounds: 1")
	end)

	it("should reject a fraction, NaN and infinities", function()
		expect(function()
			letters:Apply(1.5)
		end).toThrow("[IArray.Apply] - index out of bounds: 1.5")
		expect(function()
			letters:Apply(NAN)
		end).toThrow("[IArray.Apply] - index out of bounds")
		expect(function()
			letters:Apply(math.huge)
		end).toThrow("[IArray.Apply] - index out of bounds")
		expect(function()
			letters:Apply(-math.huge)
		end).toThrow("[IArray.Apply] - index out of bounds")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			letters:Apply("1" :: any)
		end).toThrow("Bad index")
		expect(function()
			letters:Apply(nil :: any)
		end).toThrow("Bad index")
	end)
end)

describe("IArray:Lift(index)", function()
	local letters = IArray.of("a", "b")

	it("should return a Some of the element at a position", function()
		expect(isSome(letters:Lift(1), "a")).toBe(true)
		expect(isSome(letters:Lift(2), "b")).toBe(true)
		expect(isSome(IArray.of(false):Lift(1), false)).toBe(true)
	end)

	it("should return None for a number that is not a position", function()
		expect(letters:Lift(0):IsEmpty()).toBe(true)
		expect(letters:Lift(3):IsEmpty()).toBe(true)
		expect(letters:Lift(1.5):IsEmpty()).toBe(true)
		expect(letters:Lift(NAN):IsEmpty()).toBe(true)
		expect(letters:Lift(math.huge):IsEmpty()).toBe(true)
		expect(IArray.empty():Lift(1):IsEmpty()).toBe(true)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			letters:Lift("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("IArray:IsDefinedAt(index)", function()
	local letters = IArray.of("a", "b")

	it("should be true for every position", function()
		expect(letters:IsDefinedAt(1)).toBe(true)
		expect(letters:IsDefinedAt(2)).toBe(true)
	end)

	it("should be false for a number that is not a position", function()
		expect(letters:IsDefinedAt(0)).toBe(false)
		expect(letters:IsDefinedAt(3)).toBe(false)
		expect(letters:IsDefinedAt(1.5)).toBe(false)
		expect(letters:IsDefinedAt(NAN)).toBe(false)
		expect(letters:IsDefinedAt(-math.huge)).toBe(false)
		expect(IArray.empty():IsDefinedAt(1)).toBe(false)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			letters:IsDefinedAt(true :: any)
		end).toThrow("Bad index")
	end)
end)

describe("IArray:Head()", function()
	it("should return the first element", function()
		expect(IArray.of(1, 2, 3):Head()).toBe(1)
		expect(IArray.of("only"):Head()).toBe("only")
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Head()
		end).toThrow("[IArray.Head] - head of empty IArray")
	end)
end)

describe("IArray:HeadOption()", function()
	it("should return a Some of the first element", function()
		expect(isSome(IArray.of(1, 2):HeadOption(), 1)).toBe(true)
		expect(isSome(IArray.of(false):HeadOption(), false)).toBe(true)
	end)

	it("should return None for an empty IArray", function()
		expect(IArray.empty():HeadOption():IsEmpty()).toBe(true)
	end)
end)

describe("IArray:Last()", function()
	it("should return the last element", function()
		expect(IArray.of(1, 2, 3):Last()).toBe(3)
		expect(IArray.of("only"):Last()).toBe("only")
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Last()
		end).toThrow("[IArray.Last] - last of empty IArray")
	end)
end)

describe("IArray:LastOption()", function()
	it("should return a Some of the last element", function()
		expect(isSome(IArray.of(1, 2):LastOption(), 2)).toBe(true)
	end)

	it("should return None for an empty IArray", function()
		expect(IArray.empty():LastOption():IsEmpty()).toBe(true)
	end)
end)

describe("IArray:Tail()", function()
	it("should return every element but the first", function()
		local iarray = IArray.of(1, 2, 3)

		expect(iarray:Tail():ToArray()).toEqual({ 2, 3 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should be empty for one element", function()
		expect(IArray.of(1):Tail():IsEmpty()).toBe(true)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Tail()
		end).toThrow("[IArray.Tail] - tail of empty IArray")
	end)
end)

describe("IArray:Init()", function()
	it("should return every element but the last", function()
		local iarray = IArray.of(1, 2, 3)

		expect(iarray:Init():ToArray()).toEqual({ 1, 2 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should be empty for one element", function()
		expect(IArray.of(1):Init():IsEmpty()).toBe(true)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Init()
		end).toThrow("[IArray.Init] - init of empty IArray")
	end)
end)

describe("IArray:Size()", function()
	it("should count the elements", function()
		expect(IArray.empty():Size()).toBe(0)
		expect(IArray.of(false):Size()).toBe(1)
		expect(IArray.of(1, 2, 3):Size()).toBe(3)
	end)

	it("should be what # gives", function()
		expect(#IArray.empty()).toBe(0)
		expect(#IArray.of(1, 2, 3)).toBe(3)
	end)
end)

describe("IArray:Length()", function()
	it("should be the same as Size", function()
		expect(IArray.empty():Length()).toBe(0)
		expect(IArray.of(1, 2, 3):Length()).toBe(3)
	end)
end)

describe("IArray:IsEmpty()", function()
	it("should be true only without elements", function()
		expect(IArray.empty():IsEmpty()).toBe(true)
		expect(IArray.of(false):IsEmpty()).toBe(false)
	end)
end)

describe("IArray:NonEmpty()", function()
	it("should be true only with elements", function()
		expect(IArray.empty():NonEmpty()).toBe(false)
		expect(IArray.of(false):NonEmpty()).toBe(true)
	end)
end)

describe("IArray:Prepended(element)", function()
	it("should add the element in front and leave the original unchanged", function()
		local iarray = IArray.of(2, 3)

		expect(iarray:Prepended(1):ToArray()).toEqual({ 1, 2, 3 })
		expect(iarray:ToArray()).toEqual({ 2, 3 })
	end)

	it("should work on an empty IArray and with false", function()
		expect(IArray.empty():Prepended(false):ToArray()).toEqual({ false })
	end)

	it("should reject nil", function()
		expect(function()
			IArray.of(1):Prepended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:Appended(element)", function()
	it("should add the element at the end and leave the original unchanged", function()
		local iarray = IArray.of(1, 2)

		expect(iarray:Appended(3):ToArray()).toEqual({ 1, 2, 3 })
		expect(iarray:ToArray()).toEqual({ 1, 2 })
	end)

	it("should work on an empty IArray and with false", function()
		expect(IArray.empty():Appended(false):ToArray()).toEqual({ false })
	end)

	it("should reject nil", function()
		expect(function()
			IArray.of(1):Appended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:PrependedAll(source)", function()
	it("should put the elements of the source in front", function()
		local iarray = IArray.of(3, 4)

		expect(iarray:PrependedAll({ 1, 2 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(iarray:PrependedAll(IArray.of(1)):ToArray()).toEqual({ 1, 3, 4 })
		expect(iarray:PrependedAll(Option.some(0)):ToArray()).toEqual({ 0, 3, 4 })
		expect(iarray:PrependedAll(bagOf(1, 2)):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(iarray:ToArray()).toEqual({ 3, 4 })
	end)

	it("should handle empty sides", function()
		expect(IArray.of(1):PrependedAll({}):ToArray()).toEqual({ 1 })
		expect(IArray.empty():PrependedAll({ 1, 2 }):ToArray()).toEqual({ 1, 2 })
	end)

	it("should not share an array with the source", function()
		local source = { 1, 2 }
		local result = IArray.empty():PrependedAll(source)
		source[1] = 10

		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a source that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			IArray.of(1):PrependedAll(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):PrependedAll(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:AppendedAll(source)", function()
	it("should put the elements of the source at the end", function()
		local iarray = IArray.of(1, 2)

		expect(iarray:AppendedAll({ 3, 4 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(iarray:AppendedAll(IArray.of(3)):ToArray()).toEqual({ 1, 2, 3 })
		expect(iarray:AppendedAll(HashSet.of(5, 3)):ToArray()).toEqual({ 1, 2, 5, 3 })
		expect(iarray:ToArray()).toEqual({ 1, 2 })
	end)

	it("should handle empty sides", function()
		expect(IArray.of(1):AppendedAll({}):ToArray()).toEqual({ 1 })
		expect(IArray.empty():AppendedAll({ 1, 2 }):ToArray()).toEqual({ 1, 2 })
	end)

	it("should not share an array with the source", function()
		local source = { 1, 2 }
		local result = IArray.empty():AppendedAll(source)
		source[1] = 10

		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a source that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			IArray.of(1):AppendedAll("abc")
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):AppendedAll(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:Concat(source)", function()
	it("should be the same as AppendedAll", function()
		expect(IArray.of(1, 2):Concat({ 3 }):ToArray()).toEqual({ 1, 2, 3 })
		expect(IArray.of(1, 2):Concat(IArray.of(3, 4)) == IArray.of(1, 2, 3, 4)).toBe(true)
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			IArray.of(1):Concat(nil)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("IArray:Updated(index, element)", function()
	local letters = IArray.of("a", "b", "c")

	it("should replace the element at a position and leave the original unchanged", function()
		expect(letters:Updated(1, "x"):ToArray()).toEqual({ "x", "b", "c" })
		expect(letters:Updated(2, "x"):ToArray()).toEqual({ "a", "x", "c" })
		expect(letters:Updated(3, "x"):ToArray()).toEqual({ "a", "b", "x" })
		expect(letters:ToArray()).toEqual({ "a", "b", "c" })
	end)

	it("should accept false", function()
		expect(IArray.of(true):Updated(1, false):ToArray()).toEqual({ false })
	end)

	it("should reject a number that is not a position", function()
		expect(function()
			letters:Updated(0, "x")
		end).toThrow("[IArray.Updated] - index out of bounds: 0")
		expect(function()
			letters:Updated(4, "x")
		end).toThrow("[IArray.Updated] - index out of bounds: 4")
		expect(function()
			letters:Updated(1.5, "x")
		end).toThrow("[IArray.Updated] - index out of bounds: 1.5")
		expect(function()
			letters:Updated(NAN, "x")
		end).toThrow("[IArray.Updated] - index out of bounds")
		expect(function()
			IArray.empty():Updated(1, "x")
		end).toThrow("[IArray.Updated] - index out of bounds: 1")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			letters:Updated("1" :: any, "x")
		end).toThrow("Bad index")
	end)

	it("should reject nil", function()
		expect(function()
			letters:Updated(1, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should report a bad position before a nil element", function()
		expect(function()
			letters:Updated(9, nil :: any)
		end).toThrow("index out of bounds: 9")
	end)
end)

describe("IArray:Patch(from, other, replaced)", function()
	local numbers = IArray.of(1, 2, 3, 4, 5)

	it("should replace elements with the elements of other", function()
		expect(numbers:Patch(2, { 9, 9 }, 3):ToArray()).toEqual({ 1, 9, 9, 5 })
		expect(numbers:Patch(1, IArray.of(0), 1):ToArray()).toEqual({ 0, 2, 3, 4, 5 })
		expect(numbers:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should insert when nothing is replaced and remove when other is empty", function()
		expect(numbers:Patch(2, { 0 }, 0):ToArray()).toEqual({ 1, 0, 2, 3, 4, 5 })
		expect(numbers:Patch(2, {}, 1):ToArray()).toEqual({ 1, 3, 4, 5 })
	end)

	it("should clamp from to the start and to one past the end", function()
		expect(numbers:Patch(0, { 0 }, 0):ToArray()).toEqual({ 0, 1, 2, 3, 4, 5 })
		expect(numbers:Patch(-5, { 0 }, 1):ToArray()).toEqual({ 0, 2, 3, 4, 5 })
		expect(numbers:Patch(-math.huge, { 0 }, 0):ToArray()).toEqual({ 0, 1, 2, 3, 4, 5 })
		expect(numbers:Patch(6, { 6 }, 0):ToArray()).toEqual({ 1, 2, 3, 4, 5, 6 })
		expect(numbers:Patch(99, { 6 }, 5):ToArray()).toEqual({ 1, 2, 3, 4, 5, 6 })
		expect(numbers:Patch(math.huge, { 6 }, 1):ToArray()).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("should clamp replaced to what there is", function()
		expect(numbers:Patch(2, { 9 }, -1):ToArray()).toEqual({ 1, 9, 2, 3, 4, 5 })
		expect(numbers:Patch(4, {}, 99):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Patch(1, { 0 }, math.huge):ToArray()).toEqual({ 0 })
	end)

	it("should round fractions down", function()
		expect(numbers:Patch(2.9, { 9 }, 1.9):ToArray()).toEqual({ 1, 9, 3, 4, 5 })
	end)

	it("should patch an empty IArray", function()
		expect(IArray.empty():Patch(1, { 1, 2 }, 3):ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a bad from or replaced", function()
		expect(function()
			numbers:Patch(NAN, {}, 0)
		end).toThrow("Bad from")
		expect(function()
			numbers:Patch("1" :: any, {}, 0)
		end).toThrow("Bad from")
		expect(function()
			numbers:Patch(1, {}, NAN)
		end).toThrow("Bad replaced")
		expect(function()
			numbers:Patch(1, {}, nil :: any)
		end).toThrow("Bad replaced")
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			numbers:Patch(1, 5, 0)
		end).toThrow("expected an array or a collection")
		expect(function()
			numbers:Patch(1, holey, 0)
		end).toThrow("nil cannot be an element")
	end)

	it("should check from and replaced before it reads other", function()
		expect(function()
			numbers:Patch(NAN, 5, 0)
		end).toThrow("Bad from")
		expect(function()
			numbers:Patch(1, 5, NAN)
		end).toThrow("Bad replaced")
	end)
end)

describe("IArray:PadTo(length, element)", function()
	it("should append the element until the length is reached", function()
		local iarray = IArray.of(1, 2)

		expect(iarray:PadTo(4, 0):ToArray()).toEqual({ 1, 2, 0, 0 })
		expect(iarray:ToArray()).toEqual({ 1, 2 })
		expect(IArray.empty():PadTo(2, "x"):ToArray()).toEqual({ "x", "x" })
	end)

	it("should keep the elements of an IArray that is long enough", function()
		expect(IArray.of(1, 2):PadTo(2, 0):ToArray()).toEqual({ 1, 2 })
		expect(IArray.of(1, 2):PadTo(1, 0):ToArray()).toEqual({ 1, 2 })
		expect(IArray.of(1, 2):PadTo(-math.huge, 0):ToArray()).toEqual({ 1, 2 })
	end)

	it("should round a fraction down", function()
		expect(IArray.of(1):PadTo(3.9, 0):ToArray()).toEqual({ 1, 0, 0 })
	end)

	it("should pad with false", function()
		expect(arrayOf(1):PadTo(3, false):ToArray()).toEqual({ 1, false, false } :: { any })
	end)

	it("should reject a length that is NaN, math.huge or not a number", function()
		expect(function()
			IArray.of(1):PadTo(NAN, 0)
		end).toThrow("Bad length")
		expect(function()
			IArray.of(1):PadTo(math.huge, 0)
		end).toThrow("Bad length")
		expect(function()
			IArray.of(1):PadTo("3" :: any, 0)
		end).toThrow("Bad length")
	end)

	it("should reject nil, also when it is not needed", function()
		expect(function()
			IArray.of(1):PadTo(3, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.of(1, 2):PadTo(1, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should check the length before the element", function()
		expect(function()
			IArray.of(1):PadTo(NAN, nil :: any)
		end).toThrow("Bad length")
	end)
end)

describe("IArray:Map(f)", function()
	it("should transform every element and leave the original unchanged", function()
		local iarray = IArray.of(1, 2, 3)

		expect(iarray:Map(double):ToArray()).toEqual({ 2, 4, 6 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should call f once for each element, in order", function()
		local seen: { number } = {}
		IArray.of(3, 1, 2):Map(function(value: number)
			table.insert(seen, value)
			return value
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should not call f for an empty IArray", function()
		local calls = 0
		local result = IArray.empty():Map(function(value: number)
			calls += 1
			return value
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value * 2, "extra"
		end

		expect(IArray.of(1, 2):Map(both :: any):ToArray()).toEqual({ 2, 4 })
	end)

	it("should reject a result of nil", function()
		expect(function()
			IArray.of(1, 2):Map(function(_value: number)
				return nil :: any
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should satisfy the functor laws", function()
		local iarray = IArray.of(1, 2, 3)
		local function increment(value: number): number
			return value + 1
		end

		expect(iarray:Map(function(value: number)
			return value
		end) == iarray).toBe(true)
		expect(iarray:Map(increment):Map(double) == iarray:Map(function(value: number)
			return double(increment(value))
		end)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:FlatMap(f)", function()
	it("should join the iterables that f returns", function()
		local result = IArray.of(1, 2):FlatMap(function(value: number)
			return { value, value * 10 }
		end)

		expect(result:ToArray()).toEqual({ 1, 10, 2, 20 })
	end)

	it("should take any iterable from f", function()
		local result = IArray.of(1, 2, 3, 4):FlatMap(function(value: number): any
			if value == 1 then
				return IArray.of(1, 1)
			elseif value == 2 then
				return Option.none()
			elseif value == 3 then
				return Option.some(3)
			end

			return HashSet.of(4)
		end)

		expect(result:ToArray()).toEqual({ 1, 1, 3, 4 })
	end)

	it("should be empty when f returns empty iterables, and not call f for an empty IArray", function()
		local calls = 0
		local function nothing(_value: number): { number }
			calls += 1
			return {}
		end

		expect(IArray.of(1, 2):FlatMap(nothing):IsEmpty()).toBe(true)
		expect(IArray.empty():FlatMap(nothing):IsEmpty()).toBe(true)
		expect(calls).toBe(2)
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return { value }, { 99 }
		end

		expect(IArray.of(1, 2):FlatMap(both :: any):ToArray()).toEqual({ 1, 2 })
	end)

	it("should copy an array that f returns, without freezing it", function()
		local inner = { 1, 2 }
		local result = IArray.of(0):FlatMap(function(_value: number)
			return inner
		end)
		table.insert(inner, 3)

		expect(table.isfrozen(inner)).toBe(false)
		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a result that is not iterable or has a hole", function()
		expect(function()
			IArray.of(1):FlatMap(function(value: number): any
				return value
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):FlatMap(function(_value: number): any
				local holey: { any } = { 1, nil, 3 }
				return holey
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number): any
			return IArray.of(value, value + 1)
		end
		local function g(value: number): any
			return IArray.of(value * 10)
		end
		local iarray = IArray.of(1, 2)

		expect(IArray.of(3):FlatMap(f) == f(3)).toBe(true)
		expect(iarray:FlatMap(IArray.of) == iarray).toBe(true)
		expect(iarray:FlatMap(f):FlatMap(g) == iarray:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Flatten()", function()
	it("should join an IArray of iterables", function()
		local nested = arrayOf(IArray.of(1, 2), {}, { 3 }, Option.some(4), Option.none(), HashSet.of(5))

		expect(nested:Flatten():ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should remove only one level of nesting", function()
		local nested = IArray.of(IArray.of(IArray.of(1)), IArray.of(IArray.of(2)))
		local flat = nested:Flatten()

		expect(flat:Size()).toBe(2)
		expect(flat:Apply(1) == IArray.of(1)).toBe(true)
	end)

	it("should return an empty IArray for an empty one", function()
		expect(IArray.empty():Flatten():IsEmpty()).toBe(true)
	end)

	it("should copy an array it holds, without freezing it", function()
		local inner = { 1, 2 }
		local result = arrayOf(inner):Flatten()
		table.insert(inner, 3)

		expect(table.isfrozen(inner)).toBe(false)
		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject an element that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			arrayOf({ 1 }, 2):Flatten()
		end).toThrow("expected an array or a collection")
		expect(function()
			arrayOf(holey):Flatten()
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:Collect(partialFunction)", function()
	it("should keep the results where the partial function is defined", function()
		expect(IArray.of(1, 2, 3, 4):Collect(half):ToArray()).toEqual({ 1, 2 })
		expect(IArray.of(1, 3):Collect(half):IsEmpty()).toBe(true)
		expect(IArray.empty():Collect(half):IsEmpty()).toBe(true)
	end)

	it("should check the domain once for each element", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		expect(IArray.of(1, 2, 3, 4):Collect(counted):ToArray()).toEqual({ 4, 8 })
		expect(checks).toBe(4)
	end)

	it("should reject a result of nil", function()
		local nothing = PartialFunction.new(isEven, function(_value: number)
			return nil :: any
		end)

		expect(function()
			IArray.of(2):Collect(nothing)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a plain function", function()
		expect(function()
			IArray.of(1):Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("IArray:Filter(predicate)", function()
	it("should keep the elements that pass, in order", function()
		local iarray = IArray.of(1, 2, 3, 4)

		expect(iarray:Filter(isEven):ToArray()).toEqual({ 2, 4 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3, 4 })
	end)

	it("should keep everything or nothing", function()
		expect(IArray.of(2, 4):Filter(isEven):ToArray()).toEqual({ 2, 4 })
		expect(IArray.of(1, 3):Filter(isEven):IsEmpty()).toBe(true)
		expect(IArray.empty():Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should call the predicate once for each element, in order", function()
		local seen: { number } = {}
		IArray.of(3, 1, 2):Filter(function(value: number)
			table.insert(seen, value)
			return true
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Filter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:FilterNot(predicate)", function()
	it("should keep the elements that fail, in order", function()
		expect(IArray.of(1, 2, 3, 4):FilterNot(isEven):ToArray()).toEqual({ 1, 3 })
		expect(IArray.of(2, 4):FilterNot(isEven):IsEmpty()).toBe(true)
		expect(IArray.empty():FilterNot(isEven):IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):FilterNot(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		expect(IArray.of(1, 2, 3, 4):WithFilter(isEven):ToArray()).toEqual({ 2, 4 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):WithFilter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Reverse()", function()
	it("should return the elements in the opposite order", function()
		local iarray = IArray.of(1, 2, 3)

		expect(iarray:Reverse():ToArray()).toEqual({ 3, 2, 1 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
		expect(IArray.of(1, 2):Reverse():ToArray()).toEqual({ 2, 1 })
	end)

	it("should handle an empty IArray and one element", function()
		expect(IArray.empty():Reverse():IsEmpty()).toBe(true)
		expect(IArray.of(1):Reverse():ToArray()).toEqual({ 1 })
	end)

	it("should give back the original when reversed twice", function()
		local iarray = IArray.of(1, 2, 3, 4)

		expect(iarray:Reverse():Reverse() == iarray).toBe(true)
	end)
end)

describe("IArray:Distinct()", function()
	it("should keep the first of equal elements", function()
		expect(IArray.of(1, 2, 1, 3, 2):Distinct():ToArray()).toEqual({ 1, 2, 3 })
		expect(IArray.empty():Distinct():IsEmpty()).toBe(true)
	end)

	it("should compare value objects by value", function()
		local first = pairOf(1, 2)
		local result = IArray.of(first, pairOf(1, 2), pairOf(2, 1))

		expect(result:Distinct():Size()).toBe(2)
		expect(rawequal(result:Distinct():Head(), first)).toBe(true)
	end)

	it("should keep every NaN", function()
		expect(IArray.of(NAN, 1, NAN):Distinct():Size()).toBe(3)
	end)
end)

describe("IArray:DistinctBy(f)", function()
	it("should keep the first element of each result", function()
		expect(IArray.of("apple", "avocado", "banana"):DistinctBy(firstLetter):ToArray()).toEqual({
			"apple",
			"banana",
		})
	end)

	it("should call f once for each element", function()
		local calls = 0
		IArray.of(1, 2, 3, 4):DistinctBy(function(value: number)
			calls += 1
			return value % 2
		end)

		expect(calls).toBe(4)
	end)

	it("should compare a result of nil like any other", function()
		local result = IArray.of(1, 2, 3):DistinctBy(function(value: number): any
			return if value == 2 then 0 else nil
		end)

		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):DistinctBy(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Sorted(ordering)", function()
	it("should sort with the natural ordering by default", function()
		local iarray = IArray.of(3, 1, 2)

		expect(iarray:Sorted():ToArray()).toEqual({ 1, 2, 3 })
		expect(iarray:ToArray()).toEqual({ 3, 1, 2 })
		expect(IArray.of("b", "c", "a"):Sorted():ToArray()).toEqual({ "a", "b", "c" })
	end)

	it("should sort with the ordering given", function()
		expect(IArray.of(1, 3, 2):Sorted(Ordering.natural():Reverse()):ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should keep the order of equivalent elements", function()
		local byLength = Ordering.by(length)

		expect(IArray.of("bb", "a", "cc", "d", "aa"):Sorted(byLength):ToArray()).toEqual({ "a", "d", "bb", "cc", "aa" })
	end)

	it("should treat a NaN result of the compare function as a tie", function()
		local heavyFirst = Ordering.by(weigh, Ordering.new(difference))

		expect(IArray.of("rock", "feather", "anvil"):Sorted(heavyFirst):ToArray()).toEqual({
			"feather",
			"rock",
			"anvil",
		})
		expect(IArray.of(3, 1, 2):Sorted(Ordering.new(incomparable)):ToArray()).toEqual({ 3, 1, 2 })
	end)

	it("should handle an empty IArray and one element", function()
		expect(IArray.empty():Sorted():IsEmpty()).toBe(true)
		expect(IArray.of(1):Sorted():ToArray()).toEqual({ 1 })
	end)

	it("should sort 30,000 elements without recursion", function()
		local count = 30000
		local sorted = IArray.range(count, 0, -1):Sorted()

		expect(sorted:Size()).toBe(count)
		expect(sorted:Head()).toBe(1)
		expect(sorted:Last()).toBe(count)
		expect(sorted:Apply(500)).toBe(500)
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			IArray.of(1):Sorted(difference :: any)
		end).toThrow("Bad ordering")
		expect(function()
			IArray.of(1):Sorted({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:SortBy(f, ordering)", function()
	it("should sort by the key of each element", function()
		expect(IArray.of("pear", "fig", "apple"):SortBy(length):ToArray()).toEqual({ "fig", "pear", "apple" })
	end)

	it("should sort the keys with the ordering given", function()
		expect(IArray.of("pear", "fig", "apple"):SortBy(length, Ordering.natural():Reverse()):ToArray()).toEqual({
			"apple",
			"pear",
			"fig",
		})
	end)

	it("should keep the order of elements with equivalent keys", function()
		local records = IArray.of(
			{ key = 1, id = "a" },
			{ key = 0, id = "b" },
			{ key = 1, id = "c" },
			{ key = 0, id = "d" }
		)
		local sorted = records:SortBy(function(record: { key: number, id: string })
			return record.key
		end)

		expect(sorted
			:Map(function(record: { key: number, id: string })
				return record.id
			end)
			:ToArray()).toEqual({ "b", "d", "a", "c" })
	end)

	it("should call f once for each element", function()
		local calls = 0
		IArray.of(5, 3, 4, 1, 2):SortBy(function(value: number)
			calls += 1
			return value
		end)

		expect(calls).toBe(5)
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return -value, "extra"
		end

		expect(IArray.of(1, 3, 2):SortBy(both :: any):ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should pass a key of nil to the ordering", function()
		local nilFirst = Ordering.new(function(a: any, b: any): number
			if a == nil then
				return if b == nil then 0 else -1
			elseif b == nil then
				return 1
			end

			return a - b
		end)
		local result = IArray.of(2, 1, 3):SortBy(function(value: number): any
			return if value == 3 then nil else value
		end, nilFirst)

		expect(result:ToArray()).toEqual({ 3, 1, 2 })
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			IArray.of(1):SortBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.of(1):SortBy(length :: any, difference :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:SortWith(lessThan)", function()
	it("should sort with the less than function", function()
		expect(IArray.of(1, 3, 2)
			:SortWith(function(a: number, b: number)
				return a > b
			end)
			:ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should keep the order of elements that are not less than each other", function()
		expect(IArray.of("bb", "a", "cc", "d")
			:SortWith(function(a: string, b: string)
				return #a < #b
			end)
			:ToArray()).toEqual({ "a", "d", "bb", "cc" })
	end)

	it("should reject a lessThan that is not a function", function()
		expect(function()
			IArray.of(1):SortWith(Ordering.natural() :: any)
		end).toThrow("Bad lessThan")
	end)
end)

describe("IArray:Zip(other)", function()
	it("should pair the elements by position, as long as the shorter side", function()
		local zipped = IArray.of(1, 2, 3):Zip({ "a", "b" })

		expect(zipped:Size()).toBe(2)
		expect(sameValue(zipped:Apply(1), Tuple.new(1, "a"))).toBe(true)
		expect(sameValue(zipped:Apply(2), Tuple.new(2, "b"))).toBe(true)
		expect(IArray.of(1):Zip(IArray.of("a", "b")):Size()).toBe(1)
	end)

	it("should take any iterable", function()
		expect(tostring(IArray.of(1, 2):Zip(HashSet.of("x", "y")))).toBe("IArray((1, x), (2, y))")
	end)

	it("should be empty when either side is", function()
		expect(IArray.empty():Zip({ 1 }):IsEmpty()).toBe(true)
		expect(IArray.of(1):Zip({}):IsEmpty()).toBe(true)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			IArray.of(1):Zip(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):Zip(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:ZipAll(other, thisElement, thatElement)", function()
	it("should fill in for the side that is shorter", function()
		expect(tostring(IArray.of(1, 2, 3):ZipAll({ "a" }, 0, "-"))).toBe("IArray((1, a), (2, -), (3, -))")
		expect(tostring(IArray.of(1):ZipAll({ "a", "b" }, 0, "-"))).toBe("IArray((1, a), (0, b))")
		expect(tostring(IArray.of(1):ZipAll({ "a" }, 0, "-"))).toBe("IArray((1, a))")
		expect(tostring(IArray.empty():ZipAll({}, 0, "-"))).toBe("IArray()")
	end)

	it("should reject a stand in of nil, also when it is not needed", function()
		expect(function()
			IArray.of(1, 2):ZipAll({ "a" }, 0, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.of(1):ZipAll({ "a" }, nil :: any, "-")
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a stand in of nil before it reads other", function()
		expect(function()
			IArray.of(1):ZipAll(5, nil :: any, "-")
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.of(1):ZipAll(5, 0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			IArray.of(1):ZipAll(5, 0, "-")
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):ZipAll(holey, 0, "-")
		end).toThrow("nil cannot be an element")
	end)
end)

describe("IArray:ZipWithIndex()", function()
	it("should pair every element with its position, from 1", function()
		expect(tostring(IArray.of("a", "b"):ZipWithIndex())).toBe("IArray((a, 1), (b, 2))")
		expect(IArray.empty():ZipWithIndex():IsEmpty()).toBe(true)
	end)
end)

describe("IArray:Unzip()", function()
	it("should split the pairs into two IArrays", function()
		local numbers, letters = IArray.of(Tuple.new(1, "a"), Tuple.new(2, "b")):Unzip()

		expect(numbers:ToArray()).toEqual({ 1, 2 })
		expect(letters:ToArray()).toEqual({ "a", "b" })
	end)

	it("should undo Zip", function()
		local numbers, letters = IArray.of(1, 2):Zip({ "a", "b" }):Unzip()

		expect(numbers == IArray.of(1, 2)).toBe(true)
		expect(letters == IArray.of("a", "b")).toBe(true)
	end)

	it("should return two empty IArrays for an empty one", function()
		local firsts, seconds = (IArray.empty() :: any):Unzip()

		expect(firsts:IsEmpty()).toBe(true)
		expect(seconds:IsEmpty()).toBe(true)
	end)

	it("should reject an element that is not a Tuple of 2", function()
		expect(function()
			(IArray.of(1, 2) :: any):Unzip()
		end).toThrow("[IArray.Unzip] - expected a Tuple of 2, got 1")
		expect(function()
			(IArray.of(Tuple.new(1, 2, 3)) :: any):Unzip()
		end).toThrow("[IArray.Unzip] - expected a Tuple of 2, got (1, 2, 3)")
	end)

	it("should reject a Tuple that holds nil", function()
		expect(function()
			IArray.of(Tuple.new(1, nil)):Unzip()
		end).toThrow("nil cannot be an element")
	end)

	it("should check each element in turn, as List and ScalaArrayOps do", function()
		expect(function()
			(IArray.of(Tuple.new(1, nil) :: any, 5) :: any):Unzip()
		end).toThrow("nil cannot be an element")
		expect(function()
			(IArray.of(5 :: any, Tuple.new(1, nil)) :: any):Unzip()
		end).toThrow("expected a Tuple of 2, got 5")
	end)
end)

describe("IArray:Take(n)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should take the first n elements", function()
		expect(numbers:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(numbers:Take(1):ToArray()).toEqual({ 1 })
	end)

	it("should clamp n", function()
		expect(numbers:Take(0):IsEmpty()).toBe(true)
		expect(numbers:Take(-1):IsEmpty()).toBe(true)
		expect(numbers:Take(-math.huge):IsEmpty()).toBe(true)
		expect(numbers:Take(3):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Take(10):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Take(math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(IArray.empty():Take(2):IsEmpty()).toBe(true)
	end)

	it("should round a fraction down", function()
		expect(numbers:Take(2.9):ToArray()).toEqual({ 1, 2 })
		expect(numbers:Take(0.5):IsEmpty()).toBe(true)
	end)

	it("should give back the original with Drop", function()
		for n = -1, 4 do
			expect(numbers:Take(n):Concat(numbers:Drop(n)) == numbers).toBe(true)
		end
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			numbers:Take(NAN)
		end).toThrow("Bad n")
		expect(function()
			numbers:Take("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("IArray:TakeRight(n)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should take the last n elements", function()
		expect(numbers:TakeRight(2):ToArray()).toEqual({ 2, 3 })
		expect(numbers:TakeRight(1):ToArray()).toEqual({ 3 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(numbers:TakeRight(0):IsEmpty()).toBe(true)
		expect(numbers:TakeRight(-2):IsEmpty()).toBe(true)
		expect(numbers:TakeRight(10):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:TakeRight(math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:TakeRight(1.9):ToArray()).toEqual({ 3 })
	end)

	it("should give back the original with DropRight", function()
		for n = -1, 4 do
			expect(numbers:DropRight(n):Concat(numbers:TakeRight(n)) == numbers).toBe(true)
		end
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			numbers:TakeRight(NAN)
		end).toThrow("Bad n")
		expect(function()
			numbers:TakeRight({} :: any)
		end).toThrow("Bad n")
	end)
end)

describe("IArray:TakeWhile(predicate)", function()
	it("should take elements up to the first that fails", function()
		local small = function(value: number)
			return value < 3
		end

		expect(IArray.of(1, 2, 5, 1):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
		expect(IArray.of(5, 1):TakeWhile(small):IsEmpty()).toBe(true)
		expect(IArray.of(1, 2):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
		expect(IArray.empty():TakeWhile(small):IsEmpty()).toBe(true)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local calls = 0
		IArray.of(1, 5, 1, 1):TakeWhile(function(value: number)
			calls += 1
			return value < 3
		end)

		expect(calls).toBe(2)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):TakeWhile(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Drop(n)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should drop the first n elements", function()
		expect(numbers:Drop(2):ToArray()).toEqual({ 3 })
		expect(numbers:Drop(1):ToArray()).toEqual({ 2, 3 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(numbers:Drop(0):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Drop(-5):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Drop(-math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:Drop(3):IsEmpty()).toBe(true)
		expect(numbers:Drop(math.huge):IsEmpty()).toBe(true)
		expect(numbers:Drop(1.9):ToArray()).toEqual({ 2, 3 })
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			numbers:Drop(NAN)
		end).toThrow("Bad n")
		expect(function()
			numbers:Drop(nil :: any)
		end).toThrow("Bad n")
	end)
end)

describe("IArray:DropRight(n)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should drop the last n elements", function()
		expect(numbers:DropRight(2):ToArray()).toEqual({ 1 })
		expect(numbers:DropRight(1):ToArray()).toEqual({ 1, 2 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(numbers:DropRight(0):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:DropRight(-1):ToArray()).toEqual({ 1, 2, 3 })
		expect(numbers:DropRight(5):IsEmpty()).toBe(true)
		expect(numbers:DropRight(math.huge):IsEmpty()).toBe(true)
		expect(numbers:DropRight(2.5):ToArray()).toEqual({ 1 })
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			numbers:DropRight(NAN)
		end).toThrow("Bad n")
		expect(function()
			numbers:DropRight("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("IArray:DropWhile(predicate)", function()
	it("should drop elements up to the first that fails", function()
		local small = function(value: number)
			return value < 3
		end

		expect(IArray.of(1, 2, 5, 1):DropWhile(small):ToArray()).toEqual({ 5, 1 })
		expect(IArray.of(5, 1):DropWhile(small):ToArray()).toEqual({ 5, 1 })
		expect(IArray.of(1, 2):DropWhile(small):IsEmpty()).toBe(true)
		expect(IArray.empty():DropWhile(small):IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):DropWhile(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Slice(from, to)", function()
	local letters = IArray.of("a", "b", "c", "d")

	it("should include both ends", function()
		expect(letters:Slice(2, 3):ToArray()).toEqual({ "b", "c" })
		expect(letters:Slice(1, 1):ToArray()).toEqual({ "a" })
		expect(letters:Slice(4, 4):ToArray()).toEqual({ "d" })
		expect(letters:Slice(1, 4):ToArray()).toEqual({ "a", "b", "c", "d" })
	end)

	it("should clamp a range that reaches past either end", function()
		expect(letters:Slice(0, 99):ToArray()).toEqual({ "a", "b", "c", "d" })
		expect(letters:Slice(-math.huge, math.huge):ToArray()).toEqual({ "a", "b", "c", "d" })
		expect(letters:Slice(3, 10):ToArray()).toEqual({ "c", "d" })
		expect(letters:Slice(5, 9):IsEmpty()).toBe(true)
		expect(letters:Slice(-3, -1):IsEmpty()).toBe(true)
	end)

	it("should be empty when from is past to", function()
		expect(letters:Slice(3, 2):IsEmpty()).toBe(true)
		expect(IArray.empty():Slice(1, 2):IsEmpty()).toBe(true)
	end)

	it("should round fractions down", function()
		expect(letters:Slice(1.9, 2.9):ToArray()).toEqual({ "a", "b" })
	end)

	it("should reject a from or to that is NaN or not a number", function()
		expect(function()
			letters:Slice(NAN, 2)
		end).toThrow("Bad from")
		expect(function()
			letters:Slice(1, NAN)
		end).toThrow("Bad to")
		expect(function()
			letters:Slice(1, nil :: any)
		end).toThrow("Bad to")
		expect(function()
			letters:Slice(NAN, NAN)
		end).toThrow("Bad from")
	end)
end)

describe("IArray:SplitAt(n)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should split after n elements", function()
		local first, rest = numbers:SplitAt(1)

		expect(first:ToArray()).toEqual({ 1 })
		expect(rest:ToArray()).toEqual({ 2, 3 })
	end)

	it("should clamp n and round a fraction down", function()
		local none, all = numbers:SplitAt(-1)
		local everything, nothing = numbers:SplitAt(math.huge)
		local two, one = numbers:SplitAt(2.5)

		expect(none:IsEmpty()).toBe(true)
		expect(all:ToArray()).toEqual({ 1, 2, 3 })
		expect(everything:ToArray()).toEqual({ 1, 2, 3 })
		expect(nothing:IsEmpty()).toBe(true)
		expect(two:ToArray()).toEqual({ 1, 2 })
		expect(one:ToArray()).toEqual({ 3 })
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			numbers:SplitAt(NAN)
		end).toThrow("Bad n")
	end)
end)

describe("IArray:Span(predicate)", function()
	it("should split at the first element that fails", function()
		local small, rest = IArray.of(1, 2, 5, 1):Span(function(value: number)
			return value < 3
		end)

		expect(small:ToArray()).toEqual({ 1, 2 })
		expect(rest:ToArray()).toEqual({ 5, 1 })
	end)

	it("should handle all and none passing", function()
		local all, none = IArray.of(2, 4):Span(isEven)
		local nothing, everything = IArray.of(1, 2):Span(isEven)

		expect(all:ToArray()).toEqual({ 2, 4 })
		expect(none:IsEmpty()).toBe(true)
		expect(nothing:IsEmpty()).toBe(true)
		expect(everything:ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Span(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Partition(predicate)", function()
	it("should split into the elements that pass and those that fail", function()
		local evens, odds = IArray.of(1, 2, 3, 4):Partition(isEven)

		expect(evens:ToArray()).toEqual({ 2, 4 })
		expect(odds:ToArray()).toEqual({ 1, 3 })
	end)

	it("should call the predicate once for each element", function()
		local calls = 0
		IArray.of(1, 2, 3):Partition(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(3)
	end)

	it("should return two empty IArrays for an empty one", function()
		local passing, failing = IArray.empty():Partition(isEven)

		expect(passing:IsEmpty()).toBe(true)
		expect(failing:IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Partition(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:PartitionMap(f)", function()
	local function classify(text: string): Either.Either<string, number>
		local number = tonumber(text)
		if number then
			return Either.right(number)
		end

		return Either.left(text)
	end

	it("should split the lefts from the rights, in order", function()
		local words, numbers = IArray.of("a", "1", "b", "2"):PartitionMap(classify)

		expect(words:ToArray()).toEqual({ "a", "b" })
		expect(numbers:ToArray()).toEqual({ 1, 2 })
	end)

	it("should return two empty IArrays for an empty one", function()
		local lefts, rights = IArray.empty():PartitionMap(classify)

		expect(lefts:IsEmpty()).toBe(true)
		expect(rights:IsEmpty()).toBe(true)
	end)

	it("should keep a value of false", function()
		local lefts, rights = IArray.of(1, 2):PartitionMap(function(value: number): any
			return if value == 1 then Either.left(false) else Either.right(false)
		end)

		expect(lefts:ToArray()).toEqual({ false })
		expect(rights:ToArray()).toEqual({ false })
	end)

	it("should reject a result that is not an Either", function()
		expect(function()
			IArray.of(1):PartitionMap(function(value: number): any
				return Option.some(value)
			end)
		end).toThrow("Bad f result")
		expect(function()
			IArray.of(1):PartitionMap(function(value: number): any
				return value
			end)
		end).toThrow("Bad f result")
	end)

	it("should reject an Either that holds nil", function()
		expect(function()
			IArray.of(1):PartitionMap(function(_value: number): any
				return Either.left(nil)
			end)
		end).toThrow("nil cannot be an element")
		expect(function()
			IArray.of(1):PartitionMap(function(_value: number): any
				return Either.right(nil)
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):PartitionMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:GroupBy(f)", function()
	it("should group the elements by key, in the order the keys were first seen", function()
		local groups = IArray.of("banana", "apple", "blueberry", "avocado"):GroupBy(firstLetter)

		expect(groups:Keys()).toEqual({ "b", "a" })
		expect(groups:Apply("b") == IArray.of("banana", "blueberry")).toBe(true)
		expect(groups:Apply("a") == IArray.of("apple", "avocado")).toBe(true)
		expect(tostring(groups)).toBe("HashMap(b -> IArray(banana, blueberry), a -> IArray(apple, avocado))")
	end)

	it("should call f once for each element", function()
		local calls = 0
		IArray.of(1, 2, 3):GroupBy(function(value: number)
			calls += 1
			return value % 2
		end)

		expect(calls).toBe(3)
	end)

	it("should group value objects that are equal under one key", function()
		local groups = IArray.of(1, 2, 3, 4):GroupBy(function(value: number)
			return Tuple.new(value % 2)
		end)

		expect(groups:Size()).toBe(2)
		expect(groups:Apply(Tuple.new(0)) == IArray.of(2, 4)).toBe(true)
	end)

	it("should return an empty map for an empty IArray", function()
		expect(IArray.empty():GroupBy(isEven):IsEmpty()).toBe(true)
	end)

	it("should hold frozen IArrays", function()
		local group: any = IArray.of(1, 2, 3):GroupBy(isEven):Apply(false)

		expect(group == IArray.of(1, 3)).toBe(true)
		expect(table.isfrozen(group)).toBe(true)
		expect(table.isfrozen(group._array)).toBe(true)
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			IArray.of(1):GroupBy(function(_value: number): any
				return nil
			end)
		end).toThrow("nil cannot be a key")
		expect(function()
			IArray.of(1):GroupBy(function(_value: number)
				return NAN
			end)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):GroupBy(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:GroupMap(key, f)", function()
	it("should group the results of f by key", function()
		local groups = IArray.of("apple", "avocado", "banana"):GroupMap(firstLetter, length)

		expect(groups:Keys()).toEqual({ "a", "b" })
		expect(groups:Apply("a") == IArray.of(5, 7)).toBe(true)
		expect(groups:Apply("b") == IArray.of(6)).toBe(true)
	end)

	it("should call key and then f once for each element, in order", function()
		local calls: { string } = {}
		IArray.of(1, 2):GroupMap(function(value: number)
			table.insert(calls, "key " .. value)
			return value % 2
		end, function(value: number)
			table.insert(calls, "f " .. value)
			return value
		end)

		expect(calls).toEqual({ "key 1", "f 1", "key 2", "f 2" })
	end)

	it("should group value objects that are equal under one key", function()
		local groups = IArray.of(1, 2, 3, 4):GroupMap(function(value: number)
			return Tuple.new(value % 2)
		end, double)

		expect(groups:Size()).toBe(2)
		expect(groups:Apply(Tuple.new(1)) == IArray.of(2, 6)).toBe(true)
		expect(groups:Apply(Tuple.new(0)) == IArray.of(4, 8)).toBe(true)
	end)

	it("should compare a new value object key with each earlier key once while grouping", function()
		local keys, comparisons = countedKeys(10)
		local groups = IArray.from(sequence(10)):GroupMap(function(value: number)
			return keys[value]
		end, double)

		expect(groups:Size()).toBe(10)
		expect(comparisons()).toBeLessThanOrEqual(90)
	end)

	it("should return an empty map for an empty IArray", function()
		expect(IArray.empty():GroupMap(isEven, double):IsEmpty()).toBe(true)
	end)

	it("should hold frozen IArrays", function()
		local group: any = IArray.of(1, 2, 3):GroupMap(isEven, double):Apply(false)

		expect(group == IArray.of(2, 6)).toBe(true)
		expect(table.isfrozen(group)).toBe(true)
		expect(table.isfrozen(group._array)).toBe(true)
	end)

	it("should keep a result of false", function()
		local groups = IArray.of(1, 2, 3):GroupMap(isEven, function(_value: number)
			return false
		end)

		expect(groups:Apply(false):ToArray()).toEqual({ false, false })
		expect(groups:Apply(true):ToArray()).toEqual({ false })
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			IArray.of(1):GroupMap(function(_value: number): any
				return nil
			end, double)
		end).toThrow("nil cannot be a key")
		expect(function()
			IArray.of(1):GroupMap(function(_value: number)
				return NAN
			end, double)
		end).toThrow("NaN cannot be a key")
		expect(function()
			IArray.of(1):GroupMap(function(_value: number)
				return Tuple.new(NAN)
			end, double)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject a key before calling f for its element", function()
		local calls = 0
		local function groupSecondUnder(bad: any)
			IArray.of(1, 2):GroupMap(function(value: number): any
				return if value == 2 then bad else value
			end, function(value: number): number
				calls += 1
				return value * 2
			end)
		end

		expect(function()
			groupSecondUnder(nil)
		end).toThrow("nil cannot be a key")
		expect(function()
			groupSecondUnder(NAN)
		end).toThrow("NaN cannot be a key")
		expect(calls).toBe(2)
	end)

	it("should reject a result of nil from f", function()
		expect(function()
			IArray.of(1):GroupMap(isEven, function(_value: number): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a key or f that is not a function", function()
		expect(function()
			IArray.of(1):GroupMap(5 :: any, double)
		end).toThrow("Bad key")
		expect(function()
			IArray.of(1):GroupMap(isEven, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:GroupMapReduce(key, f, reduce)", function()
	it("should combine the results of f for each key", function()
		local totals = IArray.of("apple", "avocado", "banana"):GroupMapReduce(firstLetter, length, add)

		expect(totals:Keys()).toEqual({ "a", "b" })
		expect(totals:Values()).toEqual({ 12, 6 })
	end)

	it("should call key, f and then reduce for each element in turn, as Scala does", function()
		local calls: { string } = {}
		local totals = IArray.of(1, 2, 3, 4, 5):GroupMapReduce(function(value: number)
			table.insert(calls, "key " .. value)
			return value % 2
		end, function(value: number)
			table.insert(calls, "f " .. value)
			return value
		end, function(total: number, value: number)
			table.insert(calls, "reduce " .. total .. " " .. value)
			return total + value
		end)

		expect(calls).toEqual({
			"key 1",
			"f 1",
			"key 2",
			"f 2",
			"key 3",
			"f 3",
			"reduce 1 3",
			"key 4",
			"f 4",
			"reduce 2 4",
			"key 5",
			"f 5",
			"reduce 4 5",
		})
		expect(totals:Keys()).toEqual({ 1, 0 })
		expect(totals:Values()).toEqual({ 9, 6 })
	end)

	it("should group value objects that are equal under one key", function()
		local totals = IArray.of(1, 2, 3, 4):GroupMapReduce(function(value: number)
			return Tuple.new(value % 2)
		end, double, add)

		expect(totals:Size()).toBe(2)
		expect(totals:Apply(Tuple.new(1))).toBe(8)
		expect(totals:Apply(Tuple.new(0))).toBe(12)
	end)

	it("should compare a new value object key with each earlier key once while grouping", function()
		local keys, comparisons = countedKeys(10)
		local totals = IArray.from(sequence(10)):GroupMapReduce(function(value: number)
			return keys[value]
		end, double, add)

		expect(totals:Size()).toBe(10)
		expect(comparisons()).toBeLessThanOrEqual(90)
	end)

	it("should not call reduce for a key with one value", function()
		local calls = 0
		local result = IArray.of(1, 2):GroupMapReduce(isEven, double, function(total: number, value: number)
			calls += 1
			return total + value
		end)

		expect(result:Values()).toEqual({ 2, 4 })
		expect(calls).toBe(0)
	end)

	it("should combine from the left", function()
		local result = IArray.of(1, 2, 3):GroupMapReduce(function(_value: number)
			return "all"
		end, function(value: number)
			return value
		end, subtract)

		expect(result:Apply("all")).toBe(-4)
	end)

	it("should return an empty map for an empty IArray", function()
		expect(IArray.empty():GroupMapReduce(isEven, double, add):IsEmpty()).toBe(true)
	end)

	it("should keep a value of false", function()
		local totals = IArray.of(1, 2, 3):GroupMapReduce(isEven, function(_value: number)
			return false
		end, function(total: boolean, value: boolean)
			return total and value
		end)

		expect(totals:Values()).toEqual({ false, false })
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			IArray.of(1):GroupMapReduce(function(_value: number): any
				return nil
			end, double, add)
		end).toThrow("nil cannot be a key")
		expect(function()
			IArray.of(1):GroupMapReduce(function(_value: number)
				return NAN
			end, double, add)
		end).toThrow("NaN cannot be a key")
		expect(function()
			IArray.of(1):GroupMapReduce(function(_value: number)
				return Tuple.new(NAN)
			end, double, add)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject a key before calling f for its element", function()
		local calls = 0
		local function groupSecondUnder(bad: any)
			IArray.of(1, 2):GroupMapReduce(function(value: number): any
				return if value == 2 then bad else value
			end, function(value: number): number
				calls += 1
				return value * 2
			end, add)
		end

		expect(function()
			groupSecondUnder(nil)
		end).toThrow("nil cannot be a key")
		expect(function()
			groupSecondUnder(NAN)
		end).toThrow("NaN cannot be a key")
		expect(calls).toBe(2)
	end)

	it("should reject a result of nil from f or reduce", function()
		expect(function()
			IArray.of(1):GroupMapReduce(isEven, function(_value: number): any
				return nil
			end, add)
		end).toThrow("nil cannot be a value")
		expect(function()
			IArray.of(1, 3):GroupMapReduce(isEven, double, function(_total: number, _value: number): any
				return nil
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should never call reduce with nil", function()
		local calls = 0
		local function addChecked(total: number, value: number): number
			calls += 1
			assert(total ~= nil and value ~= nil, "reduce was called with nil")
			return total + value
		end

		expect(function()
			IArray.of(1, 3, 5):GroupMapReduce(isEven, function(value: number): any
				return if value == 1 then nil else value
			end, addChecked)
		end).toThrow("nil cannot be a value")
		expect(function()
			IArray.of(1, 3, 5):GroupMapReduce(isEven, double, function(total: number, value: number): any
				return if total == 2 then nil else addChecked(total, value)
			end)
		end).toThrow("nil cannot be a value")
		expect(calls).toBe(0)
	end)

	it("should reject a key, f or reduce that is not a function", function()
		expect(function()
			IArray.of(1):GroupMapReduce(5 :: any, double, add)
		end).toThrow("Bad key")
		expect(function()
			IArray.of(1):GroupMapReduce(isEven, 5 :: any, add)
		end).toThrow("Bad f")
		expect(function()
			IArray.of(1):GroupMapReduce(isEven, double, 5 :: any)
		end).toThrow("Bad reduce")
	end)
end)

describe("IArray:Grouped(size)", function()
	it("should split into IArrays of size elements, the last one shorter", function()
		local groups = IArray.of(1, 2, 3, 4, 5):Grouped(2)

		expect(contentsOf(groups)).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(groups == IArray.of(IArray.of(1, 2), IArray.of(3, 4), IArray.of(5))).toBe(true)
	end)

	it("should hold everything in one group when size is larger", function()
		expect(contentsOf(IArray.of(1, 2, 3):Grouped(10))).toEqual({ { 1, 2, 3 } })
		expect(contentsOf(IArray.of(1, 2):Grouped(1))).toEqual({ { 1 }, { 2 } })
	end)

	it("should give no groups for an empty IArray", function()
		expect(IArray.empty():Grouped(2):IsEmpty()).toBe(true)
	end)

	it("should reject a size that is not a whole number of at least 1", function()
		for _, size in { 0, -1, 1.5, NAN, math.huge } do
			expect(function()
				IArray.of(1):Grouped(size)
			end).toThrow("Bad size")
		end
		expect(function()
			IArray.of(1):Grouped("2" :: any)
		end).toThrow("Bad size")
		expect(function()
			IArray.of(1):Grouped("two" :: any)
		end).toThrow("Bad size")
	end)
end)

describe("IArray:Sliding(size, step)", function()
	it("should slide one position at a time by default", function()
		expect(contentsOf(IArray.of(1, 2, 3, 4):Sliding(2))).toEqual({ { 1, 2 }, { 2, 3 }, { 3, 4 } })
	end)

	it("should follow Scala's rule for the step and the end", function()
		expect(contentsOf(IArray.of(1, 2, 3, 4, 5, 6):Sliding(2, 3))).toEqual({ { 1, 2 }, { 4, 5 } })
		expect(contentsOf(IArray.of(1, 2, 3, 4, 5):Sliding(2, 2))).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(contentsOf(IArray.of(1, 2, 3):Sliding(5))).toEqual({ { 1, 2, 3 } })
	end)

	it("should give no windows for an empty IArray", function()
		expect(IArray.empty():Sliding(2):IsEmpty()).toBe(true)
	end)

	it("should reject a bad size or step", function()
		expect(function()
			IArray.of(1):Sliding(0)
		end).toThrow("Bad size")
		expect(function()
			IArray.of(1):Sliding(1.5)
		end).toThrow("Bad size")
		expect(function()
			IArray.of(1):Sliding(2, 0)
		end).toThrow("Bad step")
		expect(function()
			IArray.of(1):Sliding(2, NAN)
		end).toThrow("Bad step")
		expect(function()
			IArray.of(1):Sliding(2, 1.5)
		end).toThrow("Bad step")
		expect(function()
			IArray.of(1):Sliding(2, math.huge)
		end).toThrow("Bad step")
	end)

	it("should check the size before the step", function()
		expect(function()
			IArray.of(1):Sliding(0, 0)
		end).toThrow("Bad size")
		expect(function()
			IArray.of(1):Sliding(0, 0.5)
		end).toThrow("Bad size")
	end)
end)

describe("IArray:ScanLeft(zero, f)", function()
	it("should return every intermediate result, starting with zero", function()
		expect(IArray.of(1, 2, 3):ScanLeft(0, add):ToArray()).toEqual({ 0, 1, 3, 6 })
		expect(IArray.of("a", "b")
			:ScanLeft("", function(text: string, letter: string)
				return text .. letter
			end)
			:ToArray()).toEqual({ "", "a", "ab" })
	end)

	it("should hold only zero for an empty IArray", function()
		expect(IArray.empty():ScanLeft(0, add):ToArray()).toEqual({ 0 })
	end)

	it("should accept a zero of false", function()
		local flips = arrayOf(1, 2):ScanLeft(false, function(flag: boolean, _value: number)
			return not flag
		end)

		expect(flips:ToArray()).toEqual({ false, true, false })
	end)

	it("should reject a zero of nil, also for an empty IArray", function()
		expect(function()
			IArray.empty():ScanLeft(nil :: any, add)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a result of nil", function()
		expect(function()
			IArray.of(1):ScanLeft(0, function(_total: number, _value: number): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function, before looking at zero", function()
		expect(function()
			IArray.of(1):ScanLeft(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.of(1):ScanLeft(nil :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ScanRight(zero, f)", function()
	it("should return every intermediate result, ending with zero", function()
		expect(IArray.of(1, 2, 3):ScanRight(0, add):ToArray()).toEqual({ 6, 5, 3, 0 })
		expect(IArray.of("a", "b")
			:ScanRight("", function(letter: string, text: string)
				return text .. letter
			end)
			:ToArray()).toEqual({ "ba", "b", "" })
	end)

	it("should hold only zero for an empty IArray", function()
		expect(IArray.empty():ScanRight(0, add):ToArray()).toEqual({ 0 })
	end)

	it("should accept a zero of false", function()
		local flips = arrayOf(1, 2):ScanRight(false, function(_value: number, flag: boolean)
			return not flag
		end)

		expect(flips:ToArray()).toEqual({ false, true, false })
	end)

	it("should reject a zero of nil", function()
		expect(function()
			IArray.of(1):ScanRight(nil :: any, add)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a result of nil", function()
		expect(function()
			IArray.of(1):ScanRight(0, function(_value: number, _total: number): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function, before looking at zero", function()
		expect(function()
			IArray.of(1):ScanRight(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.of(1):ScanRight(nil :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Tails()", function()
	it("should return every ending, down to the empty one", function()
		expect(contentsOf(IArray.of(1, 2, 3):Tails())).toEqual({ { 1, 2, 3 }, { 2, 3 }, { 3 }, {} })
		expect(IArray.of(1, 2):Tails() == IArray.of(IArray.of(1, 2), IArray.of(2), IArray.empty())).toBe(true)
	end)

	it("should hold one empty IArray for an empty one", function()
		expect(contentsOf(IArray.empty():Tails())).toEqual({ {} })
	end)
end)

describe("IArray:Inits()", function()
	it("should return every beginning, down to the empty one", function()
		expect(contentsOf(IArray.of(1, 2, 3):Inits())).toEqual({ { 1, 2, 3 }, { 1, 2 }, { 1 }, {} })
	end)

	it("should hold one empty IArray for an empty one", function()
		expect(contentsOf(IArray.empty():Inits())).toEqual({ {} })
	end)
end)

describe("IArray:Diff(other)", function()
	it("should remove one element for each element of other", function()
		expect(IArray.of(1, 2, 2, 3):Diff({ 2, 3, 4 }):ToArray()).toEqual({ 1, 2 })
		expect(IArray.of(1, 2, 2, 3):Diff(IArray.of(2, 2)):ToArray()).toEqual({ 1, 3 })
		expect(IArray.of(1, 2):Diff(HashSet.of(1)):ToArray()).toEqual({ 2 })
		expect(IArray.of(1, 2):Diff({}):ToArray()).toEqual({ 1, 2 })
	end)

	it("should compare value objects by value and never remove NaN", function()
		expect(IArray.of(pairOf(1, 2), pairOf(3, 4)):Diff({ pairOf(1, 2) }):Size()).toBe(1)
		expect(IArray.of(NAN, 1):Diff({ NAN }):Size()).toBe(2)
	end)

	it("should reject an other that is not iterable", function()
		expect(function()
			IArray.of(1):Diff(5)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("IArray:Intersect(other)", function()
	it("should keep one element for each element of other, in this order", function()
		expect(IArray.of(1, 2, 2, 3):Intersect({ 2, 3, 4 }):ToArray()).toEqual({ 2, 3 })
		expect(IArray.of(3, 2, 1):Intersect({ 1, 2 }):ToArray()).toEqual({ 2, 1 })
		expect(IArray.of(1, 2):Intersect({}):IsEmpty()).toBe(true)
	end)

	it("should never keep NaN", function()
		expect(IArray.of(NAN, 1):Intersect({ NAN, 1 }):ToArray()).toEqual({ 1 })
	end)

	it("should reject an other that is not iterable", function()
		expect(function()
			IArray.of(1):Intersect(nil)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("IArray:TapEach(f)", function()
	it("should call f with every element, in order, and return the IArray itself", function()
		local iarray = IArray.of(1, 2, 3)
		local seen: { number } = {}
		local result = iarray:TapEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(rawequal(result, iarray)).toBe(true)
		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should call f once for each element and never for an empty IArray", function()
		local calls = 0
		local function count(_value: number)
			calls += 1
		end

		IArray.of(1, 2, 3):TapEach(count)
		expect(calls).toBe(3)

		IArray.empty():TapEach(count)
		expect(calls).toBe(3)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):TapEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Contains(element)", function()
	it("should find an equal element", function()
		expect(IArray.of(1, 2, 3):Contains(2)).toBe(true)
		expect(IArray.of(1, 2, 3):Contains(4)).toBe(false)
		expect(IArray.of(false):Contains(false)).toBe(true)
		expect(IArray.empty():Contains(1)).toBe(false)
	end)

	it("should compare value objects by value", function()
		expect(IArray.of(pairOf(1, 2)):Contains(pairOf(1, 2))).toBe(true)
		expect(IArray.of(IArray.of(1)):Contains(IArray.of(1))).toBe(true)
	end)

	it("should not find nil or NaN", function()
		expect(IArray.of(1):Contains(nil :: any)).toBe(false)
		expect(IArray.of(NAN):Contains(NAN)).toBe(false)
	end)
end)

describe("IArray:Exists(predicate)", function()
	it("should be true when an element passes", function()
		expect(IArray.of(1, 2, 3):Exists(isEven)).toBe(true)
		expect(IArray.of(1, 3):Exists(isEven)).toBe(false)
		expect(IArray.empty():Exists(isEven)).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local calls = 0
		IArray.of(1, 2, 3, 4):Exists(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(2)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Exists(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:ForAll(predicate)", function()
	it("should be true when every element passes", function()
		expect(IArray.of(2, 4):ForAll(isEven)).toBe(true)
		expect(IArray.of(2, 3):ForAll(isEven)).toBe(false)
		expect(IArray.empty():ForAll(isEven)).toBe(true)
	end)

	it("should stop at the first element that fails", function()
		local calls = 0
		IArray.of(2, 3, 4, 6):ForAll(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(2)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):ForAll(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Count(predicate)", function()
	it("should count the elements that pass", function()
		expect(IArray.of(1, 2, 3, 4):Count(isEven)).toBe(2)
		expect(IArray.of(1, 3):Count(isEven)).toBe(0)
		expect(IArray.empty():Count(isEven)).toBe(0)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Count(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:Find(predicate)", function()
	it("should return a Some of the first element that passes", function()
		expect(isSome(IArray.of(1, 2, 3, 4):Find(isEven), 2)).toBe(true)
		expect(IArray.of(1, 3):Find(isEven):IsEmpty()).toBe(true)
		expect(IArray.empty():Find(isEven):IsEmpty()).toBe(true)
	end)

	it("should find false", function()
		local result = IArray.of(true, false):Find(function(value: boolean)
			return value == false
		end)

		expect(isSome(result, false)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):Find(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:FindLast(predicate)", function()
	it("should return a Some of the last element that passes", function()
		expect(isSome(IArray.of(1, 2, 3, 4):FindLast(isEven), 4)).toBe(true)
		expect(IArray.of(1, 3):FindLast(isEven):IsEmpty()).toBe(true)
		expect(IArray.empty():FindLast(isEven):IsEmpty()).toBe(true)
	end)

	it("should search from the end", function()
		local seen: { number } = {}
		IArray.of(1, 2, 3):FindLast(function(value: number)
			table.insert(seen, value)
			return value == 2
		end)

		expect(seen).toEqual({ 3, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			IArray.of(1):FindLast(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:IndexOf(element, from)", function()
	local letters = IArray.of("a", "b", "a")

	it("should return the position of the first equal element", function()
		expect(letters:IndexOf("a")).toBe(1)
		expect(letters:IndexOf("b")).toBe(2)
		expect(letters:IndexOf("c")).toBeNil()
		expect(IArray.of(pairOf(1, 2)):IndexOf(pairOf(1, 2))).toBe(1)
	end)

	it("should start searching at from", function()
		expect(letters:IndexOf("a", 2)).toBe(3)
		expect(letters:IndexOf("a", 3)).toBe(3)
		expect(letters:IndexOf("a", 4)).toBeNil()
		expect(letters:IndexOf("a", math.huge)).toBeNil()
	end)

	it("should search everything from a position before the start", function()
		expect(letters:IndexOf("a", 0)).toBe(1)
		expect(letters:IndexOf("a", -math.huge)).toBe(1)
	end)

	it("should round from down", function()
		expect(letters:IndexOf("a", 1.5)).toBe(1)
		expect(letters:IndexOf("a", 2.5)).toBe(3)
	end)

	it("should not find nil or NaN", function()
		expect(letters:IndexOf(nil :: any)).toBeNil()
		expect(IArray.of(NAN):IndexOf(NAN)).toBeNil()
	end)

	it("should reject a from that is NaN or not a number", function()
		expect(function()
			letters:IndexOf("a", NAN)
		end).toThrow("Bad from")
		expect(function()
			letters:IndexOf("a", "1" :: any)
		end).toThrow("Bad from")
	end)
end)

describe("IArray:LastIndexOf(element, endIndex)", function()
	local letters = IArray.of("a", "b", "a")

	it("should return the position of the last equal element", function()
		expect(letters:LastIndexOf("a")).toBe(3)
		expect(letters:LastIndexOf("b")).toBe(2)
		expect(letters:LastIndexOf("c")).toBeNil()
	end)

	it("should search backwards from endIndex", function()
		expect(letters:LastIndexOf("a", 2)).toBe(1)
		expect(letters:LastIndexOf("a", 3)).toBe(3)
		expect(letters:LastIndexOf("a", 0)).toBeNil()
		expect(letters:LastIndexOf("a", -math.huge)).toBeNil()
	end)

	it("should search everything from a position past the end", function()
		expect(letters:LastIndexOf("a", 99)).toBe(3)
		expect(letters:LastIndexOf("a", math.huge)).toBe(3)
	end)

	it("should round endIndex down", function()
		expect(letters:LastIndexOf("a", 2.9)).toBe(1)
	end)

	it("should reject an endIndex that is NaN or not a number", function()
		expect(function()
			letters:LastIndexOf("a", NAN)
		end).toThrow("Bad endIndex")
		expect(function()
			letters:LastIndexOf("a", {} :: any)
		end).toThrow("Bad endIndex")
	end)
end)

describe("IArray:IndexWhere(predicate, from)", function()
	local numbers = IArray.of(1, 2, 3, 4)

	it("should return the position of the first element that passes", function()
		expect(numbers:IndexWhere(isEven)).toBe(2)
		expect(IArray.of(1, 3):IndexWhere(isEven)).toBeNil()
	end)

	it("should start searching at from", function()
		expect(numbers:IndexWhere(isEven, 3)).toBe(4)
		expect(numbers:IndexWhere(isEven, 0)).toBe(2)
		expect(numbers:IndexWhere(isEven, 5)).toBeNil()
		expect(numbers:IndexWhere(isEven, 2.5)).toBe(2)
	end)

	it("should reject a bad predicate or from", function()
		expect(function()
			numbers:IndexWhere(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			numbers:IndexWhere(isEven, NAN)
		end).toThrow("Bad from")
		expect(function()
			numbers:IndexWhere(5 :: any, NAN)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:LastIndexWhere(predicate, endIndex)", function()
	local numbers = IArray.of(1, 2, 3, 4)

	it("should return the position of the last element that passes", function()
		expect(numbers:LastIndexWhere(isEven)).toBe(4)
		expect(IArray.of(1, 3):LastIndexWhere(isEven)).toBeNil()
	end)

	it("should search backwards from endIndex", function()
		expect(numbers:LastIndexWhere(isEven, 3)).toBe(2)
		expect(numbers:LastIndexWhere(isEven, 99)).toBe(4)
		expect(numbers:LastIndexWhere(isEven, 1)).toBeNil()
		expect(numbers:LastIndexWhere(isEven, 3.9)).toBe(2)
	end)

	it("should reject a bad predicate or endIndex", function()
		expect(function()
			numbers:LastIndexWhere(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			numbers:LastIndexWhere(isEven, NAN)
		end).toThrow("Bad endIndex")
		expect(function()
			numbers:LastIndexWhere(5 :: any, NAN)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:StartsWith(other, offset)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should compare the first elements", function()
		expect(numbers:StartsWith({ 1, 2 })).toBe(true)
		expect(numbers:StartsWith(IArray.of(1, 2, 3))).toBe(true)
		expect(numbers:StartsWith({ 2 })).toBe(false)
		expect(numbers:StartsWith({ 1, 2, 3, 4 })).toBe(false)
	end)

	it("should start comparing at offset", function()
		expect(numbers:StartsWith({ 2, 3 }, 2)).toBe(true)
		expect(numbers:StartsWith({ 3 }, 3)).toBe(true)
		expect(numbers:StartsWith({ 3 }, 4)).toBe(false)
		expect(numbers:StartsWith({ 1 }, 0)).toBe(true)
		expect(numbers:StartsWith({ 1 }, -math.huge)).toBe(true)
		expect(numbers:StartsWith({ 2, 3 }, 2.9)).toBe(true)
	end)

	it("should always start with an empty iterable", function()
		expect(numbers:StartsWith({})).toBe(true)
		expect(numbers:StartsWith({}, 99)).toBe(true)
		expect(IArray.empty():StartsWith({})).toBe(true)
	end)

	it("should reject a bad offset or other, checking the offset first", function()
		expect(function()
			numbers:StartsWith({ 1 }, NAN)
		end).toThrow("Bad offset")
		expect(function()
			numbers:StartsWith(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			numbers:StartsWith(5, NAN)
		end).toThrow("Bad offset")
	end)
end)

describe("IArray:EndsWith(other)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should compare the last elements", function()
		expect(numbers:EndsWith({ 2, 3 })).toBe(true)
		expect(numbers:EndsWith(IArray.of(3))).toBe(true)
		expect(numbers:EndsWith({ 1, 2 })).toBe(false)
		expect(numbers:EndsWith({ 0, 1, 2, 3 })).toBe(false)
		expect(numbers:EndsWith({})).toBe(true)
	end)

	it("should reject an other that is not iterable", function()
		expect(function()
			numbers:EndsWith(5)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("IArray:SameElements(other)", function()
	it("should compare with any iterable, element by element", function()
		expect(IArray.of(1, 2):SameElements({ 1, 2 })).toBe(true)
		expect(IArray.of(1, 2):SameElements(IArray.of(1, 2))).toBe(true)
		expect(IArray.of(1, 2):SameElements(HashSet.of(1, 2))).toBe(true)
		expect(IArray.of(1, 2):SameElements(HashSet.of(2, 1))).toBe(false)
		expect(IArray.of(1, 2):SameElements({ 1 })).toBe(false)
		expect(IArray.of(1):SameElements({ 1, 2 })).toBe(false)
		expect(IArray.empty():SameElements({})).toBe(true)
	end)

	it("should compare value objects by value", function()
		expect(IArray.of(pairOf(1, 2)):SameElements({ pairOf(1, 2) })).toBe(true)
	end)

	it("should reject an other that is not iterable", function()
		expect(function()
			IArray.of(1):SameElements(1)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("IArray:Corresponds(other, predicate)", function()
	local function isDouble(x: number, y: number): boolean
		return y == x * 2
	end

	it("should test every pair of elements", function()
		expect(IArray.of(1, 2, 3):Corresponds({ 2, 4, 6 }, isDouble)).toBe(true)
		expect(IArray.of(1, 2, 3):Corresponds({ 2, 4, 7 }, isDouble)).toBe(false)
		expect(IArray.empty():Corresponds({}, isDouble)).toBe(true)
	end)

	it("should not call the predicate when the sizes differ", function()
		local calls = 0
		local result = IArray.of(1, 2):Corresponds({ 2 }, function(x: number, y: number)
			calls += 1
			return isDouble(x, y)
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should reject a bad predicate or other, checking the predicate first", function()
		expect(function()
			IArray.of(1):Corresponds({ 2 }, 5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			IArray.of(1):Corresponds(5, isDouble)
		end).toThrow("expected an array or a collection")
		expect(function()
			IArray.of(1):Corresponds(5, 5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("IArray:CollectFirst(partialFunction)", function()
	it("should return a Some of the result for the first element it is defined for", function()
		expect(isSome(IArray.of(1, 3, 4, 6):CollectFirst(half), 2)).toBe(true)
		expect(IArray.of(1, 3):CollectFirst(half):IsEmpty()).toBe(true)
		expect(IArray.empty():CollectFirst(half):IsEmpty()).toBe(true)
	end)

	it("should stop at the first element it is defined for", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		IArray.of(1, 2, 3, 4):CollectFirst(counted)

		expect(checks).toBe(2)
	end)

	it("should return a Some of nil when that is the result", function()
		local nothing = PartialFunction.new(isEven, function(_value: number)
			return nil :: any
		end)
		local result = IArray.of(2):CollectFirst(nothing)

		expect(result:IsDefined()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should reject a plain function", function()
		expect(function()
			IArray.of(1):CollectFirst(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("IArray:FoldLeft(zero, f)", function()
	it("should combine from the first element to the last", function()
		expect(IArray.of("a", "b", "c"):FoldLeft("", function(text: string, letter: string)
			return text .. letter
		end)).toBe("abc")
		expect(IArray.of(1, 2, 3):FoldLeft(10, subtract)).toBe(4)
	end)

	it("should return zero for an empty IArray, nil included", function()
		expect(IArray.empty():FoldLeft(7, add)).toBe(7)
		expect(IArray.empty():FoldLeft(nil :: any, add)).toBeNil()
	end)

	it("should return exactly one value", function()
		local function both(total: number, value: number)
			return total + value, "extra"
		end

		expect(countResults(IArray.of(1, 2):FoldLeft(0, both :: any))).toBe(1)
		expect(countResults(IArray.empty():FoldLeft(0, both :: any))).toBe(1)
		expect(IArray.of(1, 2):FoldLeft(0, both :: any)).toBe(3)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:FoldRight(zero, f)", function()
	it("should combine from the last element to the first", function()
		expect(IArray.of("a", "b", "c"):FoldRight("", function(letter: string, text: string)
			return text .. letter
		end)).toBe("cba")
		expect(IArray.of(1, 2, 3):FoldRight(0, subtract)).toBe(2)
	end)

	it("should return zero for an empty IArray", function()
		expect(IArray.empty():FoldRight(7, add)).toBe(7)
	end)

	it("should return exactly one value", function()
		local function both(value: number, total: number)
			return total + value, "extra"
		end

		expect(countResults(IArray.of(1, 2):FoldRight(0, both :: any))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):FoldRight(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Fold(zero, f)", function()
	it("should be the same as FoldLeft", function()
		expect(IArray.of(1, 2, 3):Fold(10, add)).toBe(16)
		expect(IArray.of(1, 2, 3):Fold(10, subtract)).toBe(4)
		expect(IArray.empty():Fold(10, add)).toBe(10)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):Fold(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Reduce(f)", function()
	it("should combine from the first element to the last", function()
		expect(IArray.of(1, 2, 3):Reduce(add)).toBe(6)
		expect(IArray.of(1, 2, 3):Reduce(subtract)).toBe(-4)
	end)

	it("should not call f for one element", function()
		local calls = 0
		local result = IArray.of(5):Reduce(function(total: number, value: number)
			calls += 1
			return total + value
		end)

		expect(result).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value", function()
		local function both(total: number, value: number)
			return total + value, "extra"
		end

		expect(countResults(IArray.of(1, 2):Reduce(both :: any))).toBe(1)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Reduce(add)
		end).toThrow("[IArray.Reduce] - empty collection")
	end)

	it("should reject an f that is not a function, also for an empty IArray", function()
		expect(function()
			IArray.empty():Reduce(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ReduceLeft(f)", function()
	it("should combine from the first element to the last", function()
		expect(IArray.of(1, 2, 3):ReduceLeft(subtract)).toBe(-4)
		expect(IArray.of(5):ReduceLeft(subtract)).toBe(5)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():ReduceLeft(add)
		end).toThrow("[IArray.ReduceLeft] - empty collection")
	end)

	it("should reject an f that is not a function, also for an empty IArray", function()
		expect(function()
			IArray.of(1):ReduceLeft(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():ReduceLeft(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ReduceRight(f)", function()
	it("should combine from the last element to the first", function()
		expect(IArray.of(1, 2, 3):ReduceRight(subtract)).toBe(2)
		expect(IArray.of(5):ReduceRight(subtract)).toBe(5)
	end)

	it("should return exactly one value", function()
		local function both(value: number, total: number)
			return total + value, "extra"
		end

		expect(countResults(IArray.of(1, 2):ReduceRight(both :: any))).toBe(1)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():ReduceRight(add)
		end).toThrow("[IArray.ReduceRight] - empty collection")
	end)

	it("should reject an f that is not a function, also for an empty IArray", function()
		expect(function()
			IArray.of(1):ReduceRight(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():ReduceRight(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ReduceOption(f)", function()
	it("should return a Some of the result, or None when empty", function()
		expect(isSome(IArray.of(1, 2, 3):ReduceOption(subtract), -4)).toBe(true)
		expect(IArray.empty():ReduceOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.empty():ReduceOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ReduceLeftOption(f)", function()
	it("should return a Some of the result, or None when empty", function()
		expect(isSome(IArray.of(1, 2, 3):ReduceLeftOption(subtract), -4)).toBe(true)
		expect(IArray.empty():ReduceLeftOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function, also for an empty IArray", function()
		expect(function()
			IArray.of(1):ReduceLeftOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():ReduceLeftOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:ReduceRightOption(f)", function()
	it("should return a Some of the result, or None when empty", function()
		expect(isSome(IArray.of(1, 2, 3):ReduceRightOption(subtract), 2)).toBe(true)
		expect(IArray.empty():ReduceRightOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function, also for an empty IArray", function()
		expect(function()
			IArray.of(1):ReduceRightOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():ReduceRightOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:Sum()", function()
	it("should add the elements", function()
		expect(IArray.of(1, 2, 3):Sum()).toBe(6)
		expect(IArray.of(0.5, 0.25):Sum()).toBe(0.75)
	end)

	it("should be 0 for an empty IArray", function()
		expect(IArray.empty():Sum()).toBe(0)
	end)

	it("should let Luau's error through for an element that cannot be added", function()
		expect(function()
			(arrayOf(1, "a") :: any):Sum()
		end).toThrow("attempt to perform arithmetic")
	end)
end)

describe("IArray:Product()", function()
	it("should multiply the elements", function()
		expect(IArray.of(2, 3, 4):Product()).toBe(24)
	end)

	it("should be 1 for an empty IArray", function()
		expect(IArray.empty():Product()).toBe(1)
	end)

	it("should let Luau's error through for an element that cannot be multiplied", function()
		expect(function()
			(arrayOf(2, {}) :: any):Product()
		end).toThrow("attempt to perform arithmetic")
	end)
end)

describe("IArray:Min(ordering)", function()
	it("should return the smallest element", function()
		expect(IArray.of(3, 1, 2):Min()).toBe(1)
		expect(IArray.of("pear", "fig", "apple"):Min(Ordering.by(length))).toBe("fig")
		expect(IArray.of(3, 1, 2):Min(Ordering.natural():Reverse())).toBe(3)
	end)

	it("should return the first of equal elements", function()
		local first = { score = 1 }
		local second = { score = 1 }
		local byScore = Ordering.by(function(entry: { score: number })
			return entry.score
		end)

		expect(rawequal(IArray.of(first, second):Min(byScore), first)).toBe(true)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Min()
		end).toThrow("[IArray.Min] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			IArray.of(1):Min(difference :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:Max(ordering)", function()
	it("should return the largest element", function()
		expect(IArray.of(3, 1, 2):Max()).toBe(3)
		expect(IArray.of("pear", "fig", "apple"):Max(Ordering.by(length))).toBe("apple")
	end)

	it("should return the first of equal elements", function()
		local first = { score = 1 }
		local second = { score = 1 }
		local byScore = Ordering.by(function(entry: { score: number })
			return entry.score
		end)

		expect(rawequal(IArray.of(first, second):Max(byScore), first)).toBe(true)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():Max()
		end).toThrow("[IArray.Max] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			IArray.of(1):Max(difference :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MinBy(f, ordering)", function()
	it("should return the element with the smallest key", function()
		expect(IArray.of("pear", "fig", "apple"):MinBy(length)).toBe("fig")
		expect(IArray.of("pear", "fig", "apple"):MinBy(length, Ordering.natural():Reverse())).toBe("apple")
	end)

	it("should return the first of elements with equal keys, calling f once for each", function()
		local calls = 0
		local result = IArray.of("bb", "a", "c"):MinBy(function(word: string)
			calls += 1
			return #word
		end)

		expect(result).toBe("a")
		expect(calls).toBe(3)
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():MinBy(length)
		end).toThrow("[IArray.MinBy] - empty collection")
	end)

	it("should reject a bad f or ordering, also for an empty IArray", function()
		expect(function()
			IArray.of(1):MinBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.of("a"):MinBy(length, difference :: any)
		end).toThrow("Bad ordering")
		expect(function()
			IArray.empty():MinBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():MinBy(length, difference :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MaxBy(f, ordering)", function()
	it("should return the element with the largest key", function()
		expect(IArray.of("pear", "fig", "apple"):MaxBy(length)).toBe("apple")
	end)

	it("should return the first of elements with equal keys", function()
		expect(IArray.of("a", "bb", "cc"):MaxBy(length)).toBe("bb")
	end)

	it("should error for an empty IArray", function()
		expect(function()
			IArray.empty():MaxBy(length)
		end).toThrow("[IArray.MaxBy] - empty collection")
	end)

	it("should reject a bad f or ordering, also for an empty IArray", function()
		expect(function()
			IArray.of(1):MaxBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.of("a"):MaxBy(length, difference :: any)
		end).toThrow("Bad ordering")
		expect(function()
			IArray.empty():MaxBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():MaxBy(length, difference :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MinOption(ordering)", function()
	it("should return a Some of the smallest element, or None when empty", function()
		expect(isSome(IArray.of(3, 1, 2):MinOption(), 1)).toBe(true)
		expect(isSome(IArray.of(3, 1, 2):MinOption(Ordering.natural():Reverse()), 3)).toBe(true)
		expect(IArray.empty():MinOption():IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			IArray.empty():MinOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MaxOption(ordering)", function()
	it("should return a Some of the largest element, or None when empty", function()
		expect(isSome(IArray.of(3, 1, 2):MaxOption(), 3)).toBe(true)
		expect(IArray.empty():MaxOption():IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			IArray.empty():MaxOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MinByOption(f, ordering)", function()
	it("should return a Some of the element with the smallest key, or None when empty", function()
		expect(isSome(IArray.of("pear", "fig"):MinByOption(length), "fig")).toBe(true)
		expect(IArray.empty():MinByOption(length):IsEmpty()).toBe(true)
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			IArray.empty():MinByOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():MinByOption(length, 5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:MaxByOption(f, ordering)", function()
	it("should return a Some of the element with the largest key, or None when empty", function()
		expect(isSome(IArray.of("pear", "fig"):MaxByOption(length), "pear")).toBe(true)
		expect(IArray.empty():MaxByOption(length):IsEmpty()).toBe(true)
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			IArray.empty():MaxByOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			IArray.empty():MaxByOption(length, 5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("IArray:ForEach(f)", function()
	it("should call f with every element, in order", function()
		local seen: { number } = {}
		IArray.of(3, 1, 2):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should not call f for an empty IArray", function()
		local calls = 0
		IArray.empty():ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing, whatever f returns", function()
		expect(countResults(IArray.of(1):ForEach(double :: any))).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			IArray.of(1):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("IArray:MkString(startOrSeparator, separator, finish)", function()
	local numbers = IArray.of(1, 2, 3)

	it("should join with nothing, a separator, or a start, separator and end", function()
		expect(numbers:MkString()).toBe("123")
		expect(numbers:MkString(", ")).toBe("1, 2, 3")
		expect(numbers:MkString("[", ", ", "]")).toBe("[1, 2, 3]")
	end)

	it("should read a missing part of the three argument form as empty", function()
		expect(numbers:MkString("[", ", ")).toBe("[1, 2, 3")
		expect(numbers:MkString("[", nil, "]")).toBe("[123]")
		expect(numbers:MkString(nil, "-", nil)).toBe("1-2-3")
	end)

	it("should join an empty IArray", function()
		expect(IArray.empty():MkString(", ")).toBe("")
		expect(IArray.empty():MkString("[", ", ", "]")).toBe("[]")
	end)

	it("should show tuples in parentheses, also inside each other", function()
		expect(IArray.of(Tuple.new(1, Tuple.new(2, 3))):MkString(", ")).toBe("(1, (2, 3))")
	end)

	it("should reject arguments that are not strings", function()
		expect(function()
			numbers:MkString(1 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			numbers:MkString("[", 1 :: any)
		end).toThrow("Bad separator")
		expect(function()
			numbers:MkString("[", ", ", 1 :: any)
		end).toThrow("Bad finish")
		expect(function()
			numbers:MkString("[", 1 :: any, 1 :: any)
		end).toThrow("Bad separator")
	end)
end)

describe("IArray:ToArray()", function()
	it("should return a new array that can be changed, every time", function()
		local iarray = IArray.of(1, 2, 3)
		local array = iarray:ToArray()
		array[1] = 10
		table.insert(array, 4)

		expect(array).toEqual({ 10, 2, 3, 4 })
		expect(iarray:ToArray()).toEqual({ 1, 2, 3 })
		expect(rawequal(iarray:ToArray(), iarray:ToArray())).toBe(false)
		expect(table.isfrozen(iarray:ToArray())).toBe(false)
	end)

	it("should return an empty array for an empty IArray", function()
		expect(IArray.empty():ToArray()).toEqual({})
		expect(table.isfrozen(IArray.empty():ToArray())).toBe(false)
	end)
end)

describe("IArray:ToSet()", function()
	it("should hold every element once, in order", function()
		local set = IArray.of("c", "a", "c", "b"):ToSet()

		expect(HashSet.isHashSet(set)).toBe(true)
		expect(set:ToArray()).toEqual({ "c", "a", "b" })
		expect(IArray.empty():ToSet():IsEmpty()).toBe(true)
	end)

	it("should reject NaN", function()
		expect(function()
			IArray.of(NAN):ToSet()
		end).toThrow("NaN cannot be an element")
	end)
end)

describe("IArray:ToMap()", function()
	it("should make a map of pairs", function()
		local map = IArray.of(Tuple.new("a", 1), Tuple.new("b", 2)):ToMap()

		expect(HashMap.isHashMap(map)).toBe(true)
		expect(map:Keys()).toEqual({ "a", "b" })
		expect(map:Values()).toEqual({ 1, 2 })
		expect((IArray.empty() :: any):ToMap():IsEmpty()).toBe(true)
	end)

	it("should keep the position of the first key and the value of the last", function()
		local map = IArray.of(Tuple.new("a", 1), Tuple.new("b", 2), Tuple.new("a", 3)):ToMap()

		expect(map:Keys()).toEqual({ "a", "b" })
		expect(map:Values()).toEqual({ 3, 2 })
	end)

	it("should reject an element that is not a Tuple of 2", function()
		expect(function()
			(IArray.of(1, 2) :: any):ToMap()
		end).toThrow("[IArray.ToMap] - expected a Tuple of 2, got 1")
		expect(function()
			(IArray.of(Tuple.new("a", 1, 2)) :: any):ToMap()
		end).toThrow("[IArray.ToMap] - expected a Tuple of 2, got (a, 1, 2)")
	end)

	it("should reject a key of nil or NaN and a value of nil", function()
		expect(function()
			IArray.of(Tuple.new(nil, 1)):ToMap()
		end).toThrow("nil cannot be a key")
		expect(function()
			IArray.of(Tuple.new(NAN, 1)):ToMap()
		end).toThrow("NaN cannot be a key")
		expect(function()
			IArray.of(Tuple.new("a", nil)):ToMap()
		end).toThrow("nil cannot be a value")
	end)
end)

describe("IArray:To(factory)", function()
	it("should hand itself to the factory", function()
		local iarray = IArray.of(1, 2)
		local received
		local result = iarray:To({
			from = function(source: any)
				received = source
				return "built"
			end,
		})

		expect(result).toBe("built")
		expect(rawequal(received, iarray)).toBe(true)
	end)

	it("should convert to the collections of the package", function()
		expect(IArray.of(1, 2, 1):To(HashSet) == HashSet.of(1, 2)).toBe(true)
		expect(IArray.of(Tuple.new("a", 1)):To(HashMap) == HashMap.of("a", 1)).toBe(true)
	end)

	it("should return the IArray itself for IArray, as IArray.from does", function()
		local iarray = IArray.of(1, 2)

		expect(rawequal(iarray:To(IArray), iarray)).toBe(true)
	end)

	it("should return exactly one value", function()
		local both = {
			from = function(_source: any)
				return "built", "extra"
			end,
		}

		expect(countResults(IArray.of(1):To(both :: any))).toBe(1)
	end)

	it("should reject a factory without from", function()
		expect(function()
			IArray.of(1):To({} :: any)
		end).toThrow("Bad factory")
		expect(function()
			IArray.of(1):To(nil :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("IArray equality", function()
	it("should compare by value", function()
		expect(IArray.of(1, 2) == IArray.of(1, 2)).toBe(true)
		expect(IArray.of(1, 2) == IArray.of(2, 1)).toBe(false)
		expect(IArray.of(1) == IArray.of(1, 2)).toBe(false)
		expect(IArray.of(1, 2) == IArray.of(1)).toBe(false)
		expect(IArray.empty() == IArray.of()).toBe(true)
		expect(IArray.of(1, 2) ~= IArray.of(1, 2)).toBe(false)
	end)

	it("should compare nested value objects by value", function()
		expect(IArray.of(pairOf(1, 2)) == IArray.of(pairOf(1, 2))).toBe(true)
		expect(IArray.of(IArray.of(1), IArray.empty()) == IArray.of(IArray.of(1), IArray.empty())).toBe(true)
		expect(IArray.of(IArray.of(1)) == IArray.of(IArray.of(2))).toBe(false)
	end)

	it("should not equal a plain array or another kind of collection", function()
		expect(sameValue(IArray.of(1), { 1 })).toBe(false)
		expect((IArray.of(1) :: any) == HashSet.of(1)).toBe(false)
		expect((IArray.of(1) :: any) == Option.some(1)).toBe(false)
	end)

	it("should equal itself, even when it holds NaN", function()
		local iarray = IArray.of(NAN)

		expect(iarray == iarray).toBe(true)
		expect(table.find({ iarray }, iarray)).toBe(1)
		expect(IArray.of(iarray) == IArray.of(iarray)).toBe(true)
	end)

	it("should not equal another IArray that holds NaN", function()
		expect(IArray.of(NAN) == IArray.of(NAN)).toBe(false)
	end)

	it("should compare each pair of elements exactly once", function()
		local new, comparisons = newCounted()
		local first = IArray.of(new("a"), new("b"), new("c"))
		local second = IArray.of(new("a"), new("b"), new("c"))

		expect(first == second).toBe(true)
		expect(comparisons()).toBe(3)
	end)

	it("should stop at the first difference", function()
		local new, comparisons = newCounted()
		local first = IArray.of(new("a"), new("b"), new("c"))
		local second = IArray.of(new("x"), new("b"), new("c"))

		expect(first == second).toBe(false)
		expect(comparisons()).toBe(1)
	end)

	it("should not compare the elements when an IArray is compared with itself or sizes differ", function()
		local new, comparisons = newCounted()
		local iarray = IArray.of(new("a"))

		expect(iarray == iarray).toBe(true)
		expect(iarray == IArray.of(new("a"), new("b"))).toBe(false)
		expect(comparisons()).toBe(0)
	end)

	it("should answer false when the metamethod is called with a value that is not an IArray", function()
		local class: any = IArray

		expect(class.__eq(IArray.of(1), { 1 })).toBe(false)
		expect(class.__eq(IArray.of(1), nil)).toBe(false)
		expect(class.__eq(IArray.of(1), { _array = { 1 }, _size = 1 })).toBe(false)
	end)
end)

describe("tostring(iarray)", function()
	it("should read like Scala", function()
		expect(tostring(IArray.of(1, 2, 3))).toBe("IArray(1, 2, 3)")
		expect(tostring(IArray.empty())).toBe("IArray()")
		expect(tostring(IArray.of("a", "b"))).toBe("IArray(a, b)")
		expect(tostring(IArray.of(true, false))).toBe("IArray(true, false)")
		expect(tostring(IArray.of(Option.some(1), Option.none()))).toBe("IArray(Some(1), None)")
	end)

	it("should show nested IArrays and tuples", function()
		expect(tostring(IArray.of(IArray.of(1), IArray.empty()))).toBe("IArray(IArray(1), IArray())")
		expect(tostring(IArray.of(Tuple.new(1, "a")))).toBe("IArray((1, a))")
	end)

	it("should show a tuple inside a tuple in its own parentheses", function()
		expect(tostring(IArray.of(Tuple.new(1, Tuple.new(2, 3))))).toBe("IArray((1, (2, 3)))")
		expect(tostring(IArray.of(Tuple.new(Tuple.new(1, 2), 3)))).toBe("IArray(((1, 2), 3))")
	end)
end)

describe("iterating an IArray", function()
	it("should yield every position and element, in order", function()
		local indexes: { number } = {}
		local values: { string } = {}
		for index, value in IArray.of("a", "b", "c") do
			table.insert(indexes, index)
			table.insert(values, value)
		end

		expect(indexes).toEqual({ 1, 2, 3 })
		expect(values).toEqual({ "a", "b", "c" })
	end)

	it("should yield false", function()
		local values: { any } = {}
		for _, value in IArray.of(false, true) do
			table.insert(values, value)
		end

		expect(values).toEqual({ false, true })
	end)

	it("should not yield for an empty IArray", function()
		local visits = 0
		for _ in IArray.empty() do
			visits += 1
		end

		expect(visits).toBe(0)
	end)

	it("should run nested loops independently", function()
		local iarray = IArray.of(1, 2)
		local seen: { number } = {}
		for _, outer in iarray do
			for _, inner in iarray do
				table.insert(seen, outer * 10 + inner)
			end
		end

		expect(seen).toEqual({ 11, 12, 21, 22 })
	end)
end)

describe("IArray of IArrays", function()
	it("should flatten what Grouped, Sliding, Tails and Inits return", function()
		local numbers = IArray.of(1, 2, 3, 4)

		expect(numbers:Grouped(3):Flatten() == numbers).toBe(true)
		expect(numbers:Sliding(2, 2):Flatten() == numbers).toBe(true)
		expect(IArray.of(1, 2):Tails():Flatten() == IArray.of(1, 2, 2)).toBe(true)
		expect(IArray.of(1, 2):Inits():Flatten() == IArray.of(1, 2, 1)).toBe(true)
	end)

	it("should freeze every inner IArray and its array", function()
		local numbers = IArray.of(1, 2, 3)

		for _, nested in { numbers:Grouped(2), numbers:Sliding(2), numbers:Tails(), numbers:Inits() } do
			expect(table.isfrozen(nested :: any)).toBe(true)
			for _, inner in nested do
				expect(IArray.isIArray(inner)).toBe(true)
				expect(table.isfrozen(inner)).toBe(true)
				expect(table.isfrozen(inner._array)).toBe(true)
			end
		end
	end)

	it("should be a key of a HashMap and an element of a HashSet, found by value", function()
		local map = HashMap.of(IArray.of(1, 2), "pair", IArray.empty(), "none")
		local set = HashSet.of(IArray.of(1, 2), IArray.of(1, 2), IArray.of(2, 1))

		expect(isSome(map:Get(IArray.of(1, 2)), "pair")).toBe(true)
		expect(isSome(map:Get(IArray.of()), "none")).toBe(true)
		expect(set:Size()).toBe(2)
		expect(set:Contains(IArray.of(2, 1))).toBe(true)
	end)

	it("should sort, group and find nested IArrays", function()
		local nested = IArray.of(IArray.of(1, 2, 3), IArray.of(1), IArray.of(1, 2))
		local bySize = nested:SortBy(function(inner: IArray.IArray<number>)
			return inner:Size()
		end)

		expect(tostring(bySize)).toBe("IArray(IArray(1), IArray(1, 2), IArray(1, 2, 3))")
		expect(nested:IndexOf(IArray.of(1))).toBe(2)
		expect(nested:Distinct():Size()).toBe(3)
		expect(nested:Contains(IArray.of(1, 2))).toBe(true)
	end)
end)

describe("IArray with 100,000 elements", function()
	local size = 100000

	it("should build, map, filter and fold without recursion", function()
		local numbers = IArray.range(1, size + 1)
		local doubled = numbers:Map(double)
		local evens = doubled:Filter(function(value: number)
			return value % 4 == 0
		end)

		expect(numbers:Size()).toBe(size)
		expect(doubled:Last()).toBe(2 * size)
		expect(evens:Size()).toBe(size / 2)
		expect(numbers:FoldLeft(0, add)).toBe(size * (size + 1) / 2)
	end)

	it("should reverse and compare without recursion", function()
		local numbers = IArray.from(sequence(size))
		local reversed = numbers:Reverse()

		expect(reversed:Head()).toBe(size)
		expect(reversed:Reverse() == numbers).toBe(true)
		expect(IArray.from(sequence(size)) == numbers).toBe(true)
	end)

	it("should iterate without recursion", function()
		local count = 0
		for index, value in IArray.range(1, size + 1) do
			if index == value then
				count += 1
			end
		end

		expect(count).toBe(size)
	end)

	it("should convert to a string without recursion", function()
		local text = tostring(IArray.range(0, size))

		expect(string.sub(text, 1, 14)).toBe("IArray(0, 1, 2")
		expect(string.sub(text, -8)).toBe(", 99999)")
	end)
end)

describe("IArray in a For comprehension", function()
	it("should run a generator with a guard, a definition and a yield", function()
		local numbers = IArray.of(1, 2, 3, 4, 5)

		local result = For.new()
			:Bind(numbers)
			:If(function(x: number)
				return x % 2 == 1
			end)
			:Let(function(x: number)
				return x * 10
			end)
			:Yield(function(x: number, tens: number)
				return tens + x
			end)

		local byHand = numbers
			:WithFilter(function(x: number)
				return x % 2 == 1
			end)
			:Map(function(x: number)
				return Tuple.new(x, x * 10)
			end)
			:Map(function(bindings: any)
				return bindings[2] + bindings[1]
			end)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 11, 33, 55 })
		expect(result == byHand).toBe(true)
	end)

	it("should run two generators with a guard as a FlatMap around a WithFilter and a Map", function()
		local xs = IArray.of(1, 2, 3)
		local ys = IArray.of(2, 3)

		local result = For.new()
			:Bind(xs)
			:Bind(ys)
			:If(function(x: number, y: number)
				return x < y
			end)
			:Yield(function(x: number, y: number)
				return x * 10 + y
			end)

		local byHand = xs:FlatMap(function(x: number)
			return ys:WithFilter(function(y: number)
				return x < y
			end):Map(function(y: number)
				return x * 10 + y
			end)
		end)

		expect(result:ToArray()).toEqual({ 12, 13, 23 })
		expect(result == byHand).toBe(true)
	end)

	it("should let a generator depend on the one before it", function()
		local result = For.new()
			:Bind(IArray.of(1, 2))
			:Bind(function(x: number)
				return IArray.range(0, x)
			end)
			:Yield(function(x: number, y: number)
				return Tuple.new(x, y)
			end)

		expect(tostring(result)).toBe("IArray((1, 0), (2, 0), (2, 1))")
	end)

	it("should take the elements of an option that a later generator returns", function()
		local result = For.new()
			:Bind(IArray.of(1, 2, 3, 4))
			:Bind(function(x: number)
				return Option.when(x % 2 == 0, function()
					return x * 100
				end)
			end)
			:Yield(function(x: number, hundreds: number)
				return hundreds + x
			end)

		expect(result:ToArray()).toEqual({ 202, 404 })
	end)

	it("should call ForEach for a comprehension without a yield", function()
		local seen: { string } = {}
		For.new()
			:Bind(IArray.of("a", "b"))
			:Bind(IArray.of(1, 2))
			:If(function(letter: string, number: number)
				return not (letter == "b" and number == 1)
			end)
			:ForEach(function(letter: string, number: number)
				table.insert(seen, letter .. tostring(number))
			end)

		expect(seen).toEqual({ "a1", "a2", "b2" })
	end)

	it("should be empty when a generator is empty, without calling what follows", function()
		local calls = 0
		local result = For.new():Bind(IArray.of(1, 2)):Bind(IArray.empty()):Yield(function(x: number, _y: number)
			calls += 1
			return x
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)
end)
