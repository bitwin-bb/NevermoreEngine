--!strict
--[[
	@class HashSet.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local For = require("For")
local HashSet = require("HashSet")
local Jest = require("Jest")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0
local SAMPLES: { any } = { 0, 1, 2, 3, 4, 5, -0, "a", "b", "c", false, true }
local SHARED_TABLES: { any } = { {}, {} }

local Point = CaseClass.define("Point", { "x", "y" })

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

local function identity(value: any): any
	return value
end

local function add(a: number, b: number): number
	return a + b
end

local function length(text: string): number
	return #text
end

local function countResults(...: any): number
	return select("#", ...)
end

local function difference(a: number, b: number): number
	return a - b
end

local function weigh(thing: string): number
	return if thing == "feather" then 1 else math.huge
end

local function incomparable(_a: number, _b: number): number
	return NAN
end

local function sequence(count: number): { number }
	local values = table.create(count)
	for index = 1, count do
		values[index] = index
	end

	return values
end

local function setOf(...: any): HashSet.HashSet<any>
	return HashSet.of(...)
end

local function pairOf(x: number, y: number): any
	return Tuple.new(x, y)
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

local function countedArray(counted: (name: string) -> any, count: number): { any }
	local values = table.create(count)
	for index = 1, count do
		values[index] = counted(tostring(index))
	end

	return values
end

local function newHidden(): (name: string) -> any
	local Hidden = {}
	Hidden.__index = Hidden
	Hidden.__eq = function(first: any, second: any): boolean
		return first.name == second.name
	end
	Hidden.__metatable = {}

	return function(name: string): any
		return setmetatable({ name = name }, Hidden)
	end
end

local function newRandom(seed: number): () -> number
	local state = seed

	return function(): number
		state = state * 16807 % 2147483647
		return state
	end
end

local function pick(random: () -> number): any
	local choice = random() % 18
	if choice < 12 then
		return SAMPLES[choice + 1]
	elseif choice < 16 then
		return pairOf(choice % 2, (choice // 2) % 2)
	end

	return SHARED_TABLES[choice - 15]
end

local function randomArray(random: () -> number): { any }
	local size = random() % 13
	local array = table.create(size)
	for index = 1, size do
		array[index] = pick(random)
	end

	return array
end

local function sameObjects(actual: { any }, expected: { any }): boolean
	if #actual ~= #expected then
		return false
	end

	for index = 1, #expected do
		if not rawequal(actual[index], expected[index]) then
			return false
		end
	end

	return true
end

local function resumeUntilDone(body: () -> any): (number, any)
	local thread = coroutine.create(body)
	local yields = -1
	local ok, result
	repeat
		yields += 1
		ok, result = coroutine.resume(thread)
		if not ok then
			error(result, 0)
		end
	until coroutine.status(thread) == "dead"

	return yields, result
end

local function pausing(value: number): number
	coroutine.yield()
	return value
end

describe("HashSet.of(...)", function()
	it("should hold the values in the order in which they are given", function()
		local set = HashSet.of(3, 1, 2)

		expect(set:ToArray()).toEqual({ 3, 1, 2 })
		expect(set:Size()).toBe(3)
	end)

	it("should hold a value that is given more than once at the position of the first", function()
		expect(HashSet.of(1, 2, 1, 3, 2, 1):ToArray()).toEqual({ 1, 2, 3 })
		expect(HashSet.of("b", "a", "b"):ToArray()).toEqual({ "b", "a" })
	end)

	it("should return an empty set without values", function()
		local set = HashSet.of()

		expect(set:IsEmpty()).toBe(true)
		expect(set:Size()).toBe(0)
		expect(set == HashSet.empty()).toBe(true)
	end)

	it("should hold false", function()
		local set = setOf(false, true, false)

		expect(set:ToArray()).toEqual({ false, true })
		expect(set:Contains(false)).toBe(true)
	end)

	it("should hold value objects that are equal once, and keep the first of them", function()
		local first = pairOf(1, 2)
		local set = HashSet.of(first, pairOf(1, 2), pairOf(2, 1), pairOf(1, 2))

		expect(set:Size()).toBe(2)
		expect(rawequal(set:Head(), first)).toBe(true)
		expect(set:ToArray()[2] == pairOf(2, 1)).toBe(true)
	end)

	it("should hold 0 and -0 as one element", function()
		local set = HashSet.of(0, -0)

		expect(set:Size()).toBe(1)
		expect(set:Contains(0)).toBe(true)
		expect(set:Contains(-0)).toBe(true)
	end)

	it("should tell tables apart by identity", function()
		local first = {}
		local second = {}
		local set = HashSet.of(first, second, first)

		expect(set:Size()).toBe(2)
		expect(rawequal(set:ToArray()[1], first)).toBe(true)
		expect(rawequal(set:ToArray()[2], second)).toBe(true)
	end)

	it("should tell a number apart from the string that reads the same", function()
		expect(setOf(1, "1"):Size()).toBe(2)
	end)

	it("should reject nil in every position", function()
		expect(function()
			HashSet.of(nil)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(nil :: any, 1)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1, nil :: any, 3)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1, 2, nil :: any, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject NaN", function()
		expect(function()
			HashSet.of(NAN)
		end).toThrow("NaN cannot be an element")
		expect(function()
			HashSet.of(1, NAN, 3)
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject a value object that is not equal to itself", function()
		expect(function()
			HashSet.of(Tuple.new(NAN))
		end).toThrow("NaN cannot be an element")
	end)

	it("should accept an option that holds NaN and find it by identity", function()
		local option = Option.some(NAN)

		expect(HashSet.of(option):Contains(option)).toBe(true)
		expect(HashSet.of(option):Size()).toBe(1)
		expect(HashSet.of(option, Option.some(NAN)):Size()).toBe(2)
	end)

	it("should be immutable", function()
		local set: any = HashSet.of(1, 2)

		expect(table.isfrozen(set)).toBe(true)
		expect(table.isfrozen(set._elements)).toBe(true)
		expect(function()
			set._elements = {}
		end).toThrow()
		expect(function()
			table.insert(set._elements, 3)
		end).toThrow()
	end)
end)

describe("HashSet.empty()", function()
	it("should hold nothing", function()
		local set = HashSet.empty()

		expect(set:IsEmpty()).toBe(true)
		expect(set:NonEmpty()).toBe(false)
		expect(set:Size()).toBe(0)
		expect(set:ToArray()).toEqual({})
	end)

	it("should always return the same object", function()
		expect(rawequal(HashSet.empty(), HashSet.empty())).toBe(true)
	end)

	it("should be the object that every method returns for a set without elements", function()
		local empty = HashSet.empty()
		local set = HashSet.of(1, 3)
		local half = PartialFunction.new(isEven, double)
		local evens, odds = set:Partition(isEven)
		local _, none = HashSet.of(2):Partition(isEven)

		expect(rawequal(HashSet.of(), empty)).toBe(true)
		expect(rawequal(HashSet.from({}), empty)).toBe(true)
		expect(rawequal(HashSet.from(Option.none()), empty)).toBe(true)
		expect(rawequal(HashSet.of(1):Excl(1), empty)).toBe(true)
		expect(rawequal(set:Filter(isEven), empty)).toBe(true)
		expect(rawequal(HashSet.of(2, 4):FilterNot(isEven), empty)).toBe(true)
		expect(rawequal(evens, empty)).toBe(true)
		expect(rawequal(odds, set)).toBe(true)
		expect(rawequal(none, empty)).toBe(true)
		expect(rawequal(set:Diff({ 3, 1 }), empty)).toBe(true)
		expect(rawequal(set:Intersect({ 2 }), empty)).toBe(true)
		expect(rawequal(set:Collect(half), empty)).toBe(true)
		expect(rawequal(empty:Map(double), empty)).toBe(true)
		expect(rawequal(empty:Concat({}), empty)).toBe(true)
		expect(rawequal(
			set:FlatMap(function(_value: number)
				return {}
			end),
			empty
		)).toBe(true)
	end)

	it("should be immutable", function()
		local set: any = HashSet.empty()

		expect(table.isfrozen(set)).toBe(true)
		expect(table.isfrozen(set._elements)).toBe(true)
	end)

	it("should stay empty when sets are built from it", function()
		local built = HashSet.empty():Incl(1):Concat({ 2, 3 })

		expect(built:ToArray()).toEqual({ 1, 2, 3 })
		expect(HashSet.empty():Size()).toBe(0)
		expect(HashSet.empty():Contains(1)).toBe(false)
		expect(HashSet.empty():Contains(2)).toBe(false)
	end)
end)

describe("HashSet.from(source)", function()
	it("should hold the elements of an array in order", function()
		expect(HashSet.from({ 3, 1, 2 }):ToArray()).toEqual({ 3, 1, 2 })
	end)

	it("should hold an element that occurs more than once at the position of the first", function()
		expect(HashSet.from({ 2, 1, 2, 3, 1, 2 }):ToArray()).toEqual({ 2, 1, 3 })
	end)

	it("should find every element it was built from", function()
		local set = HashSet.from({ 2, 1, 2, 3 })

		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(2)).toBe(true)
		expect(set:Contains(3)).toBe(true)
		expect(set:Contains(4)).toBe(false)
	end)

	it("should return an empty set for an empty array", function()
		expect(HashSet.from({}):IsEmpty()).toBe(true)
		expect(HashSet.from({}) == HashSet.empty()).toBe(true)
	end)

	it("should not be changed by a later change to the array", function()
		local array = { 1, 2 }
		local set = HashSet.from(array)
		array[1] = 9
		table.insert(array, 3)

		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(9)).toBe(false)
		expect(set:Contains(3)).toBe(false)
	end)

	it("should not change the array", function()
		local array = { 1, 2, 1, 3 }
		HashSet.from(array)

		expect(array).toEqual({ 1, 2, 1, 3 })
		expect(table.isfrozen(array)).toBe(false)
	end)

	it("should return a set as it is", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(HashSet.from(set), set)).toBe(true)
		expect(rawequal(HashSet.from(HashSet.empty()), HashSet.empty())).toBe(true)
	end)

	it("should not hand back a value that only has the methods of a set", function()
		local lookAlike = setmetatable({}, { __index = HashSet })

		expect(function()
			HashSet.from(HashSet)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.from(lookAlike)
		end).toThrow("expected an array or a collection")
	end)

	it("should hold the value of an option", function()
		expect(HashSet.from(Option.some(1)):ToArray()).toEqual({ 1 })
		expect(HashSet.from(Option.none()):IsEmpty()).toBe(true)
	end)

	it("should hold the elements of any collection", function()
		expect(HashSet.from(bagOf("b", "a", "b")):ToArray()).toEqual({ "b", "a" })
	end)

	it("should hold value objects that are equal once", function()
		local set = HashSet.from({ pairOf(1, 2), Option.some(1), pairOf(1, 2), Option.some(1) })

		expect(set:Size()).toBe(2)
		expect(set:Contains(pairOf(1, 2))).toBe(true)
		expect(set:Contains(Option.some(1))).toBe(true)
	end)

	it("should build a set of 30,000 elements", function()
		local set = HashSet.from(sequence(30000))

		expect(set:Size()).toBe(30000)
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(30000)).toBe(true)
		expect(set:Contains(30001)).toBe(false)
		expect(set:Filter(isEven):Size()).toBe(15000)
		expect(set:Map(function(value: number)
			return value % 10
		end):ToArray()).toEqual({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 0 })
		expect(set:FoldLeft(0, add)).toBe(450015000)
		expect(set == HashSet.from(sequence(30000))).toBe(true)
		expect(set:Excl(1):Incl(1):Head()).toBe(2)
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { 1 }
		holey[3] = 3

		expect(function()
			HashSet.from({ 1, nil, 3 } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.from(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an option that holds nil", function()
		expect(function()
			HashSet.from(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should reject NaN", function()
		expect(function()
			HashSet.from({ 1, NAN })
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.from(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.from("text")
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.from(nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.from({ a = 1 })
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.from(Tuple.new(1, 2))
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashSet.isHashSet(value)", function()
	it("should accept sets", function()
		expect(HashSet.isHashSet(HashSet.of(1))).toBe(true)
		expect(HashSet.isHashSet(HashSet.empty())).toBe(true)
	end)

	it("should reject other values", function()
		expect(HashSet.isHashSet(nil)).toBe(false)
		expect(HashSet.isHashSet(1)).toBe(false)
		expect(HashSet.isHashSet("HashSet")).toBe(false)
		expect(HashSet.isHashSet({})).toBe(false)
		expect(HashSet.isHashSet({ 1, 2 })).toBe(false)
		expect(HashSet.isHashSet({ _elements = {}, _index = {} })).toBe(false)
		expect(HashSet.isHashSet(Option.some(1))).toBe(false)
		expect(HashSet.isHashSet(Tuple.new(1))).toBe(false)
	end)
end)

describe("HashSet.ClassName", function()
	it("should name the class", function()
		expect(HashSet.ClassName).toBe("HashSet")
		expect((HashSet.of(1) :: any).ClassName).toBe("HashSet")
		expect((HashSet.empty() :: any).ClassName).toBe("HashSet")
	end)
end)

describe("HashSet:Contains(element)", function()
	it("should be true for an element that the set holds", function()
		local set = HashSet.of("a", "b")

		expect(set:Contains("a")).toBe(true)
		expect(set:Contains("b")).toBe(true)
	end)

	it("should be false for a value that the set does not hold", function()
		local set = HashSet.of("a", "b")

		expect(set:Contains("c")).toBe(false)
		expect(set:Contains("")).toBe(false)
		expect(HashSet.empty():Contains("a")).toBe(false)
	end)

	it("should find a tuple by its values", function()
		local set = HashSet.of(pairOf(1, 2), pairOf(3, 4))

		expect(set:Contains(pairOf(1, 2))).toBe(true)
		expect(set:Contains(pairOf(3, 4))).toBe(true)
		expect(set:Contains(pairOf(2, 1))).toBe(false)
		expect(set:Contains(Tuple.new(1, 2, 3) :: any)).toBe(false)
	end)

	it("should find an option by its value", function()
		local set = HashSet.of(Option.some(1), Option.none())

		expect(set:Contains(Option.some(1))).toBe(true)
		expect(set:Contains(Option.none())).toBe(true)
		expect(set:Contains(Option.some(2))).toBe(false)
	end)

	it("should find an instance of a case class by its fields", function()
		local set = HashSet.of(Point.new(1, 2), Point.new(3, 4))

		expect(set:Contains(Point.new(1, 2))).toBe(true)
		expect(set:Contains(Point.new(2, 1))).toBe(false)
	end)

	it("should find a set by its elements", function()
		local set = HashSet.of(HashSet.of(1, 2), HashSet.of(3))

		expect(set:Contains(HashSet.of(2, 1))).toBe(true)
		expect(set:Contains(HashSet.of(3))).toBe(true)
		expect(set:Contains(HashSet.of(1))).toBe(false)
		expect(set:Contains(HashSet.empty())).toBe(false)
	end)

	it("should tell value objects of different classes apart", function()
		local set = setOf(Option.some(1), pairOf(1, 2), 1)

		expect(set:Contains(Tuple.new(1))).toBe(false)
		expect(set:Contains(Option.some(pairOf(1, 2)))).toBe(false)
		expect(set:Contains(HashSet.of(1))).toBe(false)
		expect(set:Contains(1)).toBe(true)
	end)

	it("should find a table only by identity", function()
		local held = { 1 }
		local set = HashSet.of(held)

		expect(set:Contains(held)).toBe(true)
		expect(set:Contains({ 1 })).toBe(false)
	end)

	it("should find false only when the set holds it", function()
		expect(setOf(false):Contains(false)).toBe(true)
		expect(setOf(true):Contains(false)).toBe(false)
		expect(HashSet.empty():Contains(false)).toBe(false)
	end)

	it("should be false for nil", function()
		expect(HashSet.of(1, 2):Contains(nil :: any)).toBe(false)
		expect(HashSet.of(pairOf(1, 2)):Contains(nil :: any)).toBe(false)
		expect(HashSet.empty():Contains(nil)).toBe(false)
	end)

	it("should be false for NaN", function()
		expect(HashSet.of(1, 2):Contains(NAN)).toBe(false)
		expect(HashSet.of(pairOf(1, 2)):Contains(Tuple.new(NAN, NAN))).toBe(false)
	end)

	it("should find an option that holds NaN by that same object only", function()
		local option = Option.some(NAN)
		local set = setOf(1, option)

		expect(set:Contains(option)).toBe(true)
		expect(set:Contains(Option.some(NAN))).toBe(false)
	end)

	it("should find 0 and -0 as the same element", function()
		expect(HashSet.of(0):Contains(-0)).toBe(true)
		expect(HashSet.of(-0):Contains(0)).toBe(true)
	end)

	it("should not find the string that reads the same as a number", function()
		expect(HashSet.of(1):Contains("1" :: any)).toBe(false)
	end)
end)

describe("HashSet:Size()", function()
	it("should count the elements", function()
		expect(HashSet.of("a", "b", "c"):Size()).toBe(3)
		expect(HashSet.of("a"):Size()).toBe(1)
		expect(HashSet.empty():Size()).toBe(0)
	end)

	it("should count an element that was given more than once a single time", function()
		expect(HashSet.of("a", "a", "a"):Size()).toBe(1)
		expect(HashSet.of(pairOf(1, 2), pairOf(1, 2)):Size()).toBe(1)
	end)

	it("should be what the length operator returns", function()
		expect(#HashSet.of("a", "b", "c")).toBe(3)
		expect(#HashSet.empty()).toBe(0)
	end)
end)

describe("HashSet:IsEmpty()", function()
	it("should be true only for a set without elements", function()
		expect(HashSet.empty():IsEmpty()).toBe(true)
		expect(HashSet.of(1):IsEmpty()).toBe(false)
		expect(setOf(false):IsEmpty()).toBe(false)
		expect(HashSet.of(1):Excl(1):IsEmpty()).toBe(true)
	end)
end)

describe("HashSet:NonEmpty()", function()
	it("should be true only for a set with elements", function()
		expect(HashSet.empty():NonEmpty()).toBe(false)
		expect(HashSet.of(1):NonEmpty()).toBe(true)
		expect(setOf(false):NonEmpty()).toBe(true)
		expect(HashSet.of(1):Excl(1):NonEmpty()).toBe(false)
	end)
end)

describe("HashSet:Incl(element)", function()
	it("should put a new element after the others", function()
		expect(HashSet.of(3, 1):Incl(2):ToArray()).toEqual({ 3, 1, 2 })
		expect(HashSet.of(3, 1):Incl(2):Incl(0):ToArray()).toEqual({ 3, 1, 2, 0 })
	end)

	it("should find the new element and the others", function()
		local set = HashSet.of(1, 2):Incl(3)

		expect(set:Size()).toBe(3)
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(2)).toBe(true)
		expect(set:Contains(3)).toBe(true)
	end)

	it("should return the set itself when it holds the element", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Incl(1), set)).toBe(true)
		expect(rawequal(set:Incl(2), set)).toBe(true)
	end)

	it("should return the set itself when it holds an equal value object", function()
		local set = HashSet.of(pairOf(1, 2), pairOf(3, 4))

		expect(rawequal(set:Incl(pairOf(3, 4)), set)).toBe(true)
	end)

	it("should leave the set it is called on unchanged", function()
		local set = HashSet.of(1, 2)
		set:Incl(3)

		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(3)).toBe(false)
	end)

	it("should put an element that was removed and is added again at the end", function()
		expect(HashSet.of(1, 2, 3):Excl(1):Incl(1):ToArray()).toEqual({ 2, 3, 1 })
		expect(HashSet.of(1, 2, 3):Excl(2):Incl(2):ToArray()).toEqual({ 1, 3, 2 })
	end)

	it("should add to the empty set", function()
		expect(HashSet.empty():Incl("a"):ToArray()).toEqual({ "a" })
	end)

	it("should add false", function()
		local set = setOf(1):Incl(false)

		expect(set:ToArray()).toEqual({ 1, false } :: { any })
		expect(set:Contains(false)).toBe(true)
		expect(rawequal(set:Incl(false), set)).toBe(true)
	end)

	it("should add a value object", function()
		local set = HashSet.of(pairOf(1, 2)):Incl(pairOf(3, 4))

		expect(set:Size()).toBe(2)
		expect(set:Contains(pairOf(1, 2))).toBe(true)
		expect(set:Contains(pairOf(3, 4))).toBe(true)
	end)

	it("should build sets that do not affect each other", function()
		local base = setOf(1, pairOf(1, 1))
		local left = base:Incl(2):Incl(pairOf(2, 2))
		local right = base:Incl(3):Incl(pairOf(3, 3))

		expect(base:Size()).toBe(2)
		expect(base:Contains(2)).toBe(false)
		expect(base:Contains(3)).toBe(false)
		expect(base:Contains(pairOf(2, 2))).toBe(false)
		expect(base:Contains(pairOf(3, 3))).toBe(false)
		expect(left:Size()).toBe(4)
		expect(left:Contains(3)).toBe(false)
		expect(left:Contains(pairOf(3, 3))).toBe(false)
		expect(right:Size()).toBe(4)
		expect(right:Contains(2)).toBe(false)
		expect(right:Contains(pairOf(2, 2))).toBe(false)
		expect(right:Contains(pairOf(3, 3))).toBe(true)
	end)

	it("should return a set that is immutable", function()
		local set: any = HashSet.of(1):Incl(2)

		expect(table.isfrozen(set)).toBe(true)
		expect(table.isfrozen(set._elements)).toBe(true)
	end)

	it("should reject nil", function()
		expect(function()
			HashSet.of(1):Incl(nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.empty():Incl(nil)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject NaN", function()
		expect(function()
			HashSet.of(1):Incl(NAN)
		end).toThrow("NaN cannot be an element")
	end)
end)

describe("HashSet:Excl(element)", function()
	it("should remove the element and keep the order of the others", function()
		local set = HashSet.of(1, 2, 3, 4)

		expect(set:Excl(1):ToArray()).toEqual({ 2, 3, 4 })
		expect(set:Excl(2):ToArray()).toEqual({ 1, 3, 4 })
		expect(set:Excl(3):ToArray()).toEqual({ 1, 2, 4 })
		expect(set:Excl(4):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should no longer find the element, and still find the others", function()
		local set = HashSet.of(1, 2, 3):Excl(2)

		expect(set:Size()).toBe(2)
		expect(set:Contains(2)).toBe(false)
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(3)).toBe(true)
	end)

	it("should return the set itself when it does not hold the element", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Excl(3), set)).toBe(true)
		expect(rawequal(set:Excl(pairOf(1, 2) :: any), set)).toBe(true)
		expect(rawequal(HashSet.empty():Excl(1), HashSet.empty())).toBe(true)
	end)

	it("should return the set itself for nil and for NaN", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Excl(nil :: any), set)).toBe(true)
		expect(rawequal(set:Excl(NAN), set)).toBe(true)
	end)

	it("should return an empty set when the only element is removed", function()
		local set = HashSet.of("a"):Excl("a")

		expect(set:IsEmpty()).toBe(true)
		expect(set:Contains("a")).toBe(false)
		expect(set == HashSet.empty()).toBe(true)
	end)

	it("should leave the set it is called on unchanged", function()
		local set = HashSet.of(1, 2, 3)
		set:Excl(2)

		expect(set:ToArray()).toEqual({ 1, 2, 3 })
		expect(set:Contains(2)).toBe(true)
	end)

	it("should remove a value object that is equal to the one given", function()
		local set = HashSet.of(pairOf(1, 1), pairOf(2, 2), pairOf(3, 3), pairOf(4, 4))
		local removed = set:Excl(pairOf(2, 2))

		expect(removed:Size()).toBe(3)
		expect(removed:Contains(pairOf(2, 2))).toBe(false)
		expect(removed:Contains(pairOf(1, 1))).toBe(true)
		expect(removed:Contains(pairOf(3, 3))).toBe(true)
		expect(removed:Contains(pairOf(4, 4))).toBe(true)
		expect(removed:ToArray()[1] == pairOf(1, 1)).toBe(true)
		expect(removed:ToArray()[2] == pairOf(3, 3)).toBe(true)
		expect(removed:ToArray()[3] == pairOf(4, 4)).toBe(true)
		expect(set:Excl(pairOf(4, 4)):ToArray()[3] == pairOf(3, 3)).toBe(true)
		expect(set:Excl(pairOf(1, 1)):ToArray()[1] == pairOf(2, 2)).toBe(true)
	end)

	it("should remove from a set that mixes value objects with other elements", function()
		local set = setOf("a", pairOf(1, 1), "b", Option.some(1), "c")

		expect(set:Excl("b"):MkString(" ")).toBe("a (1, 1) Some(1) c")
		expect(set:Excl(pairOf(1, 1)):MkString(" ")).toBe("a b Some(1) c")
		expect(set:Excl(Option.some(1)):MkString(" ")).toBe("a (1, 1) b c")
		expect(set:Excl(Option.some(2)):MkString(" ")).toBe("a (1, 1) b Some(1) c")
	end)

	it("should remove an option that holds NaN when it is given that same object", function()
		local option = Option.some(NAN)
		local set = setOf(1, option, 2)

		expect(set:Excl(option):ToArray()).toEqual({ 1, 2 })
		expect(rawequal(set:Excl(Option.some(NAN)), set)).toBe(true)
		expect(rawequal(set:Incl(option), set)).toBe(true)
		expect(set:Incl(Option.some(NAN)):Size()).toBe(4)
	end)

	it("should remove the very object given when equal objects are found by identity only", function()
		local hidden = newHidden()
		local first = hidden("a")
		local second = hidden("a")
		local set = setOf(first, second)
		local withoutSecond = set:Excl(second)
		local withoutFirst = set:Excl(first)

		expect(first == second).toBe(true)
		expect(set:Size()).toBe(2)
		expect(withoutSecond:Size()).toBe(1)
		expect(rawequal(withoutSecond:Head(), first)).toBe(true)
		expect(withoutSecond:Contains(first)).toBe(true)
		expect(withoutSecond:Contains(second)).toBe(false)
		expect(rawequal(withoutFirst:Head(), second)).toBe(true)
		expect(withoutFirst:Contains(second)).toBe(true)
		expect(withoutFirst:Contains(first)).toBe(false)
	end)

	it("should not take an element that hides its metatable for a value object that it is == to", function()
		local function alwaysEqual(_first: any, _second: any): boolean
			return true
		end
		local hidden: any = setmetatable({}, { __eq = alwaysEqual, __metatable = {} })
		local visible: any = setmetatable({}, { __eq = alwaysEqual })
		local removed = setOf(hidden, visible):Excl(visible)

		expect(removed:Size()).toBe(1)
		expect(rawequal(removed:ToArray()[1], hidden)).toBe(true)
		expect(removed:Contains(hidden)).toBe(true)
		expect(removed:Contains(visible)).toBe(false)
	end)

	it("should remove false", function()
		expect(setOf(false, 1):Excl(false):ToArray()).toEqual({ 1 })
		expect(setOf(1, false):Excl(1):ToArray()).toEqual({ false })
	end)

	it("should remove 0 when it is given -0", function()
		expect(HashSet.of(0, 1):Excl(-0):ToArray()).toEqual({ 1 })
	end)

	it("should build sets that do not affect each other", function()
		local base = setOf(1, 2, pairOf(1, 1), pairOf(2, 2))
		local withoutNumber = base:Excl(1)
		local withoutPair = base:Excl(pairOf(1, 1))

		expect(base:Size()).toBe(4)
		expect(base:Contains(1)).toBe(true)
		expect(base:Contains(pairOf(1, 1))).toBe(true)
		expect(withoutNumber:Contains(1)).toBe(false)
		expect(withoutNumber:Contains(pairOf(1, 1))).toBe(true)
		expect(withoutPair:Contains(1)).toBe(true)
		expect(withoutPair:Contains(pairOf(1, 1))).toBe(false)
		expect(withoutPair:Contains(pairOf(2, 2))).toBe(true)
	end)

	it("should return a set that is immutable", function()
		local set: any = HashSet.of(1, 2):Excl(1)

		expect(table.isfrozen(set)).toBe(true)
		expect(table.isfrozen(set._elements)).toBe(true)
	end)
end)

describe("HashSet:Concat(source)", function()
	it("should keep its own order and add what is new in the order of the source", function()
		expect(HashSet.of(3, 1):Concat({ 2, 1, 5, 3, 4 }):ToArray()).toEqual({ 3, 1, 2, 5, 4 })
	end)

	it("should add an element that occurs more than once in the source a single time", function()
		expect(HashSet.of(1):Concat({ 7, 7, 8, 7 }):ToArray()).toEqual({ 1, 7, 8 })
	end)

	it("should find its own elements and the new ones", function()
		local set = HashSet.of(1, 2):Concat({ 2, 3 })

		expect(set:Size()).toBe(3)
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(2)).toBe(true)
		expect(set:Contains(3)).toBe(true)
		expect(set:Contains(4)).toBe(false)
	end)

	it("should accept a set, an option and any other collection", function()
		expect(HashSet.of(1, 2):Concat(HashSet.of(3, 2, 0)):ToArray()).toEqual({ 1, 2, 3, 0 })
		expect(HashSet.of(1, 2):Concat(Option.some(3)):ToArray()).toEqual({ 1, 2, 3 })
		expect(HashSet.of(1, 2):Concat(Option.none()):ToArray()).toEqual({ 1, 2 })
		expect(HashSet.of(1, 2):Concat(bagOf(4, 1, 3)):ToArray()).toEqual({ 1, 2, 4, 3 })
	end)

	it("should return the set itself when the source adds nothing", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Concat({}), set)).toBe(true)
		expect(rawequal(set:Concat({ 2, 1, 2 }), set)).toBe(true)
		expect(rawequal(set:Concat(set), set)).toBe(true)
		expect(rawequal(set:Concat(HashSet.of(2)), set)).toBe(true)
		expect(rawequal(set:Concat(Option.none()), set)).toBe(true)
		expect(set:Concat({ 2, 1 }):ToArray()).toEqual({ 1, 2 })
	end)

	it("should return the set itself when it already holds equal value objects", function()
		local set = HashSet.of(pairOf(1, 1), pairOf(2, 2))

		expect(rawequal(set:Concat({ pairOf(2, 2), pairOf(1, 1) }), set)).toBe(true)
	end)

	it("should hold the elements of the source when the set is empty", function()
		expect(HashSet.empty():Concat({ 2, 1, 2 }):ToArray()).toEqual({ 2, 1 })
		expect(HashSet.empty():Concat({}):IsEmpty()).toBe(true)
	end)

	it("should add value objects that the set does not hold yet", function()
		local set = HashSet.of(pairOf(1, 1)):Concat({ pairOf(2, 2), pairOf(1, 1), pairOf(2, 2) })

		expect(set:Size()).toBe(2)
		expect(set:ToArray()[2] == pairOf(2, 2)).toBe(true)
	end)

	it("should leave the set and the source unchanged", function()
		local set = HashSet.of(1, 2)
		local source = { 3, 4 }
		local other = HashSet.of(5)
		set:Concat(source)
		set:Concat(other)

		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(3)).toBe(false)
		expect(set:Contains(5)).toBe(false)
		expect(source).toEqual({ 3, 4 })
		expect(other:ToArray()).toEqual({ 5 })
		expect(other:Contains(1)).toBe(false)
	end)

	it("should not be changed by a later change to the source", function()
		local source = { 3, 4 }
		local set = HashSet.of(1):Concat(source)
		source[1] = 9

		expect(set:ToArray()).toEqual({ 1, 3, 4 })
	end)

	it("should build sets that do not affect each other", function()
		local base = HashSet.of(1)
		local left = base:Concat({ 2 })
		local right = base:Concat({ 3 })

		expect(left:ToArray()).toEqual({ 1, 2 })
		expect(right:ToArray()).toEqual({ 1, 3 })
		expect(left:Contains(3)).toBe(false)
		expect(right:Contains(2)).toBe(false)
		expect(base:Contains(2)).toBe(false)
	end)

	it("should reject a source that holds nil", function()
		expect(function()
			HashSet.of(1):Concat({ 2, nil, 4 } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1):Concat(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an array that has an element after a hole", function()
		local holey: { any } = { 2 }
		holey[3] = 4

		expect(#holey).toBe(1)
		expect(function()
			HashSet.of(1):Concat(holey)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(2):Concat(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should read only the positions of an array that also has other keys", function()
		local array: any = { 2, 3 }
		array.name = "extra"

		expect(HashSet.of(1):Concat(array):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should reject a source that holds NaN", function()
		expect(function()
			HashSet.of(1):Concat({ 2, NAN })
		end).toThrow("NaN cannot be an element")
	end)

	it("should leave the set unchanged when the source is refused half way", function()
		local set = HashSet.of(1, 2)

		expect(function()
			set:Concat({ 3, 4, NAN, 5 })
		end).toThrow("NaN cannot be an element")
		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(3)).toBe(false)
		expect(set:Contains(4)).toBe(false)
		expect(set:Incl(3):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.of(1):Concat(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):Concat({ a = 1 })
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):Concat(nil)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashSet:Union(source)", function()
	it("should keep its own order and add what is new in the order of the source", function()
		expect(HashSet.of(3, 1):Union(HashSet.of(2, 1, 5)):ToArray()).toEqual({ 3, 1, 2, 5 })
		expect(HashSet.of(3, 1):Union({ 1, 4 }):ToArray()).toEqual({ 3, 1, 4 })
	end)

	it("should hold the same elements whichever set it is called on", function()
		local left = HashSet.of(1, 2, 3)
		local right = HashSet.of(3, 4)

		expect(left:Union(right) == right:Union(left)).toBe(true)
		expect(left:Union(right):Size()).toBe(4)
	end)

	it("should return the set itself for a union with itself or with the empty set", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Union(set), set)).toBe(true)
		expect(rawequal(set:Union(HashSet.empty()), set)).toBe(true)
		expect(HashSet.empty():Union(set) == set).toBe(true)
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.of(1):Union(5)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject a source that holds NaN", function()
		expect(function()
			HashSet.of(1):Union({ NAN })
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject a source that holds nil", function()
		local holey: { any } = { 2 }
		holey[3] = 4

		expect(function()
			HashSet.of(1):Union({ 2, nil, 4 } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1):Union(holey)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1):Union(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)
end)

describe("HashSet:Intersect(source)", function()
	it("should keep the elements that are also in the source, in its own order", function()
		expect(HashSet.of(4, 3, 2, 1):Intersect({ 1, 2, 4, 9 }):ToArray()).toEqual({ 4, 2, 1 })
	end)

	it("should accept a set, an option and any other collection", function()
		expect(HashSet.of(1, 2, 3):Intersect(HashSet.of(3, 4, 1)):ToArray()).toEqual({ 1, 3 })
		expect(HashSet.of(1, 2, 3):Intersect(Option.some(2)):ToArray()).toEqual({ 2 })
		expect(HashSet.of(1, 2, 3):Intersect(Option.none()):IsEmpty()).toBe(true)
		expect(HashSet.of(1, 2, 3):Intersect(bagOf(3, 3, 2)):ToArray()).toEqual({ 2, 3 })
	end)

	it("should be empty when nothing is shared", function()
		expect(HashSet.of(1, 2):Intersect({ 3, 4 }):IsEmpty()).toBe(true)
		expect(HashSet.of(1, 2):Intersect({}):IsEmpty()).toBe(true)
		expect(HashSet.of(1, 2):Intersect(HashSet.empty()):IsEmpty()).toBe(true)
		expect(HashSet.empty():Intersect({ 1, 2 }):IsEmpty()).toBe(true)
	end)

	it("should return the set itself when everything is shared", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Intersect({ 2, 1, 3 }), set)).toBe(true)
		expect(rawequal(set:Intersect(set), set)).toBe(true)
		expect(rawequal(set:Intersect(HashSet.of(3, 2, 1)), set)).toBe(true)
		expect(set:Intersect({ 2, 1, 3 }):ToArray()).toEqual({ 1, 2 })
	end)

	it("should find what it kept and nothing else when a few elements are left out", function()
		local set = HashSet.from(sequence(10)):Intersect(sequence(8))

		expect(set:ToArray()).toEqual(sequence(8))
		for value = 1, 8 do
			expect(set:Contains(value)).toBe(true)
		end
		expect(set:Contains(9)).toBe(false)
		expect(set:Contains(10)).toBe(false)
		expect(set:Incl(9):ToArray()).toEqual(sequence(9))
	end)

	it("should find what it kept and nothing else when most elements are left out", function()
		local set = HashSet.from(sequence(10)):Intersect({ 7, 3 })

		expect(set:ToArray()).toEqual({ 3, 7 })
		expect(set:Contains(3)).toBe(true)
		expect(set:Contains(7)).toBe(true)
		expect(set:Contains(1)).toBe(false)
		expect(set:Contains(10)).toBe(false)
		expect(set:Incl(1):ToArray()).toEqual({ 3, 7, 1 })
	end)

	it("should compare value objects by value", function()
		local set = HashSet.of(pairOf(1, 1), pairOf(2, 2), pairOf(3, 3))

		local few = set:Intersect({ pairOf(3, 3), pairOf(1, 1), pairOf(9, 9) })
		expect(few:Size()).toBe(2)
		expect(few:ToArray()[1] == pairOf(1, 1)).toBe(true)
		expect(few:ToArray()[2] == pairOf(3, 3)).toBe(true)
		expect(few:Contains(pairOf(2, 2))).toBe(false)
		expect(few:Contains(pairOf(3, 3))).toBe(true)

		local one = set:Intersect(HashSet.of(pairOf(2, 2)))
		expect(one:Size()).toBe(1)
		expect(one:Contains(pairOf(2, 2))).toBe(true)
		expect(one:Contains(pairOf(1, 1))).toBe(false)
	end)

	it("should pass over a value in the source that is not equal to itself", function()
		expect(HashSet.of(1, 2):Intersect({ 1, NAN }):ToArray()).toEqual({ 1 })
		expect(HashSet.of(1, 2):Intersect({ Tuple.new(NAN), 2 } :: { any }):ToArray()).toEqual({ 2 })
		expect(HashSet.of(1, 2):Intersect({ NAN }):IsEmpty()).toBe(true)
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { 2 }
		holey[3] = 1

		expect(function()
			HashSet.of(1, 2):Intersect({ 2, nil, 1 } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1, 2):Intersect(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an option that holds nil", function()
		expect(function()
			HashSet.of(1, 2):Intersect(Option.some(nil))
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.empty():Intersect(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should compare each element of an array only with the value objects of the set", function()
		local counted, comparisons = newCounted()
		local source = countedArray(counted, 2000)
		local set = HashSet.of(counted("1"), 5)
		local before = comparisons()

		expect(set:Intersect(source):ToArray()[1] == counted("1")).toBe(true)
		expect(comparisons() - before).toBeLessThan(#source + 10)
	end)

	it("should compare nothing when the set holds no value object", function()
		local counted, comparisons = newCounted()
		local source = countedArray(counted, 2000)
		local before = comparisons()

		expect(HashSet.of(1):Intersect(source):IsEmpty()).toBe(true)
		expect(HashSet.empty():Intersect(source):IsEmpty()).toBe(true)
		expect(comparisons()).toBe(before)
	end)

	it("should hold the same elements whichever set it is called on", function()
		local left = HashSet.of(1, 2, 3)
		local right = HashSet.of(3, 4, 2)

		expect(left:Intersect(right) == right:Intersect(left)).toBe(true)
		expect(left:Intersect(right):ToArray()).toEqual({ 2, 3 })
		expect(right:Intersect(left):ToArray()).toEqual({ 3, 2 })
	end)

	it("should leave the set and the source unchanged", function()
		local set = HashSet.of(1, 2, 3)
		local other = HashSet.of(2, 3, 4)
		local source = { 2, 3 }
		set:Intersect(other)
		set:Intersect(source)

		expect(set:ToArray()).toEqual({ 1, 2, 3 })
		expect(set:Contains(1)).toBe(true)
		expect(other:ToArray()).toEqual({ 2, 3, 4 })
		expect(other:Contains(4)).toBe(true)
		expect(source).toEqual({ 2, 3 })
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.of(1):Intersect(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):Intersect({ a = 1 })
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashSet:Diff(source)", function()
	it("should keep the elements that are not in the source, in its own order", function()
		expect(HashSet.of(4, 3, 2, 1):Diff({ 3, 9, 1 }):ToArray()).toEqual({ 4, 2 })
	end)

	it("should accept a set, an option and any other collection", function()
		expect(HashSet.of(1, 2, 3):Diff(HashSet.of(3, 4, 1)):ToArray()).toEqual({ 2 })
		expect(HashSet.of(1, 2, 3):Diff(Option.some(2)):ToArray()).toEqual({ 1, 3 })
		expect(HashSet.of(1, 2, 3):Diff(Option.none()):ToArray()).toEqual({ 1, 2, 3 })
		expect(HashSet.of(1, 2, 3):Diff(bagOf(3, 3, 2)):ToArray()).toEqual({ 1 })
	end)

	it("should return the set itself when nothing is removed", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:Diff({ 3, 4 }), set)).toBe(true)
		expect(rawequal(set:Diff({}), set)).toBe(true)
		expect(rawequal(set:Diff(HashSet.empty()), set)).toBe(true)
		expect(rawequal(set:Diff(HashSet.of(3)), set)).toBe(true)
		expect(set:Diff({ 3, 4 }):ToArray()).toEqual({ 1, 2 })
	end)

	it("should be empty when everything is removed", function()
		expect(HashSet.of(1, 2):Diff({ 2, 1, 3 }):IsEmpty()).toBe(true)
		expect(HashSet.of(1, 2):Diff(HashSet.of(1, 2)):IsEmpty()).toBe(true)
		expect(HashSet.empty():Diff({ 1 }):IsEmpty()).toBe(true)
	end)

	it("should find what it kept and nothing else when a few elements are removed", function()
		local set = HashSet.from(sequence(10)):Diff({ 4, 9 })

		expect(set:ToArray()).toEqual({ 1, 2, 3, 5, 6, 7, 8, 10 })
		expect(set:Contains(4)).toBe(false)
		expect(set:Contains(9)).toBe(false)
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(10)).toBe(true)
		expect(set:Incl(4):ToArray()).toEqual({ 1, 2, 3, 5, 6, 7, 8, 10, 4 })
	end)

	it("should find what it kept and nothing else when most elements are removed", function()
		local set = HashSet.from(sequence(10)):Diff(sequence(8))

		expect(set:ToArray()).toEqual({ 9, 10 })
		expect(set:Contains(9)).toBe(true)
		expect(set:Contains(10)).toBe(true)
		expect(set:Contains(1)).toBe(false)
		expect(set:Contains(8)).toBe(false)
		expect(set:Incl(1):ToArray()).toEqual({ 9, 10, 1 })
	end)

	it("should compare value objects by value", function()
		local set = HashSet.of(pairOf(1, 1), pairOf(2, 2), pairOf(3, 3))

		local one = set:Diff({ pairOf(3, 3), pairOf(1, 1), pairOf(9, 9) })
		expect(one:Size()).toBe(1)
		expect(one:Contains(pairOf(2, 2))).toBe(true)
		expect(one:Contains(pairOf(1, 1))).toBe(false)
		expect(one:Contains(pairOf(3, 3))).toBe(false)

		local two = set:Diff(HashSet.of(pairOf(2, 2)))
		expect(two:Size()).toBe(2)
		expect(two:ToArray()[1] == pairOf(1, 1)).toBe(true)
		expect(two:ToArray()[2] == pairOf(3, 3)).toBe(true)
		expect(two:Contains(pairOf(2, 2))).toBe(false)
		expect(two:Contains(pairOf(3, 3))).toBe(true)
	end)

	it("should pass over a value in the source that is not equal to itself", function()
		local set = HashSet.of(1, 2)

		expect(set:Diff({ 1, NAN }):ToArray()).toEqual({ 2 })
		expect(set:Diff({ Tuple.new(NAN), 2 } :: { any }):ToArray()).toEqual({ 1 })
		expect(rawequal(set:Diff({ NAN }), set)).toBe(true)
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { 2 }
		holey[3] = 1

		expect(function()
			HashSet.of(1, 2, 3):Diff({ 2, nil, 1 } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1, 2, 3):Diff(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an option that holds nil", function()
		expect(function()
			HashSet.of(1, 2):Diff(Option.some(nil))
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.empty():Diff(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should compare each element of an array only with the value objects of the set", function()
		local counted, comparisons = newCounted()
		local source = countedArray(counted, 2000)
		local set = HashSet.of(counted("1"), 5)
		local before = comparisons()

		expect(set:Diff(source):ToArray()).toEqual({ 5 })
		expect(comparisons() - before).toBeLessThan(#source + 10)
	end)

	it("should compare nothing when the set holds no value object", function()
		local counted, comparisons = newCounted()
		local source = countedArray(counted, 2000)
		local set = HashSet.of(1)
		local before = comparisons()

		expect(rawequal(set:Diff(source), set)).toBe(true)
		expect(rawequal(HashSet.empty():Diff(source), HashSet.empty())).toBe(true)
		expect(comparisons()).toBe(before)
	end)

	it("should split the set together with Intersect", function()
		local set = HashSet.of(1, 2, 3, 4, 5)
		local other = HashSet.of(5, 2, 9)

		expect(set:Diff(other):Union(set:Intersect(other)) == set).toBe(true)
		expect(set:Diff(other):Intersect(other):IsEmpty()).toBe(true)
	end)

	it("should leave the set and the source unchanged", function()
		local set = HashSet.of(1, 2, 3)
		local other = HashSet.of(2, 3, 4)
		local source = { 2, 3 }
		set:Diff(other)
		set:Diff(source)

		expect(set:ToArray()).toEqual({ 1, 2, 3 })
		expect(set:Contains(2)).toBe(true)
		expect(set:Contains(3)).toBe(true)
		expect(other:ToArray()).toEqual({ 2, 3, 4 })
		expect(other:Contains(2)).toBe(true)
		expect(source).toEqual({ 2, 3 })
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.of(1):Diff(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):Diff({ a = 1 })
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashSet:RemovedAll(source)", function()
	it("should keep the elements that are not in the source, in its own order", function()
		expect(HashSet.of(4, 3, 2, 1):RemovedAll({ 3, 9, 1 }):ToArray()).toEqual({ 4, 2 })
		expect(HashSet.of(4, 3, 2, 1):RemovedAll(HashSet.of(4)):ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should no longer find what was removed", function()
		local set = HashSet.of(1, 2, 3):RemovedAll({ 1, 3 })

		expect(set:Contains(1)).toBe(false)
		expect(set:Contains(3)).toBe(false)
		expect(set:Contains(2)).toBe(true)
	end)

	it("should return the set itself when nothing is removed", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:RemovedAll({ 3 }), set)).toBe(true)
		expect(rawequal(set:RemovedAll({}), set)).toBe(true)
		expect(rawequal(set:RemovedAll({ NAN }), set)).toBe(true)
	end)

	it("should compare each element of an array only with the value objects of the set", function()
		local counted, comparisons = newCounted()
		local source = countedArray(counted, 2000)
		local before = comparisons()

		expect(HashSet.of(counted("2000")):RemovedAll(source):IsEmpty()).toBe(true)
		expect(comparisons() - before).toBeLessThan(#source + 10)
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashSet.of(1):RemovedAll(5)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject an array with a hole", function()
		expect(function()
			HashSet.of(1, 2, 3):RemovedAll({ 2, nil, 1 } :: { any })
		end).toThrow("nil cannot be an element")
	end)
end)

describe("HashSet:SubsetOf(other)", function()
	it("should be true when the other set holds every element", function()
		expect(HashSet.of(1, 2):SubsetOf(HashSet.of(3, 2, 1))).toBe(true)
		expect(HashSet.of(2):SubsetOf(HashSet.of(3, 2, 1))).toBe(true)
	end)

	it("should be false when the other set lacks an element", function()
		expect(HashSet.of(1, 4):SubsetOf(HashSet.of(3, 2, 1))).toBe(false)
		expect(HashSet.of(4, 1):SubsetOf(HashSet.of(3, 2, 1))).toBe(false)
		expect(HashSet.of(1, 2):SubsetOf(HashSet.of(1, 3))).toBe(false)
		expect(HashSet.of(1):SubsetOf(HashSet.empty())).toBe(false)
	end)

	it("should be false for a larger set", function()
		expect(HashSet.of(1, 2, 3):SubsetOf(HashSet.of(1, 2))).toBe(false)
	end)

	it("should be true for the empty set and for the set itself", function()
		local set = HashSet.of(1, 2)

		expect(HashSet.empty():SubsetOf(set)).toBe(true)
		expect(HashSet.empty():SubsetOf(HashSet.empty())).toBe(true)
		expect(set:SubsetOf(set)).toBe(true)
		expect(set:SubsetOf(HashSet.of(2, 1))).toBe(true)
	end)

	it("should compare value objects by value", function()
		local set = HashSet.of(pairOf(1, 1), Option.some(1) :: any)

		expect(HashSet.of(pairOf(1, 1)):SubsetOf(set)).toBe(true)
		expect(HashSet.of(Option.some(1)):SubsetOf(set)).toBe(true)
		expect(HashSet.of(pairOf(1, 2)):SubsetOf(set)).toBe(false)
	end)

	it("should reject what is not a set", function()
		expect(function()
			HashSet.of(1):SubsetOf({ 1, 2 } :: any)
		end).toThrow("Bad other")
		expect(function()
			HashSet.of(1):SubsetOf(nil :: any)
		end).toThrow("Bad other")
		expect(function()
			HashSet.of(1):SubsetOf(Option.some(1) :: any)
		end).toThrow("Bad other")
	end)

	it("should reject a value that only has the methods of a set", function()
		local strictClass = setmetatable({}, {
			__index = function(_, key)
				error(string.format("%s is not a valid member", tostring(key)))
			end,
		})
		strictClass.__index = strictClass

		expect(function()
			HashSet.of(1):SubsetOf(HashSet :: any)
		end).toThrow("Bad other")
		expect(function()
			HashSet.of(1):SubsetOf(setmetatable({}, { __index = HashSet }) :: any)
		end).toThrow("Bad other")
		expect(function()
			HashSet.of(1):SubsetOf(setmetatable({}, strictClass) :: any)
		end).toThrow("Bad other")
	end)
end)

describe("HashSet:Map(f)", function()
	it("should apply f to every element in order", function()
		local seen: { number } = {}
		local mapped = HashSet.of(3, 1, 2):Map(function(value: number)
			table.insert(seen, value)
			return value * 10
		end)

		expect(mapped:ToArray()).toEqual({ 30, 10, 20 })
		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should hold results that are equal once, at the position of the first", function()
		local mapped = HashSet.of(1, 2, 3, 4, 5):Map(function(value: number)
			return value % 3
		end)

		expect(mapped:ToArray()).toEqual({ 1, 2, 0 })
		expect(mapped:Size()).toBe(3)
	end)

	it("should find the results and not the elements they were made from", function()
		local mapped = HashSet.of(1, 2, 3):Map(function(value: number)
			return value * 10
		end)

		expect(mapped:Contains(10)).toBe(true)
		expect(mapped:Contains(30)).toBe(true)
		expect(mapped:Contains(1)).toBe(false)
	end)

	it("should hold value objects that are equal once", function()
		local mapped = HashSet.of(1, 2, 3, 4):Map(function(value: number)
			return pairOf(value % 2, 0)
		end)

		expect(mapped:Size()).toBe(2)
		expect(mapped:ToArray()[1] == pairOf(1, 0)).toBe(true)
		expect(mapped:ToArray()[2] == pairOf(0, 0)).toBe(true)
	end)

	it("should use only the first value that f returns", function()
		local mapped = HashSet.of(1, 2):Map((function(value: number)
			return value * 10, "extra"
		end) :: any)

		expect(mapped:ToArray()).toEqual({ 10, 20 })
	end)

	it("should hold false when f returns it", function()
		local mapped = HashSet.of(1, 2, 3):Map(function(value: number)
			return value > 1
		end)

		expect(mapped:ToArray()).toEqual({ false, true })
	end)

	it("should not call f for the empty set", function()
		local calls = 0
		local mapped = HashSet.empty():Map(function(value: number)
			calls += 1
			return value
		end)

		expect(mapped:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should leave the set it is called on unchanged", function()
		local set = HashSet.of(1, 2)
		set:Map(double)

		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(4)).toBe(false)
	end)

	it("should let f yield", function()
		local yields, mapped = resumeUntilDone(function()
			return HashSet.of(3, 1, 2):Map(function(value: number)
				return pausing(value) % 2
			end)
		end)

		expect(yields).toBe(3)
		expect(mapped:ToArray()).toEqual({ 1, 0 })
	end)

	it("should satisfy the functor laws", function()
		local set = HashSet.of(3, 1, 2)
		local function increment(value: number): number
			return value + 1
		end

		expect(set:Map(identity) == set).toBe(true)
		expect(set:Map(identity):ToArray()).toEqual({ 3, 1, 2 })
		expect(set:Map(double):Map(increment) == set:Map(function(value: number)
			return increment(double(value))
		end)).toBe(true)
	end)

	it("should reject an f that returns nil", function()
		expect(function()
			HashSet.of(1, 2):Map(function(value: number): any
				if value == 2 then
					return nil
				end

				return value
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that returns NaN", function()
		expect(function()
			HashSet.of(1, 2):Map(function(_value: number)
				return NAN
			end)
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():Map(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:FlatMap(f)", function()
	it("should join what f returns for every element, in order", function()
		local seen: { number } = {}
		local result = HashSet.of(1, 2, 3):FlatMap(function(value: number)
			table.insert(seen, value)
			return { value * 10, value * 10 + 1 }
		end)

		expect(result:ToArray()).toEqual({ 10, 11, 20, 21, 30, 31 })
		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should hold elements that are equal once, at the position of the first", function()
		local result = HashSet.of(1, 2, 3):FlatMap(function(value: number)
			return { value, value + 1, 1 }
		end)

		expect(result:ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(result:Contains(4)).toBe(true)
		expect(result:Contains(5)).toBe(false)
	end)

	it("should accept a set, an option and any other collection from f", function()
		expect(HashSet.of(1, 2)
			:FlatMap(function(value: number)
				return HashSet.of(value, value + 1)
			end)
			:ToArray()).toEqual({ 1, 2, 3 })
		expect(HashSet.of(1, 2, 3)
			:FlatMap(function(value: number)
				return Option.when(value ~= 2, function()
					return value * 10
				end)
			end)
			:ToArray()).toEqual({ 10, 30 })
		expect(HashSet.of(1, 2)
			:FlatMap(function(value: number)
				return bagOf(value, "x")
			end)
			:ToArray()).toEqual({ 1, "x", 2 } :: { any })
	end)

	it("should be empty when f returns nothing for every element", function()
		local result = HashSet.of(1, 2):FlatMap(function(_value: number)
			return {}
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(result == HashSet.empty()).toBe(true)
	end)

	it("should hold value objects that are equal once", function()
		local result = HashSet.of(1, 2):FlatMap(function(value: number)
			return { pairOf(0, 0), pairOf(value, value) }
		end)

		expect(result:Size()).toBe(3)
		expect(result:ToArray()[1] == pairOf(0, 0)).toBe(true)
		expect(result:ToArray()[2] == pairOf(1, 1)).toBe(true)
		expect(result:ToArray()[3] == pairOf(2, 2)).toBe(true)
	end)

	it("should use only the first value that f returns", function()
		local result = HashSet.of(1, 2):FlatMap(function(value: number)
			return { value }, { "extra" }
		end)

		expect(result:ToArray()).toEqual({ 1, 2 })
	end)

	it("should not call f for the empty set", function()
		local calls = 0
		local result = HashSet.empty():FlatMap(function(value: number)
			calls += 1
			return { value }
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should not keep the arrays that f returns", function()
		local returned = { 1, 2 }
		local result = HashSet.of("a"):FlatMap(function(_value: string)
			return returned
		end)
		returned[1] = 9

		expect(result:ToArray()).toEqual({ 1, 2 })
		expect(table.isfrozen(returned)).toBe(false)
	end)

	it("should read each result before calling f again, so f can reuse one array", function()
		local buffer: { number } = {}
		local result = HashSet.of(1, 2, 3):FlatMap(function(value: number)
			buffer[1] = value
			buffer[2] = value * 10
			return buffer
		end)

		expect(result:ToArray()).toEqual({ 1, 10, 2, 20, 3, 30 })
	end)

	it("should let f yield", function()
		local yields, result = resumeUntilDone(function()
			return HashSet.of(1, 2):FlatMap(function(value: number)
				return { pausing(value), value + 1 }
			end)
		end)

		expect(yields).toBe(2)
		expect(result:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should satisfy the monad laws", function()
		local function neighbors(value: number)
			return HashSet.of(value, value + 1)
		end
		local function tens(value: number)
			return HashSet.of(value * 10, value)
		end
		local set = HashSet.of(1, 2, 3)

		expect(HashSet.of(5):FlatMap(neighbors) == neighbors(5)).toBe(true)
		expect(set:FlatMap(function(value: number)
			return HashSet.of(value)
		end) == set).toBe(true)
		expect(set:FlatMap(neighbors):FlatMap(tens) == set:FlatMap(function(value: number)
			return neighbors(value):FlatMap(tens)
		end)).toBe(true)
	end)

	it("should reject an f that does not return something iterable", function()
		expect(function()
			HashSet.of(1):FlatMap(function(value: number)
				return value
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):FlatMap(function(_value: number)
				return nil
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashSet.of(1):FlatMap(function(value: number)
				return Tuple.new(value, value)
			end)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject nil in what f returns", function()
		expect(function()
			HashSet.of(1):FlatMap(function(value: number)
				return { value, nil, value } :: { any }
			end)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashSet.of(1):FlatMap(function(_value: number)
				return Option.some(nil)
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an array from f that has an element after a hole", function()
		local holey: { any } = { 2 }
		holey[3] = 4

		expect(function()
			HashSet.of(1):FlatMap(function(_value: number)
				return holey
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject NaN in what f returns", function()
		expect(function()
			HashSet.of(1):FlatMap(function(_value: number)
				return { NAN }
			end)
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():FlatMap(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:Filter(predicate)", function()
	it("should keep the elements that pass, in order", function()
		expect(HashSet.of(5, 4, 3, 2, 1):Filter(isEven):ToArray()).toEqual({ 4, 2 })
	end)

	it("should call the predicate once for each element, in order", function()
		local seen: { number } = {}
		HashSet.of(3, 1, 2):Filter(function(value: number)
			table.insert(seen, value)
			return true
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should be empty when nothing passes", function()
		local filtered = HashSet.of(1, 3):Filter(isEven)

		expect(filtered:IsEmpty()).toBe(true)
		expect(filtered:Contains(1)).toBe(false)
		expect(HashSet.empty():Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should return the set itself when everything passes", function()
		local set = HashSet.of(2, 4)

		expect(rawequal(set:Filter(isEven), set)).toBe(true)
		expect(set:Filter(isEven):ToArray()).toEqual({ 2, 4 })
	end)

	it("should find what it kept and nothing else when a few elements fail", function()
		local filtered = HashSet.from(sequence(10)):Filter(function(value: number)
			return value ~= 5 and value ~= 10
		end)

		expect(filtered:ToArray()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9 })
		expect(filtered:Contains(5)).toBe(false)
		expect(filtered:Contains(10)).toBe(false)
		expect(filtered:Contains(1)).toBe(true)
		expect(filtered:Contains(9)).toBe(true)
		expect(filtered:Incl(5):ToArray()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9, 5 })
	end)

	it("should find what it kept and nothing else when most elements fail", function()
		local filtered = HashSet.from(sequence(10)):Filter(function(value: number)
			return value == 5 or value == 10
		end)

		expect(filtered:ToArray()).toEqual({ 5, 10 })
		expect(filtered:Contains(5)).toBe(true)
		expect(filtered:Contains(10)).toBe(true)
		expect(filtered:Contains(1)).toBe(false)
		expect(filtered:Contains(9)).toBe(false)
		expect(filtered:Incl(1):ToArray()).toEqual({ 5, 10, 1 })
	end)

	it("should not compare the elements with each other", function()
		local counted, comparisons = newCounted()
		local set = HashSet.from(countedArray(counted, 200))
		local before = comparisons()
		local most = set:Filter(function(element: any)
			return (tonumber(element.name) :: number) <= 150
		end)
		local few = set:Filter(function(element: any)
			return (tonumber(element.name) :: number) > 150
		end)

		expect(most:Size()).toBe(150)
		expect(few:Size()).toBe(50)
		expect(comparisons() - before).toBeLessThanOrEqual(200)
		expect(most:Contains(counted("150"))).toBe(true)
		expect(most:Contains(counted("151"))).toBe(false)
	end)

	it("should find the value objects it kept and not the others", function()
		local set = HashSet.of(pairOf(1, 1), pairOf(2, 2), pairOf(3, 3), pairOf(4, 4))

		local most = set:Filter(function(pair: any)
			return pair[1] ~= 2
		end)
		expect(most:Size()).toBe(3)
		expect(most:Contains(pairOf(2, 2))).toBe(false)
		expect(most:Contains(pairOf(1, 1))).toBe(true)
		expect(most:Contains(pairOf(4, 4))).toBe(true)
		expect(most:Incl(pairOf(2, 2)):Size()).toBe(4)

		local one = set:Filter(function(pair: any)
			return pair[1] == 2
		end)
		expect(one:Size()).toBe(1)
		expect(one:Contains(pairOf(2, 2))).toBe(true)
		expect(one:Contains(pairOf(1, 1))).toBe(false)
		expect(one:Incl(pairOf(1, 1)):Size()).toBe(2)
	end)

	it("should keep an element when exactly half of the elements fail", function()
		local filtered = HashSet.of(1, 2, 3, 4):Filter(isEven)

		expect(filtered:ToArray()).toEqual({ 2, 4 })
		expect(filtered:Contains(2)).toBe(true)
		expect(filtered:Contains(4)).toBe(true)
		expect(filtered:Contains(1)).toBe(false)
		expect(filtered:Contains(3)).toBe(false)
	end)

	it("should use only the first value that the predicate returns", function()
		local filtered = HashSet.of(1, 2, 3):Filter((function(value: number)
			return value == 2, true
		end) :: any)

		expect(filtered:ToArray()).toEqual({ 2 })
	end)

	it("should leave the set it is called on unchanged", function()
		local set = HashSet.of(1, 2, 3, 4, 5)
		set:Filter(isEven)
		set:Filter(function(value: number)
			return value ~= 3
		end)

		expect(set:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
		for value = 1, 5 do
			expect(set:Contains(value)).toBe(true)
		end
	end)

	it("should leave the set unchanged when the predicate raises half way", function()
		local set = HashSet.of(1, 2, 3, 4)

		expect(function()
			set:Filter(function(value: number)
				if value == 3 then
					error("predicate failed")
				end

				return value ~= 1
			end)
		end).toThrow("predicate failed")
		expect(set:ToArray()).toEqual({ 1, 2, 3, 4 })
		for value = 1, 4 do
			expect(set:Contains(value)).toBe(true)
		end
	end)

	it("should let the predicate use the set it is called on", function()
		local set = HashSet.of(1, 2, 3)
		local filtered = set:Filter(function(value: number)
			local without = set:Excl(value)

			return without:Size() == 2 and not without:Contains(value) and set:Contains(value)
		end)

		expect(rawequal(filtered, set)).toBe(true)
		expect(set:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should let the predicate yield", function()
		local yields, filtered = resumeUntilDone(function()
			return HashSet.of(3, 1, 2):Filter(function(value: number)
				return pausing(value) > 1
			end)
		end)

		expect(yields).toBe(3)
		expect(filtered:ToArray()).toEqual({ 3, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):Filter(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashSet.empty():Filter(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:FilterNot(predicate)", function()
	it("should keep the elements that fail, in order", function()
		expect(HashSet.of(5, 4, 3, 2, 1):FilterNot(isEven):ToArray()).toEqual({ 5, 3, 1 })
	end)

	it("should be empty when everything passes, and the set itself when nothing does", function()
		local evens = HashSet.of(2, 4)
		local odds = HashSet.of(1, 3)

		expect(evens:FilterNot(isEven):IsEmpty()).toBe(true)
		expect(rawequal(odds:FilterNot(isEven), odds)).toBe(true)
		expect(HashSet.empty():FilterNot(isEven):IsEmpty()).toBe(true)
	end)

	it("should find what it kept and nothing else when a few elements pass", function()
		local filtered = HashSet.from(sequence(10)):FilterNot(function(value: number)
			return value == 5
		end)

		expect(filtered:Size()).toBe(9)
		expect(filtered:Contains(5)).toBe(false)
		expect(filtered:Contains(4)).toBe(true)
		expect(filtered:Incl(5):ToArray()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9, 10, 5 })
	end)

	it("should find what it kept and nothing else when most elements pass", function()
		local filtered = HashSet.from(sequence(10)):FilterNot(function(value: number)
			return value ~= 5
		end)

		expect(filtered:ToArray()).toEqual({ 5 })
		expect(filtered:Contains(5)).toBe(true)
		expect(filtered:Contains(4)).toBe(false)
		expect(filtered:Incl(4):ToArray()).toEqual({ 5, 4 })
	end)

	it("should not compare the elements with each other", function()
		local counted, comparisons = newCounted()
		local set = HashSet.from(countedArray(counted, 200))
		local before = comparisons()
		local most = set:FilterNot(function(element: any)
			return (tonumber(element.name) :: number) > 150
		end)
		local few = set:FilterNot(function(element: any)
			return (tonumber(element.name) :: number) <= 150
		end)

		expect(most:Size()).toBe(150)
		expect(few:Size()).toBe(50)
		expect(comparisons() - before).toBeLessThanOrEqual(200)
		expect(few:Contains(counted("151"))).toBe(true)
		expect(few:Contains(counted("150"))).toBe(false)
	end)

	it("should hold what Filter leaves out", function()
		local set = HashSet.of(1, 2, 3, 4, 5)

		expect(set:FilterNot(isEven) == set:Diff(set:Filter(isEven))).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):FilterNot(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		local set = HashSet.of(5, 4, 3, 2, 1)

		expect(set:WithFilter(isEven):ToArray()).toEqual({ 4, 2 })
		expect(set:WithFilter(isEven) == set:Filter(isEven)).toBe(true)
		expect(HashSet.empty():WithFilter(isEven):IsEmpty()).toBe(true)
	end)

	it("should return the set itself when everything passes", function()
		local set = HashSet.of(2, 4)

		expect(rawequal(set:WithFilter(isEven), set)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):WithFilter(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:Partition(predicate)", function()
	it("should split the set into the elements that pass and the elements that fail", function()
		local evens, odds = HashSet.of(5, 4, 3, 2, 1):Partition(isEven)

		expect(evens:ToArray()).toEqual({ 4, 2 })
		expect(odds:ToArray()).toEqual({ 5, 3, 1 })
	end)

	it("should find every element in exactly one of the two sets", function()
		local evens, odds = HashSet.from(sequence(7)):Partition(isEven)

		for value = 1, 7 do
			expect(evens:Contains(value)).toBe(value % 2 == 0)
			expect(odds:Contains(value)).toBe(value % 2 == 1)
		end
		expect(evens:Incl(1):ToArray()).toEqual({ 2, 4, 6, 1 })
		expect(odds:Incl(2):ToArray()).toEqual({ 1, 3, 5, 7, 2 })
	end)

	it("should find the value objects in the set they went to", function()
		local small, large = HashSet.of(pairOf(1, 1), pairOf(2, 2), pairOf(3, 3)):Partition(function(pair: any)
			return pair[1] < 2
		end)

		expect(small:Size()).toBe(1)
		expect(small:Contains(pairOf(1, 1))).toBe(true)
		expect(small:Contains(pairOf(2, 2))).toBe(false)
		expect(large:Size()).toBe(2)
		expect(large:Contains(pairOf(1, 1))).toBe(false)
		expect(large:Contains(pairOf(2, 2))).toBe(true)
		expect(large:Contains(pairOf(3, 3))).toBe(true)
	end)

	it("should not compare the elements with each other", function()
		local counted, comparisons = newCounted()
		local set = HashSet.from(countedArray(counted, 200))
		local before = comparisons()
		local most, few = set:Partition(function(element: any)
			return (tonumber(element.name) :: number) <= 150
		end)

		expect(most:Size()).toBe(150)
		expect(few:Size()).toBe(50)
		expect(comparisons() - before).toBeLessThanOrEqual(200)
		expect(most:Contains(counted("150"))).toBe(true)
		expect(few:Contains(counted("150"))).toBe(false)
	end)

	it("should return the set itself and an empty set when nothing goes to one side", function()
		local set = HashSet.of(2, 4)
		local evens, odds = set:Partition(isEven)

		expect(rawequal(evens, set)).toBe(true)
		expect(odds:IsEmpty()).toBe(true)

		local none, all = set:Partition(function(_value: number)
			return false
		end)

		expect(none:IsEmpty()).toBe(true)
		expect(rawequal(all, set)).toBe(true)

		local first, second = HashSet.empty():Partition(isEven)

		expect(first:IsEmpty()).toBe(true)
		expect(second:IsEmpty()).toBe(true)
	end)

	it("should call the predicate once for each element, in order", function()
		local seen: { number } = {}
		HashSet.of(3, 1, 2):Partition(function(value: number)
			table.insert(seen, value)
			return value > 1
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should leave the set it is called on unchanged", function()
		local set = HashSet.of(1, 2, 3)
		set:Partition(isEven)

		expect(set:ToArray()).toEqual({ 1, 2, 3 })
		expect(set:Contains(1)).toBe(true)
		expect(set:Contains(2)).toBe(true)
	end)

	it("should build sets that do not affect each other when they are changed further", function()
		local set = HashSet.from(sequence(6))
		local evens, odds = set:Partition(isEven)
		local moreEvens = evens:Incl(7)
		local fewerOdds = odds:Excl(1)
		local lessEvens = evens:Excl(2)

		expect(set:ToArray()).toEqual(sequence(6))
		for value = 1, 6 do
			expect(set:Contains(value)).toBe(true)
		end
		expect(set:Contains(7)).toBe(false)
		expect(evens:ToArray()).toEqual({ 2, 4, 6 })
		expect(evens:Contains(2)).toBe(true)
		expect(evens:Contains(7)).toBe(false)
		expect(odds:ToArray()).toEqual({ 1, 3, 5 })
		expect(odds:Contains(1)).toBe(true)
		expect(moreEvens:ToArray()).toEqual({ 2, 4, 6, 7 })
		expect(fewerOdds:ToArray()).toEqual({ 3, 5 })
		expect(fewerOdds:Contains(1)).toBe(false)
		expect(lessEvens:ToArray()).toEqual({ 4, 6 })
		expect(lessEvens:Contains(2)).toBe(false)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):Partition(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:Collect(partialFunction)", function()
	local half = PartialFunction.new(isEven, function(value: number)
		return value / 2
	end)

	it("should hold the results for the elements the partial function is defined for", function()
		expect(HashSet.of(8, 3, 4, 5, 2):Collect(half):ToArray()).toEqual({ 4, 2, 1 })
	end)

	it("should hold results that are equal once, at the position of the first", function()
		local parity = PartialFunction.new(function(value: number)
			return value > 1
		end, function(value: number)
			return value % 2
		end)
		local collected = HashSet.of(1, 2, 3, 4, 5):Collect(parity)

		expect(collected:ToArray()).toEqual({ 0, 1 })
		expect(collected:Contains(0)).toBe(true)
		expect(collected:Contains(2)).toBe(false)
	end)

	it("should be empty when the partial function is defined for no element", function()
		expect(HashSet.of(1, 3):Collect(half):IsEmpty()).toBe(true)
		expect(HashSet.empty():Collect(half):IsEmpty()).toBe(true)
	end)

	it("should check the domain once for each element", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		expect(HashSet.of(1, 2, 3):Collect(counted):ToArray()).toEqual({ 4 })
		expect(checks).toBe(3)
	end)

	it("should reject a partial function that returns nil", function()
		local toNil = PartialFunction.new(isEven, function(_value: number): any
			return nil
		end)

		expect(function()
			HashSet.of(1, 2):Collect(toNil)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a partial function that returns NaN", function()
		local toNaN = PartialFunction.new(isEven, function(_value: number)
			return NAN
		end)

		expect(function()
			HashSet.of(1, 2):Collect(toNaN)
		end).toThrow("NaN cannot be an element")
	end)

	it("should reject a plain function", function()
		expect(function()
			HashSet.of(1):Collect(double :: any)
		end).toThrow("Bad partialFunction")
		expect(function()
			HashSet.empty():Collect(nil :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("HashSet:ForEach(f)", function()
	it("should call f with every element in the order in which they were added", function()
		local seen: { number } = {}
		HashSet.of(3, 1, 2):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 3, 1, 2 })
	end)

	it("should call f with one argument", function()
		local counts: { number } = {}
		HashSet.of("a", "b"):ForEach(function(...: any)
			table.insert(counts, select("#", ...))
		end)

		expect(counts).toEqual({ 1, 1 })
	end)

	it("should call f with false", function()
		local seen: { any } = {}
		setOf(false, 1):ForEach(function(value: any)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ false, 1 } :: { any })
	end)

	it("should not call f for the empty set", function()
		local calls = 0
		HashSet.empty():ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing", function()
		expect(select(
			"#",
			HashSet.of(1, 2):ForEach((function(value: number)
				return value
			end) :: any)
		)).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():ForEach(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:Exists(predicate)", function()
	it("should be true when an element passes", function()
		expect(HashSet.of(1, 3, 4):Exists(isEven)).toBe(true)
		expect(HashSet.of(2):Exists(isEven)).toBe(true)
	end)

	it("should be false when no element passes, and for the empty set", function()
		expect(HashSet.of(1, 3):Exists(isEven)).toBe(false)
		expect(HashSet.empty():Exists(isEven)).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local seen: { number } = {}
		local result = HashSet.of(1, 2, 3, 4):Exists(function(value: number)
			table.insert(seen, value)
			return value == 2
		end)

		expect(result).toBe(true)
		expect(seen).toEqual({ 1, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):Exists(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashSet.empty():Exists(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:ForAll(predicate)", function()
	it("should be true when every element passes, and for the empty set", function()
		expect(HashSet.of(2, 4):ForAll(isEven)).toBe(true)
		expect(HashSet.empty():ForAll(isEven)).toBe(true)
	end)

	it("should be false when an element fails", function()
		expect(HashSet.of(2, 3, 4):ForAll(isEven)).toBe(false)
		expect(HashSet.of(1):ForAll(isEven)).toBe(false)
	end)

	it("should stop at the first element that fails", function()
		local seen: { number } = {}
		local result = HashSet.of(2, 3, 4, 5):ForAll(function(value: number)
			table.insert(seen, value)
			return value % 2 == 0
		end)

		expect(result).toBe(false)
		expect(seen).toEqual({ 2, 3 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):ForAll(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashSet.empty():ForAll(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:Count(predicate)", function()
	it("should count the elements that pass", function()
		expect(HashSet.of(1, 2, 3, 4):Count(isEven)).toBe(2)
		expect(HashSet.of(2, 4):Count(isEven)).toBe(2)
		expect(HashSet.of(1, 3):Count(isEven)).toBe(0)
		expect(HashSet.empty():Count(isEven)).toBe(0)
	end)

	it("should call the predicate once for each element", function()
		local calls = 0
		HashSet.of(1, 2, 3):Count(function(_value: number)
			calls += 1
			return true
		end)

		expect(calls).toBe(3)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):Count(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashSet.empty():Count(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:Find(predicate)", function()
	it("should return the first element that passes, in the order in which they were added", function()
		expect((HashSet.of(1, 4, 3, 2):Find(isEven) :: any) == Option.some(4)).toBe(true)
		expect((HashSet.of(2, 4):Find(isEven) :: any) == Option.some(2)).toBe(true)
	end)

	it("should return None when no element passes", function()
		expect(HashSet.of(1, 3):Find(isEven):IsEmpty()).toBe(true)
		expect(HashSet.empty():Find(isEven):IsEmpty()).toBe(true)
	end)

	it("should return a Some holding false when that is the element found", function()
		local found = setOf(1, false):Find(function(value: any)
			return value == false
		end)

		expect(found:IsDefined()).toBe(true)
		expect(found:Get()).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local seen: { number } = {}
		HashSet.of(1, 2, 3, 4):Find(function(value: number)
			table.insert(seen, value)
			return value == 2
		end)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashSet.of(1):Find(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashSet.empty():Find(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashSet:FoldLeft(zero, f)", function()
	it("should combine the elements in the order in which they were added", function()
		local result = HashSet.of("c", "a", "b"):FoldLeft("", function(text: string, letter: string)
			return text .. letter
		end)

		expect(result).toBe("cab")
	end)

	it("should pass the value so far first and the element second", function()
		local result = HashSet.of(1, 2, 3):FoldLeft(10, function(total: number, value: number)
			return total - value
		end)

		expect(result).toBe(4)
	end)

	it("should return zero for the empty set without calling f", function()
		local calls = 0
		local function count(total: number, _value: number): number
			calls += 1
			return total
		end

		expect(HashSet.empty():FoldLeft(7, count)).toBe(7)
		expect(HashSet.empty():FoldLeft(nil :: any, count)).toBeNil()
		expect(calls).toBe(0)
	end)

	it("should let the result be of another type than the elements", function()
		local result = HashSet.of(1, 2):FoldLeft({} :: { string }, function(texts: { string }, value: number)
			table.insert(texts, tostring(value))
			return texts
		end)

		expect(result).toEqual({ "1", "2" })
	end)

	it("should return exactly one value when f returns several or none", function()
		local set = HashSet.of(1, 2)
		local function several(total: number, value: number): (number, string)
			return total + value, "extra"
		end
		local function none(_total: number, _value: number) end

		expect(countResults(set:FoldLeft(0, several :: any))).toBe(1)
		expect(set:FoldLeft(0, several :: any)).toBe(3)
		expect(countResults(set:FoldLeft(0, none :: any))).toBe(1)
		expect(set:FoldLeft(0, none :: any)).toBeNil()
		expect(countResults(HashSet.empty():FoldLeft(nil :: any, several :: any))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():FoldLeft(0, nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:Fold(zero, f)", function()
	it("should combine the elements like FoldLeft", function()
		local set = HashSet.of(1, 2, 3)
		local function subtract(total: number, value: number): number
			return total - value
		end

		expect(set:Fold(10, subtract)).toBe(4)
		expect(set:Fold(10, subtract)).toBe(set:FoldLeft(10, subtract))
		expect(HashSet.empty():Fold(7, subtract)).toBe(7)
	end)

	it("should return exactly one value when f returns several or none", function()
		local set = HashSet.of(1, 2)

		expect(countResults(set:Fold(
			0,
			function(total: number, value: number)
				return total + value, "extra"
			end :: any
		))).toBe(1)
		expect(countResults(set:Fold(0, function(_total: number, _value: number) end :: any))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):Fold(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:Reduce(f)", function()
	it("should combine the elements in the order in which they were added", function()
		local result = HashSet.of(10, 2, 3):Reduce(function(total: number, value: number)
			return total - value
		end)

		expect(result).toBe(5)
	end)

	it("should return the only element without calling f", function()
		local calls = 0
		local result = HashSet.of(7):Reduce(function(total: number, value: number)
			calls += 1
			return total + value
		end)

		expect(result).toBe(7)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value when f returns several or none", function()
		local set = HashSet.of(1, 2)

		expect(countResults(set:Reduce(function(total: number, value: number)
			return total + value, "extra"
		end :: any))).toBe(1)
		expect(countResults(set:Reduce(function(_total: number, _value: number) end :: any))).toBe(1)
		expect(countResults(HashSet.of(7):Reduce(add))).toBe(1)
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():Reduce(add)
		end).toThrow("[HashSet.Reduce] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):Reduce(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():Reduce(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:ReduceOption(f)", function()
	it("should return a Some holding what Reduce returns", function()
		local result: any = HashSet.of(10, 2, 3):ReduceOption(function(total: number, value: number)
			return total - value
		end)

		expect(result == Option.some(5)).toBe(true)
		expect((HashSet.of(7):ReduceOption(add) :: any) == Option.some(7)).toBe(true)
	end)

	it("should return None for the empty set", function()
		expect(HashSet.empty():ReduceOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of(1):ReduceOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():ReduceOption(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashSet:Sum()", function()
	it("should add the elements", function()
		expect(HashSet.of(1, 2, 3):Sum()).toBe(6)
		expect(HashSet.of(2.5):Sum()).toBe(2.5)
	end)

	it("should be 0 for the empty set", function()
		expect(HashSet.empty():Sum()).toBe(0)
	end)

	it("should let the error of Luau through for elements that cannot be added", function()
		expect(function()
			(HashSet.of("a", "b") :: any):Sum()
		end).toThrow()
	end)
end)

describe("HashSet:Product()", function()
	it("should multiply the elements", function()
		expect(HashSet.of(2, 3, 4):Product()).toBe(24)
		expect(HashSet.of(2.5):Product()).toBe(2.5)
	end)

	it("should be 1 for the empty set", function()
		expect(HashSet.empty():Product()).toBe(1)
	end)

	it("should let the error of Luau through for elements that cannot be multiplied", function()
		expect(function()
			(HashSet.of("a", "b") :: any):Product()
		end).toThrow()
	end)
end)

describe("HashSet:Min(ordering)", function()
	it("should return the smallest element in the natural order", function()
		expect(HashSet.of(3, 1, 2):Min()).toBe(1)
		expect(HashSet.of("pear", "fig", "apple"):Min()).toBe("apple")
		expect(HashSet.of(5):Min()).toBe(5)
	end)

	it("should use the ordering that is given", function()
		expect(HashSet.of(3, 1, 2):Min(Ordering.natural():Reverse())).toBe(3)
		expect(HashSet.of("pear", "fig", "apple"):Min(Ordering.by(length))).toBe("fig")
	end)

	it("should return the element that was added first when several are the smallest", function()
		local byLength = Ordering.by(length)

		expect(HashSet.of("pear", "bear", "apple"):Min(byLength)).toBe("pear")
		expect(HashSet.of("bear", "pear", "apple"):Min(byLength)).toBe("bear")
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local lightestFirst = Ordering.by(weigh, Ordering.new(difference))

		expect(HashSet.of(3, 1, 2):Min(Ordering.new(incomparable))).toBe(3)
		expect(HashSet.of("feather", "rock", "anvil"):Min(lightestFirst:Reverse())).toBe("rock")
		expect(HashSet.of("feather", "anvil", "rock"):Min(lightestFirst:Reverse())).toBe("anvil")
		expect(HashSet.of("rock", "feather", "anvil"):Min(lightestFirst)).toBe("feather")
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():Min()
		end).toThrow("[HashSet.Min] - empty collection")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of(1):Min(5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.of(1):Min(add :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():Min({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:Max(ordering)", function()
	it("should return the largest element in the natural order", function()
		expect(HashSet.of(1, 3, 2):Max()).toBe(3)
		expect(HashSet.of("pear", "fig", "apple"):Max()).toBe("pear")
		expect(HashSet.of(5):Max()).toBe(5)
	end)

	it("should use the ordering that is given", function()
		expect(HashSet.of(3, 1, 2):Max(Ordering.natural():Reverse())).toBe(1)
		expect(HashSet.of("pear", "fig", "apple"):Max(Ordering.by(length))).toBe("apple")
	end)

	it("should return the element that was added first when several are the largest", function()
		local byLength = Ordering.by(length)

		expect(HashSet.of("fig", "pear", "bear"):Max(byLength)).toBe("pear")
		expect(HashSet.of("fig", "bear", "pear"):Max(byLength)).toBe("bear")
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local lightestFirst = Ordering.by(weigh, Ordering.new(difference))

		expect(HashSet.of(3, 1, 2):Max(Ordering.new(incomparable))).toBe(3)
		expect(HashSet.of("feather", "rock", "anvil"):Max(lightestFirst)).toBe("rock")
		expect(HashSet.of("feather", "anvil", "rock"):Max(lightestFirst)).toBe("anvil")
		expect(HashSet.of("rock", "feather", "anvil"):Max(lightestFirst:Reverse())).toBe("feather")
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():Max()
		end).toThrow("[HashSet.Max] - empty collection")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of(1):Max(5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():Max({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:MinOption(ordering)", function()
	it("should return a Some holding the smallest element", function()
		local smallest: any = HashSet.of(3, 1, 2):MinOption()
		local reversed: any = HashSet.of(3, 1, 2):MinOption(Ordering.natural():Reverse())

		expect(smallest == Option.some(1)).toBe(true)
		expect(reversed == Option.some(3)).toBe(true)
	end)

	it("should return the element that was added first when several are the smallest", function()
		local shortest: any = HashSet.of("pear", "bear", "apple"):MinOption(Ordering.by(length))

		expect(shortest == Option.some("pear")).toBe(true)
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local first: any = HashSet.of(3, 1, 2):MinOption(Ordering.new(incomparable))

		expect(first == Option.some(3)).toBe(true)
	end)

	it("should return a Some holding the only element of a set of one", function()
		local only: any = HashSet.of(5):MinOption()

		expect(only == Option.some(5)).toBe(true)
	end)

	it("should return None for the empty set", function()
		expect(HashSet.empty():MinOption():IsEmpty()).toBe(true)
		expect(HashSet.empty():MinOption(Ordering.natural()):IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of(1):MinOption(5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():MinOption({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:MaxOption(ordering)", function()
	it("should return a Some holding the largest element", function()
		local largest: any = HashSet.of(1, 3, 2):MaxOption()
		local reversed: any = HashSet.of(3, 1, 2):MaxOption(Ordering.natural():Reverse())

		expect(largest == Option.some(3)).toBe(true)
		expect(reversed == Option.some(1)).toBe(true)
	end)

	it("should return the element that was added first when several are the largest", function()
		local longest: any = HashSet.of("fig", "pear", "bear"):MaxOption(Ordering.by(length))

		expect(longest == Option.some("pear")).toBe(true)
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local first: any = HashSet.of(3, 1, 2):MaxOption(Ordering.new(incomparable))

		expect(first == Option.some(3)).toBe(true)
	end)

	it("should return a Some holding the only element of a set of one", function()
		local only: any = HashSet.of(5):MaxOption()

		expect(only == Option.some(5)).toBe(true)
	end)

	it("should return None for the empty set", function()
		expect(HashSet.empty():MaxOption():IsEmpty()).toBe(true)
		expect(HashSet.empty():MaxOption(Ordering.natural()):IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of(1):MaxOption(5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():MaxOption({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:MinBy(f, ordering)", function()
	it("should return the element that f gives the smallest result for", function()
		expect(HashSet.of("pear", "fig", "apple"):MinBy(length)).toBe("fig")
		expect(HashSet.of("apple"):MinBy(length)).toBe("apple")
	end)

	it("should compare the results with the ordering that is given", function()
		expect(HashSet.of("pear", "fig", "apple"):MinBy(length, Ordering.natural():Reverse())).toBe("apple")
	end)

	it("should return the element that was added first when several give the smallest result", function()
		expect(HashSet.of("apple", "pear", "bear"):MinBy(length)).toBe("pear")
		expect(HashSet.of("apple", "bear", "pear"):MinBy(length)).toBe("bear")
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local heaviestFirst = Ordering.new(difference):Reverse()

		expect(HashSet.of(3, 1, 2):MinBy(double, Ordering.new(incomparable))).toBe(3)
		expect(HashSet.of("feather", "rock", "anvil"):MinBy(weigh, heaviestFirst)).toBe("rock")
		expect(HashSet.of("feather", "anvil", "rock"):MinBy(weigh, heaviestFirst)).toBe("anvil")
		expect(HashSet.of("rock", "feather", "anvil"):MinBy(weigh, Ordering.new(difference))).toBe("feather")
	end)

	it("should call f once for each element", function()
		local seen: { string } = {}
		HashSet.of("pear", "fig", "apple"):MinBy(function(word: string)
			table.insert(seen, word)
			return #word
		end)

		expect(seen).toEqual({ "pear", "fig", "apple" })
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():MinBy(length)
		end).toThrow("[HashSet.MinBy] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of("a"):MinBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():MinBy(nil :: any)
		end).toThrow("Bad f")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of("a"):MinBy(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():MinBy(length, {} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:MaxBy(f, ordering)", function()
	it("should return the element that f gives the largest result for", function()
		expect(HashSet.of("pear", "fig", "apple"):MaxBy(length)).toBe("apple")
		expect(HashSet.of("fig"):MaxBy(length)).toBe("fig")
	end)

	it("should compare the results with the ordering that is given", function()
		expect(HashSet.of("pear", "fig", "apple"):MaxBy(length, Ordering.natural():Reverse())).toBe("fig")
	end)

	it("should return the element that was added first when several give the largest result", function()
		expect(HashSet.of("fig", "pear", "bear"):MaxBy(length)).toBe("pear")
		expect(HashSet.of("fig", "bear", "pear"):MaxBy(length)).toBe("bear")
	end)

	it("should read a comparison that gives NaN as a tie", function()
		local lightestFirst = Ordering.new(difference)

		expect(HashSet.of(3, 1, 2):MaxBy(double, Ordering.new(incomparable))).toBe(3)
		expect(HashSet.of("feather", "rock", "anvil"):MaxBy(weigh, lightestFirst)).toBe("rock")
		expect(HashSet.of("feather", "anvil", "rock"):MaxBy(weigh, lightestFirst)).toBe("anvil")
		expect(HashSet.of("rock", "feather", "anvil"):MaxBy(weigh, lightestFirst:Reverse())).toBe("feather")
	end)

	it("should call f once for each element", function()
		local seen: { string } = {}
		HashSet.of("pear", "fig", "apple"):MaxBy(function(word: string)
			table.insert(seen, word)
			return #word
		end)

		expect(seen).toEqual({ "pear", "fig", "apple" })
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():MaxBy(length)
		end).toThrow("[HashSet.MaxBy] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashSet.of("a"):MaxBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashSet.empty():MaxBy(nil :: any)
		end).toThrow("Bad f")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			HashSet.of("a"):MaxBy(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			HashSet.empty():MaxBy(length, {} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("HashSet:Head()", function()
	it("should return the element that was added first", function()
		expect(HashSet.of("c", "a", "b"):Head()).toBe("c")
		expect(HashSet.of("c", "a", "b"):Excl("c"):Head()).toBe("a")
		expect(HashSet.of("c"):Incl("d"):Head()).toBe("c")
	end)

	it("should return the only element of a set of one", function()
		expect(HashSet.of("a"):Head()).toBe("a")
	end)

	it("should return false when that is the first element", function()
		expect(setOf(false, 1):Head()).toBe(false)
		expect(setOf(false):Head()).toBe(false)
	end)

	it("should error for the empty set", function()
		expect(function()
			HashSet.empty():Head()
		end).toThrow("[HashSet.Head] - head of empty HashSet")
	end)
end)

describe("HashSet:HeadOption()", function()
	it("should return a Some holding the element that was added first", function()
		expect((HashSet.of("c", "a", "b"):HeadOption() :: any) == Option.some("c")).toBe(true)
		expect((HashSet.of("a"):HeadOption() :: any) == Option.some("a")).toBe(true)
	end)

	it("should return a Some holding false when that is the first element", function()
		local head = setOf(false, 1):HeadOption()

		expect(head:IsDefined()).toBe(true)
		expect(head:Get()).toBe(false)
	end)

	it("should return None for the empty set", function()
		expect(HashSet.empty():HeadOption():IsEmpty()).toBe(true)
	end)
end)

describe("HashSet:MkString(startOrSeparator, separator, finish)", function()
	it("should join the elements with nothing between them without arguments", function()
		expect(HashSet.of(1, 2, 3):MkString()).toBe("123")
		expect(HashSet.empty():MkString()).toBe("")
	end)

	it("should use one argument as the separator", function()
		expect(HashSet.of(1, 2, 3):MkString(", ")).toBe("1, 2, 3")
		expect(HashSet.of(1):MkString(", ")).toBe("1")
		expect(HashSet.empty():MkString(", ")).toBe("")
	end)

	it("should use three arguments as the start, the separator and the end", function()
		expect(HashSet.of(1, 2, 3):MkString("[", ", ", "]")).toBe("[1, 2, 3]")
		expect(HashSet.empty():MkString("[", ", ", "]")).toBe("[]")
	end)

	it("should use an empty string for an argument that is left out of the three", function()
		local set = HashSet.of(1, 2, 3)

		expect(set:MkString("[", ", ")).toBe("[1, 2, 3")
		expect(set:MkString(nil, ", ")).toBe("1, 2, 3")
		expect(set:MkString(nil, nil, "]")).toBe("123]")
		expect(set:MkString("[", nil, "]")).toBe("[123]")
		expect(set:MkString(nil, ", ", "]")).toBe("1, 2, 3]")
	end)

	it("should show the elements in the order in which they were added", function()
		expect(HashSet.of("c", "a", "b"):MkString("-")).toBe("c-a-b")
	end)

	it("should show a tuple in parentheses and other values as tostring does", function()
		expect(setOf(pairOf(1, 2), Option.some(3), false, "text"):MkString("; ")).toBe("(1, 2); Some(3); false; text")
	end)

	it("should show a tuple inside a tuple in parentheses too", function()
		expect(HashSet.of(Tuple.new(1, Tuple.new(2, 3))):MkString()).toBe("(1, (2, 3))")
		expect(setOf(Tuple.new(Tuple.new(1, 2), 3), 4):MkString("<", " | ", ">")).toBe("<((1, 2), 3) | 4>")
	end)

	it("should reject arguments that are not strings", function()
		expect(function()
			HashSet.of(1):MkString(5 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			HashSet.of(1):MkString("[", 5 :: any)
		end).toThrow("Bad separator")
		expect(function()
			HashSet.of(1):MkString("[", ", ", 5 :: any)
		end).toThrow("Bad finish")
		expect(function()
			HashSet.empty():MkString(nil, nil, 5 :: any)
		end).toThrow("Bad finish")
	end)
end)

describe("HashSet:ToArray()", function()
	it("should return the elements in the order in which they were added", function()
		expect(HashSet.of(3, 1, 2):ToArray()).toEqual({ 3, 1, 2 })
		expect(HashSet.empty():ToArray()).toEqual({})
	end)

	it("should return a new array each time", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:ToArray(), set:ToArray())).toBe(false)
		expect(rawequal(HashSet.empty():ToArray(), HashSet.empty():ToArray())).toBe(false)
	end)

	it("should return an array that can be changed without changing the set", function()
		local set = HashSet.of(1, 2)
		local array = set:ToArray()

		expect(table.isfrozen(array)).toBe(false)

		array[1] = 9
		table.insert(array, 3)

		expect(set:ToArray()).toEqual({ 1, 2 })
		expect(set:Contains(9)).toBe(false)
		expect(set:Contains(3)).toBe(false)
		expect(set:Size()).toBe(2)
	end)
end)

describe("HashSet:To(factory)", function()
	it("should hand itself to the factory and return what the factory returns", function()
		local set = HashSet.of(1, 2)
		local received
		local result = set:To({
			from = function(source: any)
				received = source
				return "built"
			end,
		})

		expect(result).toBe("built")
		expect(rawequal(received, set)).toBe(true)
	end)

	it("should return the set itself for its own class", function()
		local set = HashSet.of(1, 2)

		expect(rawequal(set:To(HashSet), set)).toBe(true)
	end)

	it("should return exactly one value when the factory returns several or none", function()
		local set = HashSet.of(1, 2)
		local several = {
			from = function(_source: any): (string, string)
				return "built", "extra"
			end,
		}
		local none = {
			from = function(_source: any) end,
		}

		expect(countResults(set:To(several :: any))).toBe(1)
		expect(set:To(several :: any)).toBe("built")
		expect(countResults(set:To(none :: any))).toBe(1)
		expect(set:To(none :: any)).toBeNil()
	end)

	it("should reject a factory without a from function", function()
		expect(function()
			HashSet.of(1):To({} :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashSet.of(1):To({ from = 5 } :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashSet.of(1):To(nil :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashSet.of(1):To(5 :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("HashSet equality", function()
	it("should be equal to a set of the same elements", function()
		expect(HashSet.of(1, 2, 3) == HashSet.of(1, 2, 3)).toBe(true)
		expect(HashSet.of("a") == HashSet.from({ "a", "a" })).toBe(true)
		expect(HashSet.of(1, 2, 3) ~= HashSet.of(1, 2, 3)).toBe(false)
	end)

	it("should ignore the order of the elements", function()
		expect(HashSet.of(1, 2, 3) == HashSet.of(3, 1, 2)).toBe(true)
		expect(HashSet.of(1, 2, 3):Excl(1):Incl(1) == HashSet.of(1, 2, 3)).toBe(true)
	end)

	it("should not be equal to a set of another size", function()
		expect(HashSet.of(1, 2) == HashSet.of(1, 2, 3)).toBe(false)
		expect(HashSet.of(1, 2, 3) == HashSet.of(1, 2)).toBe(false)
		expect(HashSet.of(1) == HashSet.empty()).toBe(false)
		expect(HashSet.empty() == HashSet.of(1)).toBe(false)
	end)

	it("should not be equal to a set of the same size that holds another element", function()
		expect(HashSet.of(1, 2, 3) == HashSet.of(1, 2, 4)).toBe(false)
		expect(HashSet.of(1, 2, 4) == HashSet.of(1, 2, 3)).toBe(false)
		expect(HashSet.of(1, 2, 3) ~= HashSet.of(1, 2, 4)).toBe(true)
	end)

	it("should compare the sizes before any element", function()
		local counted, comparisons = newCounted()
		local small = HashSet.of(counted("a"))
		local large = HashSet.of(counted("a"), counted("b"))
		local before = comparisons()

		expect(small == large).toBe(false)
		expect(large == small).toBe(false)
		expect(comparisons()).toBe(before)
	end)

	it("should be equal to itself without comparing any element", function()
		local counted, comparisons = newCounted()
		local set = HashSet.of(counted("a"), counted("b"))
		local before = comparisons()

		expect(set == set).toBe(true)
		expect(comparisons()).toBe(before)
	end)

	it("should compare value objects by value", function()
		expect(HashSet.of(pairOf(1, 2), pairOf(3, 4)) == HashSet.of(pairOf(3, 4), pairOf(1, 2))).toBe(true)
		expect(HashSet.of(pairOf(1, 2)) == HashSet.of(pairOf(2, 1))).toBe(false)
		expect(HashSet.of(Option.some(1)) == HashSet.of(Option.some(1))).toBe(true)
		expect(HashSet.of(Point.new(1, 2)) == HashSet.of(Point.new(1, 2))).toBe(true)
		expect(HashSet.of(Point.new(1, 2)) == HashSet.of(Point.new(1, 3))).toBe(false)
	end)

	it("should compare sets that hold sets", function()
		expect(HashSet.of(HashSet.of(1, 2), HashSet.of(3)) == HashSet.of(HashSet.of(3), HashSet.of(2, 1))).toBe(true)
		expect(HashSet.of(HashSet.of(1, 2)) == HashSet.of(HashSet.of(1, 3))).toBe(false)
	end)

	it("should tell tables apart by identity", function()
		local held = {}

		expect(HashSet.of(held) == HashSet.of(held)).toBe(true)
		expect(HashSet.of(held) == HashSet.of({})).toBe(false)
	end)

	it("should be equal to itself when an element holds NaN, and to a set of that same element", function()
		local option = Option.some(NAN)
		local set = HashSet.of(option)

		expect(set == set).toBe(true)
		expect(set == HashSet.of(option)).toBe(true)
		expect(set == HashSet.of(Option.some(NAN))).toBe(false)
		expect(HashSet.of(set) == HashSet.of(set)).toBe(true)
	end)

	it("should be equal to itself, and empty sets to each other", function()
		local set = HashSet.of(1, 2)

		expect(set == set).toBe(true)
		expect(HashSet.empty() == HashSet.empty()).toBe(true)
		expect(HashSet.of() == HashSet.from({})).toBe(true)
		expect(HashSet.of(1):Excl(1) == HashSet.empty()).toBe(true)
	end)

	it("should not be equal to a value of another kind", function()
		local set: any = HashSet.of(1, 2)
		local empty: any = HashSet.empty()
		local array = { 1, 2 }

		expect(set == array).toBe(false)
		expect(set == 1).toBe(false)
		expect(set == "HashSet(1, 2)").toBe(false)
		expect(set == nil).toBe(false)
		expect(set == Option.some(1)).toBe(false)
		expect(set == Tuple.new(1, 2)).toBe(false)
		expect(empty == Option.none()).toBe(false)
	end)

	it("should not be equal to another collection that holds the same elements", function()
		local Lookalike = {}
		Lookalike.__index = Lookalike
		Lookalike.ToArray = Bag.ToArray
		Lookalike.Size = Bag.Size
		Lookalike.__eq = function(_first: any, _second: any): boolean
			return true
		end
		local lookalike: any = setmetatable({ _items = { 1, 2 } }, Lookalike)
		local set: any = HashSet.of(1, 2)
		local equals = (HashSet :: any).__eq

		expect(set == lookalike).toBe(false)
		expect(lookalike == set).toBe(false)
		expect(set == bagOf(1, 2)).toBe(false)
		expect(equals(set, lookalike)).toBe(false)
		expect(equals(set, bagOf(1, 2))).toBe(false)
		expect(set == HashSet.from(lookalike)).toBe(true)
	end)

	it("should not error when the metamethod is called with a value of another kind", function()
		local set = HashSet.of(1, 2)
		local equals = (HashSet :: any).__eq

		expect(equals(set, 5)).toBe(false)
		expect(equals(set, nil)).toBe(false)
		expect(equals(set, "text")).toBe(false)
		expect(equals(set, { 1, 2 })).toBe(false)
		expect(equals(set, Option.some(1))).toBe(false)
		expect(equals(set, HashSet.of(2, 1))).toBe(true)
	end)
end)

describe("tostring(set)", function()
	it("should read like Scala", function()
		expect(tostring(HashSet.of(1, 2, 3))).toBe("HashSet(1, 2, 3)")
		expect(tostring(HashSet.of("b", "a"))).toBe("HashSet(b, a)")
		expect(tostring(HashSet.of(1))).toBe("HashSet(1)")
		expect(tostring(HashSet.empty())).toBe("HashSet()")
	end)

	it("should show the elements in the order in which they were added", function()
		expect(tostring(HashSet.of(3, 1, 2):Excl(3):Incl(3))).toBe("HashSet(1, 2, 3)")
	end)

	it("should show a tuple in parentheses and other values as tostring does", function()
		expect(tostring(HashSet.of(pairOf(1, 2), pairOf(3, 4)))).toBe("HashSet((1, 2), (3, 4))")
		expect(tostring(setOf(Option.some(1), Option.none(), false))).toBe("HashSet(Some(1), None, false)")
		expect(tostring(HashSet.of(HashSet.of(1, 2), HashSet.empty()))).toBe("HashSet(HashSet(1, 2), HashSet())")
		expect(tostring(HashSet.of(Point.new(1, 2)))).toBe("HashSet(Point(1, 2))")
	end)

	it("should show a tuple inside a tuple in parentheses too", function()
		expect(tostring(HashSet.of(Tuple.new(1, Tuple.new(2, 3))))).toBe("HashSet((1, (2, 3)))")
		expect(tostring(setOf(Tuple.new(Tuple.new(1, 2), 3), Option.some(pairOf(4, 5))))).toBe(
			"HashSet(((1, 2), 3), Some((4, 5)))"
		)
	end)
end)

describe("iterating a set", function()
	it("should yield every element once, in the order in which they were added", function()
		local seen: { string } = {}
		for element in HashSet.of("c", "a", "b", "a") do
			table.insert(seen, element)
		end

		expect(seen).toEqual({ "c", "a", "b" })
	end)

	it("should yield one value for each step", function()
		local seconds: { any } = {}
		for _, second in HashSet.of("a", "b") :: any do
			table.insert(seconds, second == nil)
		end

		local iterator = (HashSet :: any).__iter(HashSet.of("a"))

		expect(seconds).toEqual({ true, true })
		expect(select("#", iterator())).toBe(1)
		expect(select("#", iterator())).toBe(1)
	end)

	it("should go on past an element that is false", function()
		local seen: { any } = {}
		for element in setOf(false, 1, false, 2) do
			table.insert(seen, element)
		end

		expect(seen).toEqual({ false, 1, 2 } :: { any })
	end)

	it("should not visit the empty set", function()
		local visits = 0
		for _ in HashSet.empty() do
			visits += 1
		end

		expect(visits).toBe(0)
	end)

	it("should start again from the first element for every loop", function()
		local set = HashSet.of(1, 2)
		local seen: { number } = {}
		for outer in set do
			for inner in set do
				table.insert(seen, outer * 10 + inner)
			end
		end

		expect(seen).toEqual({ 11, 12, 21, 22 })
	end)
end)

describe("HashSet in a For comprehension", function()
	it("should run a generator with a guard, a definition and a yield", function()
		local numbers = HashSet.of(5, 4, 3, 2, 1)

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

		expect(HashSet.isHashSet(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 55, 33, 11 })
		expect(result == byHand).toBe(true)
	end)

	it("should run two generators with a guard as a FlatMap around a WithFilter and a Map", function()
		local xs = HashSet.of(1, 2, 3)
		local ys = HashSet.of(2, 3)

		local result = For.new()
			:Bind(xs)
			:Bind(ys)
			:If(function(x: number, y: number)
				return x < y
			end)
			:Yield(function(x: number, y: number)
				return x + y
			end)

		local byHand = xs:FlatMap(function(x: number)
			return ys:WithFilter(function(y: number)
				return x < y
			end):Map(function(y: number)
				return x + y
			end)
		end)

		expect(result:ToArray()).toEqual({ 3, 4, 5 })
		expect(result == byHand).toBe(true)
	end)

	it("should let a generator depend on the one before it", function()
		local result = For.new()
			:Bind(HashSet.of(1, 2))
			:Bind(function(x: number)
				return HashSet.of(x, x * 10)
			end)
			:Yield(function(_x: number, y: number)
				return y
			end)

		expect(result:ToArray()).toEqual({ 1, 10, 2, 20 })
	end)

	it("should hold results that are equal once, as Map and FlatMap do", function()
		local result = For.new():Bind(HashSet.of(1, 2, 3)):Bind(HashSet.of(10, 20)):Yield(function(x: number, y: number)
			return (x + y) % 3
		end)

		expect(result:ToArray()).toEqual({ 2, 0, 1 })
	end)

	it("should take the elements of an option that a later generator returns", function()
		local result = For.new()
			:Bind(HashSet.of(1, 2, 3, 4))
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
			:Bind(HashSet.of("a", "b"))
			:Bind(HashSet.of(1, 2))
			:If(function(letter: string, number: number)
				return not (letter == "b" and number == 1)
			end)
			:ForEach(function(letter: string, number: number)
				table.insert(seen, letter .. tostring(number))
			end)

		expect(seen).toEqual({ "a1", "a2", "b2" })
	end)

	it("should be empty when a generator is empty", function()
		local calls = 0
		local result = For.new():Bind(HashSet.of(1, 2)):Bind(HashSet.empty()):Yield(function(x: number, _y: number)
			calls += 1
			return x
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)
end)

describe("HashSet compared with ScalaArrayOps", function()
	it("should agree with the array operations on the distinct elements of random arrays", function()
		local random = newRandom(20261203)
		local byText = Ordering.by(function(value: any): string
			return tostring(value)
		end)
		local function compareText(a: any, b: any): number
			return byText:Compare(a, b)
		end
		local function passes(value: any): boolean
			return #tostring(value) % 2 == 1
		end
		local function initial(value: any): string
			return string.sub(tostring(value), 1, 1)
		end
		local function expand(value: any): { any }
			return { value, initial(value) }
		end
		local function join(text: string, value: any): string
			return text .. "|" .. tostring(value)
		end
		local echo = PartialFunction.new(passes, function(value: any): string
			return "<" .. tostring(value) .. ">"
		end)
		local mismatches: { string } = {}
		local function check(round: number, operation: string, agrees: boolean)
			if not agrees then
				table.insert(mismatches, string.format("%s in round %d", operation, round))
			end
		end

		for round = 1, 200 do
			local a = randomArray(random)
			local b = randomArray(random)
			local probe = pick(random)
			local distinctA = ScalaArrayOps.distinct(a)
			local distinctB = ScalaArrayOps.distinct(b)
			local union = ScalaArrayOps.distinct(ScalaArrayOps.concat(a, b))
			local set = HashSet.from(a)
			local other = HashSet.from(b)
			local passing, failing = set:Partition(passes)
			local expectedPassing, expectedFailing = ScalaArrayOps.partition(distinctA, passes)
			local function inB(value: any): boolean
				return ScalaArrayOps.contains(b, value)
			end
			local function isNotProbe(value: any): boolean
				return not (value == probe)
			end

			check(round, "from", sameObjects(set:ToArray(), distinctA))
			check(round, "of", sameObjects(HashSet.of(table.unpack(a)):ToArray(), distinctA))
			check(round, "Size", set:Size() == #distinctA and #set == #distinctA)
			check(round, "Contains", set:Contains(probe) == ScalaArrayOps.contains(distinctA, probe))
			check(
				round,
				"Incl",
				sameObjects(set:Incl(probe):ToArray(), ScalaArrayOps.distinct(ScalaArrayOps.appended(a, probe)))
			)
			check(round, "Excl", sameObjects(set:Excl(probe):ToArray(), ScalaArrayOps.filter(distinctA, isNotProbe)))
			check(round, "Filter", sameObjects(set:Filter(passes):ToArray(), ScalaArrayOps.filter(distinctA, passes)))
			check(
				round,
				"FilterNot",
				sameObjects(set:FilterNot(passes):ToArray(), ScalaArrayOps.filterNot(distinctA, passes))
			)
			check(round, "Partition", sameObjects(passing:ToArray(), expectedPassing))
			check(round, "Partition", sameObjects(failing:ToArray(), expectedFailing))
			check(
				round,
				"Map",
				sameObjects(set:Map(initial):ToArray(), ScalaArrayOps.distinct(ScalaArrayOps.map(distinctA, initial)))
			)
			check(
				round,
				"FlatMap",
				sameObjects(
					set:FlatMap(expand):ToArray(),
					ScalaArrayOps.distinct(ScalaArrayOps.flatMap(distinctA, expand))
				)
			)
			check(
				round,
				"Collect",
				sameObjects(set:Collect(echo):ToArray(), ScalaArrayOps.distinct(ScalaArrayOps.collect(distinctA, echo)))
			)
			check(round, "Diff", sameObjects(set:Diff(b):ToArray(), ScalaArrayOps.diff(distinctA, b)))
			check(round, "Diff", sameObjects(set:Diff(other):ToArray(), ScalaArrayOps.diff(distinctA, b)))
			check(round, "Intersect", sameObjects(set:Intersect(b):ToArray(), ScalaArrayOps.intersect(distinctA, b)))
			check(
				round,
				"Intersect",
				sameObjects(set:Intersect(other):ToArray(), ScalaArrayOps.intersect(distinctA, b))
			)
			check(round, "Union", sameObjects(set:Union(b):ToArray(), union))
			check(round, "Union", sameObjects(set:Union(other):ToArray(), union))
			check(round, "Count", set:Count(passes) == ScalaArrayOps.count(distinctA, passes))
			check(round, "Exists", set:Exists(passes) == ScalaArrayOps.exists(distinctA, passes))
			check(round, "ForAll", set:ForAll(passes) == ScalaArrayOps.forAll(distinctA, passes))
			check(round, "Find", rawequal(set:Find(passes):OrNil(), ScalaArrayOps.find(distinctA, passes)))
			check(round, "FoldLeft", set:FoldLeft("", join) == ScalaArrayOps.foldLeft(distinctA, "", join))
			check(round, "MkString", set:MkString(", ") == ScalaArrayOps.mkString(distinctA, ", "))
			check(round, "MkString", set:MkString("<", ";", ">") == ScalaArrayOps.mkString(distinctA, ";", "<", ">"))
			check(round, "SubsetOf", set:SubsetOf(other) == ScalaArrayOps.forAll(distinctA, inB))
			check(round, "equality", set == HashSet.from(ScalaArrayOps.reverse(a)))
			check(
				round,
				"equality",
				(set == other) == (#distinctA == #distinctB and ScalaArrayOps.forAll(distinctA, inB))
			)
			if #distinctA > 0 then
				check(round, "Min", rawequal(set:Min(byText), ScalaArrayOps.min(distinctA, compareText)))
				check(round, "Max", rawequal(set:Max(byText), ScalaArrayOps.max(distinctA, compareText)))
				check(round, "Head", rawequal(set:Head(), distinctA[1]))
			else
				check(round, "MinOption", set:MinOption(byText):IsEmpty() and rawequal(set, HashSet.empty()))
			end
		end

		expect(table.concat(mismatches, ", ")).toBe("")
	end)
end)
