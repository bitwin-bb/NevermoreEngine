--!strict
--[[
	@class HashMap.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local Jest = require("Jest")
local Option = require("Option")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0

local Point = CaseClass.define("Point", { "x", "y" })

local function mapOf(...: any): HashMap.HashMap<any, any>
	return HashMap.of(...)
end

local function pairOf(first: any, second: any): any
	return Tuple.new(first, second)
end

local function isSome(option: any, value: any): boolean
	return Option.isOption(option) and option == Option.some(value)
end

local function isBig(_key: any, value: number): boolean
	return value > 10
end

local function sameEntry(key: any, value: any): (any, any)
	return key, value
end

local function countResults(...: any): number
	return select("#", ...)
end

local function expectEntries(map: any, expected: { { any } })
	local keys: { any }, values: { any } = {}, {}
	for position, entry in expected do
		keys[position] = entry[1]
		values[position] = entry[2]
	end

	expect(map:Size()).toBe(#expected)
	expect(map:Keys()).toEqual(keys)
	expect(map:Values()).toEqual(values)
	for _, entry in expected do
		expect(map:Contains(entry[1])).toBe(true)
		expect(map:Apply(entry[1])).toBe(entry[2])
	end
end

local function numbered(count: number): { any }
	local entries = table.create(count)
	for index = 1, count do
		entries[index] = Tuple.new(index, index * 2)
	end

	return entries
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

local function alwaysEqual(_first: any, _second: any): boolean
	return true
end

local function hiddenEqual(): any
	return setmetatable({}, { __eq = alwaysEqual, __metatable = {} })
end

local function visibleEqual(): any
	return setmetatable({}, { __eq = alwaysEqual })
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

local function countedMap(count: number): (any, () -> number, (name: string) -> any)
	local counted, comparisons = newCounted()
	local entries = table.create(count)
	for index = 1, count do
		entries[index] = Tuple.new(counted(tostring(index)), index)
	end

	return HashMap.from(entries), comparisons, counted
end

describe("HashMap.of(...)", function()
	it("should hold the entries in the order in which they are given", function()
		expectEntries(HashMap.of("c", 3, "a", 1, "b", 2), { { "c", 3 }, { "a", 1 }, { "b", 2 } })
	end)

	it("should hold a key that is given more than once at the position of the first, with the last value", function()
		expectEntries(HashMap.of("a", 1, "b", 2, "a", 3), { { "a", 3 }, { "b", 2 } })
		expectEntries(HashMap.of("a", 1, "a", 2, "b", 5, "a", 3, "b", 6), { { "a", 3 }, { "b", 6 } })
	end)

	it("should keep keys apart that have the same value", function()
		expectEntries(HashMap.of("a", 1, "b", 1), { { "a", 1 }, { "b", 1 } })
	end)

	it("should return the empty map without arguments", function()
		local map = HashMap.of()

		expect(map:IsEmpty()).toBe(true)
		expect(rawequal(map, HashMap.empty())).toBe(true)
	end)

	it("should hold false as a key and as a value", function()
		local map = mapOf(false, 1, "x", false)

		expectEntries(map, { { false, 1 }, { "x", false } })
		expect(isSome(map:Get(false), 1)).toBe(true)
		expect(isSome(map:Get("x"), false)).toBe(true)
	end)

	it("should replace a value by false and false by a value", function()
		expectEntries(mapOf("a", 1, "a", false), { { "a", false } })
		expectEntries(mapOf("a", false, "a", 1), { { "a", 1 } })
	end)

	it("should hold keys that are equal value objects once, and keep the first of them", function()
		local first = pairOf(1, 2)
		local map = mapOf(first, "a", pairOf(2, 1), "b", pairOf(1, 2), "c")

		expect(map:Size()).toBe(2)
		expect(rawequal(map:Keys()[1], first)).toBe(true)
		expect(map:Keys()[2] == pairOf(2, 1)).toBe(true)
		expect(map:Values()).toEqual({ "c", "b" })
		expect(map:Apply(pairOf(1, 2))).toBe("c")
	end)

	it("should hold 0 and -0 as one key", function()
		local map = HashMap.of(0, "a", -0, "b")

		expect(map:Size()).toBe(1)
		expect(map:Apply(0)).toBe("b")
		expect(map:Apply(-0)).toBe("b")
	end)

	it("should tell tables that are keys apart by identity", function()
		local first = {}
		local second = {}
		local map = mapOf(first, 1, second, 2, first, 3)

		expect(map:Size()).toBe(2)
		expect(map:Apply(first)).toBe(3)
		expect(map:Apply(second)).toBe(2)
		expect(map:Contains({})).toBe(false)
	end)

	it("should tell a number apart from the string that reads the same", function()
		expectEntries(mapOf(1, "number", "1", "string"), { { 1, "number" }, { "1", "string" } })
	end)

	it("should hold NaN as a value", function()
		local map = mapOf("a", NAN)
		local value = map:Apply("a")

		expect(map:Size()).toBe(1)
		expect(value ~= value).toBe(true)
	end)

	it("should reject an odd number of arguments", function()
		expect(function()
			HashMap.of("a", 1, "b")
		end).toThrow("[HashMap.of] - expected an even number of arguments, got 3")
		expect(function()
			HashMap.of("a")
		end).toThrow("[HashMap.of] - expected an even number of arguments, got 1")
		expect(function()
			HashMap.of("a", 1, nil)
		end).toThrow("[HashMap.of] - expected an even number of arguments, got 3")
	end)

	it("should reject nil as a key", function()
		expect(function()
			HashMap.of(nil, 1)
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.of("a", 1, nil, 2)
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.of(nil, nil)
		end).toThrow("nil cannot be a key")
	end)

	it("should reject NaN as a key", function()
		expect(function()
			HashMap.of(NAN, 1)
		end).toThrow("NaN cannot be a key")
		expect(function()
			HashMap.of("a", 1, NAN, 2)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject a key that is a value object that is not equal to itself", function()
		expect(function()
			HashMap.of(Tuple.new(NAN), 1)
		end).toThrow("NaN cannot be a key")
	end)

	it("should accept an option that holds NaN and find it by identity", function()
		local option = Option.some(NAN)

		expect(isSome(HashMap.of(option, 1):Get(option), 1)).toBe(true)
		expect(HashMap.of(option, 1):Contains(option)).toBe(true)
		expect(HashMap.of(option, 1, Option.some(NAN), 2):Size()).toBe(2)
	end)

	it("should reject nil as a value", function()
		expect(function()
			HashMap.of("a", nil)
		end).toThrow("nil cannot be a value")
		expect(function()
			HashMap.of("a", 1, "b", nil)
		end).toThrow("nil cannot be a value")
	end)

	it("should be immutable", function()
		local map: any = HashMap.of("a", 1)

		expect(table.isfrozen(map)).toBe(true)
		expect(table.isfrozen(map._keys)).toBe(true)
		expect(table.isfrozen(map._values)).toBe(true)
		expect(function()
			map._keys = {}
		end).toThrow()
		expect(function()
			map._values[1] = 2
		end).toThrow()
	end)
end)

describe("HashMap.empty()", function()
	it("should hold nothing", function()
		local map = HashMap.empty()

		expect(map:IsEmpty()).toBe(true)
		expect(map:NonEmpty()).toBe(false)
		expect(map:Size()).toBe(0)
		expect(map:Keys()).toEqual({})
		expect(map:Values()).toEqual({})
		expect(map:ToArray()).toEqual({})
	end)

	it("should always return the same object", function()
		expect(rawequal(HashMap.empty(), HashMap.empty())).toBe(true)
	end)

	it("should be immutable", function()
		local map: any = HashMap.empty()

		expect(table.isfrozen(map)).toBe(true)
		expect(table.isfrozen(map._keys)).toBe(true)
		expect(table.isfrozen(map._values)).toBe(true)
	end)

	it("should be the object that every method returns for a map without entries", function()
		local empty = HashMap.empty()
		local map = HashMap.of("a", 1, "b", 3)
		local big, small = map:Partition(isBig)
		local _, none = HashMap.of("a", 50):Partition(isBig)

		expect(rawequal(HashMap.of(), empty)).toBe(true)
		expect(rawequal(HashMap.from({}), empty)).toBe(true)
		expect(rawequal(HashMap.from(Option.none()), empty)).toBe(true)
		expect(rawequal(HashMap.fromTable({}), empty)).toBe(true)
		expect(rawequal(HashMap.of("a", 1):Removed("a"), empty)).toBe(true)
		expect(rawequal(HashMap.of("a", 1):UpdatedWith("a", Option.none), empty)).toBe(true)
		expect(rawequal(map:RemovedAll({ "b", "a" }), empty)).toBe(true)
		expect(rawequal(map:Filter(isBig), empty)).toBe(true)
		expect(rawequal(HashMap.of("a", 50):FilterNot(isBig), empty)).toBe(true)
		expect(rawequal(big, empty)).toBe(true)
		expect(rawequal(small, map)).toBe(true)
		expect(rawequal(none, empty)).toBe(true)
		expect(rawequal(empty:Map(sameEntry), empty)).toBe(true)
		expect(rawequal(empty:MapValues(tostring), empty)).toBe(true)
		expect(rawequal(empty:Transform(sameEntry), empty)).toBe(true)
		expect(rawequal(empty:Concat({}), empty)).toBe(true)
		expect(rawequal(
			map:FlatMap(function(_key: string, _value: number)
				return {}
			end),
			empty
		)).toBe(true)
	end)

	it("should stay empty when maps are built from it", function()
		local built = HashMap.empty():Updated("a", 1):Concat({ pairOf("b", 2) })

		expectEntries(built, { { "a", 1 }, { "b", 2 } })
		expect(HashMap.empty():Size()).toBe(0)
		expect(HashMap.empty():Contains("a")).toBe(false)
		expect(HashMap.empty():Contains("b")).toBe(false)
	end)
end)

describe("HashMap.from(source)", function()
	it("should hold the entries of an array of tuples in order", function()
		expectEntries(HashMap.from({ pairOf("c", 3), pairOf("a", 1), pairOf("b", 2) }), {
			{ "c", 3 },
			{ "a", 1 },
			{ "b", 2 },
		})
	end)

	it("should hold a key that occurs more than once at the position of the first, with the last value", function()
		expectEntries(
			HashMap.from({ pairOf("a", 1), pairOf("b", 2), pairOf("a", 3), pairOf("b", 4), pairOf("a", 5) }),
			{
				{ "a", 5 },
				{ "b", 4 },
			}
		)
	end)

	it("should return the empty map for an empty array", function()
		expect(rawequal(HashMap.from({}), HashMap.empty())).toBe(true)
	end)

	it("should return a map as it is", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(HashMap.from(map), map)).toBe(true)
		expect(rawequal(HashMap.from(HashMap.empty()), HashMap.empty())).toBe(true)
	end)

	it("should not hand back a value that only has the methods of a map", function()
		local lookAlike = setmetatable({}, { __index = HashMap })

		expect(function()
			HashMap.from(HashMap)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.from(lookAlike)
		end).toThrow("expected an array or a collection")
	end)

	it("should hold the entry of an option that holds a tuple", function()
		expectEntries(HashMap.from(Option.some(pairOf("a", 1))), { { "a", 1 } })
		expect(HashMap.from(Option.none()):IsEmpty()).toBe(true)
	end)

	it("should hold the entries of any collection of tuples", function()
		expectEntries(HashMap.from(bagOf(pairOf("b", 2), pairOf("a", 1), pairOf("b", 3))), { { "b", 3 }, { "a", 1 } })
		expectEntries(HashMap.from(HashSet.of(pairOf("a", 1), pairOf("b", 2))), { { "a", 1 }, { "b", 2 } })
	end)

	it("should hold false as a key and as a value", function()
		expectEntries(HashMap.from({ pairOf(false, 1), pairOf("x", false) }), { { false, 1 }, { "x", false } })
	end)

	it("should hold keys that are equal value objects once", function()
		local map = HashMap.from({ pairOf(pairOf(1, 2), "a"), pairOf(Option.some(1), "b"), pairOf(pairOf(1, 2), "c") })

		expect(map:Size()).toBe(2)
		expect(map:Apply(pairOf(1, 2))).toBe("c")
		expect(map:Apply(Option.some(1))).toBe("b")
		expect(map:Values()).toEqual({ "c", "b" })
	end)

	it("should not be changed by a later change to the array or to its tuples", function()
		local first = pairOf("a", 1)
		local array = { first, pairOf("b", 2) }
		local map = HashMap.from(array)
		first[1] = "z"
		first[2] = 99
		array[2] = pairOf("c", 3)
		table.insert(array, pairOf("d", 4))

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("z")).toBe(false)
		expect(map:Contains("c")).toBe(false)
		expect(map:Contains("d")).toBe(false)
	end)

	it("should not change the array or its tuples", function()
		local first = pairOf("a", 1)
		local array = { first, pairOf("a", 2) }
		HashMap.from(array)

		expect(#array).toBe(2)
		expect(rawequal(array[1], first)).toBe(true)
		expect(table.isfrozen(array)).toBe(false)
		expect(table.isfrozen(first)).toBe(false)
		expect(first[2]).toBe(1)
	end)

	it("should build a map of 20,000 entries", function()
		local map = HashMap.from(numbered(20000))

		expect(map:Size()).toBe(20000)
		expect(map:Apply(1)).toBe(2)
		expect(map:Apply(20000)).toBe(40000)
		expect(map:Contains(20001)).toBe(false)
		expect(map:Keys()[20000]).toBe(20000)
		expect(map:Values()[20000]).toBe(40000)
		expect(map:Filter(function(key: number, _value: number)
			return key % 2 == 0
		end):Size()).toBe(10000)
		expect(map:FoldLeft(0, function(total: number, _key: number, value: number)
			return total + value
		end)).toBe(400020000)
		expect(map == HashMap.from(numbered(20000))).toBe(true)
		expect(map:Removed(1):Updated(1, 0):Keys()[20000]).toBe(1)
	end)

	it("should reject an element that is not a tuple of two", function()
		expect(function()
			HashMap.from({ "a", "b" })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got a")
		expect(function()
			HashMap.from({ pairOf("a", 1), 5 } :: { any })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got 5")
		expect(function()
			HashMap.from({ Tuple.new(1) })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got (1)")
		expect(function()
			HashMap.from({ Tuple.new(1, 2, 3) })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got (1, 2, 3)")
		expect(function()
			HashMap.from({ Tuple.new() })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got ()")
		expect(function()
			HashMap.from({ Option.some(1) })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got Some(1)")
		expect(function()
			HashMap.from({ { "a", 1 } :: { any } })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got table")
	end)

	it("should reject a packed table of two values, which is not a tuple", function()
		expect(function()
			HashMap.from({ table.pack("a", 1) })
		end).toThrow("[HashMap.from] - expected a Tuple of 2, got table")
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { pairOf("a", 1) }
		holey[3] = pairOf("c", 3)

		expect(function()
			HashMap.from({ pairOf("a", 1), nil, pairOf("c", 3) } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashMap.from(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should read only the positions of an array that also has other keys", function()
		local array: any = { pairOf("a", 1) }
		array.name = "extra"

		expectEntries(HashMap.from(array), { { "a", 1 } })
	end)

	it("should reject a tuple that holds nil or NaN as the key", function()
		expect(function()
			HashMap.from({ Tuple.new(nil, 1) })
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.from({ pairOf("a", 1), Tuple.new(NAN, 1) })
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject a tuple that holds nil as the value", function()
		expect(function()
			HashMap.from({ Tuple.new("a", nil) })
		end).toThrow("nil cannot be a value")
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashMap.from(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.from("text")
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.from(nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.from({ a = 1 })
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.from(Tuple.new("a", 1))
		end).toThrow("expected an array or a collection, got table")
	end)

	it("should name HashMap.fromTable for a dictionary", function()
		expect(function()
			HashMap.from({ a = 1 })
		end).toThrow("[HashMap.from] - expected an array or a collection, got a dictionary: use HashMap.fromTable")
		expect(function()
			HashMap.from({ [pairOf(1, 2)] = "a" })
		end).toThrow("[HashMap.from] - expected an array or a collection, got a dictionary: use HashMap.fromTable")
	end)

	it("should not name HashMap.fromTable for a table with a metatable", function()
		local ok, message = pcall(HashMap.from, Tuple.new("a", 1))

		expect(ok).toBe(false)
		expect(string.find(tostring(message), "fromTable", 1, true)).toBe(nil)
	end)

	it("should reject a table whose first position is empty without naming HashMap.fromTable", function()
		local sparse: { any } = {}
		sparse[2] = pairOf("b", 2)
		local mixed: any = { name = "a" }
		mixed[3] = pairOf("c", 3)
		local ok, message = pcall(HashMap.from, sparse)

		expect(ok).toBe(false)
		expect(string.find(tostring(message), "fromTable", 1, true)).toBe(nil)
		expect(function()
			HashMap.from(sparse)
		end).toThrow("[HashMap.from] - expected an array or a collection, got table")
		expect(function()
			HashMap.from(mixed)
		end).toThrow("[HashMap.from] - expected an array or a collection, got table")
		expect(function()
			HashMap.of("a", 1):Concat(sparse)
		end).toThrow("expected an array or a collection")
	end)

	it("should name HashMap.fromTable for a dictionary whose number keys are not positions", function()
		expect(function()
			HashMap.from({ [0] = "zero", [1.5] = "half", [-1] = "minus" })
		end).toThrow("[HashMap.from] - expected an array or a collection, got a dictionary: use HashMap.fromTable")
	end)

	it("should reject a class table, which a call with a colon passes, without naming HashMap.fromTable", function()
		local ok, message = pcall(function()
			return (HashMap :: any):from({ pairOf("a", 1) })
		end)

		expect(ok).toBe(false)
		expect(string.find(tostring(message), "fromTable", 1, true)).toBe(nil)
		expect(function()
			(HashMap :: any):from({ pairOf("a", 1) })
		end).toThrow("[HashMap.from] - expected an array or a collection, got table")
		expect(function()
			HashMap.from(HashSet :: any)
		end).toThrow("[HashMap.from] - expected an array or a collection, got table")
	end)
end)

describe("HashMap.fromTable(dictionary)", function()
	it("should hold the entries of a dictionary", function()
		local map = HashMap.fromTable({ a = 1, b = 2, c = 3 })

		expect(map:Size()).toBe(3)
		expect(map:Apply("a")).toBe(1)
		expect(map:Apply("b")).toBe(2)
		expect(map:Apply("c")).toBe(3)
		expect(map:Contains("d")).toBe(false)
		expect(map == HashMap.of("c", 3, "b", 2, "a", 1)).toBe(true)
	end)

	it("should list every key with its own value", function()
		local dictionary = { a = 1, b = 2, c = 3, d = 4 }
		local map = HashMap.fromTable(dictionary)
		local keys = map:Keys()
		local values = map:Values()

		expect(#keys).toBe(4)
		for position, key in keys do
			expect(values[position]).toBe(dictionary[key])
		end
	end)

	it("should hold one entry in the only order there is", function()
		expectEntries(HashMap.fromTable({ apple = 3 }), { { "apple", 3 } })
	end)

	it("should return the empty map for an empty table", function()
		expect(rawequal(HashMap.fromTable({}), HashMap.empty())).toBe(true)
	end)

	it("should hold the positions of an array as its keys", function()
		local map = HashMap.fromTable({ "a", "b" })

		expect(map:Size()).toBe(2)
		expect(map:Apply(1)).toBe("a")
		expect(map:Apply(2)).toBe("b")
	end)

	it("should hold false as a value and as a key", function()
		local map = HashMap.fromTable({ a = false, [false] = 1 } :: { [any]: any })

		expect(map:Size()).toBe(2)
		expect(isSome(map:Get("a"), false)).toBe(true)
		expect(isSome(map:Get(false), 1)).toBe(true)
	end)

	it("should accept a frozen table", function()
		expectEntries(HashMap.fromTable(table.freeze({ a = 1 })), { { "a", 1 } })
	end)

	it("should not be changed by a later change to the dictionary", function()
		local dictionary = { a = 1 }
		local map = HashMap.fromTable(dictionary)
		dictionary.a = 9
		dictionary.b = 2

		expectEntries(map, { { "a", 1 } })
		expect(map:Contains("b")).toBe(false)
	end)

	it("should not change the dictionary", function()
		local dictionary = { a = 1, b = 2 }
		HashMap.fromTable(dictionary)

		expect(dictionary).toEqual({ a = 1, b = 2 })
		expect(table.isfrozen(dictionary)).toBe(false)
	end)

	it("should make one key of keys that are equal value objects", function()
		local map = HashMap.fromTable({ [pairOf(1, 2)] = "a", [pairOf(1, 2)] = "b", [pairOf(2, 1)] = "c" })
		local value = map:Apply(pairOf(1, 2))

		expect(map:Size()).toBe(2)
		expect(value == "a" or value == "b").toBe(true)
		expect(map:Apply(pairOf(2, 1))).toBe("c")
	end)

	it("should reject a key that is a value object that is not equal to itself", function()
		expect(function()
			HashMap.fromTable({ [Tuple.new(NAN)] = 1 })
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject what is not a plain table", function()
		expect(function()
			HashMap.fromTable(5 :: any)
		end).toThrow("Bad dictionary")
		expect(function()
			HashMap.fromTable(nil :: any)
		end).toThrow("Bad dictionary")
		expect(function()
			HashMap.fromTable("text" :: any)
		end).toThrow("Bad dictionary")
		expect(function()
			HashMap.fromTable(HashMap.of("a", 1) :: any)
		end).toThrow("Bad dictionary")
		expect(function()
			HashMap.fromTable(Tuple.new("a", 1) :: any)
		end).toThrow("Bad dictionary")
	end)
end)

describe("HashMap.isHashMap(value)", function()
	it("should accept maps", function()
		expect(HashMap.isHashMap(HashMap.of("a", 1))).toBe(true)
		expect(HashMap.isHashMap(HashMap.empty())).toBe(true)
	end)

	it("should reject other values", function()
		expect(HashMap.isHashMap(nil)).toBe(false)
		expect(HashMap.isHashMap(1)).toBe(false)
		expect(HashMap.isHashMap("HashMap")).toBe(false)
		expect(HashMap.isHashMap({})).toBe(false)
		expect(HashMap.isHashMap({ a = 1 })).toBe(false)
		expect(HashMap.isHashMap({ _keys = {}, _values = {}, _index = {} })).toBe(false)
		expect(HashMap.isHashMap(HashSet.of(pairOf("a", 1)))).toBe(false)
		expect(HashMap.isHashMap(Option.some(1))).toBe(false)
		expect(HashMap.isHashMap(Tuple.new("a", 1))).toBe(false)
	end)
end)

describe("HashMap:Get(key)", function()
	it("should return a Some holding the value of a key that the map holds", function()
		local map = HashMap.of("a", 1, "b", 2)

		expect(isSome(map:Get("a"), 1)).toBe(true)
		expect(isSome(map:Get("b"), 2)).toBe(true)
	end)

	it("should return None for a key that the map does not hold", function()
		local map = HashMap.of("a", 1)

		expect(map:Get("b"):IsEmpty()).toBe(true)
		expect(map:Get(""):IsEmpty()).toBe(true)
		expect(map:Get(1 :: any):IsEmpty()).toBe(true)
		expect(HashMap.empty():Get("a"):IsEmpty()).toBe(true)
	end)

	it("should return a Some holding false for a value that is false", function()
		local found = mapOf("a", false):Get("a")

		expect(found:IsDefined()).toBe(true)
		expect(found:Get()).toBe(false)
	end)

	it("should find the value of the key false", function()
		expect(isSome(mapOf(false, "no"):Get(false), "no")).toBe(true)
		expect(mapOf(true, "yes"):Get(false):IsEmpty()).toBe(true)
	end)

	it("should find a key that is a tuple by its values", function()
		local map = mapOf(pairOf(1, 2), "a", pairOf(3, 4), "b")

		expect(isSome(map:Get(pairOf(1, 2)), "a")).toBe(true)
		expect(isSome(map:Get(pairOf(3, 4)), "b")).toBe(true)
		expect(map:Get(pairOf(2, 1)):IsEmpty()).toBe(true)
		expect(map:Get(Tuple.new(1, 2, 3)):IsEmpty()).toBe(true)
	end)

	it("should find a key that is an option, an instance of a case class or a collection by value", function()
		local map = mapOf(
			Option.some(1),
			"option",
			Option.none(),
			"none",
			Point.new(1, 2),
			"point",
			HashSet.of(1, 2),
			"set",
			HashMap.of("k", 1),
			"map"
		)

		expect(isSome(map:Get(Option.some(1)), "option")).toBe(true)
		expect(isSome(map:Get(Option.none()), "none")).toBe(true)
		expect(isSome(map:Get(Point.new(1, 2)), "point")).toBe(true)
		expect(isSome(map:Get(HashSet.of(2, 1)), "set")).toBe(true)
		expect(isSome(map:Get(HashMap.of("k", 1)), "map")).toBe(true)
		expect(map:Get(Option.some(2)):IsEmpty()).toBe(true)
		expect(map:Get(Point.new(2, 1)):IsEmpty()).toBe(true)
		expect(map:Get(HashSet.of(1)):IsEmpty()).toBe(true)
		expect(map:Get(HashMap.of("k", 2)):IsEmpty()).toBe(true)
	end)

	it("should tell keys of different kinds apart", function()
		local map = mapOf(1, "number", "1", "string", pairOf(1, 1), "tuple")

		expect(isSome(map:Get(1), "number")).toBe(true)
		expect(isSome(map:Get("1"), "string")).toBe(true)
		expect(map:Get(Tuple.new(1)):IsEmpty()).toBe(true)
		expect(map:Get(Option.some(1)):IsEmpty()).toBe(true)
	end)

	it("should find a key that is a table only by identity", function()
		local held = { 1 }
		local map = mapOf(held, "a")

		expect(isSome(map:Get(held), "a")).toBe(true)
		expect(map:Get({ 1 }):IsEmpty()).toBe(true)
	end)

	it("should return None for nil and for NaN", function()
		local map = mapOf("a", 1, pairOf(1, 2), 2)

		expect(map:Get(nil):IsEmpty()).toBe(true)
		expect(map:Get(NAN):IsEmpty()).toBe(true)
		expect(map:Get(Tuple.new(NAN, NAN)):IsEmpty()).toBe(true)
		expect(HashMap.empty():Get(nil):IsEmpty()).toBe(true)
	end)

	it("should find 0 and -0 as the same key", function()
		expect(isSome(HashMap.of(0, "zero"):Get(-0), "zero")).toBe(true)
		expect(isSome(HashMap.of(-0, "zero"):Get(0), "zero")).toBe(true)
	end)

	it("should return a Some holding NaN for a value that is NaN", function()
		local found = mapOf("a", NAN):Get("a")
		local value = found:Get()

		expect(found:IsDefined()).toBe(true)
		expect(value ~= value).toBe(true)
	end)
end)

describe("HashMap:Apply(key)", function()
	it("should return the value of a key that the map holds", function()
		local map = HashMap.of("a", 1, "b", 2)

		expect(map:Apply("a")).toBe(1)
		expect(map:Apply("b")).toBe(2)
	end)

	it("should return false when that is the value", function()
		expect(mapOf("a", false):Apply("a")).toBe(false)
	end)

	it("should find a key that is a value object by its contents", function()
		expect(mapOf(pairOf(1, 2), "a"):Apply(pairOf(1, 2))).toBe("a")
	end)

	it("should error for a key that the map does not hold", function()
		expect(function()
			HashMap.of("a", 1):Apply("b")
		end).toThrow("[HashMap.Apply] - key not found: b")
		expect(function()
			mapOf("a", 1):Apply(5)
		end).toThrow("[HashMap.Apply] - key not found: 5")
		expect(function()
			HashMap.empty():Apply("a")
		end).toThrow("[HashMap.Apply] - key not found: a")
		expect(function()
			mapOf("a", 1):Apply(false)
		end).toThrow("[HashMap.Apply] - key not found: false")
	end)

	it("should show a tuple in parentheses in the error", function()
		expect(function()
			mapOf("a", 1):Apply(pairOf(1, 2))
		end).toThrow("[HashMap.Apply] - key not found: (1, 2)")
		expect(function()
			mapOf("a", 1):Apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[HashMap.Apply] - key not found: (1, (2, 3))")
	end)

	it("should error for nil and for NaN, which are never keys", function()
		expect(function()
			mapOf("a", 1):Apply(nil)
		end).toThrow("[HashMap.Apply] - key not found: nil")
		expect(function()
			mapOf("a", 1):Apply(NAN)
		end).toThrow("[HashMap.Apply] - key not found: ")
	end)
end)

describe("HashMap:GetOrElse(key, default)", function()
	it("should return the value of a key that the map holds", function()
		expect(HashMap.of("a", 1):GetOrElse("a", 0)).toBe(1)
	end)

	it("should return the default for a key that the map does not hold", function()
		expect(HashMap.of("a", 1):GetOrElse("b", 0)).toBe(0)
		expect(HashMap.empty():GetOrElse("a", "none")).toBe("none")
		expect(mapOf("a", 1):GetOrElse(nil, 0)).toBe(0)
		expect(mapOf("a", 1):GetOrElse(NAN, 0)).toBe(0)
	end)

	it("should return a value that is false in place of the default", function()
		expect(mapOf("a", false):GetOrElse("a", true)).toBe(false)
	end)

	it("should return a default that is nil or false as it is", function()
		expect(mapOf("a", 1):GetOrElse("b", nil)).toBeNil()
		expect(mapOf("a", 1):GetOrElse("b", false)).toBe(false)
	end)

	it("should find a key that is a value object by its contents", function()
		expect(mapOf(pairOf(1, 2), "a"):GetOrElse(pairOf(1, 2), "default")).toBe("a")
		expect(mapOf(pairOf(1, 2), "a"):GetOrElse(pairOf(2, 1), "default")).toBe("default")
	end)
end)

describe("HashMap:GetOrElseLazy(key, default)", function()
	it("should return the value of a key that the map holds without calling the default", function()
		local calls = 0
		local value = HashMap.of("a", 1):GetOrElseLazy("a", function()
			calls += 1
			return 0
		end)

		expect(value).toBe(1)
		expect(calls).toBe(0)
	end)

	it("should return the result of the default for a key that the map does not hold", function()
		local calls = 0
		local value = HashMap.of("a", 1):GetOrElseLazy("b", function()
			calls += 1
			return 100
		end)

		expect(value).toBe(100)
		expect(calls).toBe(1)
	end)

	it("should call the default without arguments", function()
		local count = -1
		HashMap.of("a", 1):GetOrElseLazy("b", function(...: any)
			count = select("#", ...)
			return 0
		end)

		expect(count).toBe(0)
	end)

	it("should return a value that is false without calling the default", function()
		local calls = 0
		local value = mapOf("a", false):GetOrElseLazy("a", function()
			calls += 1
			return true
		end)

		expect(value).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should return only the first value that the default returns", function()
		local results = table.pack(HashMap.of("a", 1):GetOrElseLazy(
			"b",
			function()
				return 5, "extra"
			end :: any
		))

		expect(results.n).toBe(1)
		expect(results[1]).toBe(5)
	end)

	it("should return exactly one value when the default returns none", function()
		local function none() end

		expect(countResults(HashMap.of("a", 1):GetOrElseLazy("b", none :: any))).toBe(1)
		expect(HashMap.of("a", 1):GetOrElseLazy("b", none :: any)).toBeNil()
		expect(countResults(HashMap.of("a", 1):GetOrElseLazy("a", none :: any))).toBe(1)
	end)

	it("should reject a default that is not a function, also when the map holds the key", function()
		expect(function()
			HashMap.of("a", 1):GetOrElseLazy("b", 5 :: any)
		end).toThrow("Bad default")
		expect(function()
			HashMap.of("a", 1):GetOrElseLazy("a", nil :: any)
		end).toThrow("Bad default")
	end)
end)

describe("HashMap:Contains(key)", function()
	it("should be true for a key that the map holds", function()
		local map = HashMap.of("a", 1, "b", 2)

		expect(map:Contains("a")).toBe(true)
		expect(map:Contains("b")).toBe(true)
	end)

	it("should be false for a key that the map does not hold", function()
		local map = mapOf("a", 1)

		expect(map:Contains("b")).toBe(false)
		expect(map:Contains(1)).toBe(false)
		expect(HashMap.empty():Contains("a")).toBe(false)
	end)

	it("should be true for a key whose value is false", function()
		expect(mapOf("a", false):Contains("a")).toBe(true)
	end)

	it("should find the key false only when the map holds it", function()
		expect(mapOf(false, 1):Contains(false)).toBe(true)
		expect(mapOf(true, 1):Contains(false)).toBe(false)
	end)

	it("should find a key that is a value object by its contents", function()
		local map = mapOf(pairOf(1, 2), "a", Option.some(1), "b")

		expect(map:Contains(pairOf(1, 2))).toBe(true)
		expect(map:Contains(Option.some(1))).toBe(true)
		expect(map:Contains(pairOf(2, 1))).toBe(false)
		expect(map:Contains(Option.some(2))).toBe(false)
	end)

	it("should not look among the values", function()
		expect(mapOf("a", "b"):Contains("b")).toBe(false)
	end)

	it("should be false for nil and for NaN", function()
		expect(mapOf("a", 1):Contains(nil)).toBe(false)
		expect(mapOf("a", 1):Contains(NAN)).toBe(false)
		expect(mapOf(pairOf(1, 2), 1):Contains(Tuple.new(NAN))).toBe(false)
	end)

	it("should find 0 and -0 as the same key", function()
		expect(HashMap.of(0, "a"):Contains(-0)).toBe(true)
		expect(HashMap.of(-0, "a"):Contains(0)).toBe(true)
	end)
end)

describe("HashMap:Size()", function()
	it("should count the entries", function()
		expect(HashMap.of("a", 1, "b", 2, "c", 3):Size()).toBe(3)
		expect(HashMap.of("a", 1):Size()).toBe(1)
		expect(HashMap.empty():Size()).toBe(0)
	end)

	it("should count a key that was given more than once a single time", function()
		expect(HashMap.of("a", 1, "a", 2, "a", 3):Size()).toBe(1)
		expect(mapOf(pairOf(1, 2), 1, pairOf(1, 2), 2):Size()).toBe(1)
	end)

	it("should be what the length operator returns", function()
		expect(#HashMap.of("a", 1, "b", 2, "c", 3)).toBe(3)
		expect(#HashMap.empty()).toBe(0)
	end)
end)

describe("HashMap:IsEmpty()", function()
	it("should be true only for a map without entries", function()
		expect(HashMap.empty():IsEmpty()).toBe(true)
		expect(HashMap.of("a", 1):IsEmpty()).toBe(false)
		expect(mapOf(false, false):IsEmpty()).toBe(false)
		expect(HashMap.of("a", 1):Removed("a"):IsEmpty()).toBe(true)
	end)
end)

describe("HashMap:NonEmpty()", function()
	it("should be true only for a map with entries", function()
		expect(HashMap.empty():NonEmpty()).toBe(false)
		expect(HashMap.of("a", 1):NonEmpty()).toBe(true)
		expect(mapOf(false, false):NonEmpty()).toBe(true)
		expect(HashMap.of("a", 1):Removed("a"):NonEmpty()).toBe(false)
	end)
end)

describe("HashMap:Updated(key, value)", function()
	it("should put a new key after the others", function()
		expectEntries(HashMap.of("c", 3, "a", 1):Updated("b", 2), { { "c", 3 }, { "a", 1 }, { "b", 2 } })
		expectEntries(HashMap.of("c", 3):Updated("b", 2):Updated("a", 1), { { "c", 3 }, { "b", 2 }, { "a", 1 } })
	end)

	it("should give a key that the map holds the new value and keep its position", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)

		expectEntries(map:Updated("a", 10), { { "a", 10 }, { "b", 2 }, { "c", 3 } })
		expectEntries(map:Updated("b", 20), { { "a", 1 }, { "b", 20 }, { "c", 3 } })
		expectEntries(map:Updated("c", 30), { { "a", 1 }, { "b", 2 }, { "c", 30 } })
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		map:Updated("c", 3)
		map:Updated("a", 10)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("c")).toBe(false)
	end)

	it("should add to the empty map", function()
		expectEntries(HashMap.empty():Updated("a", 1), { { "a", 1 } })
	end)

	it("should update the only entry", function()
		expectEntries(HashMap.of("a", 1):Updated("a", 2), { { "a", 2 } })
	end)

	it("should return the map itself when the key already has that very value", function()
		local held = {}
		local map = mapOf("a", 1, "b", false, "c", held)

		expect(rawequal(map:Updated("a", 1), map)).toBe(true)
		expect(rawequal(map:Updated("b", false), map)).toBe(true)
		expect(rawequal(map:Updated("c", held), map)).toBe(true)
	end)

	it("should return the map itself when the key already has the same zero", function()
		local positive = HashMap.of("a", 0)
		local negative = HashMap.of("a", -0)

		expect(rawequal(positive:Updated("a", 0), positive)).toBe(true)
		expect(rawequal(negative:Updated("a", -0), negative)).toBe(true)
	end)

	it("should put a value that is equal and another object in the place of the old one", function()
		local old = pairOf(1, 2)
		local new = pairOf(1, 2)
		local map = mapOf("a", old)
		local updated = map:Updated("a", new)

		expect(rawequal(updated, map)).toBe(false)
		expect(rawequal(updated:Apply("a"), new)).toBe(true)
		expect(rawequal(updated:Values()[1], new)).toBe(true)
		expect(rawequal(map:Apply("a"), old)).toBe(true)
	end)

	it("should tell 0 apart from -0 as a value", function()
		local negative = HashMap.of("a", 0):Updated("a", -0)
		local positive = HashMap.of("a", -0):Updated("a", 0)

		expect(1 / negative:Apply("a")).toBe(-math.huge)
		expect(1 / negative:Values()[1]).toBe(-math.huge)
		expect(1 / positive:Apply("a")).toBe(math.huge)
		expect(1 / positive:Values()[1]).toBe(math.huge)
	end)

	it("should replace a value by false and false by a value", function()
		expectEntries(mapOf("a", 1, "b", 2):Updated("a", false), { { "a", false }, { "b", 2 } })
		expectEntries(mapOf("a", false, "b", 2):Updated("a", 1), { { "a", 1 }, { "b", 2 } })
		expectEntries(mapOf("a", false, "b", 2):Updated("c", false), { { "a", false }, { "b", 2 }, { "c", false } })
	end)

	it("should hold false as a key", function()
		expectEntries(mapOf("a", 1):Updated(false, 2):Updated(false, 3), { { "a", 1 }, { false, 3 } })
	end)

	it("should hold NaN as a value", function()
		local map = mapOf("a", 1):Updated("a", NAN):Updated("b", NAN)
		local first, second = map:Apply("a"), map:Values()[2]

		expect(map:Size()).toBe(2)
		expect(first ~= first).toBe(true)
		expect(second ~= second).toBe(true)
	end)

	it("should put a key that was removed and is added again at the end", function()
		expectEntries(HashMap.of("a", 1, "b", 2, "c", 3):Removed("a"):Updated("a", 9), {
			{ "b", 2 },
			{ "c", 3 },
			{ "a", 9 },
		})
	end)

	it("should keep the key it has when it is given an equal value object", function()
		local first = pairOf(1, 1)
		local map = mapOf(first, "a", pairOf(2, 2), "b")
		local updated = map:Updated(pairOf(1, 1), "c")

		expect(updated:Size()).toBe(2)
		expect(rawequal(updated:Keys()[1], first)).toBe(true)
		expect(updated:Values()).toEqual({ "c", "b" })
		expect(updated:Apply(pairOf(1, 1))).toBe("c")
		expect(map:Apply(pairOf(1, 1))).toBe("a")
	end)

	it("should update the value at the position of an equal value object", function()
		local map = mapOf(pairOf(1, 1), "a", pairOf(2, 2), "b", pairOf(3, 3), "c")

		expect(map:Updated(pairOf(1, 1), "x"):Values()).toEqual({ "x", "b", "c" })
		expect(map:Updated(pairOf(2, 2), "x"):Values()).toEqual({ "a", "x", "c" })
		expect(map:Updated(pairOf(3, 3), "x"):Values()).toEqual({ "a", "b", "x" })
		expect(map:Updated(pairOf(4, 4), "x"):Values()).toEqual({ "a", "b", "c", "x" })
		expect(map:Updated(pairOf(4, 4), "x"):Apply(pairOf(4, 4))).toBe("x")
	end)

	it("should treat 0 and -0 as the same key", function()
		expectEntries(HashMap.of(0, "a", 1, "b"):Updated(-0, "c"), { { 0, "c" }, { 1, "b" } })
	end)

	it("should find a key that hides its metatable by identity, whatever == says of it", function()
		local first, second = hiddenEqual(), hiddenEqual()
		local map = mapOf(first, 1, second, 2)
		local updated = map:Updated(second, 20)

		expect(first == second).toBe(true)
		expect(updated:Size()).toBe(2)
		expect(rawequal(updated:Keys()[1], first)).toBe(true)
		expect(rawequal(updated:Keys()[2], second)).toBe(true)
		expect(updated:Values()).toEqual({ 1, 20 })
		expect(updated:Apply(first)).toBe(1)
		expect(updated:Apply(second)).toBe(20)
	end)

	it("should not take a key that hides its metatable for a value object that it is == to", function()
		local hidden, visible = hiddenEqual(), visibleEqual()
		local map = mapOf(hidden, 1, visible, 2)
		local updated = map:Updated(visible, 20)

		expect(hidden == visible).toBe(true)
		expect(map:Size()).toBe(2)
		expect(updated:Values()).toEqual({ 1, 20 })
		expect(updated:Apply(hidden)).toBe(1)
		expect(updated:Apply(visible)).toBe(20)
	end)

	it("should find a key that is an option that holds NaN by that same object only", function()
		local key = Option.some(NAN)
		local map = mapOf("a", 1, key, 2, "b", 3)

		expect(map:Updated(key, 20):Values()).toEqual({ 1, 20, 3 })
		expect(map:Updated(Option.some(NAN), 20):Values()).toEqual({ 1, 2, 3, 20 })
		expect(map:Removed(key):Values()).toEqual({ 1, 3 })
		expect(rawequal(map:Removed(Option.some(NAN)), map)).toBe(true)
		expect(map:Get(Option.some(NAN)):IsEmpty()).toBe(true)
	end)

	it("should build maps that do not affect each other", function()
		local base = mapOf("a", 1, pairOf(1, 1), "p")
		local left = base:Updated("b", 2):Updated(pairOf(2, 2), "q"):Updated("a", 10)
		local right = base:Updated("c", 3):Updated(pairOf(1, 1), "r")

		expect(base:Size()).toBe(2)
		expect(base:Apply("a")).toBe(1)
		expect(base:Apply(pairOf(1, 1))).toBe("p")
		expect(base:Contains("b")).toBe(false)
		expect(base:Contains("c")).toBe(false)
		expect(base:Contains(pairOf(2, 2))).toBe(false)
		expect(base:Values()).toEqual({ 1, "p" } :: { any })
		expect(left:Size()).toBe(4)
		expect(left:Apply("a")).toBe(10)
		expect(left:Apply(pairOf(1, 1))).toBe("p")
		expect(left:Contains("c")).toBe(false)
		expect(left:Values()).toEqual({ 10, "p", 2, "q" } :: { any })
		expect(right:Size()).toBe(3)
		expect(right:Apply("a")).toBe(1)
		expect(right:Apply(pairOf(1, 1))).toBe("r")
		expect(right:Contains("b")).toBe(false)
		expect(right:Contains(pairOf(2, 2))).toBe(false)
		expect(right:Values()).toEqual({ 1, "r", 3 } :: { any })
	end)

	it("should return a map that is immutable", function()
		local added: any = HashMap.of("a", 1):Updated("b", 2)
		local changed: any = HashMap.of("a", 1):Updated("a", 2)

		expect(table.isfrozen(added)).toBe(true)
		expect(table.isfrozen(added._keys)).toBe(true)
		expect(table.isfrozen(added._values)).toBe(true)
		expect(table.isfrozen(changed)).toBe(true)
		expect(table.isfrozen(changed._keys)).toBe(true)
		expect(table.isfrozen(changed._values)).toBe(true)
	end)

	it("should reject nil as a key", function()
		expect(function()
			mapOf("a", 1):Updated(nil, 1)
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.empty():Updated(nil, nil)
		end).toThrow("nil cannot be a key")
	end)

	it("should reject NaN as a key", function()
		expect(function()
			mapOf("a", 1):Updated(NAN, 1)
		end).toThrow("NaN cannot be a key")
		expect(function()
			mapOf("a", 1):Updated(Tuple.new(NAN), 1)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject nil as a value", function()
		expect(function()
			mapOf("a", 1):Updated("a", nil)
		end).toThrow("nil cannot be a value")
		expect(function()
			mapOf("a", 1):Updated("b", nil)
		end).toThrow("nil cannot be a value")
	end)
end)

describe("HashMap:UpdatedWith(key, remap)", function()
	local function increment(count: any): any
		return Option.some(count:GetOrElse(0) + 1)
	end

	it("should give remap a Some holding the value of a key that the map holds", function()
		local received
		HashMap.of("a", 1):UpdatedWith("a", function(value)
			received = value
			return value
		end)

		expect(isSome(received, 1)).toBe(true)
	end)

	it("should give remap None for a key that the map does not hold", function()
		local received: any
		HashMap.of("a", 1):UpdatedWith("b", function(value)
			received = value
			return value
		end)

		expect(Option.isOption(received)).toBe(true)
		expect(received:IsEmpty()).toBe(true)
	end)

	it("should give remap a Some holding false for a value that is false", function()
		local received: any
		mapOf("a", false):UpdatedWith("a", function(value)
			received = value
			return value
		end)

		expect(received:IsDefined()).toBe(true)
		expect(received:Get()).toBe(false)
	end)

	it("should call remap once, with one argument", function()
		local counts: { number } = {}
		HashMap.of("a", 1):UpdatedWith("a", function(...: any)
			table.insert(counts, select("#", ...))
			return Option.none()
		end)

		expect(counts).toEqual({ 1 })
	end)

	it("should set the value that a Some holds and keep the position of the key", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)

		expectEntries(map:UpdatedWith("b", increment), { { "a", 1 }, { "b", 3 }, { "c", 3 } })
		expectEntries(map:UpdatedWith("a", increment), { { "a", 2 }, { "b", 2 }, { "c", 3 } })
	end)

	it("should put a key that the map does not hold after the others", function()
		expectEntries(HashMap.of("a", 1):UpdatedWith("b", increment), { { "a", 1 }, { "b", 1 } })
		expectEntries(HashMap.empty():UpdatedWith("a", increment), { { "a", 1 } })
	end)

	it("should remove the key when remap returns None", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)

		expectEntries(map:UpdatedWith("b", Option.none), { { "a", 1 }, { "c", 3 } })
		expect(map:UpdatedWith("b", Option.none):Contains("b")).toBe(false)
	end)

	it("should return the map itself when remap returns None for a key that the map does not hold", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:UpdatedWith("b", Option.none), map)).toBe(true)
		expect(rawequal(HashMap.empty():UpdatedWith("a", Option.none), HashMap.empty())).toBe(true)
	end)

	it("should return the map itself when remap returns a Some holding the value that the key has", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(
			map:UpdatedWith("a", function(value)
				return value
			end),
			map
		)).toBe(true)
	end)

	it("should set false when remap returns a Some holding false", function()
		expectEntries(
			mapOf("a", 1):UpdatedWith("a", function(_value)
				return Option.some(false)
			end),
			{ { "a", false } }
		)
	end)

	it("should use only the first value that remap returns", function()
		local map = HashMap.of("a", 1):UpdatedWith(
			"a",
			function(_value)
				return Option.some(5), Option.none()
			end :: any
		)

		expectEntries(map, { { "a", 5 } })
	end)

	it("should find a key that is a value object by its contents", function()
		local map = mapOf(pairOf(1, 1), 1, pairOf(2, 2), 2)

		expect(map:UpdatedWith(pairOf(2, 2), increment):Values()).toEqual({ 1, 3 })
		expect(map:UpdatedWith(pairOf(1, 1), Option.none):Values()).toEqual({ 2 })
		expect(map:UpdatedWith(pairOf(3, 3), increment):Values()).toEqual({ 1, 2, 1 })
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		map:UpdatedWith("a", increment)
		map:UpdatedWith("b", Option.none)
		map:UpdatedWith("c", increment)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("c")).toBe(false)
	end)

	it("should reject a remap that is not a function", function()
		expect(function()
			HashMap.of("a", 1):UpdatedWith("a", 5 :: any)
		end).toThrow("Bad remap")
		expect(function()
			mapOf("a", 1):UpdatedWith(nil, nil :: any)
		end).toThrow("Bad remap")
	end)

	it("should reject nil and NaN as a key before it calls remap", function()
		local calls = 0
		local function counted(value: any): any
			calls += 1
			return value
		end

		expect(function()
			mapOf("a", 1):UpdatedWith(nil, counted)
		end).toThrow("nil cannot be a key")
		expect(function()
			mapOf("a", 1):UpdatedWith(NAN, counted)
		end).toThrow("NaN cannot be a key")
		expect(function()
			mapOf("a", 1):UpdatedWith(Tuple.new(NAN), counted)
		end).toThrow("NaN cannot be a key")
		expect(calls).toBe(0)
	end)

	it("should reject a result of remap that is not an option", function()
		expect(function()
			HashMap.of("a", 1):UpdatedWith("a", function(_value): any
				return 5
			end)
		end).toThrow("Bad remap result")
		expect(function()
			HashMap.of("a", 1):UpdatedWith("b", function(_value): any
				return nil
			end)
		end).toThrow("Bad remap result")
		expect(function()
			HashMap.of("a", 1):UpdatedWith("a", function(_value): any
				return { 1 }
			end)
		end).toThrow("Bad remap result")
	end)

	it("should reject a Some that holds nil, for a key that the map holds and for one that it does not", function()
		expect(function()
			HashMap.of("a", 1):UpdatedWith("a", function(_value)
				return Option.some(nil)
			end)
		end).toThrow("nil cannot be a value")
		expect(function()
			HashMap.of("a", 1):UpdatedWith("b", function(_value)
				return Option.some(nil)
			end)
		end).toThrow("nil cannot be a value")
	end)
end)

describe("HashMap:Removed(key)", function()
	it("should remove the entry and keep the order of the others", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3, "d", 4)

		expectEntries(map:Removed("a"), { { "b", 2 }, { "c", 3 }, { "d", 4 } })
		expectEntries(map:Removed("b"), { { "a", 1 }, { "c", 3 }, { "d", 4 } })
		expectEntries(map:Removed("c"), { { "a", 1 }, { "b", 2 }, { "d", 4 } })
		expectEntries(map:Removed("d"), { { "a", 1 }, { "b", 2 }, { "c", 3 } })
	end)

	it("should no longer find the key", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3):Removed("b")

		expect(map:Contains("b")).toBe(false)
		expect(map:Get("b"):IsEmpty()).toBe(true)
	end)

	it("should return the map itself when it does not hold the key", function()
		local map = mapOf("a", 1, "b", 2)

		expect(rawequal(map:Removed("c"), map)).toBe(true)
		expect(rawequal(map:Removed(1), map)).toBe(true)
		expect(rawequal(map:Removed(pairOf("a", 1)), map)).toBe(true)
		expect(rawequal(HashMap.empty():Removed("a"), HashMap.empty())).toBe(true)
	end)

	it("should return the map itself for nil and for NaN", function()
		local map = mapOf("a", 1)

		expect(rawequal(map:Removed(nil), map)).toBe(true)
		expect(rawequal(map:Removed(NAN), map)).toBe(true)
	end)

	it("should return the empty map when the only key is removed", function()
		expect(rawequal(HashMap.of("a", 1):Removed("a"), HashMap.empty())).toBe(true)
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)
		map:Removed("b")

		expectEntries(map, { { "a", 1 }, { "b", 2 }, { "c", 3 } })
	end)

	it("should remove a key that is a value object equal to the one given", function()
		local map = mapOf(pairOf(1, 1), "a", pairOf(2, 2), "b", pairOf(3, 3), "c", pairOf(4, 4), "d")
		local removed = map:Removed(pairOf(2, 2))

		expect(removed:Size()).toBe(3)
		expect(removed:Contains(pairOf(2, 2))).toBe(false)
		expect(removed:Apply(pairOf(1, 1))).toBe("a")
		expect(removed:Apply(pairOf(3, 3))).toBe("c")
		expect(removed:Apply(pairOf(4, 4))).toBe("d")
		expect(removed:Values()).toEqual({ "a", "c", "d" })
		expect(removed:Keys()[2] == pairOf(3, 3)).toBe(true)
		expect(map:Removed(pairOf(1, 1)):Values()).toEqual({ "b", "c", "d" })
		expect(map:Removed(pairOf(4, 4)):Values()).toEqual({ "a", "b", "c" })
		expect(map:Removed(pairOf(4, 4)):Keys()[3] == pairOf(3, 3)).toBe(true)
	end)

	it("should remove from a map that mixes value objects with other keys", function()
		local map = mapOf("a", 1, pairOf(1, 1), 2, "b", 3, Option.some(1), 4, "c", 5)

		expect(map:Removed("b"):Values()).toEqual({ 1, 2, 4, 5 })
		expect(map:Removed(pairOf(1, 1)):Values()).toEqual({ 1, 3, 4, 5 })
		expect(map:Removed(Option.some(1)):Values()).toEqual({ 1, 2, 3, 5 })
		expect(map:Removed(Option.some(1)):Contains(pairOf(1, 1))).toBe(true)
		expect(rawequal(map:Removed(Option.some(2)), map)).toBe(true)
	end)

	it("should remove the key false and a key whose value is false", function()
		expectEntries(mapOf(false, 1, "a", 2):Removed(false), { { "a", 2 } })
		expectEntries(mapOf("a", false, "b", 2):Removed("a"), { { "b", 2 } })
		expectEntries(mapOf("a", false, "b", 2):Removed("b"), { { "a", false } })
	end)

	it("should remove 0 when it is given -0", function()
		expectEntries(HashMap.of(0, "a", 1, "b"):Removed(-0), { { 1, "b" } })
	end)

	it("should remove a key that hides its metatable by identity, whatever == says of it", function()
		local first, second = hiddenEqual(), hiddenEqual()
		local removed = mapOf(first, 1, second, 2):Removed(second)

		expect(first == second).toBe(true)
		expect(removed:Size()).toBe(1)
		expect(rawequal(removed:Keys()[1], first)).toBe(true)
		expect(removed:Values()).toEqual({ 1 })
		expect(removed:Contains(first)).toBe(true)
		expect(removed:Contains(second)).toBe(false)
	end)

	it("should not take a key that hides its metatable for a value object that it is == to", function()
		local hidden, visible = hiddenEqual(), visibleEqual()
		local removed = mapOf(hidden, 1, visible, 2):Removed(visible)

		expect(removed:Size()).toBe(1)
		expect(rawequal(removed:Keys()[1], hidden)).toBe(true)
		expect(removed:Values()).toEqual({ 1 })
		expect(removed:Contains(hidden)).toBe(true)
		expect(removed:Contains(visible)).toBe(false)
	end)

	it("should build maps that do not affect each other", function()
		local base = mapOf("a", 1, "b", 2, pairOf(1, 1), 3, pairOf(2, 2), 4)
		local withoutPlain = base:Removed("a")
		local withoutPair = base:Removed(pairOf(1, 1))

		expect(base:Size()).toBe(4)
		expect(base:Apply("a")).toBe(1)
		expect(base:Apply(pairOf(1, 1))).toBe(3)
		expect(withoutPlain:Contains("a")).toBe(false)
		expect(withoutPlain:Apply(pairOf(1, 1))).toBe(3)
		expect(withoutPair:Apply("a")).toBe(1)
		expect(withoutPair:Contains(pairOf(1, 1))).toBe(false)
		expect(withoutPair:Apply(pairOf(2, 2))).toBe(4)
	end)

	it("should return a map that is immutable", function()
		local map: any = HashMap.of("a", 1, "b", 2):Removed("a")

		expect(table.isfrozen(map)).toBe(true)
		expect(table.isfrozen(map._keys)).toBe(true)
		expect(table.isfrozen(map._values)).toBe(true)
	end)
end)

describe("HashMap:RemovedAll(keys)", function()
	it("should remove every key that the iterable holds and keep the order of the others", function()
		expectEntries(HashMap.of("a", 1, "b", 2, "c", 3, "d", 4):RemovedAll({ "c", "a" }), { { "b", 2 }, { "d", 4 } })
	end)

	it("should accept a set, an option and any other collection", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)

		expectEntries(map:RemovedAll(HashSet.of("b", "z")), { { "a", 1 }, { "c", 3 } })
		expectEntries(map:RemovedAll(Option.some("a")), { { "b", 2 }, { "c", 3 } })
		expectEntries(map:RemovedAll(Option.none()), { { "a", 1 }, { "b", 2 }, { "c", 3 } })
		expectEntries(map:RemovedAll(bagOf("c", "c", "a")), { { "b", 2 } })
	end)

	it("should no longer find what was removed", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3):RemovedAll({ "a", "c" })

		expect(map:Contains("a")).toBe(false)
		expect(map:Contains("c")).toBe(false)
		expect(map:Get("a"):IsEmpty()).toBe(true)
	end)

	it("should return the map itself when nothing is removed", function()
		local map = HashMap.of("a", 1, "b", 2)

		expect(rawequal(map:RemovedAll({ "c", "d" }), map)).toBe(true)
		expect(rawequal(map:RemovedAll({}), map)).toBe(true)
		expect(rawequal(map:RemovedAll(HashSet.empty()), map)).toBe(true)
	end)

	it("should return the empty map when everything is removed", function()
		expect(rawequal(HashMap.of("a", 1, "b", 2):RemovedAll({ "b", "a", "c" }), HashMap.empty())).toBe(true)
		expect(rawequal(HashMap.empty():RemovedAll({ "a" }), HashMap.empty())).toBe(true)
	end)

	it("should hold what it kept and nothing else when a few keys are removed", function()
		local map = HashMap.from(numbered(10)):RemovedAll({ 4, 9 })

		expect(map:Keys()).toEqual({ 1, 2, 3, 5, 6, 7, 8, 10 })
		expect(map:Values()).toEqual({ 2, 4, 6, 10, 12, 14, 16, 20 })
		expect(map:Contains(4)).toBe(false)
		expect(map:Contains(9)).toBe(false)
		expect(map:Apply(1)).toBe(2)
		expect(map:Apply(10)).toBe(20)
		expect(map:Updated(4, 0):Keys()).toEqual({ 1, 2, 3, 5, 6, 7, 8, 10, 4 })
	end)

	it("should hold what it kept and nothing else when most keys are removed", function()
		local map = HashMap.from(numbered(10)):RemovedAll({ 1, 2, 3, 4, 5, 6, 7, 8 })

		expectEntries(map, { { 9, 18 }, { 10, 20 } })
		expect(map:Contains(1)).toBe(false)
		expect(map:Contains(8)).toBe(false)
		expect(map:Updated(1, 0):Keys()).toEqual({ 9, 10, 1 })
	end)

	it("should compare keys that are value objects by value", function()
		local map = mapOf(pairOf(1, 1), "a", pairOf(2, 2), "b", pairOf(3, 3), "c")

		local one = map:RemovedAll({ pairOf(3, 3), pairOf(1, 1), pairOf(9, 9) })
		expect(one:Values()).toEqual({ "b" })
		expect(one:Apply(pairOf(2, 2))).toBe("b")
		expect(one:Contains(pairOf(1, 1))).toBe(false)

		local two = map:RemovedAll(HashSet.of(pairOf(2, 2)))
		expect(two:Values()).toEqual({ "a", "c" })
		expect(two:Contains(pairOf(2, 2))).toBe(false)
		expect(two:Apply(pairOf(3, 3))).toBe("c")
	end)

	it("should compare each key given only with the keys of the map", function()
		local counted, comparisons = newCounted()
		local keys = table.create(100)
		for index = 1, 100 do
			keys[index] = counted(tostring(index))
		end
		local plain = mapOf("a", 1)
		local before = comparisons()

		expect(rawequal(plain:RemovedAll(keys), plain)).toBe(true)
		expect(rawequal(HashMap.empty():RemovedAll(keys), HashMap.empty())).toBe(true)
		expect(comparisons()).toBe(before)

		local single = mapOf(counted("50"), "x", "b", 2)
		local afterBuilding = comparisons()

		expectEntries(single:RemovedAll(keys), { { "b", 2 } })
		expect(comparisons() - afterBuilding).toBeLessThanOrEqual(102)
	end)

	it("should remove from a small map quickly whatever the number of keys given", function()
		local tuples = table.create(20000)
		for index = 1, 20000 do
			tuples[index] = Tuple.new(index, 0)
		end
		local map = mapOf(1, true)

		expect(rawequal(map:RemovedAll(tuples), map)).toBe(true)
		expect(rawequal(mapOf(pairOf(7, 0), true):RemovedAll(tuples), HashMap.empty())).toBe(true)
	end)

	it("should pass over a key in the iterable that is not equal to itself", function()
		local map = mapOf("a", 1, "b", 2)

		expectEntries(map:RemovedAll({ "a", NAN } :: { any }), { { "b", 2 } })
		expectEntries(map:RemovedAll({ Tuple.new(NAN), "b" } :: { any }), { { "a", 1 } })
		expect(rawequal(map:RemovedAll({ NAN }), map)).toBe(true)
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { "b" }
		holey[3] = "a"

		expect(function()
			mapOf("a", 1, "b", 2, "c", 3):RemovedAll({ "b", nil, "a" } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			mapOf("a", 1, "b", 2, "c", 3):RemovedAll(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should remove the key false", function()
		expectEntries(mapOf(false, 1, "a", 2):RemovedAll({ false }), { { "a", 2 } })
	end)

	it("should read a map that is given as its pairs, which are not its keys", function()
		local map = mapOf("a", 1, pairOf("b", 2), 3)

		expect(rawequal(map:RemovedAll(HashMap.of("a", 1)), map)).toBe(true)
		expectEntries(map:RemovedAll(HashMap.of("b", 2)), { { "a", 1 } })

		local byKeys = map:RemovedAll(HashMap.of("a", 1):Keys())

		expect(byKeys:Size()).toBe(1)
		expect(byKeys:Contains("a")).toBe(false)
		expect(byKeys:Apply(pairOf("b", 2))).toBe(3)
	end)

	it("should leave the map and the keys unchanged", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3)
		local keys = { "b", "c" }
		local set = HashSet.of("a")
		map:RemovedAll(keys)
		map:RemovedAll(set)

		expectEntries(map, { { "a", 1 }, { "b", 2 }, { "c", 3 } })
		expect(keys).toEqual({ "b", "c" })
		expect(set:ToArray()).toEqual({ "a" })
	end)

	it("should reject keys that are not iterable", function()
		expect(function()
			HashMap.of("a", 1):RemovedAll(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):RemovedAll({ a = 1 })
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):RemovedAll(nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):RemovedAll("a")
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashMap:Concat(source)", function()
	it("should keep its own order and add the new keys in the order of the source", function()
		expectEntries(HashMap.of("c", 3, "a", 1):Concat({ pairOf("b", 2), pairOf("e", 5), pairOf("d", 4) }), {
			{ "c", 3 },
			{ "a", 1 },
			{ "b", 2 },
			{ "e", 5 },
			{ "d", 4 },
		})
		expectEntries(HashMap.of("c", 3, "a", 1):Concat(HashMap.of("b", 2, "d", 4)), {
			{ "c", 3 },
			{ "a", 1 },
			{ "b", 2 },
			{ "d", 4 },
		})
	end)

	it("should give a key that both hold the value of the source and keep its position", function()
		expectEntries(HashMap.of("a", 1, "b", 2, "c", 3):Concat(HashMap.of("d", 40, "b", 20, "a", 10)), {
			{ "a", 10 },
			{ "b", 20 },
			{ "c", 3 },
			{ "d", 40 },
		})
		expectEntries(HashMap.of("a", 1, "b", 2):Concat({ pairOf("b", 20), pairOf("c", 30) }), {
			{ "a", 1 },
			{ "b", 20 },
			{ "c", 30 },
		})
	end)

	it("should use the last value of a key that occurs more than once in the source", function()
		expectEntries(HashMap.of("a", 1):Concat({ pairOf("b", 2), pairOf("a", 5), pairOf("b", 3), pairOf("a", 6) }), {
			{ "a", 6 },
			{ "b", 3 },
		})
	end)

	it("should accept a map, an option and any other collection of tuples", function()
		local map = HashMap.of("a", 1)

		expectEntries(map:Concat(HashMap.of("b", 2)), { { "a", 1 }, { "b", 2 } })
		expectEntries(map:Concat(Option.some(pairOf("b", 2))), { { "a", 1 }, { "b", 2 } })
		expectEntries(map:Concat(bagOf(pairOf("b", 2), pairOf("a", 3))), { { "a", 3 }, { "b", 2 } })
		expectEntries(map:Concat(HashSet.of(pairOf("b", 2), pairOf("c", 3))), { { "a", 1 }, { "b", 2 }, { "c", 3 } })
	end)

	it("should return the map itself when the source holds nothing", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:Concat({}), map)).toBe(true)
		expect(rawequal(map:Concat(HashMap.empty()), map)).toBe(true)
		expect(rawequal(map:Concat(Option.none()), map)).toBe(true)
		expect(rawequal(HashMap.empty():Concat({}), HashMap.empty())).toBe(true)
	end)

	it("should return the other map itself when this map holds nothing", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(HashMap.empty():Concat(map), map)).toBe(true)
	end)

	it("should hold the entries of the source when the map is empty", function()
		expectEntries(HashMap.empty():Concat({ pairOf("b", 2), pairOf("a", 1), pairOf("b", 3) }), {
			{ "b", 3 },
			{ "a", 1 },
		})
	end)

	it("should replace a value by false and false by a value", function()
		expectEntries(mapOf("a", true, "b", false):Concat(mapOf("a", false, "b", true)), {
			{ "a", false },
			{ "b", true },
		})
		expectEntries(mapOf("a", 1):Concat({ pairOf("a", false) }), { { "a", false } })
	end)

	it("should compare keys that are value objects by value, and keep the key it has", function()
		local first = pairOf(1, 1)
		local map = mapOf(first, "a"):Concat({ pairOf(pairOf(2, 2), "b"), pairOf(pairOf(1, 1), "c") })

		expect(map:Size()).toBe(2)
		expect(rawequal(map:Keys()[1], first)).toBe(true)
		expect(map:Values()).toEqual({ "c", "b" })
		expect(map:Apply(pairOf(1, 1))).toBe("c")
		expect(map:Apply(pairOf(2, 2))).toBe("b")
	end)

	it("should leave the map and the source unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		local source = { pairOf("b", 20), pairOf("c", 30) }
		local other = HashMap.of("a", 10, "d", 40)
		map:Concat(source)
		map:Concat(other)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("c")).toBe(false)
		expect(map:Contains("d")).toBe(false)
		expect(#source).toBe(2)
		expect(source[1] == pairOf("b", 20)).toBe(true)
		expect(table.isfrozen(source)).toBe(false)
		expectEntries(other, { { "a", 10 }, { "d", 40 } })
		expect(other:Contains("b")).toBe(false)
	end)

	it("should not be changed by a later change to the source", function()
		local tuple = pairOf("b", 2)
		local source = { tuple }
		local map = HashMap.of("a", 1):Concat(source)
		tuple[2] = 99
		source[1] = pairOf("z", 0)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
	end)

	it("should build maps that do not affect each other", function()
		local base = HashMap.of("a", 1)
		local left = base:Concat({ pairOf("b", 2), pairOf("a", 10) })
		local right = base:Concat(HashMap.of("c", 3))

		expectEntries(base, { { "a", 1 } })
		expectEntries(left, { { "a", 10 }, { "b", 2 } })
		expectEntries(right, { { "a", 1 }, { "c", 3 } })
		expect(base:Contains("b")).toBe(false)
		expect(left:Contains("c")).toBe(false)
		expect(right:Contains("b")).toBe(false)
	end)

	it("should reject an element that is not a tuple of two", function()
		expect(function()
			HashMap.of("a", 1):Concat({ 5 })
		end).toThrow("[HashMap.Concat] - expected a Tuple of 2, got 5")
		expect(function()
			HashMap.of("a", 1):Concat({ pairOf("b", 2), Tuple.new("c", 3, 4) })
		end).toThrow("[HashMap.Concat] - expected a Tuple of 2, got (c, 3, 4)")
		expect(function()
			HashMap.of("a", 1):Concat(HashSet.of("b"))
		end).toThrow("[HashMap.Concat] - expected a Tuple of 2, got b")
	end)

	it("should reject a tuple that holds nil or NaN as the key, or nil as the value", function()
		expect(function()
			HashMap.of("a", 1):Concat({ Tuple.new(nil, 1) })
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.of("a", 1):Concat({ Tuple.new(NAN, 1) })
		end).toThrow("NaN cannot be a key")
		expect(function()
			HashMap.of("a", 1):Concat({ Tuple.new("a", nil) })
		end).toThrow("nil cannot be a value")
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { pairOf("b", 2) }
		holey[3] = pairOf("c", 3)

		expect(function()
			HashMap.of("a", 1):Concat({ pairOf("b", 2), nil, pairOf("c", 3) } :: { any })
		end).toThrow("nil cannot be an element")
		expect(function()
			HashMap.of("a", 1):Concat(holey)
		end).toThrow("nil cannot be an element")
	end)

	it("should read only the positions of an array that also has other keys", function()
		local source: any = { pairOf("b", 2) }
		source.name = "extra"

		expectEntries(HashMap.of("a", 1):Concat(source), { { "a", 1 }, { "b", 2 } })
	end)

	it("should reject a source that is not iterable", function()
		expect(function()
			HashMap.of("a", 1):Concat(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):Concat({ b = 2 })
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):Concat(nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.empty():Concat(pairOf("b", 2))
		end).toThrow("expected an array or a collection")
	end)
end)

describe("HashMap:Keys()", function()
	it("should return the keys in the order in which they were added", function()
		expect(HashMap.of("c", 3, "a", 1, "b", 2):Keys()).toEqual({ "c", "a", "b" })
		expect(HashMap.of("c", 3, "a", 1):Updated("c", 0):Keys()).toEqual({ "c", "a" })
		expect(HashMap.empty():Keys()).toEqual({})
	end)

	it("should return the key false", function()
		expect(mapOf(false, 1, "a", 2):Keys()).toEqual({ false, "a" } :: { any })
	end)

	it("should return a new array each time", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:Keys(), map:Keys())).toBe(false)
		expect(rawequal(HashMap.empty():Keys(), HashMap.empty():Keys())).toBe(false)
	end)

	it("should return an array that can be changed without changing the map", function()
		local map = HashMap.of("a", 1, "b", 2)
		local keys = map:Keys()

		expect(table.isfrozen(keys)).toBe(false)

		keys[1] = "z"
		table.insert(keys, "c")

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("z")).toBe(false)
		expect(map:Contains("c")).toBe(false)
	end)
end)

describe("HashMap:Values()", function()
	it("should return the values in the order in which their keys were added", function()
		expect(HashMap.of("c", 3, "a", 1, "b", 2):Values()).toEqual({ 3, 1, 2 })
		expect(HashMap.empty():Values()).toEqual({})
	end)

	it("should return a value as often as there are keys that have it", function()
		expect(HashMap.of("a", 1, "b", 2, "c", 1):Values()).toEqual({ 1, 2, 1 })
	end)

	it("should return the value that a key was given last, at the position of the key", function()
		expect(HashMap.of("a", 1, "b", 2):Updated("a", 3):Values()).toEqual({ 3, 2 })
		expect(HashMap.of("a", 1, "b", 2, "a", 3):Values()).toEqual({ 3, 2 })
	end)

	it("should return values that are false", function()
		expect(mapOf("a", false, "b", 1, "c", false):Values()).toEqual({ false, 1, false } :: { any })
	end)

	it("should return a new array each time", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:Values(), map:Values())).toBe(false)
		expect(rawequal(HashMap.empty():Values(), HashMap.empty():Values())).toBe(false)
	end)

	it("should return an array that can be changed without changing the map", function()
		local map = HashMap.of("a", 1, "b", 2)
		local values = map:Values()

		expect(table.isfrozen(values)).toBe(false)

		values[1] = 99
		table.insert(values, 3)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
	end)
end)

describe("HashMap:KeySet()", function()
	it("should return a set of the keys in the order in which they were added", function()
		local keys = HashMap.of("c", 3, "a", 1, "b", 2):KeySet()

		expect(HashSet.isHashSet(keys)).toBe(true)
		expect(keys:ToArray()).toEqual({ "c", "a", "b" })
		expect(keys:Contains("a")).toBe(true)
		expect(keys:Contains("d")).toBe(false)
	end)

	it("should return the empty set for the empty map", function()
		expect(rawequal(HashMap.empty():KeySet(), HashSet.empty())).toBe(true)
	end)

	it("should hold keys that are value objects, which are found by value", function()
		local keys = mapOf(pairOf(1, 2), "a", pairOf(3, 4), "b"):KeySet()

		expect(keys:Size()).toBe(2)
		expect(keys:Contains(pairOf(3, 4))).toBe(true)
		expect(keys:Contains(pairOf(4, 3))).toBe(false)
	end)

	it("should hold the key false and not the values", function()
		local keys = mapOf(false, "x", "a", "y"):KeySet()

		expect(keys:ToArray()).toEqual({ false, "a" } :: { any })
		expect(keys:Contains("x")).toBe(false)
	end)

	it("should return a set that changes do not carry over from", function()
		local map = HashMap.of("a", 1)
		local keys = map:KeySet():Incl("b")

		expect(keys:Size()).toBe(2)
		expect(map:Contains("b")).toBe(false)
		expect(map:KeySet():Size()).toBe(1)
	end)
end)

describe("HashMap:Map(f)", function()
	it("should give f the key and the value of every entry, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):Map(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return ...
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should make an entry of the two values that f returns", function()
		local swapped: any = HashMap.of("a", 1, "b", 2):Map(function(key: string, value: number)
			return value, key
		end)

		expectEntries(swapped, { { 1, "a" }, { 2, "b" } })
		expect(swapped:Contains("a")).toBe(false)
	end)

	it("should hold a key that f returns more than once at the position of the first, with the last value", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3, "d", 4):Map(function(_key: string, value: number)
			return value % 2, value
		end)

		expectEntries(map, { { 1, 3 }, { 0, 4 } })
	end)

	it("should hold new keys that are equal value objects once", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3):Map(function(key: string, value: number)
			return pairOf(value % 2, 0), key
		end)

		expect(map:Size()).toBe(2)
		expect(map:Keys()[1] == pairOf(1, 0)).toBe(true)
		expect(map:Keys()[2] == pairOf(0, 0)).toBe(true)
		expect(map:Values()).toEqual({ "c", "b" })
		expect(map:Apply(pairOf(1, 0))).toBe("c")
	end)

	it("should use only the first two values that f returns", function()
		local map = HashMap.of("a", 1):Map(function(key: string, value: number)
			return key, value, "extra"
		end :: any)

		expectEntries(map, { { "a", 1 } })
	end)

	it("should hold false when f returns it as a key or as a value", function()
		local map = HashMap.of("a", 1, "b", 2):Map(function(key: string, value: number): (any, any)
			return value > 1, key == "a"
		end)

		expectEntries(map, { { false, true }, { true, false } })
	end)

	it("should hold NaN when f returns it as a value", function()
		local map = HashMap.of("a", 1):Map(function(key: string, _value: number)
			return key, NAN
		end)
		local value = map:Apply("a")

		expect(value ~= value).toBe(true)
	end)

	it("should accept a key that is a frozen table with a metatable, as a For comprehension returns", function()
		local metatable = table.freeze({
			__tostring = function()
				return "packed"
			end,
		})
		local packed: { any } = {}
		local map = HashMap.of("a", 1, "b", 2):Map(function(key: string, value: number)
			local bindings = table.freeze(setmetatable({ key :: any, value, n = 2 }, metatable))
			table.insert(packed, bindings)
			return bindings, true
		end)

		expect(map:Size()).toBe(2)
		expect(map:Apply(packed[1])).toBe(true)
		expect(map:Apply(packed[2])).toBe(true)
		expect(rawequal(map:Keys()[2], packed[2])).toBe(true)
		expect(map:Contains(table.freeze(setmetatable({ "a" :: any, 1, n = 2 }, metatable)))).toBe(false)
	end)

	it("should not call f for the empty map", function()
		local calls = 0
		local map = HashMap.empty():Map(function(key: any, value: any)
			calls += 1
			return key, value
		end)

		expect(map:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		map:Map(function(key: string, value: number)
			return key .. key, value * 10
		end)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("aa")).toBe(false)
	end)

	it("should satisfy the functor laws", function()
		local map = HashMap.of("c", 3, "a", 1, "b", 2)
		local function shout(key: string, value: number): (string, number)
			return string.upper(key), value + 1
		end
		local function double(key: string, value: number): (string, number)
			return key .. key, value * 2
		end

		expect(map:Map(sameEntry) == map).toBe(true)
		expectEntries(map:Map(sameEntry), { { "c", 3 }, { "a", 1 }, { "b", 2 } })
		expect(map:Map(shout):Map(double) == map:Map(function(key: string, value: number)
			return double(shout(key, value))
		end)).toBe(true)
	end)

	it("should reject an f whose first result is nil", function()
		expect(function()
			HashMap.of("a", 1):Map(function(_key: string, value: number): (any, any)
				return nil, value
			end)
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.of("a", 1):Map(function(_key: string, _value: number): (any, any)
				return nil, nil
			end)
		end).toThrow("nil cannot be a key")
	end)

	it("should reject an f that returns one value", function()
		expect(function()
			HashMap.of("a", 1):Map(function(key: string, _value: number)
				return key
			end :: any)
		end).toThrow("nil cannot be a value")
		expect(function()
			HashMap.of("a", 1):Map(function(key: string, _value: number): (any, any)
				return key, nil
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject an f whose first result is NaN", function()
		expect(function()
			HashMap.of("a", 1):Map(function(_key: string, value: number)
				return NAN, value
			end)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():Map(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:MapValues(f)", function()
	it("should give f every value alone, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):MapValues(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return 0
		end)

		expect(seen).toEqual({ { 1, 3 }, { 1, 1 }, { 1, 2 } })
	end)

	it("should keep the keys in their order and hold what f returns as their values", function()
		local map = HashMap.of("c", 3, "a", 1, "b", 2):MapValues(function(value: number)
			return value * 10
		end)

		expectEntries(map, { { "c", 30 }, { "a", 10 }, { "b", 20 } })
	end)

	it("should use only the first value that f returns", function()
		local map = HashMap.of("a", 1):MapValues(function(value: number)
			return value * 10, "extra"
		end :: any)

		expectEntries(map, { { "a", 10 } })
	end)

	it("should hold false and NaN when f returns them", function()
		local falses = HashMap.of("a", 1, "b", 2):MapValues(function(value: number)
			return value > 1
		end)
		local nans = HashMap.of("a", 1):MapValues(function(_value: number)
			return NAN
		end)
		local value = nans:Apply("a")

		expectEntries(falses, { { "a", false }, { "b", true } })
		expect(value ~= value).toBe(true)
	end)

	it("should still find keys that are value objects by value", function()
		local first = pairOf(1, 1)
		local map = mapOf(first, 1, pairOf(2, 2), 2):MapValues(function(value: number)
			return value * 10
		end)

		expect(map:Size()).toBe(2)
		expect(map:Apply(pairOf(1, 1))).toBe(10)
		expect(map:Apply(pairOf(2, 2))).toBe(20)
		expect(rawequal(map:Keys()[1], first)).toBe(true)
		expect(map:Values()).toEqual({ 10, 20 })
	end)

	it("should not compare the keys with each other", function()
		local map, comparisons, counted = countedMap(20)
		local before = comparisons()
		local mapped = map:MapValues(function(value: number)
			return value * 10
		end)

		expect(comparisons() - before).toBeLessThanOrEqual(20)
		expect(mapped:Size()).toBe(20)
		expect(mapped:Apply(counted("7"))).toBe(70)
		expect(mapped:Contains(counted("21"))).toBe(false)
	end)

	it("should return the empty map for the empty map without calling f", function()
		local calls = 0
		local map = HashMap.empty():MapValues(function(value: any)
			calls += 1
			return value
		end)

		expect(rawequal(map, HashMap.empty())).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		map:MapValues(function(value: number)
			return value * 10
		end)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
	end)

	it("should return a map that changes do not carry over from", function()
		local map = HashMap.of("a", 1, "b", 2)
		local mapped = map:MapValues(function(value: number)
			return value * 10
		end)
		local grown = mapped:Updated("c", 30):Removed("a")

		expectEntries(grown, { { "b", 20 }, { "c", 30 } })
		expectEntries(mapped, { { "a", 10 }, { "b", 20 } })
		expectEntries(map, { { "a", 1 }, { "b", 2 } })
	end)

	it("should return a map that is immutable", function()
		local map: any = HashMap.of("a", 1):MapValues(tostring)

		expect(table.isfrozen(map)).toBe(true)
		expect(table.isfrozen(map._keys)).toBe(true)
		expect(table.isfrozen(map._values)).toBe(true)
	end)

	it("should reject an f that returns nil", function()
		expect(function()
			HashMap.of("a", 1, "b", 2):MapValues(function(value: number): any
				if value == 2 then
					return nil
				end

				return value
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):MapValues(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():MapValues(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:Transform(f)", function()
	it("should give f the key and the value of every entry, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):Transform(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return 0
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should keep the keys in their order and hold what f returns as their values", function()
		local map = HashMap.of("c", 3, "a", 1, "b", 2):Transform(function(key: string, value: number)
			return key .. tostring(value)
		end)

		expectEntries(map, { { "c", "c3" }, { "a", "a1" }, { "b", "b2" } })
	end)

	it("should use only the first value that f returns", function()
		local map = HashMap.of("a", 1):Transform(function(key: string, _value: number)
			return key, "extra"
		end :: any)

		expectEntries(map, { { "a", "a" } })
	end)

	it("should hold false and NaN when f returns them", function()
		local falses = HashMap.of("a", 1, "b", 2):Transform(function(_key: string, value: number)
			return value > 1
		end)
		local nans = HashMap.of("a", 1):Transform(function(_key: string, _value: number)
			return NAN
		end)
		local value = nans:Apply("a")

		expectEntries(falses, { { "a", false }, { "b", true } })
		expect(value ~= value).toBe(true)
	end)

	it("should still find keys that are value objects by value", function()
		local map = mapOf(pairOf(1, 1), 1, pairOf(2, 2), 2):Transform(function(key: any, value: number)
			return key[1] + value
		end)

		expect(map:Apply(pairOf(1, 1))).toBe(2)
		expect(map:Apply(pairOf(2, 2))).toBe(4)
		expect(map:Values()).toEqual({ 2, 4 })
	end)

	it("should not compare the keys with each other", function()
		local map, comparisons, counted = countedMap(20)
		local before = comparisons()
		local transformed = map:Transform(function(key: any, value: number)
			return key.name .. ":" .. tostring(value)
		end)

		expect(comparisons() - before).toBeLessThanOrEqual(20)
		expect(transformed:Size()).toBe(20)
		expect(transformed:Apply(counted("7"))).toBe("7:7")
		expect(transformed:Contains(counted("21"))).toBe(false)
	end)

	it("should return the empty map for the empty map without calling f", function()
		local calls = 0
		local map = HashMap.empty():Transform(function(_key: any, value: any)
			calls += 1
			return value
		end)

		expect(rawequal(map, HashMap.empty())).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		local transformed = map:Transform(function(_key: string, value: number)
			return value * 10
		end)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expectEntries(transformed:Removed("a"), { { "b", 20 } })
		expectEntries(transformed, { { "a", 10 }, { "b", 20 } })
	end)

	it("should reject an f that returns nil", function()
		expect(function()
			HashMap.of("a", 1):Transform(function(_key: string, _value: number): any
				return nil
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Transform(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():Transform(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:FlatMap(f)", function()
	it("should give f the key and the value of every entry, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1):FlatMap(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return {}
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 } } :: { { any } })
	end)

	it("should join the entries that f returns for every entry, in order", function()
		local map = HashMap.of("a", 1, "b", 2):FlatMap(function(key: string, value: number)
			return { pairOf(key, value), pairOf(key .. key, value * 11) }
		end)

		expectEntries(map, { { "a", 1 }, { "aa", 11 }, { "b", 2 }, { "bb", 22 } })
	end)

	it("should hold a key that occurs more than once at the position of the first, with the last value", function()
		local map = HashMap.of("a", 1, "b", 2, "c", 3):FlatMap(function(key: string, value: number)
			return { pairOf("last", key), pairOf(key, value), pairOf("total", value) }
		end)

		expectEntries(map, { { "last", "c" }, { "a", 1 }, { "total", 3 }, { "b", 2 }, { "c", 3 } })
	end)

	it("should accept a map, an option and any other collection of tuples from f", function()
		expectEntries(
			HashMap.of("a", 1, "b", 2):FlatMap(function(key: string, value: number)
				return HashMap.of(key, value, value, key)
			end),
			{ { "a", 1 }, { 1, "a" }, { "b", 2 }, { 2, "b" } }
		)
		expectEntries(
			HashMap.of("a", 1, "b", 2, "c", 3):FlatMap(function(key: string, value: number)
				return Option.when(value ~= 2, function()
					return pairOf(key, value * 10)
				end)
			end),
			{ { "a", 10 }, { "c", 30 } }
		)
		expectEntries(
			HashMap.of("a", 1):FlatMap(function(key: string, value: number)
				return bagOf(pairOf(key, value), pairOf("x", 0))
			end),
			{ { "a", 1 }, { "x", 0 } }
		)
		expectEntries(
			HashMap.of("a", 1):FlatMap(function(key: string, value: number)
				return HashSet.of(pairOf(key, value))
			end),
			{ { "a", 1 } }
		)
	end)

	it("should return the empty map when f returns nothing for every entry", function()
		local map = HashMap.of("a", 1, "b", 2):FlatMap(function(_key: string, _value: number)
			return HashMap.empty()
		end)

		expect(rawequal(map, HashMap.empty())).toBe(true)
	end)

	it("should compare new keys that are value objects by value", function()
		local map = HashMap.of("a", 1, "b", 2):FlatMap(function(key: string, value: number)
			return { pairOf(pairOf(0, 0), key), pairOf(pairOf(value, value), key) }
		end)

		expect(map:Size()).toBe(3)
		expect(map:Values()).toEqual({ "b", "a", "b" })
		expect(map:Apply(pairOf(0, 0))).toBe("b")
		expect(map:Apply(pairOf(1, 1))).toBe("a")
	end)

	it("should use only the first value that f returns", function()
		local map = HashMap.of("a", 1):FlatMap(function(key: string, value: number)
			return { pairOf(key, value) }, { pairOf("extra", 0) }
		end)

		expectEntries(map, { { "a", 1 } })
	end)

	it("should not call f for the empty map", function()
		local calls = 0
		local map = HashMap.empty():FlatMap(function(key: any, value: any)
			calls += 1
			return { pairOf(key, value) }
		end)

		expect(map:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should not keep the arrays and the tuples that f returns", function()
		local tuple = pairOf("x", 1)
		local returned = { tuple }
		local map = HashMap.of("a", 1):FlatMap(function(_key: string, _value: number)
			return returned
		end)
		tuple[2] = 99
		returned[1] = pairOf("z", 0)

		expectEntries(map, { { "x", 1 } })
		expect(table.isfrozen(returned)).toBe(false)
		expect(table.isfrozen(tuple)).toBe(false)
	end)

	it("should leave the map it is called on, and a map that f returns, unchanged", function()
		local map = HashMap.of("a", 1, "b", 2)
		local other = HashMap.of("x", 0)
		map:FlatMap(function(key: string, value: number)
			return if key == "a" then other else { pairOf("y", value) }
		end)

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expectEntries(other, { { "x", 0 } })
		expect(other:Contains("y")).toBe(false)
	end)

	it("should satisfy the monad laws", function()
		local function both(key: string, value: number)
			return HashMap.of(key, value, key .. "!", value + 1)
		end
		local function tens(key: string, value: number)
			return HashMap.of(key, value * 10, "sum", value)
		end
		local map = HashMap.of("a", 1, "b", 2, "c", 3)

		expect(HashMap.of("k", 5):FlatMap(both) == both("k", 5)).toBe(true)
		expect(map:FlatMap(function(key: string, value: number)
			return HashMap.of(key, value)
		end) == map).toBe(true)
		expect(map:FlatMap(both):FlatMap(tens) == map:FlatMap(function(key: string, value: number)
			return both(key, value):FlatMap(tens)
		end)).toBe(true)
	end)

	it("should reject an f that does not return something iterable", function()
		expect(function()
			HashMap.of("a", 1):FlatMap(function(_key: string, value: number)
				return value
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(_key: string, _value: number)
				return nil
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, value: number)
				return pairOf(key, value)
			end)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject an element of what f returns that is not a tuple of two", function()
		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, _value: number)
				return { key }
			end)
		end).toThrow("[HashMap.FlatMap] - expected a Tuple of 2, got a")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, value: number)
				return { Tuple.new(key, value, 3) }
			end)
		end).toThrow("[HashMap.FlatMap] - expected a Tuple of 2, got (a, 1, 3)")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, _value: number)
				return Option.some(key)
			end)
		end).toThrow("[HashMap.FlatMap] - expected a Tuple of 2, got a")
	end)

	it("should reject nil and NaN as a key, and nil as a value, in what f returns", function()
		expect(function()
			HashMap.of("a", 1):FlatMap(function(_key: string, value: number)
				return { Tuple.new(nil, value) }
			end)
		end).toThrow("nil cannot be a key")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(_key: string, value: number)
				return { Tuple.new(NAN, value) }
			end)
		end).toThrow("NaN cannot be a key")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, _value: number)
				return { Tuple.new(key, nil) }
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject an array from f that has a hole", function()
		local holey: { any } = { pairOf("b", 2) }
		holey[3] = pairOf("c", 3)

		expect(function()
			HashMap.of("a", 1):FlatMap(function(key: string, value: number)
				return { pairOf(key, value), nil, pairOf(key, value) } :: { any }
			end)
		end).toThrow("nil cannot be an element")
		expect(function()
			HashMap.of("a", 1):FlatMap(function(_key: string, _value: number)
				return holey
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should read only the positions of an array from f that also has other keys", function()
		local returned: any = { pairOf("b", 2) }
		returned.name = "extra"

		local map = HashMap.of("a", 1):FlatMap(function(_key: string, _value: number)
			return returned
		end)

		expectEntries(map, { { "b", 2 } })
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():FlatMap(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:Filter(predicate)", function()
	it("should keep the entries that pass, in order", function()
		expectEntries(HashMap.of("e", 5, "d", 40, "c", 3, "b", 20, "a", 1):Filter(isBig), { { "d", 40 }, { "b", 20 } })
	end)

	it("should give the predicate the key and the value of every entry once, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):Filter(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return true
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should let the predicate decide by the key", function()
		expectEntries(
			HashMap.of("a", 1, "b", 2, "c", 3):Filter(function(key: string, _value: number)
				return key ~= "b"
			end),
			{ { "a", 1 }, { "c", 3 } }
		)
	end)

	it("should return the empty map when nothing passes", function()
		expect(rawequal(HashMap.of("a", 1, "b", 3):Filter(isBig), HashMap.empty())).toBe(true)
		expect(rawequal(HashMap.empty():Filter(isBig), HashMap.empty())).toBe(true)
	end)

	it("should return the map itself when everything passes", function()
		local map = HashMap.of("a", 20, "b", 40)

		expect(rawequal(map:Filter(isBig), map)).toBe(true)
	end)

	it("should hold what it kept and nothing else when a few entries fail", function()
		local filtered = HashMap.from(numbered(10)):Filter(function(key: number, _value: number)
			return key ~= 5 and key ~= 10
		end)

		expect(filtered:Keys()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9 })
		expect(filtered:Values()).toEqual({ 2, 4, 6, 8, 12, 14, 16, 18 })
		expect(filtered:Contains(5)).toBe(false)
		expect(filtered:Contains(10)).toBe(false)
		expect(filtered:Get(5):IsEmpty()).toBe(true)
		expect(filtered:Apply(1)).toBe(2)
		expect(filtered:Apply(9)).toBe(18)
		expect(filtered:Updated(5, 0):Keys()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9, 5 })
	end)

	it("should hold what it kept and nothing else when most entries fail", function()
		local filtered = HashMap.from(numbered(10)):Filter(function(key: number, _value: number)
			return key == 5 or key == 10
		end)

		expectEntries(filtered, { { 5, 10 }, { 10, 20 } })
		expect(filtered:Contains(1)).toBe(false)
		expect(filtered:Contains(9)).toBe(false)
		expect(filtered:Updated(1, 0):Keys()).toEqual({ 5, 10, 1 })
	end)

	it("should hold what it kept when exactly half of the entries fail", function()
		local filtered = HashMap.of("a", 1, "b", 20, "c", 3, "d", 40):Filter(isBig)

		expectEntries(filtered, { { "b", 20 }, { "d", 40 } })
		expect(filtered:Contains("a")).toBe(false)
		expect(filtered:Contains("c")).toBe(false)
	end)

	it("should find the keys that are value objects that it kept, and not the others", function()
		local map = mapOf(pairOf(1, 1), 1, pairOf(2, 2), 2, pairOf(3, 3), 3, pairOf(4, 4), 4)

		local most = map:Filter(function(_key: any, value: number)
			return value ~= 2
		end)
		expect(most:Values()).toEqual({ 1, 3, 4 })
		expect(most:Contains(pairOf(2, 2))).toBe(false)
		expect(most:Apply(pairOf(1, 1))).toBe(1)
		expect(most:Apply(pairOf(4, 4))).toBe(4)
		expect(most:Updated(pairOf(2, 2), 0):Size()).toBe(4)

		local one = map:Filter(function(_key: any, value: number)
			return value == 2
		end)
		expect(one:Values()).toEqual({ 2 })
		expect(one:Apply(pairOf(2, 2))).toBe(2)
		expect(one:Contains(pairOf(1, 1))).toBe(false)
		expect(one:Updated(pairOf(1, 1), 0):Size()).toBe(2)
	end)

	it("should not compare the keys with each other", function()
		local map, comparisons, counted = countedMap(20)
		local before = comparisons()
		local half = map:Filter(function(_key: any, value: number)
			return value <= 10
		end)

		expect(comparisons() - before).toBeLessThanOrEqual(10)
		expect(half:Size()).toBe(10)
		expect(half:Contains(counted("11"))).toBe(false)
		expect(half:Apply(counted("10"))).toBe(10)

		local afterHalf = comparisons()
		local most = map:Filter(function(_key: any, value: number)
			return value > 5
		end)

		expect(comparisons() - afterHalf).toBeLessThanOrEqual(15)
		expect(most:Size()).toBe(15)
		expect(most:Contains(counted("5"))).toBe(false)
		expect(most:Apply(counted("6"))).toBe(6)
	end)

	it("should keep entries whose key or value is false", function()
		local map = mapOf(false, 1, "a", false, "b", 2)

		expectEntries(
			map:Filter(function(_key: any, value: any)
				return value ~= 2
			end),
			{ { false, 1 }, { "a", false } }
		)
	end)

	it("should use only the first value that the predicate returns", function()
		local filtered = HashMap.of("a", 1, "b", 2):Filter(function(key: string, _value: number)
			return key == "b", true
		end :: any)

		expectEntries(filtered, { { "b", 2 } })
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.from(numbered(5))
		map:Filter(function(key: number, _value: number)
			return key % 2 == 0
		end)
		map:Filter(function(key: number, _value: number)
			return key ~= 3
		end)

		expectEntries(map, { { 1, 2 }, { 2, 4 }, { 3, 6 }, { 4, 8 }, { 5, 10 } })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Filter(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():Filter(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:FilterNot(predicate)", function()
	it("should keep the entries that fail, in order", function()
		expectEntries(HashMap.of("e", 5, "d", 40, "c", 3, "b", 20, "a", 1):FilterNot(isBig), {
			{ "e", 5 },
			{ "c", 3 },
			{ "a", 1 },
		})
	end)

	it("should give the predicate the key and the value of every entry once, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1):FilterNot(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return true
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 } } :: { { any } })
	end)

	it("should return the empty map when everything passes, and the map itself when nothing does", function()
		local big = HashMap.of("a", 20, "b", 40)
		local small = HashMap.of("a", 1, "b", 3)

		expect(rawequal(big:FilterNot(isBig), HashMap.empty())).toBe(true)
		expect(rawequal(small:FilterNot(isBig), small)).toBe(true)
		expect(rawequal(HashMap.empty():FilterNot(isBig), HashMap.empty())).toBe(true)
	end)

	it("should hold what it kept and nothing else when a few entries pass", function()
		local filtered = HashMap.from(numbered(10)):FilterNot(function(key: number, _value: number)
			return key == 5
		end)

		expect(filtered:Size()).toBe(9)
		expect(filtered:Contains(5)).toBe(false)
		expect(filtered:Apply(4)).toBe(8)
		expect(filtered:Values()).toEqual({ 2, 4, 6, 8, 12, 14, 16, 18, 20 })
		expect(filtered:Updated(5, 0):Keys()).toEqual({ 1, 2, 3, 4, 6, 7, 8, 9, 10, 5 })
	end)

	it("should hold what it kept and nothing else when most entries pass", function()
		local filtered = HashMap.from(numbered(10)):FilterNot(function(key: number, _value: number)
			return key ~= 5
		end)

		expectEntries(filtered, { { 5, 10 } })
		expect(filtered:Contains(4)).toBe(false)
		expect(filtered:Updated(4, 0):Keys()).toEqual({ 5, 4 })
	end)

	it("should hold what Filter leaves out", function()
		local map = HashMap.of("a", 1, "b", 20, "c", 3)

		expect(map:FilterNot(isBig) == map:RemovedAll(map:Filter(isBig):Keys())).toBe(true)
		expect(map:FilterNot(isBig):Concat(map:Filter(isBig)) == map).toBe(true)
	end)

	it("should not compare the keys with each other", function()
		local map, comparisons, counted = countedMap(20)
		local before = comparisons()
		local filtered = map:FilterNot(function(_key: any, value: number)
			return value % 2 == 0
		end)

		expect(comparisons() - before).toBeLessThanOrEqual(10)
		expect(filtered:Size()).toBe(10)
		expect(filtered:Contains(counted("4"))).toBe(false)
		expect(filtered:Apply(counted("3"))).toBe(3)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):FilterNot(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():FilterNot(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		local map = HashMap.of("e", 5, "d", 40, "c", 3, "b", 20)

		expectEntries(map:WithFilter(isBig), { { "d", 40 }, { "b", 20 } })
		expect(map:WithFilter(isBig) == map:Filter(isBig)).toBe(true)
		expect(rawequal(HashMap.empty():WithFilter(isBig), HashMap.empty())).toBe(true)
	end)

	it("should give the predicate the key and the value as two arguments", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1):WithFilter(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return true
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 } } :: { { any } })
	end)

	it("should return the map itself when everything passes", function()
		local map = HashMap.of("a", 20)

		expect(rawequal(map:WithFilter(isBig), map)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):WithFilter(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:Partition(predicate)", function()
	it("should split the map into the entries that pass and the entries that fail", function()
		local big, small = HashMap.of("e", 5, "d", 40, "c", 3, "b", 20, "a", 1):Partition(isBig)

		expectEntries(big, { { "d", 40 }, { "b", 20 } })
		expectEntries(small, { { "e", 5 }, { "c", 3 }, { "a", 1 } })
	end)

	it("should find every key in exactly one of the two maps", function()
		local evens, odds = HashMap.from(numbered(7)):Partition(function(key: number, _value: number)
			return key % 2 == 0
		end)

		for key = 1, 7 do
			expect(evens:Contains(key)).toBe(key % 2 == 0)
			expect(odds:Contains(key)).toBe(key % 2 == 1)
		end
		expect(evens:Values()).toEqual({ 4, 8, 12 })
		expect(odds:Values()).toEqual({ 2, 6, 10, 14 })
		expect(evens:Updated(1, 0):Keys()).toEqual({ 2, 4, 6, 1 })
		expect(odds:Updated(2, 0):Keys()).toEqual({ 1, 3, 5, 7, 2 })
	end)

	it("should find the keys that are value objects in the map they went to", function()
		local small, large = mapOf(pairOf(1, 1), 1, pairOf(2, 2), 2, pairOf(3, 3), 3):Partition(
			function(_key: any, value: number)
				return value < 2
			end
		)

		expect(small:Values()).toEqual({ 1 })
		expect(small:Apply(pairOf(1, 1))).toBe(1)
		expect(small:Contains(pairOf(2, 2))).toBe(false)
		expect(large:Values()).toEqual({ 2, 3 })
		expect(large:Contains(pairOf(1, 1))).toBe(false)
		expect(large:Apply(pairOf(2, 2))).toBe(2)
		expect(large:Apply(pairOf(3, 3))).toBe(3)
	end)

	it("should not compare the keys with each other", function()
		local map, comparisons, counted = countedMap(20)
		local before = comparisons()
		local small, large = map:Partition(function(_key: any, value: number)
			return value < 11
		end)

		expect(comparisons() - before).toBeLessThanOrEqual(20)
		expect(small:Size()).toBe(10)
		expect(large:Size()).toBe(10)
		expect(small:Contains(counted("11"))).toBe(false)
		expect(large:Apply(counted("20"))).toBe(20)
	end)

	it("should return the map itself and the empty map when nothing goes to one side", function()
		local map = HashMap.of("a", 20, "b", 40)
		local big, small = map:Partition(isBig)

		expect(rawequal(big, map)).toBe(true)
		expect(rawequal(small, HashMap.empty())).toBe(true)

		local none, all = map:Partition(function(_key: string, _value: number)
			return false
		end)

		expect(rawequal(none, HashMap.empty())).toBe(true)
		expect(rawequal(all, map)).toBe(true)

		local first, second = HashMap.empty():Partition(isBig)

		expect(first:IsEmpty()).toBe(true)
		expect(second:IsEmpty()).toBe(true)
	end)

	it("should give the predicate the key and the value of every entry once, in order", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):Partition(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return select("#", ...) > 5
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should leave the map it is called on unchanged", function()
		local map = HashMap.of("a", 1, "b", 20, "c", 3)
		map:Partition(isBig)

		expectEntries(map, { { "a", 1 }, { "b", 20 }, { "c", 3 } })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Partition(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():Partition(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:ForEach(f)", function()
	it("should call f with the key and the value of every entry, in the order of the keys", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1, "b", 2):ForEach(function(...: any)
			table.insert(seen, { select("#", ...), ... })
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should call f with keys and values that are false", function()
		local seen: { { any } } = {}
		mapOf(false, 1, "a", false):ForEach(function(key: any, value: any)
			table.insert(seen, { key, value })
		end)

		expect(seen).toEqual({ { false, 1 }, { "a", false } } :: { { any } })
	end)

	it("should call f with the value that a key was given last", function()
		local seen: { { any } } = {}
		HashMap.of("a", 1, "b", 2):Updated("a", 3):ForEach(function(key: string, value: number)
			table.insert(seen, { key, value } :: { any })
		end)

		expect(seen).toEqual({ { "a", 3 }, { "b", 2 } } :: { { any } })
	end)

	it("should not call f for the empty map", function()
		local calls = 0
		HashMap.empty():ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing", function()
		expect(select(
			"#",
			HashMap.of("a", 1):ForEach(function(key: string, _value: number)
				return key
			end :: any)
		)).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():ForEach(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:Exists(predicate)", function()
	it("should be true when an entry passes", function()
		expect(HashMap.of("a", 1, "b", 20):Exists(isBig)).toBe(true)
		expect(HashMap.of("a", 20):Exists(isBig)).toBe(true)
	end)

	it("should be false when no entry passes, and for the empty map", function()
		expect(HashMap.of("a", 1, "b", 3):Exists(isBig)).toBe(false)
		expect(HashMap.empty():Exists(isBig)).toBe(false)
	end)

	it("should give the predicate the key and the value, and stop at the first entry that passes", function()
		local seen: { { any } } = {}
		local result = HashMap.of("a", 1, "b", 2, "c", 3):Exists(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return select(1, ...) == "b"
		end)

		expect(result).toBe(true)
		expect(seen).toEqual({ { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Exists(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():Exists(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:ForAll(predicate)", function()
	it("should be true when every entry passes, and for the empty map", function()
		expect(HashMap.of("a", 20, "b", 40):ForAll(isBig)).toBe(true)
		expect(HashMap.empty():ForAll(isBig)).toBe(true)
	end)

	it("should be false when an entry fails", function()
		expect(HashMap.of("a", 20, "b", 3, "c", 40):ForAll(isBig)).toBe(false)
		expect(HashMap.of("a", 1):ForAll(isBig)).toBe(false)
	end)

	it("should give the predicate the key and the value, and stop at the first entry that fails", function()
		local seen: { { any } } = {}
		local result = HashMap.of("a", 1, "b", 2, "c", 3):ForAll(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return select(1, ...) ~= "b"
		end)

		expect(result).toBe(false)
		expect(seen).toEqual({ { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):ForAll(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():ForAll(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:Count(predicate)", function()
	it("should count the entries that pass", function()
		expect(HashMap.of("a", 1, "b", 20, "c", 3, "d", 40):Count(isBig)).toBe(2)
		expect(HashMap.of("a", 20, "b", 40):Count(isBig)).toBe(2)
		expect(HashMap.of("a", 1):Count(isBig)).toBe(0)
		expect(HashMap.empty():Count(isBig)).toBe(0)
	end)

	it("should give the predicate the key and the value of every entry once", function()
		local seen: { { any } } = {}
		HashMap.of("c", 3, "a", 1):Count(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return true
		end)

		expect(seen).toEqual({ { 2, "c", 3 }, { 2, "a", 1 } } :: { { any } })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Count(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():Count(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:Find(predicate)", function()
	it("should return a Some holding a tuple of the first entry that passes, in the order of the keys", function()
		local found = HashMap.of("a", 1, "b", 20, "c", 30):Find(isBig)
		local entry: any = found:Get()

		expect(found:IsDefined()).toBe(true)
		expect(Tuple.isTuple(entry)).toBe(true)
		expect(entry.n).toBe(2)
		expect(entry[1]).toBe("b")
		expect(entry[2]).toBe(20)
		expect((found :: any) == Option.some(pairOf("b", 20))).toBe(true)
	end)

	it("should return None when no entry passes", function()
		expect(HashMap.of("a", 1, "b", 3):Find(isBig):IsEmpty()).toBe(true)
		expect(HashMap.empty():Find(isBig):IsEmpty()).toBe(true)
	end)

	it("should find an entry whose key and value are false", function()
		local found = mapOf("a", 1, false, false):Find(function(key: any, _value: any)
			return key == false
		end)
		local entry: any = found:Get()

		expect(found:IsDefined()).toBe(true)
		expect(entry.n).toBe(2)
		expect(entry[1]).toBe(false)
		expect(entry[2]).toBe(false)
	end)

	it("should give the predicate the key and the value, and stop at the first entry that passes", function()
		local seen: { { any } } = {}
		HashMap.of("a", 1, "b", 2, "c", 3):Find(function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return select(1, ...) == "b"
		end)

		expect(seen).toEqual({ { 2, "a", 1 }, { 2, "b", 2 } } :: { { any } })
	end)

	it("should return a tuple that can be changed without changing the map", function()
		local map = HashMap.of("a", 20)
		local entry: any = map:Find(isBig):Get()
		entry[1] = "z"
		entry[2] = 99

		expectEntries(map, { { "a", 20 } })
		expect(rawequal(map:Find(isBig):Get(), entry)).toBe(false)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			HashMap.of("a", 1):Find(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			HashMap.empty():Find(nil :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("HashMap:FoldLeft(zero, f)", function()
	it("should combine the entries in the order in which the keys were added", function()
		local result = HashMap.of("c", 3, "a", 1, "b", 2)
			:FoldLeft("", function(text: string, key: string, value: number)
				return text .. key .. tostring(value)
			end)

		expect(result).toBe("c3a1b2")
	end)

	it("should give f the value so far, the key and the value", function()
		local seen: { { any } } = {}
		local result = HashMap.of("a", 1, "b", 2):FoldLeft(10, function(...: any)
			table.insert(seen, { select("#", ...), ... })
			return select(1, ...) - select(3, ...)
		end)

		expect(result).toBe(7)
		expect(seen).toEqual({ { 3, 10, "a", 1 }, { 3, 9, "b", 2 } } :: { { any } })
	end)

	it("should return zero for the empty map without calling f", function()
		local calls = 0
		local function count(total: any, _key: any, _value: any): any
			calls += 1
			return total
		end

		expect(HashMap.empty():FoldLeft(7, count)).toBe(7)
		expect(HashMap.empty():FoldLeft(nil, count)).toBeNil()
		expect(calls).toBe(0)
	end)

	it("should use only the first value that f returns", function()
		local result = HashMap.of("a", 1, "b", 2):FoldLeft(
			0,
			function(total: number, _key: string, value: number)
				return total + value, "extra"
			end :: any
		)

		expect(result).toBe(3)
	end)

	it("should return exactly one value when f returns several or none", function()
		local map = HashMap.of("a", 1, "b", 2)
		local function several(total: number, _key: string, value: number): (number, string)
			return total + value, "extra"
		end
		local function none(_total: number, _key: string, _value: number) end

		expect(countResults(map:FoldLeft(0, several :: any))).toBe(1)
		expect(countResults(map:FoldLeft(0, none :: any))).toBe(1)
		expect(map:FoldLeft(0, none :: any)).toBeNil()
		expect(countResults(HashMap.empty():FoldLeft(nil, several :: any))).toBe(1)
	end)

	it("should let the result be of another type than the keys and the values", function()
		local result = HashMap.of("a", 1, "b", 2)
			:FoldLeft({} :: { string }, function(texts: { string }, key: string, _value: number)
				table.insert(texts, key)
				return texts
			end)

		expect(result).toEqual({ "a", "b" })
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			HashMap.of("a", 1):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			HashMap.empty():FoldLeft(0, nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("HashMap:ToArray()", function()
	it("should return a tuple of the key and the value of every entry, in the order of the keys", function()
		local entries: { any } = HashMap.of("c", 3, "a", 1):Updated("c", 30):ToArray()

		expect(#entries).toBe(2)
		expect(Tuple.isTuple(entries[1])).toBe(true)
		expect(entries[1].n).toBe(2)
		expect(entries[1][1]).toBe("c")
		expect(entries[1][2]).toBe(30)
		expect(entries[2] == pairOf("a", 1)).toBe(true)
	end)

	it("should return an empty array for the empty map", function()
		expect(HashMap.empty():ToArray()).toEqual({})
	end)

	it("should return tuples that hold false", function()
		local entries: { any } = mapOf(false, false):ToArray()

		expect(entries[1].n).toBe(2)
		expect(entries[1][1]).toBe(false)
		expect(entries[1][2]).toBe(false)
	end)

	it("should return a new array of new tuples each time", function()
		local map = HashMap.of("a", 1)
		local first: { any } = map:ToArray()
		local second: { any } = map:ToArray()

		expect(rawequal(first, second)).toBe(false)
		expect(rawequal(first[1], second[1])).toBe(false)
		expect(rawequal(HashMap.empty():ToArray(), HashMap.empty():ToArray())).toBe(false)
	end)

	it("should return an array and tuples that can be changed without changing the map", function()
		local map = HashMap.of("a", 1, "b", 2)
		local entries: { any } = map:ToArray()

		expect(table.isfrozen(entries)).toBe(false)

		entries[1][1] = "z"
		entries[1][2] = 99
		entries[2] = pairOf("c", 3)
		table.insert(entries, pairOf("d", 4))

		expectEntries(map, { { "a", 1 }, { "b", 2 } })
		expect(map:Contains("z")).toBe(false)
		expect(map:ToArray()[1] == pairOf("a", 1)).toBe(true)
	end)

	it("should make the map an iterable of pairs for other collections", function()
		local pairs = HashSet.from(HashMap.of("a", 1, "b", 2))

		expect(pairs:Size()).toBe(2)
		expect(pairs:Contains(pairOf("a", 1))).toBe(true)
		expect(pairs:Contains(pairOf("b", 2))).toBe(true)
		expect(pairs:Contains(pairOf("a", 2))).toBe(false)
		expect(HashMap.from(pairs) == HashMap.of("a", 1, "b", 2)).toBe(true)
	end)
end)

describe("HashMap:ToTable()", function()
	it("should return a dictionary of the entries", function()
		expect(HashMap.of("a", 1, "b", 2):ToTable()).toEqual({ a = 1, b = 2 })
		expect(HashMap.of("a", 1, "b", 2):Updated("a", 3):ToTable()).toEqual({ a = 3, b = 2 })
		expect(HashMap.empty():ToTable()).toEqual({})
	end)

	it("should hold keys and values that are false", function()
		local dictionary = mapOf(false, 1, "a", false):ToTable()

		expect(dictionary[false]).toBe(1)
		expect(dictionary.a).toBe(false)
	end)

	it("should return a new table each time", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:ToTable(), map:ToTable())).toBe(false)
		expect(rawequal(HashMap.empty():ToTable(), HashMap.empty():ToTable())).toBe(false)
	end)

	it("should return a table that can be changed without changing the map", function()
		local map = HashMap.of("a", 1)
		local dictionary = map:ToTable()

		expect(table.isfrozen(dictionary)).toBe(false)

		dictionary.a = 99
		dictionary.b = 2

		expectEntries(map, { { "a", 1 } })
		expect(map:Contains("b")).toBe(false)
	end)

	it("should hold a key that is a value object as the object that the map holds", function()
		local key = pairOf(1, 2)
		local dictionary = mapOf(key, "a"):ToTable()

		expect(dictionary[key]).toBe("a")
		expect(dictionary[pairOf(1, 2)]).toBeNil()
	end)

	it("should undo fromTable", function()
		local dictionary = { a = 1, b = 2, c = 3 }

		expect(HashMap.fromTable(dictionary):ToTable()).toEqual(dictionary)
		expect(HashMap.fromTable(HashMap.of("a", 1, "b", 2):ToTable()) == HashMap.of("a", 1, "b", 2)).toBe(true)
	end)
end)

describe("HashMap:To(factory)", function()
	it("should hand itself to the factory and return what the factory returns", function()
		local map = HashMap.of("a", 1)
		local received
		local result = map:To({
			from = function(source: any)
				received = source
				return "built"
			end,
		})

		expect(result).toBe("built")
		expect(rawequal(received, map)).toBe(true)
	end)

	it("should return the map itself for its own class", function()
		local map = HashMap.of("a", 1)

		expect(rawequal(map:To(HashMap), map)).toBe(true)
	end)

	it("should return exactly one value when the factory returns several or none", function()
		local map = HashMap.of("a", 1)
		local several = {
			from = function(_source: any): (string, string)
				return "built", "extra"
			end,
		}
		local none = {
			from = function(_source: any) end,
		}

		expect(countResults(map:To(several :: any))).toBe(1)
		expect(map:To(several :: any)).toBe("built")
		expect(countResults(map:To(none :: any))).toBe(1)
		expect(map:To(none :: any)).toBeNil()
	end)

	it("should convert to a collection of pairs", function()
		local pairs = HashMap.of("a", 1, "b", 2):To(HashSet)

		expect(HashSet.isHashSet(pairs)).toBe(true)
		expect(pairs:Size()).toBe(2)
		expect(pairs:Contains(pairOf("b", 2))).toBe(true)
		expect(tostring(pairs)).toBe("HashSet((a, 1), (b, 2))")
	end)

	it("should reject a factory without a from function", function()
		expect(function()
			HashMap.of("a", 1):To({} :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashMap.of("a", 1):To({ from = 5 } :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashMap.of("a", 1):To(nil :: any)
		end).toThrow("Bad factory")
		expect(function()
			HashMap.of("a", 1):To(5 :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("HashMap equality", function()
	it("should be equal to a map of the same entries", function()
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("a", 1, "b", 2)).toBe(true)
		expect(HashMap.of("a", 1) == HashMap.from({ pairOf("a", 0), pairOf("a", 1) })).toBe(true)
		expect(HashMap.of("a", 1, "b", 2) ~= HashMap.of("a", 1, "b", 2)).toBe(false)
	end)

	it("should ignore the order of the entries", function()
		expect(HashMap.of("a", 1, "b", 2, "c", 3) == HashMap.of("c", 3, "a", 1, "b", 2)).toBe(true)
		expect(HashMap.of("a", 1, "b", 2):Removed("a"):Updated("a", 1) == HashMap.of("a", 1, "b", 2)).toBe(true)
	end)

	it("should not be equal to a map of another size", function()
		expect(HashMap.of("a", 1) == HashMap.of("a", 1, "b", 2)).toBe(false)
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("a", 1)).toBe(false)
		expect(HashMap.of("a", 1) == HashMap.empty()).toBe(false)
		expect(HashMap.empty() == HashMap.of("a", 1)).toBe(false)
	end)

	it("should not be equal to a map that has another value for a key", function()
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("a", 1, "b", 3)).toBe(false)
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("a", 9, "b", 2)).toBe(false)
		expect(HashMap.of("a", 1, "b", 2) ~= HashMap.of("a", 1, "b", 3)).toBe(true)
	end)

	it("should not be equal to a map of the same size that holds another key", function()
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("a", 1, "c", 2)).toBe(false)
		expect(HashMap.of("a", 1, "b", 2) == HashMap.of("c", 1, "b", 2)).toBe(false)
	end)

	it("should tell a value that is false apart from a key that is missing", function()
		expect(mapOf("a", false) == mapOf("a", false)).toBe(true)
		expect(mapOf("a", false) == mapOf("b", false)).toBe(false)
		expect(mapOf("a", false) == mapOf("a", true)).toBe(false)
		expect(mapOf(false, 1) == mapOf(false, 1)).toBe(true)
	end)

	it("should compare the sizes before any key or value", function()
		local counted, comparisons = newCounted()
		local small = mapOf(counted("a"), counted("x"))
		local large = mapOf(counted("a"), counted("x"), counted("b"), counted("y"))
		local before = comparisons()

		expect(small == large).toBe(false)
		expect(large == small).toBe(false)
		expect(comparisons()).toBe(before)
	end)

	it("should be equal to itself without comparing any key or value", function()
		local counted, comparisons = newCounted()
		local map = mapOf(counted("a"), counted("x"), counted("b"), counted("y"))
		local before = comparisons()

		expect(map == map).toBe(true)
		expect(comparisons()).toBe(before)
	end)

	it("should compare values with ==", function()
		expect(mapOf("a", pairOf(1, 2)) == mapOf("a", pairOf(1, 2))).toBe(true)
		expect(mapOf("a", pairOf(1, 2)) == mapOf("a", pairOf(2, 1))).toBe(false)
		expect(mapOf("a", Option.some(1)) == mapOf("a", Option.some(1))).toBe(true)
		expect(mapOf("a", HashSet.of(1, 2)) == mapOf("a", HashSet.of(2, 1))).toBe(true)
		expect(mapOf("a", HashMap.of("k", 1)) == mapOf("a", HashMap.of("k", 1))).toBe(true)
		expect(mapOf("a", HashMap.of("k", 1)) == mapOf("a", HashMap.of("k", 2))).toBe(false)
		expect(mapOf("a", {}) == mapOf("a", {})).toBe(false)
	end)

	it("should compare keys that are value objects by value", function()
		expect(mapOf(pairOf(1, 2), "a", pairOf(3, 4), "b") == mapOf(pairOf(3, 4), "b", pairOf(1, 2), "a")).toBe(true)
		expect(mapOf(pairOf(1, 2), "a") == mapOf(pairOf(2, 1), "a")).toBe(false)
		expect(mapOf(Point.new(1, 2), "a") == mapOf(Point.new(1, 2), "a")).toBe(true)
		expect(mapOf(Point.new(1, 2), "a") == mapOf(Point.new(1, 3), "a")).toBe(false)
	end)

	it("should not be equal to a separately built map when a value is NaN", function()
		local map = mapOf("a", NAN)

		expect(map == mapOf("a", NAN)).toBe(false)
		expect(map == map).toBe(true)
	end)

	it("should be equal to itself when a key holds NaN, and to a map with that same key", function()
		local key = Option.some(NAN)
		local map = mapOf(key, 1)

		expect(map == map).toBe(true)
		expect(map == mapOf(key, 1)).toBe(true)
		expect(map == mapOf(Option.some(NAN), 1)).toBe(false)
	end)

	it("should compare a value that holds NaN by that same object only", function()
		local value = Option.some(NAN)

		expect(mapOf("a", value) == mapOf("a", value)).toBe(true)
		expect(mapOf("a", value) == mapOf("a", Option.some(NAN))).toBe(false)
	end)

	it("should be equal to itself, and empty maps to each other", function()
		local map = HashMap.of("a", 1)

		expect(map == map).toBe(true)
		expect(HashMap.empty() == HashMap.empty()).toBe(true)
		expect(HashMap.of() == HashMap.from({})).toBe(true)
	end)

	it("should not be equal to a value of another kind", function()
		local map: any = HashMap.of("a", 1)
		local empty: any = HashMap.empty()
		local dictionary = { a = 1 }

		expect(map == dictionary).toBe(false)
		expect(map == 1).toBe(false)
		expect(map == "HashMap(a -> 1)").toBe(false)
		expect(map == nil).toBe(false)
		expect(map == HashSet.of(pairOf("a", 1))).toBe(false)
		expect(map == Option.some(pairOf("a", 1))).toBe(false)
		expect(empty == HashSet.empty()).toBe(false)
		expect(empty == Option.none()).toBe(false)
	end)

	it("should not error when the metamethod is called with a value of another kind", function()
		local map = HashMap.of("a", 1)
		local equals = (HashMap :: any).__eq

		expect(equals(map, 5)).toBe(false)
		expect(equals(map, nil)).toBe(false)
		expect(equals(map, "text")).toBe(false)
		expect(equals(map, { a = 1 })).toBe(false)
		expect(equals(map, HashSet.of(pairOf("a", 1)))).toBe(false)
		expect(equals(map, HashMap.of("a", 1))).toBe(true)
	end)
end)

describe("tostring(map)", function()
	it("should read like Scala", function()
		expect(tostring(HashMap.of("a", 1, "b", 2))).toBe("HashMap(a -> 1, b -> 2)")
		expect(tostring(HashMap.of("a", 1))).toBe("HashMap(a -> 1)")
		expect(tostring(HashMap.empty())).toBe("HashMap()")
	end)

	it("should show the entries in the order in which the keys were added", function()
		expect(tostring(HashMap.of("c", 3, "a", 1):Updated("c", 0):Updated("b", 2))).toBe(
			"HashMap(c -> 0, a -> 1, b -> 2)"
		)
	end)

	it("should show a tuple in parentheses, as a key, as a value and inside another tuple", function()
		expect(tostring(mapOf(pairOf(1, 2), "a"))).toBe("HashMap((1, 2) -> a)")
		expect(tostring(mapOf("a", pairOf(1, 2)))).toBe("HashMap(a -> (1, 2))")
		expect(tostring(mapOf(pairOf(1, pairOf(2, 3)), pairOf(pairOf(4, 5), 6)))).toBe(
			"HashMap((1, (2, 3)) -> ((4, 5), 6))"
		)
	end)

	it("should show other values as tostring does", function()
		expect(tostring(mapOf(false, true, 1.5, Option.some(1), Option.none(), HashSet.of(1, 2)))).toBe(
			"HashMap(false -> true, 1.5 -> Some(1), None -> HashSet(1, 2))"
		)
		expect(tostring(mapOf("in", HashMap.of("a", 1), Point.new(1, 2), "p"))).toBe(
			"HashMap(in -> HashMap(a -> 1), Point(1, 2) -> p)"
		)
	end)
end)

describe("iterating a map", function()
	it("should yield the key and the value of every entry, in the order of the keys", function()
		local seen: { { any } } = {}
		for key, value in HashMap.of("c", 3, "a", 1, "b", 2):Updated("c", 30) do
			table.insert(seen, { key, value })
		end

		expect(seen).toEqual({ { "c", 30 }, { "a", 1 }, { "b", 2 } } :: { { any } })
	end)

	it("should yield two values for each step", function()
		local thirds: { any } = {}
		for _, _, third in HashMap.of("a", 1, "b", 2) :: any do
			table.insert(thirds, third == nil)
		end

		local iterator = (HashMap :: any).__iter(HashMap.of("a", 1))

		expect(thirds).toEqual({ true, true })
		expect(select("#", iterator())).toBe(2)
		expect(select("#", iterator())).toBe(2)
	end)

	it("should go on past a key and a value that are false", function()
		local seen: { { any } } = {}
		for key, value in mapOf(false, 1, "a", false, "b", 2) do
			table.insert(seen, { key, value })
		end

		expect(seen).toEqual({ { false, 1 }, { "a", false }, { "b", 2 } } :: { { any } })
	end)

	it("should not visit the empty map", function()
		local visits = 0
		for _ in HashMap.empty() do
			visits += 1
		end

		expect(visits).toBe(0)
	end)

	it("should start again from the first entry for every loop", function()
		local map = HashMap.of("a", 1, "b", 2)
		local seen: { string } = {}
		for outer in map do
			for inner, value in map do
				table.insert(seen, outer .. inner .. tostring(value))
			end
		end

		expect(seen).toEqual({ "aa1", "ab2", "ba1", "bb2" })
	end)
end)

describe("HashMap in a For comprehension", function()
	it("should run a generator with a guard, a definition and a yield", function()
		local stock = HashMap.of("apple", 3, "pear", 0, "fig", 12)

		local result = For.new()
			:Bind(stock)
			:If(function(_name: string, count: number)
				return count > 0
			end)
			:Let(function(_name: string, count: number)
				return count * 2
			end)
			:Yield(function(name: string, _count: number, doubled: number)
				return name, doubled
			end)

		local byHand = stock
			:WithFilter(function(_name: string, count: number)
				return count > 0
			end)
			:Map(function(name: string, count: number)
				return Tuple.new(name, count, count * 2), true
			end)
			:Map(function(bindings: any, _marker: boolean)
				return bindings[1], bindings[3]
			end)

		expect(HashMap.isHashMap(result)).toBe(true)
		expectEntries(result, { { "apple", 6 }, { "fig", 24 } })
		expect(result == byHand).toBe(true)
	end)

	it("should yield a key and a value for every entry back into a map", function()
		local map = HashMap.of("a", 1, "b", 2)

		local result = For.new():Bind(map):Yield(function(key: string, value: number)
			return value, key
		end)

		expect(HashMap.isHashMap(result)).toBe(true)
		expectEntries(result, { { 1, "a" }, { 2, "b" } })
		expect(result == map:Map(function(key: string, value: number)
			return value, key
		end)).toBe(true)
	end)

	it("should run a definition that directly follows the generator", function()
		local map = HashMap.of("a", 1, "b", 2)

		local result = For.new()
			:Bind(map)
			:Let(function(key: string, value: number)
				return key .. tostring(value)
			end)
			:Yield(function(_key: string, value: number, label: string)
				return label, value * 10
			end)

		local byHand = map:Map(function(key: string, value: number)
			return Tuple.new(key, value, key .. tostring(value)), true
		end):Map(function(bindings: any, _marker: boolean)
			return bindings[3], bindings[2] * 10
		end)

		expectEntries(result, { { "a1", 10 }, { "b2", 20 } })
		expect(result == byHand).toBe(true)
	end)

	it("should run guards and definitions that follow a definition", function()
		local seen: { { any } } = {}

		local result = For.new()
			:Bind(HashMap.of("a", 1, "b", 2, "c", 3))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:Let(function(key: string, _value: number, tens: number)
				return key .. tostring(tens)
			end)
			:If(function(...: any)
				table.insert(seen, { select("#", ...), ... })
				return select(3, ...) > 10
			end)
			:Let(function(_key: string, value: number, tens: number, _label: string)
				return tens + value
			end)
			:Yield(function(_key: string, _value: number, _tens: number, label: string, sum: number)
				return label, sum
			end)

		expectEntries(result, { { "b20", 22 }, { "c30", 33 } })
		expect(seen).toEqual(
			{ { 4, "a", 1, 10, "a10" }, { 4, "b", 2, 20, "b20" }, { 4, "c", 3, 30, "c30" } } :: { { any } }
		)
	end)

	it("should keep entries apart whose definitions are equal", function()
		local result = For.new()
			:Bind(HashMap.of("a", 1, "b", 1))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:Yield(function(key: string, _value: number, tens: number)
				return key, tens
			end)

		expectEntries(result, { { "a", 10 }, { "b", 10 } })
	end)

	it("should run two generators as a FlatMap around a Map", function()
		local prices = HashMap.of("apple", 3, "fig", 12)
		local sizes = HashMap.of("small", 1, "large", 2)

		local result = For.new()
			:Bind(prices)
			:Bind(sizes)
			:If(function(_fruit: string, price: number, _size: string, factor: number)
				return price * factor < 20
			end)
			:Yield(function(fruit: string, price: number, size: string, factor: number)
				return size .. " " .. fruit, price * factor
			end)

		local byHand = prices:FlatMap(function(fruit: string, price: number)
			return sizes
				:WithFilter(function(_size: string, factor: number)
					return price * factor < 20
				end)
				:Map(function(size: string, factor: number)
					return size .. " " .. fruit, price * factor
				end)
		end)

		expectEntries(result, { { "small apple", 3 }, { "large apple", 6 }, { "small fig", 12 } })
		expect(result == byHand).toBe(true)
	end)

	it("should let a generator depend on the entry of the one before it", function()
		local result = For.new()
			:Bind(HashMap.of("a", 2, "b", 1))
			:Bind(function(key: string, count: number)
				return HashMap.of(key, count, string.rep(key, count), count * 10)
			end)
			:Yield(function(_key: string, _count: number, name: string, amount: number)
				return name, amount
			end)

		expectEntries(result, { { "a", 2 }, { "aa", 20 }, { "b", 10 } })
	end)

	it("should hold a key that is yielded more than once at the position of the first, with the last value", function()
		local result = For.new():Bind(HashMap.of("a", 1, "b", 2, "c", 3)):Yield(function(key: string, value: number)
			return value % 2, key
		end)

		expectEntries(result, { { 1, "c" }, { 0, "b" } })
	end)

	it("should take the tuple of an option that a later generator returns", function()
		local result = For.new()
			:Bind(HashMap.of("a", 1, "b", 2, "c", 3))
			:Bind(function(_key: string, value: number)
				return Option.when(value ~= 2, function()
					return value * 100
				end)
			end)
			:Yield(function(key: string, _value: number, hundreds: number)
				return Tuple.new(key, hundreds)
			end)

		expectEntries(result, { { "a", 100 }, { "c", 300 } })
	end)

	it("should pass its pairs on to a set that comes before it", function()
		local result = For.new()
			:Bind(HashSet.of(1, 2))
			:Bind(function(factor: number)
				return HashMap.of("a", factor, "b", factor * 10)
			end)
			:Yield(function(_factor: number, key: string, value: number)
				return key, value
			end)

		expect(HashSet.isHashSet(result)).toBe(true)
		expect(tostring(result)).toBe("HashSet((a, 1), (b, 10), (a, 2), (b, 20))")
	end)

	it("should call ForEach for a comprehension without a yield", function()
		local seen: { { any } } = {}
		For.new()
			:Bind(HashMap.of("a", 1, "b", 2))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:Bind(HashMap.of("x", true))
			:ForEach(function(...: any)
				table.insert(seen, { select("#", ...), ... })
			end)

		expect(seen).toEqual({ { 5, "a", 1, 10, "x", true }, { 5, "b", 2, 20, "x", true } } :: { { any } })
	end)

	it("should return the empty map when a generator is empty", function()
		local calls = 0
		local result = For.new()
			:Bind(HashMap.of("a", 1))
			:Bind(HashMap.empty())
			:Yield(function(key: string, value: number, _otherKey: any, _otherValue: any)
				calls += 1
				return key, value
			end)

		expect(rawequal(result, HashMap.empty())).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should reject a yield of one value, because a map is built from a key and a value", function()
		expect(function()
			For.new():Bind(HashMap.of("a", 1)):Yield(function(key: string, _value: number)
				return key
			end)
		end).toThrow("nil cannot be a value")
	end)
end)
