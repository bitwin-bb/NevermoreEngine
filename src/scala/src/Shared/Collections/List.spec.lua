--!strict
--[[
	@class List.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local Jest = require("Jest")
local List = require("List")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

local function add(a: number, b: number): number
	return a + b
end

local function counter(result: boolean): (() -> any, () -> number)
	local comparisons = 0
	local Counted = {}
	Counted.__eq = function(): boolean
		comparisons += 1
		return result
	end

	return function(): any
		return setmetatable({}, Counted)
	end, function(): number
		return comparisons
	end
end

local function equalKeys(calls: { string }): () -> any
	local Key = {}
	Key.__eq = function(a: any, b: any): boolean
		if not rawequal(a, b) then
			table.insert(calls, "compare")
		end

		return true
	end

	return function(): any
		return setmetatable({}, Key)
	end
end

local function nestedArrays(lists: any): { any }
	local arrays = {}
	for index, inner in lists do
		arrays[index] = inner:ToArray()
	end

	return arrays
end

describe("List.of(...)", function()
	it("should hold the values in order", function()
		local list = List.of(1, 2, 3)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Size()).toBe(3)
		expect(list:Head()).toBe(1)
	end)

	it("should return the empty list for no values", function()
		expect(rawequal(List.of(), List.empty())).toBe(true)
	end)

	it("should hold false", function()
		expect(List.of(false, true):ToArray()).toEqual({ false, true })
	end)

	it("should reject nil at any position", function()
		expect(function()
			List.of(nil)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(nil :: any, 2)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1, nil :: any, 3)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1, 2, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should be immutable", function()
		local list: any = List.of(1, 2)

		expect(table.isfrozen(list)).toBe(true)
		expect(table.isfrozen(list:Tail())).toBe(true)
		expect(function()
			list._head = 5
		end).toThrow()
	end)
end)

describe("List.empty()", function()
	it("should hold nothing", function()
		local list = List.empty()

		expect(list:Size()).toBe(0)
		expect(list:IsEmpty()).toBe(true)
		expect(list:ToArray()).toEqual({})
	end)

	it("should always return the same object", function()
		expect(rawequal(List.empty(), List.empty())).toBe(true)
	end)

	it("should be what every empty result is", function()
		local list = List.of(1, 2, 3)

		expect(rawequal(List.of(1):Tail(), List.empty())).toBe(true)
		expect(rawequal(list:Drop(5), List.empty())).toBe(true)
		expect(rawequal(
			list:Filter(function()
				return false
			end),
			List.empty()
		)).toBe(true)
		expect(rawequal(list:Take(0), List.empty())).toBe(true)
		expect(rawequal(List.from({}), List.empty())).toBe(true)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(List.empty() :: any)).toBe(true)
	end)
end)

describe("List.from(source)", function()
	it("should read a plain array", function()
		expect(List.from({ "a", "b", "c" }):ToArray()).toEqual({ "a", "b", "c" })
		expect(List.from({}):IsEmpty()).toBe(true)
	end)

	it("should not keep the array", function()
		local array = { 1, 2, 3 }
		local list = List.from(array)
		array[1] = 10
		table.insert(array, 4)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should return a list as it is", function()
		local list = List.of(1, 2)

		expect(rawequal(List.from(list), list)).toBe(true)
	end)

	it("should not hand back a value that only has the methods of a list", function()
		local lookAlike = setmetatable({}, { __index = List })

		expect(function()
			List.from(List)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.from(lookAlike)
		end).toThrow("expected an array or a collection")
	end)

	it("should read options and other collections", function()
		expect(List.from(Option.some(5)):ToArray()).toEqual({ 5 })
		expect(List.from(Option.none()):IsEmpty()).toBe(true)
		expect(List.from(HashSet.of("b", "a")):ToArray()).toEqual({ "b", "a" })

		local entries = List.from(HashMap.of("a", 1, "b", 2))
		expect(entries:Size()).toBe(2)
		expect((entries:Apply(1) :: any) == Tuple.new("a", 1)).toBe(true)
		expect((entries:Apply(2) :: any) == Tuple.new("b", 2)).toBe(true)
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { 1, nil, 3 }
		local trailing: { any } = { 1, 2, nil, nil, nil, 6 }

		expect(function()
			List.from(holey)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.from(trailing)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an option that holds nil", function()
		expect(function()
			List.from(Option.some(nil))
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a value that is not iterable", function()
		expect(function()
			List.from(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.from("abc")
		end).toThrow("expected an array or a collection")
		expect(function()
			List.from({ name = "a" })
		end).toThrow("expected an array or a collection")
		expect(function()
			List.from(nil)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.from(Tuple.new(1, 2))
		end).toThrow("expected an array or a collection")
	end)
end)

describe("List.fill(count, element)", function()
	it("should repeat the element", function()
		expect(List.fill(3, "x"):ToArray()).toEqual({ "x", "x", "x" })
	end)

	it("should hold the very same value at every position", function()
		local value = {}
		local list = List.fill(2, value)

		expect(rawequal(list:Apply(1), value)).toBe(true)
		expect(rawequal(list:Apply(2), value)).toBe(true)
	end)

	it("should return the empty list for a count below 1", function()
		expect(rawequal(List.fill(0, "x"), List.empty())).toBe(true)
		expect(List.fill(-3, "x"):IsEmpty()).toBe(true)
		expect(List.fill(0.5, "x"):IsEmpty()).toBe(true)
		expect(List.fill(-math.huge, "x"):IsEmpty()).toBe(true)
	end)

	it("should round a fraction down", function()
		expect(List.fill(2.9, "x"):Size()).toBe(2)
	end)

	it("should reject a count that is NaN, infinite or not a number", function()
		expect(function()
			List.fill(0 / 0, "x")
		end).toThrow("Bad count")
		expect(function()
			List.fill(math.huge, "x")
		end).toThrow("Bad count")
		expect(function()
			List.fill("3" :: any, "x")
		end).toThrow("Bad count")
	end)

	it("should reject nil, also when the count is 0", function()
		expect(function()
			List.fill(2, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.fill(0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List.tabulate(count, f)", function()
	it("should compute the element of each position", function()
		local list = List.tabulate(4, function(index: number)
			return index * index
		end)

		expect(list:ToArray()).toEqual({ 1, 4, 9, 16 })
	end)

	it("should call f with every position in order", function()
		local seen = {}
		List.tabulate(3, function(index: number)
			table.insert(seen, index)
			return index
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should not call f for a count below 1", function()
		local calls = 0
		local list = List.tabulate(0, function(index: number)
			calls += 1
			return index
		end)

		expect(list:IsEmpty()).toBe(true)
		expect(List.tabulate(-2, double):IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should round a fraction down", function()
		expect(List.tabulate(2.5, double):ToArray()).toEqual({ 2, 4 })
	end)

	it("should keep only the first result of f", function()
		local function both(index: number)
			return index, "extra"
		end

		expect(List.tabulate(2, both :: any):ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a nil result", function()
		expect(function()
			List.tabulate(3, function(index: number): number?
				return if index == 2 then nil else index
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a bad count or f", function()
		expect(function()
			List.tabulate(0 / 0, double)
		end).toThrow("Bad count")
		expect(function()
			List.tabulate(math.huge, double)
		end).toThrow("Bad count")
		expect(function()
			List.tabulate(nil :: any, double)
		end).toThrow("Bad count")
		expect(function()
			List.tabulate(2, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.tabulate(0 / 0, 5 :: any)
		end).toThrow("Bad count")
	end)
end)

describe("List.range(start, stop, step)", function()
	it("should count up to the stop, which is left out", function()
		expect(List.range(1, 5):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(List.range(0, 10, 3):ToArray()).toEqual({ 0, 3, 6, 9 })
		expect(List.range(0, 9, 3):ToArray()).toEqual({ 0, 3, 6 })
	end)

	it("should count down with a negative step", function()
		expect(List.range(5, 0, -2):ToArray()).toEqual({ 5, 3, 1 })
		expect(List.range(5, 1, -1):ToArray()).toEqual({ 5, 4, 3, 2 })
	end)

	it("should be empty when the step counts away from the stop", function()
		expect(List.range(5, 1):IsEmpty()).toBe(true)
		expect(List.range(1, 5, -1):IsEmpty()).toBe(true)
		expect(List.range(3, 3):IsEmpty()).toBe(true)
		expect(List.range(3, 3, -1):IsEmpty()).toBe(true)
	end)

	it("should compute fractional elements by multiplication", function()
		local tenths = List.range(0, 1, 0.1)

		expect(tenths:Size()).toBe(10)
		expect(tenths:Apply(4)).toBe(3 * 0.1)
		expect(tenths:Last()).toBe(9 * 0.1)
		expect(List.range(0, 1, 0.25):ToArray()).toEqual({ 0, 0.25, 0.5, 0.75 })
		expect(List.range(1, 0, -0.5):ToArray()).toEqual({ 1, 0.5 })
	end)

	it("should reject bounds that are not finite numbers", function()
		expect(function()
			List.range(0 / 0, 5)
		end).toThrow("Bad start")
		expect(function()
			List.range(-math.huge, 5)
		end).toThrow("Bad start")
		expect(function()
			List.range("1" :: any, 5)
		end).toThrow("Bad start")
		expect(function()
			List.range(1, 0 / 0)
		end).toThrow("Bad stop")
		expect(function()
			List.range(1, math.huge)
		end).toThrow("Bad stop")
	end)

	it("should reject a step that is 0 or not a finite number", function()
		expect(function()
			List.range(1, 5, 0)
		end).toThrow("Bad step")
		expect(function()
			List.range(1, 5, 0 / 0)
		end).toThrow("Bad step")
		expect(function()
			List.range(1, 5, math.huge)
		end).toThrow("Bad step")
		expect(function()
			List.range(1, 5, "1" :: any)
		end).toThrow("Bad step")
	end)

	it("should check start, stop and step in that order", function()
		expect(function()
			List.range(0 / 0, 0 / 0, 0)
		end).toThrow("Bad start")
		expect(function()
			List.range(1, 0 / 0, 0)
		end).toThrow("Bad stop")
	end)
end)

describe("List.iterate(start, length, f)", function()
	it("should apply f to the element before", function()
		expect(List.iterate(1, 5, double):ToArray()).toEqual({ 1, 2, 4, 8, 16 })
	end)

	it("should call f length - 1 times", function()
		local calls = 0
		local function increment(value: number): number
			calls += 1
			return value + 1
		end

		expect(List.iterate(0, 4, increment):ToArray()).toEqual({ 0, 1, 2, 3 })
		expect(calls).toBe(3)

		calls = 0
		expect(List.iterate(7, 1, increment):ToArray()).toEqual({ 7 })
		expect(List.iterate(7, 0, increment):IsEmpty()).toBe(true)
		expect(List.iterate(7, -1, increment):IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should round a fraction down", function()
		expect(List.iterate(1, 2.9, double):ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject a nil start, also when the length is 0", function()
		expect(function()
			List.iterate(nil :: any, 3, double)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.iterate(nil :: any, 0, double)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a nil result", function()
		expect(function()
			List.iterate(1, 3, function(_value: number): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a bad length or f", function()
		expect(function()
			List.iterate(1, 0 / 0, double)
		end).toThrow("Bad length")
		expect(function()
			List.iterate(1, math.huge, double)
		end).toThrow("Bad length")
		expect(function()
			List.iterate(1, 3, nil :: any)
		end).toThrow("Bad f")
		expect(function()
			List.iterate(1, 0 / 0, nil :: any)
		end).toThrow("Bad length")
	end)
end)

describe("List.unfold(initial, f)", function()
	it("should build elements until f returns nil", function()
		local countdown = List.unfold(3, function(state: number)
			if state == 0 then
				return nil, nil
			end

			return state, state - 1
		end)

		expect(countdown:ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should pass the states along, nil included", function()
		local states: { any } = {}
		local calls = 0
		local list = List.unfold(nil :: any, function(state: any): (string?, any)
			calls += 1
			table.insert(states, if state == nil then "nil" else state)
			if calls == 1 then
				return "a", nil
			elseif calls == 2 then
				return "b", "last"
			end

			return nil, nil
		end)

		expect(list:ToArray()).toEqual({ "a", "b" })
		expect(states).toEqual({ "nil", "nil", "last" })
	end)

	it("should keep false as an element", function()
		local list = List.unfold(0, function(state: number)
			if state < 2 then
				return false, state + 1
			end

			return nil, nil
		end)

		expect(list:ToArray()).toEqual({ false, false })
	end)

	it("should return the empty list when f stops at once", function()
		expect(rawequal(
			List.unfold(1, function()
				return nil, nil
			end),
			List.empty()
		)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.unfold(1, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List.concat(...)", function()
	it("should join the elements of every argument in order", function()
		local list = List.concat({ 1, 2 }, List.of(3), Option.some(4), HashSet.of(5, 6))

		expect(list:ToArray()).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("should return the empty list for no arguments", function()
		expect(rawequal(List.concat(), List.empty())).toBe(true)
		expect(List.concat({}, List.empty(), Option.none()):IsEmpty()).toBe(true)
	end)

	it("should reject an argument that is not iterable, nil included", function()
		expect(function()
			List.concat({ 1 }, 2)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.concat({ 1 }, nil, { 2 })
		end).toThrow("expected an array or a collection")
		expect(function()
			List.concat({ 1 }, nil)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject an array with a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.concat({ 1 }, holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List.cons(head, tail)", function()
	it("should put the head in front of the tail", function()
		local tail = List.of(2, 3)
		local list = List.cons(1, tail)

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(tail:ToArray()).toEqual({ 2, 3 })
	end)

	it("should keep the tail as the rest of the list", function()
		local tail = List.of(2, 3)

		expect(rawequal(List.cons(1, tail):Tail(), tail)).toBe(true)
		expect(rawequal(List.cons(1, List.empty()):Tail(), List.empty())).toBe(true)
	end)

	it("should reject a nil head", function()
		expect(function()
			List.cons(nil :: any, List.of(1))
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a tail that is not a list", function()
		expect(function()
			List.cons(1, { 2 } :: any)
		end).toThrow("Bad tail")
		expect(function()
			List.cons(1, nil :: any)
		end).toThrow("Bad tail")
	end)

	it("should reject a tail that only has the methods of a list", function()
		local lookAlike = setmetatable({}, { __index = List })

		expect(function()
			List.cons(1, List :: any)
		end).toThrow("Bad tail")
		expect(function()
			List.cons(1, lookAlike :: any)
		end).toThrow("Bad tail")
	end)
end)

describe("List.isList(value)", function()
	it("should accept lists", function()
		expect(List.isList(List.of(1))).toBe(true)
		expect(List.isList(List.empty())).toBe(true)
	end)

	it("should reject other values", function()
		expect(List.isList(nil)).toBe(false)
		expect(List.isList(1)).toBe(false)
		expect(List.isList({ 1, 2 })).toBe(false)
		expect(List.isList(Option.some(1))).toBe(false)
		expect(List.isList(HashSet.of(1))).toBe(false)
		expect(List.isList({ _head = 1, _tail = {}, _size = 1 })).toBe(false)
	end)
end)

describe("List:Apply(index)", function()
	it("should return the element at a position", function()
		local list = List.of("a", "b", "c")

		expect(list:Apply(1)).toBe("a")
		expect(list:Apply(2)).toBe("b")
		expect(list:Apply(3)).toBe("c")
	end)

	it("should error for a number that is not the position of an element", function()
		local list = List.of("a", "b", "c")

		expect(function()
			list:Apply(4)
		end).toThrow("[List.Apply] - index out of bounds: 4")
		expect(function()
			list:Apply(0)
		end).toThrow("[List.Apply] - index out of bounds: 0")
		expect(function()
			list:Apply(-1)
		end).toThrow("[List.Apply] - index out of bounds: -1")
		expect(function()
			list:Apply(1.5)
		end).toThrow("[List.Apply] - index out of bounds: 1.5")
		expect(function()
			list:Apply(0 / 0)
		end).toThrow("index out of bounds")
		expect(function()
			list:Apply(math.huge)
		end).toThrow("index out of bounds")
		expect(function()
			list:Apply(-math.huge)
		end).toThrow("index out of bounds")
		expect(function()
			List.empty():Apply(1)
		end).toThrow("[List.Apply] - index out of bounds: 1")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			List.of("a"):Apply("1" :: any)
		end).toThrow("Bad index")
		expect(function()
			List.of("a"):Apply(nil :: any)
		end).toThrow("Bad index")
	end)
end)

describe("List:Lift(index)", function()
	it("should return a Some for a position", function()
		local list = List.of("a", "b")

		expect(list:Lift(1) == (Option.some("a") :: any)).toBe(true)
		expect(list:Lift(2) == (Option.some("b") :: any)).toBe(true)
	end)

	it("should return None for any other number", function()
		local list = List.of("a", "b")

		expect(list:Lift(0):IsEmpty()).toBe(true)
		expect(list:Lift(3):IsEmpty()).toBe(true)
		expect(list:Lift(1.5):IsEmpty()).toBe(true)
		expect(list:Lift(0 / 0):IsEmpty()).toBe(true)
		expect(list:Lift(math.huge):IsEmpty()).toBe(true)
		expect(List.empty():Lift(1):IsEmpty()).toBe(true)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			List.of("a"):Lift("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("List:IsDefinedAt(index)", function()
	it("should be true only for the position of an element", function()
		local list = List.of("a", "b")

		expect(list:IsDefinedAt(1)).toBe(true)
		expect(list:IsDefinedAt(2)).toBe(true)
		expect(list:IsDefinedAt(0)).toBe(false)
		expect(list:IsDefinedAt(3)).toBe(false)
		expect(list:IsDefinedAt(1.5)).toBe(false)
		expect(list:IsDefinedAt(0 / 0)).toBe(false)
		expect(list:IsDefinedAt(-math.huge)).toBe(false)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			List.of("a"):IsDefinedAt({} :: any)
		end).toThrow("Bad index")
	end)
end)

describe("List:Head()", function()
	it("should return the first element", function()
		expect(List.of(1, 2):Head()).toBe(1)
		expect(List.of(false):Head()).toBe(false)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Head()
		end).toThrow("[List.Head] - head of empty list")
	end)
end)

describe("List:HeadOption()", function()
	it("should return the first element in a Some, or None", function()
		expect(List.of(1, 2):HeadOption() == (Option.some(1) :: any)).toBe(true)
		expect(List.of(1):HeadOption() == (Option.some(1) :: any)).toBe(true)
		expect(List.empty():HeadOption():IsEmpty()).toBe(true)
	end)
end)

describe("List:Last()", function()
	it("should return the last element", function()
		expect(List.of(1, 2, 3):Last()).toBe(3)
		expect(List.of(1):Last()).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Last()
		end).toThrow("[List.Last] - last of empty list")
	end)
end)

describe("List:LastOption()", function()
	it("should return the last element in a Some, or None", function()
		expect(List.of(1, 2):LastOption() == (Option.some(2) :: any)).toBe(true)
		expect(List.of(1):LastOption() == (Option.some(1) :: any)).toBe(true)
		expect(List.empty():LastOption():IsEmpty()).toBe(true)
	end)
end)

describe("List:Tail()", function()
	it("should return the list without its first element", function()
		expect(List.of(1, 2, 3):Tail():ToArray()).toEqual({ 2, 3 })
		expect(rawequal(List.of(1):Tail(), List.empty())).toBe(true)
	end)

	it("should return the rest of the list itself", function()
		local rest = List.of(2, 3)
		local list = rest:Prepended(1)

		expect(rawequal(list:Tail(), rest)).toBe(true)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Tail()
		end).toThrow("[List.Tail] - tail of empty list")
	end)
end)

describe("List:Init()", function()
	it("should return every element but the last", function()
		local list = List.of(1, 2, 3)

		expect(list:Init():ToArray()).toEqual({ 1, 2 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(rawequal(List.of(1):Init(), List.empty())).toBe(true)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Init()
		end).toThrow("[List.Init] - init of empty list")
	end)
end)

describe("List:Size()", function()
	it("should count the elements", function()
		expect(List.of(1, 2, 3):Size()).toBe(3)
		expect(List.empty():Size()).toBe(0)
		expect(List.of(1, 2, 3):Tail():Size()).toBe(2)
	end)

	it("should be what # gives", function()
		expect(#List.of(1, 2, 3)).toBe(3)
		expect(#List.empty()).toBe(0)
	end)
end)

describe("List:Length()", function()
	it("should be the same as Size", function()
		expect(List.of(1, 2):Length()).toBe(2)
		expect(List.empty():Length()).toBe(0)
	end)
end)

describe("List:IsEmpty()", function()
	it("should be true only for the empty list", function()
		expect(List.empty():IsEmpty()).toBe(true)
		expect(List.of(1):IsEmpty()).toBe(false)
	end)
end)

describe("List:NonEmpty()", function()
	it("should be true only for a list with elements", function()
		expect(List.of(1):NonEmpty()).toBe(true)
		expect(List.empty():NonEmpty()).toBe(false)
	end)
end)

describe("List:Prepended(element)", function()
	it("should put the element in front", function()
		local list = List.of(2, 3)

		expect(list:Prepended(1):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:ToArray()).toEqual({ 2, 3 })
		expect(List.empty():Prepended(1):ToArray()).toEqual({ 1 })
	end)

	it("should keep the list as the rest of the new one", function()
		local list = List.of(1, 2, 3)

		expect(rawequal(list:Prepended(0):Tail(), list)).toBe(true)
	end)

	it("should reject nil", function()
		expect(function()
			List.of(1):Prepended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Appended(element)", function()
	it("should put the element at the end", function()
		local list = List.of(1, 2)

		expect(list:Appended(3):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(List.empty():Appended(1):ToArray()).toEqual({ 1 })
	end)

	it("should reject nil", function()
		expect(function()
			List.of(1):Appended(nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:PrependedAll(source)", function()
	it("should put the elements of any iterable in front", function()
		local list = List.of(3, 4)

		expect(list:PrependedAll({ 1, 2 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(list:PrependedAll(List.of(1, 2)):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(list:PrependedAll(Option.some(2)):ToArray()).toEqual({ 2, 3, 4 })
		expect(list:ToArray()).toEqual({ 3, 4 })
	end)

	it("should keep the list as the part after the new elements", function()
		local list = List.of(3, 4)

		expect(rawequal(list:PrependedAll({ 1, 2 }):Drop(2), list)).toBe(true)
		expect(rawequal(list:PrependedAll(List.of(1, 2)):Drop(2), list)).toBe(true)
		expect(rawequal(List.empty():PrependedAll(list), list)).toBe(true)
		expect(rawequal(list:PrependedAll({}), list)).toBe(true)
		expect(rawequal(list:PrependedAll(List.empty()), list)).toBe(true)
	end)

	it("should keep the same elements for an empty source", function()
		expect(List.of(1, 2):PrependedAll({}):ToArray()).toEqual({ 1, 2 })
		expect(List.empty():PrependedAll({ 1 }):ToArray()).toEqual({ 1 })
	end)

	it("should reject a source that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):PrependedAll(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):PrependedAll(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:AppendedAll(source)", function()
	it("should put the elements of any iterable at the end", function()
		local list = List.of(1, 2)

		expect(list:AppendedAll({ 3, 4 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(list:AppendedAll(List.of(3)):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:AppendedAll(Option.some(3)):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:AppendedAll(HashSet.of(3, 4)):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(list:ToArray()).toEqual({ 1, 2 })
	end)

	it("should keep a list that is appended as the end of the new one", function()
		local list = List.of(1, 2)
		local suffix = List.of(3, 4)

		expect(rawequal(list:AppendedAll(suffix):Drop(2), suffix)).toBe(true)
		expect(rawequal(List.empty():AppendedAll(suffix), suffix)).toBe(true)
	end)

	it("should keep the same elements for an empty source", function()
		expect(List.of(1, 2):AppendedAll({}):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 2):AppendedAll(List.empty()):ToArray()).toEqual({ 1, 2 })
		expect(List.empty():AppendedAll({}):IsEmpty()).toBe(true)
	end)

	it("should reject a source that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):AppendedAll(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):AppendedAll(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Concat(source)", function()
	it("should be the same as AppendedAll", function()
		local suffix = List.of(3)

		expect(List.of(1, 2):Concat({ 3, 4 }):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(rawequal(List.of(1, 2):Concat(suffix):Drop(2), suffix)).toBe(true)
		expect(function()
			List.of(1):Concat(true)
		end).toThrow("expected an array or a collection")
	end)

	it("should satisfy Take(n) ++ Drop(n) == list", function()
		local list = List.of(1, 2, 3, 4)

		for n = -1, 5 do
			expect(list:Take(n):Concat(list:Drop(n)) == list).toBe(true)
		end
	end)
end)

describe("List:Updated(index, element)", function()
	it("should replace the element at a position", function()
		local list = List.of("a", "b", "c")

		expect(list:Updated(1, "x"):ToArray()).toEqual({ "x", "b", "c" })
		expect(list:Updated(2, "x"):ToArray()).toEqual({ "a", "x", "c" })
		expect(list:Updated(3, "x"):ToArray()).toEqual({ "a", "b", "x" })
		expect(list:ToArray()).toEqual({ "a", "b", "c" })
	end)

	it("should keep the cells after the position", function()
		local list = List.of("a", "b", "c", "d")

		expect(rawequal(list:Updated(2, "x"):Drop(2), list:Drop(2))).toBe(true)
		expect(rawequal(list:Updated(1, "x"):Tail(), list:Tail())).toBe(true)
	end)

	it("should error for a number that is not the position of an element", function()
		local list = List.of("a", "b")

		expect(function()
			list:Updated(3, "x")
		end).toThrow("[List.Updated] - index out of bounds: 3")
		expect(function()
			list:Updated(0, "x")
		end).toThrow("[List.Updated] - index out of bounds: 0")
		expect(function()
			list:Updated(1.5, "x")
		end).toThrow("[List.Updated] - index out of bounds: 1.5")
		expect(function()
			list:Updated(0 / 0, "x")
		end).toThrow("index out of bounds")
		expect(function()
			list:Updated(math.huge, "x")
		end).toThrow("index out of bounds")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			List.of("a"):Updated("1" :: any, "x")
		end).toThrow("Bad index")
	end)

	it("should reject nil", function()
		expect(function()
			List.of("a"):Updated(1, nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Patch(from, other, replaced)", function()
	it("should replace elements with the elements of other", function()
		local list = List.of(1, 2, 3, 4, 5)

		expect(list:Patch(2, { 9, 9 }, 3):ToArray()).toEqual({ 1, 9, 9, 5 })
		expect(list:Patch(1, List.of(7), 1):ToArray()).toEqual({ 7, 2, 3, 4, 5 })
		expect(list:Patch(5, Option.some(7), 1):ToArray()).toEqual({ 1, 2, 3, 4, 7 })
		expect(list:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should insert when nothing is replaced and remove when other is empty", function()
		expect(List.of(1, 2, 3):Patch(2, { 9 }, 0):ToArray()).toEqual({ 1, 9, 2, 3 })
		expect(List.of(1, 2, 3):Patch(2, {}, 1):ToArray()).toEqual({ 1, 3 })
	end)

	it("should clamp from to the start and to one past the end", function()
		local list = List.of(1, 2, 3)

		expect(list:Patch(0, { 9 }, 1):ToArray()).toEqual({ 9, 2, 3 })
		expect(list:Patch(-5, { 9 }, 0):ToArray()).toEqual({ 9, 1, 2, 3 })
		expect(list:Patch(-math.huge, { 9 }, 0):ToArray()).toEqual({ 9, 1, 2, 3 })
		expect(list:Patch(4, { 9 }, 1):ToArray()).toEqual({ 1, 2, 3, 9 })
		expect(list:Patch(10, { 9 }, 1):ToArray()).toEqual({ 1, 2, 3, 9 })
		expect(list:Patch(math.huge, { 9 }, 1):ToArray()).toEqual({ 1, 2, 3, 9 })
	end)

	it("should clamp replaced to what there is", function()
		local list = List.of(1, 2, 3)

		expect(list:Patch(2, { 9 }, -1):ToArray()).toEqual({ 1, 9, 2, 3 })
		expect(list:Patch(2, { 9 }, 10):ToArray()).toEqual({ 1, 9 })
		expect(list:Patch(2, { 9 }, math.huge):ToArray()).toEqual({ 1, 9 })
	end)

	it("should round fractions down", function()
		expect(List.of(1, 2, 3, 4):Patch(2.9, { 9 }, 1.9):ToArray()).toEqual({ 1, 9, 3, 4 })
	end)

	it("should keep the cells after the replaced ones", function()
		local list = List.of(1, 2, 3, 4, 5)

		expect(rawequal(list:Patch(2, { 9, 9, 9 }, 2):Drop(4), list:Drop(3))).toBe(true)
	end)

	it("should reject a from or replaced that is NaN or not a number", function()
		expect(function()
			List.of(1):Patch(0 / 0, {}, 0)
		end).toThrow("Bad from")
		expect(function()
			List.of(1):Patch("1" :: any, {}, 0)
		end).toThrow("Bad from")
		expect(function()
			List.of(1):Patch(1, {}, 0 / 0)
		end).toThrow("Bad replaced")
		expect(function()
			List.of(1):Patch(1, {}, nil :: any)
		end).toThrow("Bad replaced")
		expect(function()
			List.of(1):Patch(0 / 0, {}, 0 / 0)
		end).toThrow("Bad from")
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):Patch(1, 5, 0)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):Patch(1, holey, 0)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:PadTo(length, element)", function()
	it("should append the element until the length is reached", function()
		local list = List.of(1, 2)

		expect(list:PadTo(4, 0):ToArray()).toEqual({ 1, 2, 0, 0 })
		expect(list:ToArray()).toEqual({ 1, 2 })
		expect(List.empty():PadTo(2, "x"):ToArray()).toEqual({ "x", "x" })
	end)

	it("should keep a list that is long enough", function()
		expect(List.of(1, 2):PadTo(2, 0):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 2):PadTo(1, 0):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 2):PadTo(-math.huge, 0):ToArray()).toEqual({ 1, 2 })
	end)

	it("should round a fraction down", function()
		expect(List.of(1):PadTo(3.9, 0):ToArray()).toEqual({ 1, 0, 0 })
	end)

	it("should reject a length that is NaN, infinite or not a number", function()
		expect(function()
			List.of(1):PadTo(0 / 0, 0)
		end).toThrow("Bad length")
		expect(function()
			List.of(1):PadTo(math.huge, 0)
		end).toThrow("Bad length")
		expect(function()
			List.of(1):PadTo("3" :: any, 0)
		end).toThrow("Bad length")
	end)

	it("should reject nil, also when no padding is needed", function()
		expect(function()
			List.of(1):PadTo(3, nil :: any)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1, 2, 3):PadTo(1, nil :: any)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Map(f)", function()
	it("should transform every element in order", function()
		local list = List.of(1, 2, 3)

		expect(list:Map(double):ToArray()).toEqual({ 2, 4, 6 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(List.empty():Map(double):IsEmpty()).toBe(true)
	end)

	it("should call f once for each element, in order", function()
		local seen = {}
		List.of(1, 2, 3):Map(function(value: number)
			table.insert(seen, value)
			return value
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should keep only the first result of f", function()
		local function both(value: number)
			return value * 2, "extra"
		end

		expect(List.of(1, 2):Map(both :: any):ToArray()).toEqual({ 2, 4 })
	end)

	it("should keep false", function()
		expect(List.of(1, 2):Map(isEven):ToArray()).toEqual({ false, true })
	end)

	it("should reject a nil result", function()
		expect(function()
			List.of(1, 2):Map(function(value: number): number?
				return if value == 2 then nil else value
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should satisfy the functor laws", function()
		local list = List.of(1, 2, 3)

		expect(list:Map(function(value: number)
			return value
		end) == list).toBe(true)
		expect(list:Map(double):Map(double) == list:Map(function(value: number)
			return double(double(value))
		end)).toBe(true)
	end)

	it("should return a frozen list", function()
		expect(table.isfrozen(List.of(1, 2):Map(double) :: any)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.of(1):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:FlatMap(f)", function()
	it("should join what f returns for every element", function()
		local list = List.of(1, 2)

		expect(list:FlatMap(function(value: number)
			return { value, value * 10 }
		end):ToArray()).toEqual({ 1, 10, 2, 20 })
		expect(list:FlatMap(function(value: number)
			return List.of(value, value)
		end):ToArray()).toEqual({ 1, 1, 2, 2 })
		expect(list:FlatMap(function(value: number)
			return Option.when(value == 2, function()
				return value
			end)
		end):ToArray()).toEqual({ 2 })
	end)

	it("should keep the lists that f returns inside a list", function()
		local nested = List.of(1, 2):FlatMap(function(value: number)
			return List.of(List.of(value))
		end)

		expect((nested :: any) == List.of(List.of(1), List.of(2))).toBe(true)
	end)

	it("should return the empty list when f returns nothing", function()
		expect(List.of(1, 2)
			:FlatMap(function()
				return {}
			end)
			:IsEmpty()).toBe(true)
		expect(List.empty()
			:FlatMap(function()
				return { 1 }
			end)
			:IsEmpty()).toBe(true)
	end)

	it("should reject a result that is not iterable or has a hole", function()
		expect(function()
			List.of(1):FlatMap(function(value: number)
				return value
			end)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):FlatMap(function()
				local holey: { any } = { 1, nil, 3 }
				return holey
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should satisfy the monad laws", function()
		local function f(value: number)
			return List.of(value, value + 1)
		end
		local function g(value: number)
			return List.of(value * 10)
		end
		local list = List.of(1, 2)

		expect(List.of(3):FlatMap(f) == f(3)).toBe(true)
		expect(list:FlatMap(function(value: number)
			return List.of(value)
		end) == list).toBe(true)
		expect(list:FlatMap(f):FlatMap(g) == list:FlatMap(function(value: number)
			return f(value):FlatMap(g)
		end)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Flatten()", function()
	it("should join the elements of the elements", function()
		expect(List.of(List.of(1, 2), List.empty(), List.of(3)):Flatten():ToArray()).toEqual({ 1, 2, 3 })
		expect(List.of({ 1 }, { 2, 3 }):Flatten():ToArray()).toEqual({ 1, 2, 3 })
		expect(List.of(Option.some(1), Option.none(), Option.some(3)):Flatten():ToArray()).toEqual({ 1, 3 })
		expect(List.empty():Flatten():IsEmpty()).toBe(true)
	end)

	it("should remove one level of nesting only", function()
		local nested = List.of(List.of(List.of(1)), List.of(List.of(2)))

		expect((nested:Flatten() :: any) == List.of(List.of(1), List.of(2))).toBe(true)
	end)

	it("should reject an element that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			(List.of(1, 2) :: any):Flatten()
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(holey):Flatten()
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Collect(partialFunction)", function()
	local half = PartialFunction.new(isEven, function(value: number)
		return value / 2
	end)

	it("should apply the partial function where it is defined", function()
		expect(List.of(1, 2, 3, 4):Collect(half):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 3):Collect(half):IsEmpty()).toBe(true)
	end)

	it("should check each element once", function()
		local checks = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, double)

		expect(List.of(1, 2, 3, 4):Collect(counted):ToArray()).toEqual({ 4, 8 })
		expect(checks).toBe(4)
	end)

	it("should reject a nil result", function()
		local toNil = PartialFunction.new(isEven, function(): number?
			return nil
		end)

		expect(function()
			List.of(2):Collect(toNil)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a plain function", function()
		expect(function()
			List.empty():Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("List:Filter(predicate)", function()
	it("should keep the elements that pass, in order", function()
		local list = List.of(1, 2, 3, 4)

		expect(list:Filter(isEven):ToArray()).toEqual({ 2, 4 })
		expect(list:ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(List.of(1, 3):Filter(isEven):IsEmpty()).toBe(true)
		expect(List.empty():Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should call the predicate once for each element", function()
		local calls = 0
		List.of(1, 2, 3):Filter(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(3)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Filter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:FilterNot(predicate)", function()
	it("should keep the elements that fail, in order", function()
		expect(List.of(1, 2, 3, 4):FilterNot(isEven):ToArray()).toEqual({ 1, 3 })
		expect(List.of(2, 4):FilterNot(isEven):IsEmpty()).toBe(true)
	end)

	it("should look at every element, the last one included", function()
		expect(List.of(2, 4, 5):FilterNot(isEven):ToArray()).toEqual({ 5 })
		expect(List.of(1):FilterNot(isEven):ToArray()).toEqual({ 1 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():FilterNot(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		expect(List.of(1, 2, 3, 4):WithFilter(isEven):ToArray()).toEqual({ 2, 4 })
		expect(function()
			List.empty():WithFilter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Reverse()", function()
	it("should reverse the order", function()
		local list = List.of(1, 2, 3)

		expect(list:Reverse():ToArray()).toEqual({ 3, 2, 1 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(List.of(1):Reverse():ToArray()).toEqual({ 1 })
		expect(List.empty():Reverse():IsEmpty()).toBe(true)
	end)

	it("should give back an equal list when reversed twice", function()
		local list = List.of(1, 2, 3)

		expect(list:Reverse():Reverse() == list).toBe(true)
	end)
end)

describe("List:Distinct()", function()
	it("should keep the first of equal elements", function()
		expect(List.of(1, 2, 1, 3, 2):Distinct():ToArray()).toEqual({ 1, 2, 3 })
		expect(List.empty():Distinct():IsEmpty()).toBe(true)
	end)

	it("should compare with value equality", function()
		local first = Tuple.new(1, 2)
		local distinct = List.of(first, Tuple.new(1, 2), Tuple.new(2, 1)):Distinct()

		expect(distinct:Size()).toBe(2)
		expect(rawequal(distinct:Head(), first)).toBe(true)
		expect((List.of(List.of(1), List.of(1)):Distinct() :: any) == List.of(List.of(1))).toBe(true)
	end)

	it("should keep every NaN", function()
		expect(List.of(0 / 0, 0 / 0):Distinct():Size()).toBe(2)
	end)
end)

describe("List:DistinctBy(f)", function()
	it("should keep the first element of each key", function()
		local words = List.of("apple", "avocado", "banana", "blueberry", "cherry")
		local firsts = words:DistinctBy(function(word: string)
			return string.sub(word, 1, 1)
		end)

		expect(firsts:ToArray()).toEqual({ "apple", "banana", "cherry" })
	end)

	it("should call f once for each element", function()
		local calls = 0
		List.of(1, 2, 3, 4):DistinctBy(function(value: number)
			calls += 1
			return value % 2
		end)

		expect(calls).toBe(4)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():DistinctBy(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Sorted(ordering)", function()
	it("should sort in the natural order", function()
		local list = List.of(3, 1, 2)

		expect(list:Sorted():ToArray()).toEqual({ 1, 2, 3 })
		expect(list:ToArray()).toEqual({ 3, 1, 2 })
		expect(List.of("b", "c", "a"):Sorted():ToArray()).toEqual({ "a", "b", "c" })
		expect(List.empty():Sorted():IsEmpty()).toBe(true)
	end)

	it("should sort with an ordering", function()
		expect(List.of(3, 1, 2):Sorted(Ordering.natural():Reverse()):ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should keep the order of equivalent elements", function()
		local byLevel = Ordering.new(function(a: any, b: any): number
			return a.level - b.level
		end)
		local entries = List.of(
			{ name = "a", level = 2 },
			{ name = "b", level = 1 },
			{ name = "c", level = 2 },
			{ name = "d", level = 1 }
		)
		local names = entries:Sorted(byLevel):Map(function(entry: any)
			return entry.name
		end)

		expect(names:ToArray()).toEqual({ "b", "d", "a", "c" })
	end)

	it("should treat a compare result of NaN as a tie", function()
		local byKey = Ordering.new(function(a: any, b: any): number
			return a.key - b.key
		end)
		local entries = List.of(
			{ key = math.huge, name = "first" },
			{ key = 1, name = "second" },
			{ key = math.huge, name = "third" }
		)
		local names = entries:Sorted(byKey):Map(function(entry: any)
			return entry.name
		end)

		expect(names:ToArray()).toEqual({ "second", "first", "third" })
	end)

	it("should let the error of values that cannot be compared through", function()
		expect(function()
			List.of(true, false):Sorted()
		end).toThrow()
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			List.empty():Sorted(function() end :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("List:SortBy(f, ordering)", function()
	local function length(word: string): number
		return #word
	end

	it("should sort by the key of each element", function()
		local words = List.of("pear", "fig", "apple", "kiwi")

		expect(words:SortBy(length):ToArray()).toEqual({ "fig", "pear", "kiwi", "apple" })
		expect(words:ToArray()).toEqual({ "pear", "fig", "apple", "kiwi" })
	end)

	it("should order the keys with the ordering", function()
		local words = List.of("pear", "fig", "apple")

		expect(words:SortBy(length, Ordering.natural():Reverse()):ToArray()).toEqual({ "apple", "pear", "fig" })
	end)

	it("should call f once for each element", function()
		local calls = 0
		List.of(5, 3, 4, 1, 2):SortBy(function(value: number)
			calls += 1
			return value
		end)

		expect(calls).toBe(5)
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			List.empty():SortBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():SortBy(double, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			List.empty():SortBy(5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:SortWith(lessThan)", function()
	it("should sort with a less than function", function()
		local sorted = List.of(1, 3, 2):SortWith(function(a: number, b: number)
			return a > b
		end)

		expect(sorted:ToArray()).toEqual({ 3, 2, 1 })
	end)

	it("should keep the order of equivalent elements", function()
		local sorted = List.of("b", "B", "a", "A"):SortWith(function(a: string, b: string)
			return string.lower(a) < string.lower(b)
		end)

		expect(sorted:ToArray()).toEqual({ "a", "A", "b", "B" })
	end)

	it("should reject a lessThan that is not a function", function()
		expect(function()
			List.empty():SortWith(5 :: any)
		end).toThrow("Bad lessThan")
	end)
end)

describe("List:Zip(other)", function()
	it("should pair elements up to the shorter side", function()
		local zipped = List.of(1, 2, 3):Zip({ "a", "b" })

		expect(zipped:Size()).toBe(2)
		expect((zipped:Apply(1) :: any) == Tuple.new(1, "a")).toBe(true)
		expect((zipped:Apply(2) :: any) == Tuple.new(2, "b")).toBe(true)
		expect(List.of(1):Zip(List.of("a", "b")):Size()).toBe(1)
		expect(List.of(1):Zip(Option.some("a")):Size()).toBe(1)
		expect(List.of(1, 2):Zip({}):IsEmpty()).toBe(true)
		expect(List.empty():Zip({ 1 }):IsEmpty()).toBe(true)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):Zip(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):Zip(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:ZipAll(other, thisElement, thatElement)", function()
	it("should go on to the end of the longer side", function()
		local longer = List.of(1, 2, 3):ZipAll({ "a" }, 0, "-")
		local shorter = List.of(1):ZipAll({ "a", "b" }, 0, "-")

		expect(longer:Size()).toBe(3)
		expect((longer:Apply(1) :: any) == Tuple.new(1, "a")).toBe(true)
		expect((longer:Apply(2) :: any) == Tuple.new(2, "-")).toBe(true)
		expect((longer:Apply(3) :: any) == Tuple.new(3, "-")).toBe(true)
		expect(shorter:Size()).toBe(2)
		expect((shorter:Apply(1) :: any) == Tuple.new(1, "a")).toBe(true)
		expect((shorter:Apply(2) :: any) == Tuple.new(0, "b")).toBe(true)
		expect(List.empty():ZipAll({}, 0, "-"):IsEmpty()).toBe(true)
	end)

	it("should reject a nil stand-in, also when it is not needed", function()
		expect(function()
			List.of(1):ZipAll({ "a" }, nil :: any, "-")
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1):ZipAll({ "a" }, 0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should check the stand-ins before it reads other", function()
		expect(function()
			List.of(1):ZipAll(5, nil :: any, "-")
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1):ZipAll(5, 0, nil :: any)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an other that is not iterable", function()
		expect(function()
			List.of(1):ZipAll(5, 0, "-")
		end).toThrow("expected an array or a collection")
	end)
end)

describe("List:ZipWithIndex()", function()
	it("should pair every element with its position from 1", function()
		local numbered = List.of("a", "b"):ZipWithIndex()

		expect(numbered:Size()).toBe(2)
		expect((numbered:Apply(1) :: any) == Tuple.new("a", 1)).toBe(true)
		expect((numbered:Apply(2) :: any) == Tuple.new("b", 2)).toBe(true)
		expect(List.empty():ZipWithIndex():IsEmpty()).toBe(true)
	end)
end)

describe("List:Unzip()", function()
	it("should split pairs into two lists", function()
		local numbers, letters = List.of(Tuple.new(1, "a"), Tuple.new(2, "b")):Unzip()

		expect(numbers:ToArray()).toEqual({ 1, 2 })
		expect(letters:ToArray()).toEqual({ "a", "b" })
	end)

	it("should undo Zip", function()
		local numbers, letters = List.of(1, 2):Zip({ "a", "b" }):Unzip()

		expect(numbers:ToArray()).toEqual({ 1, 2 })
		expect(letters:ToArray()).toEqual({ "a", "b" })
	end)

	it("should return two empty lists for the empty list", function()
		local first, second = (List.empty() :: any):Unzip()

		expect(first:IsEmpty()).toBe(true)
		expect(second:IsEmpty()).toBe(true)
	end)

	it("should reject an element that is not a tuple of two", function()
		expect(function()
			(List.of(5) :: any):Unzip()
		end).toThrow("[List.Unzip] - expected a Tuple of 2, got 5")
		expect(function()
			(List.of(Tuple.new(1, 2, 3)) :: any):Unzip()
		end).toThrow("[List.Unzip] - expected a Tuple of 2, got (1, 2, 3)")
		expect(function()
			(List.of(Tuple.new(1, Tuple.new(2, 3), 4)) :: any):Unzip()
		end).toThrow("got (1, (2, 3), 4)")
	end)

	it("should reject a tuple that holds nil", function()
		expect(function()
			List.of(Tuple.new(1, nil)):Unzip()
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(Tuple.new(nil, 1)):Unzip()
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Take(n)", function()
	it("should keep the first n elements", function()
		local list = List.of(1, 2, 3)

		expect(list:Take(2):ToArray()).toEqual({ 1, 2 })
		expect(list:Take(1):ToArray()).toEqual({ 1 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should clamp n", function()
		local list = List.of(1, 2, 3)

		expect(list:Take(0):IsEmpty()).toBe(true)
		expect(list:Take(-1):IsEmpty()).toBe(true)
		expect(list:Take(-math.huge):IsEmpty()).toBe(true)
		expect(list:Take(3):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Take(10):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Take(math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(List.empty():Take(2):IsEmpty()).toBe(true)
	end)

	it("should round a fraction down", function()
		expect(List.of(1, 2, 3):Take(2.9):ToArray()).toEqual({ 1, 2 })
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			List.of(1):Take(0 / 0)
		end).toThrow("Bad n")
		expect(function()
			List.of(1):Take("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("List:TakeRight(n)", function()
	it("should keep the last n elements", function()
		local list = List.of(1, 2, 3)

		expect(list:TakeRight(2):ToArray()).toEqual({ 2, 3 })
		expect(list:TakeRight(0):IsEmpty()).toBe(true)
		expect(list:TakeRight(-1):IsEmpty()).toBe(true)
		expect(list:TakeRight(10):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:TakeRight(math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:TakeRight(1.9):ToArray()).toEqual({ 3 })
	end)

	it("should return the end of the list itself", function()
		local list = List.of(1, 2, 3)

		expect(rawequal(list:TakeRight(2), list:Tail())).toBe(true)
	end)

	it("should reject an n that is NaN", function()
		expect(function()
			List.of(1):TakeRight(0 / 0)
		end).toThrow("Bad n")
	end)
end)

describe("List:TakeWhile(predicate)", function()
	local function small(value: number): boolean
		return value < 3
	end

	it("should keep the elements before the first that fails", function()
		expect(List.of(1, 2, 5, 1):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 2):TakeWhile(small):ToArray()).toEqual({ 1, 2 })
		expect(List.of(5, 1):TakeWhile(small):IsEmpty()).toBe(true)
		expect(List.empty():TakeWhile(small):IsEmpty()).toBe(true)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local seen = {}
		List.of(1, 2, 5, 1, 0):TakeWhile(function(value: number)
			table.insert(seen, value)
			return value < 3
		end)

		expect(seen).toEqual({ 1, 2, 5 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():TakeWhile(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Drop(n)", function()
	it("should leave out the first n elements", function()
		local list = List.of(1, 2, 3)

		expect(list:Drop(2):ToArray()).toEqual({ 3 })
		expect(list:Drop(0):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Drop(-1):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Drop(-math.huge):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:Drop(3):IsEmpty()).toBe(true)
		expect(list:Drop(math.huge):IsEmpty()).toBe(true)
		expect(list:Drop(1.9):ToArray()).toEqual({ 2, 3 })
	end)

	it("should return the end of the list itself", function()
		local list = List.of(1, 2, 3)

		expect(rawequal(list:Drop(1), list:Tail())).toBe(true)
		expect(rawequal(list:Drop(2), list:Tail():Tail())).toBe(true)
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			List.of(1):Drop(0 / 0)
		end).toThrow("Bad n")
		expect(function()
			List.of(1):Drop({} :: any)
		end).toThrow("Bad n")
	end)
end)

describe("List:DropRight(n)", function()
	it("should leave out the last n elements", function()
		local list = List.of(1, 2, 3)

		expect(list:DropRight(2):ToArray()).toEqual({ 1 })
		expect(list:DropRight(0):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:DropRight(-1):ToArray()).toEqual({ 1, 2, 3 })
		expect(list:DropRight(3):IsEmpty()).toBe(true)
		expect(list:DropRight(math.huge):IsEmpty()).toBe(true)
		expect(list:DropRight(1.9):ToArray()).toEqual({ 1, 2 })
		expect(list:ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should reject an n that is NaN", function()
		expect(function()
			List.of(1):DropRight(0 / 0)
		end).toThrow("Bad n")
	end)
end)

describe("List:DropWhile(predicate)", function()
	local function small(value: number): boolean
		return value < 3
	end

	it("should leave out the elements before the first that fails", function()
		expect(List.of(1, 2, 5, 1):DropWhile(small):ToArray()).toEqual({ 5, 1 })
		expect(List.of(1, 2):DropWhile(small):IsEmpty()).toBe(true)
		expect(List.of(5, 1):DropWhile(small):ToArray()).toEqual({ 5, 1 })
		expect(List.empty():DropWhile(small):IsEmpty()).toBe(true)
	end)

	it("should return the end of the list itself", function()
		local list = List.of(1, 2, 5, 1)

		expect(rawequal(list:DropWhile(small), list:Tail():Tail())).toBe(true)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local seen = {}
		List.of(1, 5, 2, 0):DropWhile(function(value: number)
			table.insert(seen, value)
			return value < 3
		end)

		expect(seen).toEqual({ 1, 5 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():DropWhile(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Slice(from, to)", function()
	it("should keep the positions from and to, both included", function()
		local list = List.of("a", "b", "c", "d")

		expect(list:Slice(2, 3):ToArray()).toEqual({ "b", "c" })
		expect(list:Slice(1, 1):ToArray()).toEqual({ "a" })
		expect(list:Slice(4, 4):ToArray()).toEqual({ "d" })
		expect(list:Slice(1, 4):ToArray()).toEqual({ "a", "b", "c", "d" })
		expect(list:ToArray()).toEqual({ "a", "b", "c", "d" })
	end)

	it("should clamp both ends", function()
		local list = List.of("a", "b", "c", "d")

		expect(list:Slice(0, 99):ToArray()).toEqual({ "a", "b", "c", "d" })
		expect(list:Slice(-math.huge, math.huge):ToArray()).toEqual({ "a", "b", "c", "d" })
		expect(list:Slice(3, 99):ToArray()).toEqual({ "c", "d" })
		expect(list:Slice(0, 2):ToArray()).toEqual({ "a", "b" })
		expect(list:Slice(5, 9):IsEmpty()).toBe(true)
		expect(list:Slice(math.huge, math.huge):IsEmpty()).toBe(true)
		expect(list:Slice(-5, 0):IsEmpty()).toBe(true)
		expect(List.empty():Slice(1, 2):IsEmpty()).toBe(true)
	end)

	it("should be empty when from is greater than to", function()
		expect(List.of(1, 2, 3):Slice(3, 2):IsEmpty()).toBe(true)
	end)

	it("should round fractions down", function()
		expect(List.of(1, 2, 3, 4):Slice(1.9, 3.9):ToArray()).toEqual({ 1, 2, 3 })
	end)

	it("should return the end of the list itself when it reaches the end", function()
		local list = List.of(1, 2, 3)

		expect(rawequal(list:Slice(2, 3), list:Tail())).toBe(true)
	end)

	it("should reject a from or to that is NaN or not a number", function()
		expect(function()
			List.of(1):Slice(0 / 0, 1)
		end).toThrow("Bad from")
		expect(function()
			List.of(1):Slice(1, 0 / 0)
		end).toThrow("Bad to")
		expect(function()
			List.of(1):Slice(1, nil :: any)
		end).toThrow("Bad to")
		expect(function()
			List.of(1):Slice(0 / 0, 0 / 0)
		end).toThrow("Bad from")
	end)
end)

describe("List:SplitAt(n)", function()
	it("should split after n elements", function()
		local list = List.of(1, 2, 3)
		local first, rest = list:SplitAt(1)

		expect(first:ToArray()).toEqual({ 1 })
		expect(rest:ToArray()).toEqual({ 2, 3 })
		expect(rawequal(rest, list:Tail())).toBe(true)
	end)

	it("should clamp n and round it down", function()
		local list = List.of(1, 2)
		local none, all = list:SplitAt(-1)
		local every, nothing = list:SplitAt(math.huge)
		local one, other = list:SplitAt(1.5)

		expect(none:IsEmpty()).toBe(true)
		expect(all:ToArray()).toEqual({ 1, 2 })
		expect(every:ToArray()).toEqual({ 1, 2 })
		expect(nothing:IsEmpty()).toBe(true)
		expect(one:ToArray()).toEqual({ 1 })
		expect(other:ToArray()).toEqual({ 2 })
	end)

	it("should reject an n that is NaN", function()
		expect(function()
			List.of(1):SplitAt(0 / 0)
		end).toThrow("Bad n")
	end)
end)

describe("List:Span(predicate)", function()
	local function small(value: number): boolean
		return value < 3
	end

	it("should split at the first element that fails", function()
		local list = List.of(1, 2, 5, 1)
		local before, rest = list:Span(small)

		expect(before:ToArray()).toEqual({ 1, 2 })
		expect(rest:ToArray()).toEqual({ 5, 1 })
		expect(rawequal(rest, list:Tail():Tail())).toBe(true)
	end)

	it("should stop calling the predicate at the first element that fails", function()
		local calls = 0
		List.of(1, 5, 2, 0):Span(function(value: number)
			calls += 1
			return value < 3
		end)

		expect(calls).toBe(2)
	end)

	it("should handle the empty list and a list that passes completely", function()
		local before, after = List.empty():Span(isEven)
		local all, none = List.of(2, 4):Span(isEven)

		expect(before:IsEmpty()).toBe(true)
		expect(after:IsEmpty()).toBe(true)
		expect(all:ToArray()).toEqual({ 2, 4 })
		expect(none:IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Span(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Partition(predicate)", function()
	it("should split into the elements that pass and those that fail", function()
		local evens, odds = List.of(1, 2, 3, 4):Partition(isEven)

		expect(evens:ToArray()).toEqual({ 2, 4 })
		expect(odds:ToArray()).toEqual({ 1, 3 })
	end)

	it("should call the predicate once for each element", function()
		local calls = 0
		List.of(1, 2, 3):Partition(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(3)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Partition(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:PartitionMap(f)", function()
	it("should split by the side of the either f returns", function()
		local words, numbers = List.of("a", "1", "b", "2"):PartitionMap(function(text: string)
			local number = tonumber(text)
			if number then
				return Either.right(number)
			end

			return Either.left(text)
		end)

		expect(words:ToArray()).toEqual({ "a", "b" })
		expect(numbers:ToArray()).toEqual({ 1, 2 })
	end)

	it("should keep false values", function()
		local lefts, rights = List.of(1, 2):PartitionMap(function(value: number)
			if value == 1 then
				return Either.left(false)
			end

			return Either.right(false)
		end)

		expect(lefts:ToArray()).toEqual({ false })
		expect(rights:ToArray()).toEqual({ false })
	end)

	it("should call f once for each element, in order", function()
		local seen = {}
		List.of(1, 2, 3):PartitionMap(function(value: number)
			table.insert(seen, value)
			return Either.left(value)
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should reject a result that is not an either", function()
		expect(function()
			List.of(1):PartitionMap(function(value: number)
				return value :: any
			end)
		end).toThrow("Bad f result")
	end)

	it("should reject an either that holds nil", function()
		expect(function()
			List.of(1):PartitionMap(function()
				return Either.left(nil)
			end)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1):PartitionMap(function()
				return Either.right(nil)
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():PartitionMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:GroupBy(f)", function()
	local function firstLetter(word: string): string
		return string.sub(word, 1, 1)
	end

	it("should group the elements by key, in the order the keys were first seen", function()
		local groups = List.of("banana", "apple", "blueberry", "avocado"):GroupBy(firstLetter)

		expect(groups:Keys()).toEqual({ "b", "a" })
		expect(groups:Apply("b"):ToArray()).toEqual({ "banana", "blueberry" })
		expect(groups:Apply("a"):ToArray()).toEqual({ "apple", "avocado" })
		expect(List.isList(groups:Apply("a"))).toBe(true)
	end)

	it("should call f once for each element and compare keys by value", function()
		local calls = 0
		local groups = List.of(1, 2, 3, 4):GroupBy(function(value: number)
			calls += 1
			return Tuple.new(value % 2)
		end)

		expect(calls).toBe(4)
		expect(groups:Size()).toBe(2)
		expect(groups:Apply(Tuple.new(0)):ToArray()).toEqual({ 2, 4 })
	end)

	it("should return the empty map for the empty list", function()
		expect(List.empty():GroupBy(firstLetter):IsEmpty()).toBe(true)
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			List.of(1):GroupBy(function(): any
				return nil
			end)
		end).toThrow("nil cannot be a key")
		expect(function()
			List.of(1):GroupBy(function(): any
				return 0 / 0
			end)
		end).toThrow("NaN cannot be a key")
		expect(function()
			List.of(1):GroupBy(function(): any
				return Tuple.new(0 / 0)
			end)
		end).toThrow("NaN cannot be a key")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():GroupBy(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:GroupMap(key, f)", function()
	local scores = List.of(Tuple.new("red", 3), Tuple.new("blue", 5), Tuple.new("red", 4))

	local function team(entry: any): string
		return entry[1]
	end

	local function score(entry: any): number
		return entry[2]
	end

	it("should group what f returns by key", function()
		local groups = scores:GroupMap(team, score)

		expect(groups:Keys()).toEqual({ "red", "blue" })
		expect(groups:Apply("red"):ToArray()).toEqual({ 3, 4 })
		expect(groups:Apply("blue"):ToArray()).toEqual({ 5 })
		expect(List.isList(groups:Apply("red"))).toBe(true)
	end)

	it("should call key and then f for every element in turn", function()
		local calls = {}
		List.of(1, 2):GroupMap(function(value: number)
			table.insert(calls, "key " .. value)
			return value
		end, function(value: number)
			table.insert(calls, "f " .. value)
			return value
		end)

		expect(calls).toEqual({ "key 1", "f 1", "key 2", "f 2" })
	end)

	it("should look the key of an element up before calling f for it", function()
		local calls = {}
		local makeKey = equalKeys(calls)
		local groups = List.of(1, 2):GroupMap(function(value: number): any
			table.insert(calls, "key " .. value)
			return makeKey()
		end, function(value: number): number
			table.insert(calls, "f " .. value)
			return value
		end)

		expect(calls).toEqual({ "key 1", "f 1", "key 2", "compare", "f 2" })
		expect(groups:Values()[1]:ToArray()).toEqual({ 1, 2 })
	end)

	it("should return the empty map for the empty list", function()
		expect(List.empty():GroupMap(team, score):IsEmpty()).toBe(true)
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			scores:GroupMap(function(): any
				return nil
			end, score)
		end).toThrow("nil cannot be a key")
		expect(function()
			scores:GroupMap(function(): any
				return 0 / 0
			end, score)
		end).toThrow("NaN cannot be a key")
	end)

	it("should check the key of an element before calling f for it", function()
		local calls = 0
		local function counted(value: number): number
			calls += 1
			return value
		end

		expect(function()
			List.of(1, 2):GroupMap(function(value: number): any
				return if value == 2 then nil else value
			end, counted)
		end).toThrow("nil cannot be a key")
		expect(calls).toBe(1)
		expect(function()
			List.of(1, 2):GroupMap(function(value: number): any
				return if value == 2 then 0 / 0 else value
			end, counted)
		end).toThrow("NaN cannot be a key")
		expect(calls).toBe(2)
	end)

	it("should reject a nil value", function()
		expect(function()
			scores:GroupMap(team, function(): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a key or f that is not a function", function()
		expect(function()
			scores:GroupMap(5 :: any, score)
		end).toThrow("Bad key")
		expect(function()
			scores:GroupMap(team, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			scores:GroupMap(5 :: any, 5 :: any)
		end).toThrow("Bad key")
	end)
end)

describe("List:GroupMapReduce(key, f, reduce)", function()
	local scores = List.of(Tuple.new("red", 3), Tuple.new("blue", 5), Tuple.new("red", 4))

	local function team(entry: any): string
		return entry[1]
	end

	local function score(entry: any): number
		return entry[2]
	end

	it("should combine the values of each key", function()
		local totals = scores:GroupMapReduce(team, score, add)

		expect(totals:Keys()).toEqual({ "red", "blue" })
		expect(totals:Apply("red")).toBe(7)
		expect(totals:Apply("blue")).toBe(5)
	end)

	it("should combine from the first value to the last, and not call reduce for one value", function()
		local calls = 0
		local joined = List.of("a1", "b1", "a2", "a3"):GroupMapReduce(function(word: string)
			return string.sub(word, 1, 1)
		end, function(word: string)
			return string.sub(word, 2)
		end, function(text: string, digit: string)
			calls += 1
			return text .. digit
		end)

		expect(joined:Apply("a")).toBe("123")
		expect(joined:Apply("b")).toBe("1")
		expect(calls).toBe(2)
	end)

	it("should call key, then f, then reduce for every element in turn", function()
		local calls = {}
		local totals = List.of(1, 2, 3):GroupMapReduce(function(value: number): string
			table.insert(calls, "key " .. value)
			return "same"
		end, function(value: number): number
			table.insert(calls, "f " .. value)
			return value
		end, function(total: number, value: number): number
			table.insert(calls, "reduce " .. total .. " " .. value)
			return total + value
		end)

		expect(calls).toEqual({ "key 1", "f 1", "key 2", "f 2", "reduce 1 2", "key 3", "f 3", "reduce 3 3" })
		expect(totals:Apply("same")).toBe(6)
	end)

	it("should look the key of an element up before calling f for it", function()
		local calls = {}
		local makeKey = equalKeys(calls)
		List.of(1, 2):GroupMapReduce(function(value: number): any
			table.insert(calls, "key " .. value)
			return makeKey()
		end, function(value: number): number
			table.insert(calls, "f " .. value)
			return value
		end, function(total: number, value: number): number
			table.insert(calls, "reduce")
			return total + value
		end)

		expect(calls).toEqual({ "key 1", "f 1", "key 2", "compare", "f 2", "reduce" })
	end)

	it("should stop at a nil from reduce before calling key for the next element", function()
		local calls = 0

		expect(function()
			List.of(1, 2, 3):GroupMapReduce(function(): string
				calls += 1
				return "same"
			end, function(value: number): number
				return value
			end, function(): any
				return nil
			end)
		end).toThrow("nil cannot be a value")
		expect(calls).toBe(2)
	end)

	it("should return the empty map for the empty list", function()
		expect(List.empty():GroupMapReduce(team, score, add):IsEmpty()).toBe(true)
	end)

	it("should reject a key that is nil or NaN", function()
		expect(function()
			scores:GroupMapReduce(function(): any
				return nil
			end, score, add)
		end).toThrow("nil cannot be a key")
		expect(function()
			scores:GroupMapReduce(function(): any
				return 0 / 0
			end, score, add)
		end).toThrow("NaN cannot be a key")
	end)

	it("should check the key of an element before calling f for it", function()
		local calls = 0
		local function counted(value: number): number
			calls += 1
			return value
		end

		expect(function()
			List.of(1, 2):GroupMapReduce(function(value: number): any
				return if value == 2 then nil else value
			end, counted, add)
		end).toThrow("nil cannot be a key")
		expect(calls).toBe(1)
		expect(function()
			List.of(1, 2):GroupMapReduce(function(value: number): any
				return if value == 2 then 0 / 0 else value
			end, counted, add)
		end).toThrow("NaN cannot be a key")
		expect(calls).toBe(2)
	end)

	it("should reject a nil value from f or from reduce", function()
		expect(function()
			scores:GroupMapReduce(team, function(): any
				return nil
			end, add)
		end).toThrow("nil cannot be a value")
		expect(function()
			scores:GroupMapReduce(team, score, function(): any
				return nil
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject nil from reduce, also when a later call would return a value", function()
		expect(function()
			List.of(1, 2, 3):GroupMapReduce(function(): string
				return "same"
			end, function(value: number): number
				return value
			end, function(total: any, value: number): any
				return if total == 1 then nil else value
			end)
		end).toThrow("nil cannot be a value")
	end)

	it("should reject a key, f or reduce that is not a function", function()
		expect(function()
			scores:GroupMapReduce(5 :: any, score, add)
		end).toThrow("Bad key")
		expect(function()
			scores:GroupMapReduce(team, 5 :: any, add)
		end).toThrow("Bad f")
		expect(function()
			scores:GroupMapReduce(team, score, 5 :: any)
		end).toThrow("Bad reduce")
		expect(function()
			scores:GroupMapReduce(5 :: any, 5 :: any, 5 :: any)
		end).toThrow("Bad key")
		expect(function()
			scores:GroupMapReduce(team, 5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Grouped(size)", function()
	it("should split into lists of size elements", function()
		local groups = List.of(1, 2, 3, 4, 5):Grouped(2)

		expect(nestedArrays(groups)).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(List.isList(groups:Head())).toBe(true)
		expect(nestedArrays(List.of(1, 2, 3, 4):Grouped(2))).toEqual({ { 1, 2 }, { 3, 4 } })
		expect(nestedArrays(List.of(1, 2):Grouped(5))).toEqual({ { 1, 2 } })
		expect(nestedArrays(List.of(1, 2):Grouped(1))).toEqual({ { 1 }, { 2 } })
		expect(List.empty():Grouped(2):IsEmpty()).toBe(true)
	end)

	it("should reject a size that is not a whole number of at least 1", function()
		for _, size in { 0, -1, 1.5, 0 / 0, math.huge } do
			expect(function()
				List.of(1):Grouped(size)
			end).toThrow("Bad size")
		end
		expect(function()
			List.of(1):Grouped("2" :: any)
		end).toThrow("Bad size")
	end)
end)

describe("List:Sliding(size, step)", function()
	it("should slide a window one step at a time", function()
		expect(nestedArrays(List.of(1, 2, 3, 4):Sliding(2))).toEqual({ { 1, 2 }, { 2, 3 }, { 3, 4 } })
		expect(List.isList(List.of(1, 2):Sliding(1):Head())).toBe(true)
	end)

	it("should follow Scala's rule for steps and the end", function()
		expect(nestedArrays(List.of(1, 2, 3, 4, 5, 6):Sliding(2, 3))).toEqual({ { 1, 2 }, { 4, 5 } })
		expect(nestedArrays(List.of(1, 2, 3, 4, 5):Sliding(2, 2))).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(nestedArrays(List.of(1, 2, 3):Sliding(5))).toEqual({ { 1, 2, 3 } })
		expect(List.empty():Sliding(2):IsEmpty()).toBe(true)
	end)

	it("should reject a size or step that is not a whole number of at least 1", function()
		for _, size in { 0, -1, 1.5, 0 / 0, math.huge } do
			expect(function()
				List.of(1):Sliding(size)
			end).toThrow("Bad size")
			expect(function()
				List.of(1):Sliding(1, size)
			end).toThrow("Bad step")
		end
		expect(function()
			List.of(1):Sliding(0, 0)
		end).toThrow("Bad size")
	end)
end)

describe("List:ScanLeft(zero, f)", function()
	it("should return every intermediate result, starting with zero", function()
		expect(List.of(1, 2, 3):ScanLeft(0, add):ToArray()).toEqual({ 0, 1, 3, 6 })
		expect(List.empty():ScanLeft(0, add):ToArray()).toEqual({ 0 })
	end)

	it("should fold from the left", function()
		local scanned = List.of("a", "b"):ScanLeft("", function(text: string, letter: string)
			return text .. letter
		end)

		expect(scanned:ToArray()).toEqual({ "", "a", "ab" })
	end)

	it("should reject a nil zero or result", function()
		expect(function()
			List.empty():ScanLeft(nil :: any, add)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1):ScanLeft(0, function(): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ScanLeft(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ScanRight(zero, f)", function()
	it("should return every intermediate result, ending with zero", function()
		expect(List.of(1, 2, 3):ScanRight(0, add):ToArray()).toEqual({ 6, 5, 3, 0 })
		expect(List.empty():ScanRight(0, add):ToArray()).toEqual({ 0 })
	end)

	it("should fold from the right", function()
		local scanned = List.of("a", "b"):ScanRight("", function(letter: string, text: string)
			return letter .. text
		end)

		expect(scanned:ToArray()).toEqual({ "ab", "b", "" })
	end)

	it("should reject a nil zero or result", function()
		expect(function()
			List.empty():ScanRight(nil :: any, add)
		end).toThrow("nil cannot be an element")
		expect(function()
			List.of(1):ScanRight(0, function(): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ScanRight(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Tails()", function()
	it("should return every ending, down to the empty list", function()
		expect(nestedArrays(List.of(1, 2, 3):Tails())).toEqual({ { 1, 2, 3 }, { 2, 3 }, { 3 }, {} })
		expect(nestedArrays(List.empty():Tails())).toEqual({ {} })
		expect(List.isList(List.of(1):Tails():Head())).toBe(true)
	end)

	it("should return parts of the list itself", function()
		local list = List.of(1, 2, 3)
		local tails = list:Tails()

		expect(rawequal(tails:Apply(1), list)).toBe(true)
		expect(rawequal(tails:Apply(2), list:Tail())).toBe(true)
		expect(rawequal(tails:Apply(3), list:Tail():Tail())).toBe(true)
	end)
end)

describe("List:Inits()", function()
	it("should return every beginning, down to the empty list", function()
		expect(nestedArrays(List.of(1, 2, 3):Inits())).toEqual({ { 1, 2, 3 }, { 1, 2 }, { 1 }, {} })
		expect(nestedArrays(List.empty():Inits())).toEqual({ {} })
		expect(List.isList(List.of(1):Inits():Head())).toBe(true)
	end)
end)

describe("List:Diff(other)", function()
	it("should remove one equal element for each element of other", function()
		expect(List.of(1, 2, 2, 3):Diff({ 2, 3, 4 }):ToArray()).toEqual({ 1, 2 })
		expect(List.of(1, 2, 2, 3):Diff(List.of(2, 2)):ToArray()).toEqual({ 1, 3 })
		expect(List.of(1, 2):Diff({}):ToArray()).toEqual({ 1, 2 })
		expect(List.of(Tuple.new(1), Tuple.new(2)):Diff({ Tuple.new(1) }):Size()).toBe(1)
	end)

	it("should never remove NaN", function()
		expect(List.of(0 / 0):Diff({ 0 / 0 }):Size()).toBe(1)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):Diff(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):Diff(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Intersect(other)", function()
	it("should keep one equal element for each element of other, in this order", function()
		expect(List.of(1, 2, 2, 3):Intersect({ 3, 2, 4 }):ToArray()).toEqual({ 2, 3 })
		expect(List.of(1, 2, 2, 3):Intersect(List.of(2, 2)):ToArray()).toEqual({ 2, 2 })
		expect(List.of(1, 2):Intersect({}):IsEmpty()).toBe(true)
	end)

	it("should never keep NaN", function()
		expect(List.of(0 / 0):Intersect({ 0 / 0 }):IsEmpty()).toBe(true)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):Intersect(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1):Intersect(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:TapEach(f)", function()
	it("should call f for every element in order and return the list itself", function()
		local list = List.of(1, 2, 3)
		local seen = {}
		local result = list:TapEach(function(value: number)
			table.insert(seen, value)
			return nil
		end)

		expect(seen).toEqual({ 1, 2, 3 })
		expect(rawequal(result, list)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():TapEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Contains(element)", function()
	it("should find an equal element", function()
		local list = List.of(1, 2, 3)

		expect(list:Contains(2)).toBe(true)
		expect(list:Contains(4)).toBe(false)
		expect(List.empty():Contains(1)).toBe(false)
		expect(List.of(Tuple.new(1, 2)):Contains(Tuple.new(1, 2))).toBe(true)
		expect(List.of(false):Contains(false)).toBe(true)
	end)

	it("should be false for nil and for NaN", function()
		expect(List.of(1):Contains(nil :: any)).toBe(false)
		expect(List.of(0 / 0):Contains(0 / 0)).toBe(false)
	end)

	it("should stop at the first equal element", function()
		local make, comparisons = counter(true)

		expect(List.of(make(), make(), make()):Contains(make())).toBe(true)
		expect(comparisons()).toBe(1)
	end)

	it("should compare every element once when none is equal", function()
		local make, comparisons = counter(false)

		expect(List.of(make(), make(), make()):Contains(make())).toBe(false)
		expect(comparisons()).toBe(3)
	end)
end)

describe("List:Exists(predicate)", function()
	it("should be true when an element passes", function()
		expect(List.of(1, 2, 3):Exists(isEven)).toBe(true)
		expect(List.of(1, 3):Exists(isEven)).toBe(false)
		expect(List.empty():Exists(isEven)).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local seen = {}
		List.of(1, 2, 3, 4):Exists(function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should look at every element, the last one included", function()
		expect(List.of(1, 3, 4):Exists(isEven)).toBe(true)
		expect(List.of(2):Exists(isEven)).toBe(true)
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Exists(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:ForAll(predicate)", function()
	it("should be true when every element passes", function()
		expect(List.of(2, 4):ForAll(isEven)).toBe(true)
		expect(List.of(2, 3):ForAll(isEven)).toBe(false)
		expect(List.empty():ForAll(isEven)).toBe(true)
	end)

	it("should stop at the first element that fails", function()
		local seen = {}
		List.of(2, 3, 4, 5):ForAll(function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 2, 3 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():ForAll(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Count(predicate)", function()
	it("should count the elements that pass", function()
		expect(List.of(1, 2, 3, 4):Count(isEven)).toBe(2)
		expect(List.of(1, 3):Count(isEven)).toBe(0)
		expect(List.empty():Count(isEven)).toBe(0)
	end)

	it("should call the predicate once for each element, in order", function()
		local seen = {}
		List.of(1, 2, 3):Count(function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2, 3 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Count(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:Find(predicate)", function()
	it("should return the first element that passes", function()
		expect(List.of(1, 2, 3, 4):Find(isEven) == (Option.some(2) :: any)).toBe(true)
		expect(List.of(1, 3):Find(isEven):IsEmpty()).toBe(true)
		expect(List.empty():Find(isEven):IsEmpty()).toBe(true)
		expect(List.of(false):Find(function(value: boolean)
			return not value
		end) == (Option.some(false) :: any)).toBe(true)
	end)

	it("should stop at the first element that passes", function()
		local seen = {}
		List.of(1, 2, 3, 4):Find(function(value: number)
			table.insert(seen, value)
			return isEven(value)
		end)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():Find(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:FindLast(predicate)", function()
	it("should return the last element that passes", function()
		expect(List.of(1, 2, 3, 4, 5):FindLast(isEven) == (Option.some(4) :: any)).toBe(true)
		expect(List.of(1, 3):FindLast(isEven):IsEmpty()).toBe(true)
		expect(List.empty():FindLast(isEven):IsEmpty()).toBe(true)
	end)

	it("should search from the end and stop at the first element that passes", function()
		local seen = {}
		List.of(1, 2, 3, 4, 5):FindLast(function(value: number)
			table.insert(seen, value)
			return value < 3
		end)

		expect(seen).toEqual({ 5, 4, 3, 2 })
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			List.empty():FindLast(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:IndexOf(element, from)", function()
	local letters = List.of("a", "b", "a")

	it("should return the position of the first equal element", function()
		expect(letters:IndexOf("a")).toBe(1)
		expect(letters:IndexOf("b")).toBe(2)
		expect(letters:IndexOf("c")).toBe(nil)
		expect(List.empty():IndexOf("a")).toBe(nil)
		expect(letters:IndexOf(nil :: any)).toBe(nil)
		expect(List.of(0 / 0):IndexOf(0 / 0)).toBe(nil)
	end)

	it("should start at from", function()
		expect(letters:IndexOf("a", 2)).toBe(3)
		expect(letters:IndexOf("a", 3)).toBe(3)
		expect(letters:IndexOf("b", 3)).toBe(nil)
	end)

	it("should clamp from and round it down", function()
		expect(letters:IndexOf("a", 0)).toBe(1)
		expect(letters:IndexOf("a", -math.huge)).toBe(1)
		expect(letters:IndexOf("a", 4)).toBe(nil)
		expect(letters:IndexOf("a", math.huge)).toBe(nil)
		expect(letters:IndexOf("a", 1.9)).toBe(1)
		expect(letters:IndexOf("a", 2.5)).toBe(3)
	end)

	it("should stop at the first equal element", function()
		local make, comparisons = counter(true)
		local list = List.of(make(), make(), make())

		expect(list:IndexOf(make())).toBe(1)
		expect(comparisons()).toBe(1)
		expect(list:IndexOf(make(), 2)).toBe(2)
		expect(comparisons()).toBe(2)
	end)

	it("should reject a from that is NaN or not a number", function()
		expect(function()
			letters:IndexOf("a", 0 / 0)
		end).toThrow("Bad from")
		expect(function()
			letters:IndexOf("a", "1" :: any)
		end).toThrow("Bad from")
	end)
end)

describe("List:LastIndexOf(element, endIndex)", function()
	local letters = List.of("a", "b", "a")

	it("should return the position of the last equal element", function()
		expect(letters:LastIndexOf("a")).toBe(3)
		expect(letters:LastIndexOf("b")).toBe(2)
		expect(letters:LastIndexOf("c")).toBe(nil)
		expect(List.empty():LastIndexOf("a")).toBe(nil)
		expect(letters:LastIndexOf(nil :: any)).toBe(nil)
	end)

	it("should search backwards from endIndex", function()
		expect(letters:LastIndexOf("a", 2)).toBe(1)
		expect(letters:LastIndexOf("a", 1)).toBe(1)
		expect(letters:LastIndexOf("b", 1)).toBe(nil)
	end)

	it("should clamp endIndex and round it down", function()
		expect(letters:LastIndexOf("a", 99)).toBe(3)
		expect(letters:LastIndexOf("a", math.huge)).toBe(3)
		expect(letters:LastIndexOf("a", 0)).toBe(nil)
		expect(letters:LastIndexOf("a", -math.huge)).toBe(nil)
		expect(letters:LastIndexOf("a", 2.9)).toBe(1)
	end)

	it("should stop at the first equal element from the end", function()
		local make, comparisons = counter(true)

		expect(List.of(make(), make(), make()):LastIndexOf(make())).toBe(3)
		expect(comparisons()).toBe(1)
	end)

	it("should reject an endIndex that is NaN", function()
		expect(function()
			letters:LastIndexOf("a", 0 / 0)
		end).toThrow("Bad endIndex")
	end)
end)

describe("List:IndexWhere(predicate, from)", function()
	local numbers = List.of(1, 2, 3, 4)

	it("should return the position of the first element that passes", function()
		expect(numbers:IndexWhere(isEven)).toBe(2)
		expect(List.of(2, 3):IndexWhere(isEven)).toBe(1)
		expect(List.of(1, 3):IndexWhere(isEven)).toBe(nil)
		expect(List.empty():IndexWhere(isEven)).toBe(nil)
	end)

	it("should start at from, clamped and rounded down", function()
		expect(numbers:IndexWhere(isEven, 3)).toBe(4)
		expect(numbers:IndexWhere(isEven, 4)).toBe(4)
		expect(numbers:IndexWhere(isEven, 3.9)).toBe(4)
		expect(numbers:IndexWhere(isEven, 2.5)).toBe(2)
		expect(numbers:IndexWhere(isEven, -5)).toBe(2)
		expect(numbers:IndexWhere(isEven, 5)).toBe(nil)
		expect(numbers:IndexWhere(isEven, math.huge)).toBe(nil)
	end)

	it("should call the predicate from from and stop at the first element that passes", function()
		local seen = {}
		numbers:IndexWhere(function(value: number)
			table.insert(seen, value)
			return value > 2
		end, 2)

		expect(seen).toEqual({ 2, 3 })
	end)

	it("should reject a bad predicate or from", function()
		expect(function()
			numbers:IndexWhere(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			numbers:IndexWhere(isEven, 0 / 0)
		end).toThrow("Bad from")
		expect(function()
			numbers:IndexWhere(true :: any, 0 / 0)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:LastIndexWhere(predicate, endIndex)", function()
	local numbers = List.of(1, 2, 3, 4)

	it("should return the position of the last element that passes", function()
		expect(numbers:LastIndexWhere(isEven)).toBe(4)
		expect(List.of(1, 3):LastIndexWhere(isEven)).toBe(nil)
		expect(List.empty():LastIndexWhere(isEven)).toBe(nil)
	end)

	it("should search backwards from endIndex, clamped and rounded down", function()
		expect(numbers:LastIndexWhere(isEven, 3)).toBe(2)
		expect(numbers:LastIndexWhere(isEven, 3.9)).toBe(2)
		expect(numbers:LastIndexWhere(isEven, 99)).toBe(4)
		expect(numbers:LastIndexWhere(isEven, 1)).toBe(nil)
		expect(numbers:LastIndexWhere(isEven, -math.huge)).toBe(nil)
	end)

	it("should call the predicate backwards and stop at the first element that passes", function()
		local seen = {}
		numbers:LastIndexWhere(function(value: number)
			table.insert(seen, value)
			return value < 2
		end, 3)

		expect(seen).toEqual({ 3, 2, 1 })
	end)

	it("should reject a bad predicate or endIndex", function()
		expect(function()
			numbers:LastIndexWhere(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			numbers:LastIndexWhere(isEven, 0 / 0)
		end).toThrow("Bad endIndex")
		expect(function()
			numbers:LastIndexWhere(true :: any, 0 / 0)
		end).toThrow("Bad predicate")
	end)
end)

describe("List:StartsWith(other, offset)", function()
	local list = List.of(1, 2, 3)

	it("should compare the start of the list", function()
		expect(list:StartsWith({ 1, 2 })).toBe(true)
		expect(list:StartsWith(List.of(1, 2, 3))).toBe(true)
		expect(list:StartsWith({ 2 })).toBe(false)
		expect(list:StartsWith({ 1, 2, 3, 4 })).toBe(false)
		expect(List.empty():StartsWith({ 1 })).toBe(false)
	end)

	it("should start comparing at offset", function()
		expect(list:StartsWith({ 2, 3 }, 2)).toBe(true)
		expect(list:StartsWith({ 3 }, 3)).toBe(true)
		expect(list:StartsWith({ 2 }, 3)).toBe(false)
		expect(list:StartsWith({ 3, 4 }, 3)).toBe(false)
		expect(list:StartsWith({ 1 }, 4)).toBe(false)
	end)

	it("should treat an offset before the start as the start and round it down", function()
		expect(list:StartsWith({ 1 }, 0)).toBe(true)
		expect(list:StartsWith({ 1 }, -math.huge)).toBe(true)
		expect(list:StartsWith({ 2 }, 2.9)).toBe(true)
		expect(list:StartsWith({ 1 }, math.huge)).toBe(false)
	end)

	it("should start with an empty collection at any offset", function()
		expect(list:StartsWith({})).toBe(true)
		expect(list:StartsWith({}, 99)).toBe(true)
		expect(List.empty():StartsWith({})).toBe(true)
	end)

	it("should stop at the first element that differs", function()
		local make, comparisons = counter(false)

		expect(List.of(make(), make(), make()):StartsWith({ make(), make() })).toBe(false)
		expect(comparisons()).toBe(1)
	end)

	it("should reject a bad offset or other", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			list:StartsWith({ 1 }, 0 / 0)
		end).toThrow("Bad offset")
		expect(function()
			list:StartsWith(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			list:StartsWith(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:EndsWith(other)", function()
	local list = List.of(1, 2, 3)

	it("should compare the end of the list", function()
		expect(list:EndsWith({ 2, 3 })).toBe(true)
		expect(list:EndsWith(List.of(1, 2, 3))).toBe(true)
		expect(list:EndsWith({ 1, 2 })).toBe(false)
		expect(list:EndsWith({ 0, 1, 2, 3 })).toBe(false)
		expect(list:EndsWith({})).toBe(true)
		expect(List.empty():EndsWith({})).toBe(true)
		expect(List.empty():EndsWith({ 1 })).toBe(false)
	end)

	it("should stop at the first element that differs", function()
		local make, comparisons = counter(false)

		expect(List.of(make(), make(), make()):EndsWith({ make(), make() })).toBe(false)
		expect(comparisons()).toBe(1)
	end)

	it("should compare nothing when other is longer", function()
		local make, comparisons = counter(true)

		expect(List.of(make()):EndsWith({ make(), make() })).toBe(false)
		expect(List.of(make()):EndsWith(List.of(make(), make()))).toBe(false)
		expect(comparisons()).toBe(0)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			list:EndsWith(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			list:EndsWith(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:SameElements(other)", function()
	it("should compare with any iterable", function()
		local list = List.of(1, 2)

		expect(list:SameElements({ 1, 2 })).toBe(true)
		expect(list:SameElements(List.of(1, 2))).toBe(true)
		expect(list:SameElements(HashSet.of(1, 2))).toBe(true)
		expect(list:SameElements({ 2, 1 })).toBe(false)
		expect(list:SameElements(List.of(1, 2, 3))).toBe(false)
		expect(list:SameElements({ 1 })).toBe(false)
		expect(List.empty():SameElements({})).toBe(true)
		expect(List.of(1):SameElements(Option.some(1))).toBe(true)
	end)

	it("should compare each element once and stop at the first that differs", function()
		local makeEqual, equalComparisons = counter(true)
		local makeDifferent, differentComparisons = counter(false)
		local equal = List.of(makeEqual(), makeEqual())
		local different = List.of(makeDifferent(), makeDifferent())

		expect(equal:SameElements({ makeEqual(), makeEqual() })).toBe(true)
		expect(equal:SameElements(List.of(makeEqual(), makeEqual()))).toBe(true)
		expect(equalComparisons()).toBe(4)
		expect(different:SameElements({ makeDifferent(), makeDifferent() })).toBe(false)
		expect(different:SameElements(List.of(makeDifferent(), makeDifferent()))).toBe(false)
		expect(differentComparisons()).toBe(2)
	end)

	it("should compare nothing when the sizes differ", function()
		local make, comparisons = counter(true)

		expect(List.of(make()):SameElements({ make(), make() })).toBe(false)
		expect(List.of(make()):SameElements(List.of(make(), make()))).toBe(false)
		expect(comparisons()).toBe(0)
	end)

	it("should treat the same list, or a tail both lists share, as the same elements without comparing them", function()
		local list = List.of(0 / 0)
		local make, comparisons = counter(false)
		local shared = List.of(make(), make())

		expect(list:SameElements(list)).toBe(true)
		expect(List.cons(1, list):SameElements(List.cons(1, list))).toBe(true)
		expect(List.cons(1, list):SameElements(List.cons(2, list))).toBe(false)
		expect(shared:SameElements(shared)).toBe(true)
		expect(List.cons(1, shared):SameElements(List.cons(1, shared))).toBe(true)
		expect(comparisons()).toBe(0)
		expect(list:SameElements({ 0 / 0 })).toBe(false)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			List.of(1):SameElements(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			List.of(1, 2, 3):SameElements(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("List:Corresponds(other, predicate)", function()
	local function isDouble(x: number, y: number): boolean
		return y == x * 2
	end

	it("should check every pair at the same position", function()
		expect(List.of(1, 2, 3):Corresponds({ 2, 4, 6 }, isDouble)).toBe(true)
		expect(List.of(1, 2, 3):Corresponds(List.of(2, 4, 7), isDouble)).toBe(false)
		expect(List.empty():Corresponds({}, isDouble)).toBe(true)
	end)

	it("should not call the predicate when the sizes differ", function()
		local calls = 0
		local result = List.of(1, 2):Corresponds({ 2, 4, 6 }, function()
			calls += 1
			return true
		end)

		expect(result).toBe(false)
		expect(calls).toBe(0)
	end)

	it("should stop at the first pair that fails", function()
		local calls = 0
		List.of(1, 2, 3):Corresponds({ 9, 9, 9 }, function()
			calls += 1
			return false
		end)

		expect(calls).toBe(1)
	end)

	it("should reject a bad predicate or other", function()
		expect(function()
			List.empty():Corresponds({ 1 }, true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			List.of(1):Corresponds(5, isDouble)
		end).toThrow("expected an array or a collection")
	end)
end)

describe("List:CollectFirst(partialFunction)", function()
	it("should return the result for the first element the partial function is defined for", function()
		local half = PartialFunction.new(isEven, function(value: number)
			return value / 2
		end)

		expect(List.of(1, 3, 4, 6):CollectFirst(half) == (Option.some(2) :: any)).toBe(true)
		expect(List.of(1, 3):CollectFirst(half):IsEmpty()).toBe(true)
		expect(List.empty():CollectFirst(half):IsEmpty()).toBe(true)
	end)

	it("should stop at the first element the partial function is defined for", function()
		local checks = 0
		local calls = 0
		local counted = PartialFunction.new(function(value: number)
			checks += 1
			return isEven(value)
		end, function(value: number)
			calls += 1
			return value
		end)

		List.of(1, 3, 4, 6):CollectFirst(counted)

		expect(checks).toBe(3)
		expect(calls).toBe(1)
	end)

	it("should look at every element, the last one included", function()
		local half = PartialFunction.new(isEven, function(value: number)
			return value / 2
		end)

		expect(List.of(1, 3, 4):CollectFirst(half) == (Option.some(2) :: any)).toBe(true)
		expect(List.of(6):CollectFirst(half) == (Option.some(3) :: any)).toBe(true)
	end)

	it("should reject a plain function", function()
		expect(function()
			List.empty():CollectFirst(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("List:FoldLeft(zero, f)", function()
	local function join(text: string, letter: string): string
		return text .. letter
	end

	it("should combine from the first element to the last", function()
		expect(List.of("a", "b", "c"):FoldLeft("", join)).toBe("abc")
		expect(List.of(1, 2, 3):FoldLeft(10, add)).toBe(16)
		expect(List.empty():FoldLeft("zero", join)).toBe("zero")
	end)

	it("should return exactly one value", function()
		local function twoResults(total: number, value: number)
			return total + value, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):FoldLeft(0, twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):FoldLeft(0, noResult :: any))).toBe(1)
		expect(select("#", List.empty():FoldLeft(0, add))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:FoldRight(zero, f)", function()
	it("should combine from the last element to the first", function()
		local reversed = List.of("a", "b", "c"):FoldRight("", function(letter: string, text: string)
			return text .. letter
		end)
		local subtracted = List.of(1, 2, 3):FoldRight(0, function(value: number, total: number)
			return value - total
		end)

		expect(reversed).toBe("cba")
		expect(subtracted).toBe(2)
		expect(List.empty():FoldRight("zero", function(): string
			return "called"
		end)).toBe("zero")
	end)

	it("should return exactly one value", function()
		local function twoResults(value: number, total: number)
			return total + value, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):FoldRight(0, twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):FoldRight(0, noResult :: any))).toBe(1)
		expect(select("#", List.empty():FoldRight(0, add))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():FoldRight(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Fold(zero, f)", function()
	it("should combine like FoldLeft", function()
		expect(List.of(1, 2, 3):Fold(10, add)).toBe(16)
		expect(List.of(1, 2, 3):Fold(0, function(total: number, digit: number)
			return total * 10 + digit
		end)).toBe(123)
		expect(List.of("a", "b"):Fold("", function(text: string, letter: string)
			return text .. letter
		end)).toBe("ab")
		expect(List.empty():Fold(0, add)).toBe(0)
	end)

	it("should return exactly one value", function()
		local function twoResults(total: number, value: number)
			return total + value, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):Fold(0, twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):Fold(0, noResult :: any))).toBe(1)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():Fold(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Reduce(f)", function()
	local function subtract(a: number, b: number): number
		return a - b
	end

	it("should combine from the first element to the last", function()
		expect(List.of(1, 2, 3):Reduce(add)).toBe(6)
		expect(List.of(1, 2, 3):Reduce(subtract)).toBe(-4)
	end)

	it("should return the only element without calling f", function()
		local calls = 0
		local result = List.of(7):Reduce(function(a: number, b: number)
			calls += 1
			return a + b
		end)

		expect(result).toBe(7)
		expect(calls).toBe(0)
	end)

	it("should return exactly one value", function()
		local function twoResults(a: number, b: number)
			return a + b, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):Reduce(twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):Reduce(noResult :: any))).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Reduce(add)
		end).toThrow("[List.Reduce] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():Reduce(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ReduceLeft(f)", function()
	it("should combine from the first element to the last", function()
		expect(List.of(1, 2, 3):ReduceLeft(function(a: number, b: number)
			return a - b
		end)).toBe(-4)
		expect(List.of(5):ReduceLeft(add)).toBe(5)
	end)

	it("should return exactly one value", function()
		local function twoResults(a: number, b: number)
			return a + b, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):ReduceLeft(twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):ReduceLeft(noResult :: any))).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():ReduceLeft(add)
		end).toThrow("[List.ReduceLeft] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ReduceLeft(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ReduceRight(f)", function()
	it("should combine from the last element to the first", function()
		expect(List.of(1, 2, 3):ReduceRight(function(value: number, total: number)
			return value - total
		end)).toBe(2)
		expect(List.of(5):ReduceRight(add)).toBe(5)
	end)

	it("should return exactly one value", function()
		local function twoResults(value: number, total: number)
			return value + total, "extra"
		end
		local function noResult() end

		expect(select("#", List.of(1, 2):ReduceRight(twoResults :: any))).toBe(1)
		expect(select("#", List.of(1, 2):ReduceRight(noResult :: any))).toBe(1)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():ReduceRight(add)
		end).toThrow("[List.ReduceRight] - empty collection")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ReduceRight(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ReduceOption(f)", function()
	it("should return the combined value in a Some, or None for the empty list", function()
		expect(List.of(1, 2, 3):ReduceOption(add) == (Option.some(6) :: any)).toBe(true)
		expect(List.of(1, 2, 3):ReduceOption(function(a: number, b: number)
			return a - b
		end) == (Option.some(-4) :: any)).toBe(true)
		expect(List.empty():ReduceOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ReduceOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ReduceLeftOption(f)", function()
	it("should return the combined value in a Some, or None for the empty list", function()
		expect(List.of(1, 2, 3):ReduceLeftOption(function(a: number, b: number)
			return a - b
		end) == (Option.some(-4) :: any)).toBe(true)
		expect(List.empty():ReduceLeftOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ReduceLeftOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ReduceRightOption(f)", function()
	it("should return the combined value in a Some, or None for the empty list", function()
		expect(List.of(1, 2, 3):ReduceRightOption(function(value: number, total: number)
			return value - total
		end) == (Option.some(2) :: any)).toBe(true)
		expect(List.empty():ReduceRightOption(add):IsEmpty()).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ReduceRightOption(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:Sum()", function()
	it("should add the elements", function()
		expect(List.of(1, 2, 3):Sum()).toBe(6)
		expect(List.of(0.5, 0.25):Sum()).toBe(0.75)
		expect(List.empty():Sum()).toBe(0)
	end)

	it("should let the error of a value that cannot be added through", function()
		expect(function()
			List.of({} :: any):Sum()
		end).toThrow()
	end)
end)

describe("List:Product()", function()
	it("should multiply the elements", function()
		expect(List.of(2, 3, 4):Product()).toBe(24)
		expect(List.of(2, 0):Product()).toBe(0)
		expect(List.empty():Product()).toBe(1)
	end)

	it("should let the error of a value that cannot be multiplied through", function()
		expect(function()
			List.of({} :: any):Product()
		end).toThrow()
	end)
end)

describe("List:Min(ordering)", function()
	local byLevel = Ordering.by(function(entry: any)
		return entry.level
	end)

	it("should return the smallest element", function()
		expect(List.of(3, 1, 2):Min()).toBe(1)
		expect(List.of("b", "a", "c"):Min()).toBe("a")
		expect(List.of(3, 1, 2):Min(Ordering.natural():Reverse())).toBe(3)
	end)

	it("should return the first of several smallest elements", function()
		local first = { level = 1 }
		local second = { level = 1 }

		expect(List.of({ level = 2 }, first, second):Min(byLevel)).toBe(first)
	end)

	it("should compare the smallest element so far with each next one, in that order", function()
		local compared: { any } = {}
		local recording = Ordering.new(function(a: number, b: number): number
			table.insert(compared, { a, b })
			return a - b
		end)

		expect(List.of(3, 1, 2):Min(recording)).toBe(1)
		expect(compared).toEqual({ { 3, 1 }, { 1, 2 } })
	end)

	it("should treat a compare result of NaN as a tie", function()
		local byKey = Ordering.new(function(a: any, b: any): number
			return a.key - b.key
		end)
		local first = { key = math.huge }
		local second = { key = math.huge }

		expect(List.of(first, second):Min(byKey)).toBe(first)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Min()
		end).toThrow("[List.Min] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			List.empty():Min(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("List:Max(ordering)", function()
	local byLevel = Ordering.by(function(entry: any)
		return entry.level
	end)

	it("should return the largest element", function()
		expect(List.of(1, 3, 2):Max()).toBe(3)
		expect(List.of(1, 3, 2):Max(Ordering.natural():Reverse())).toBe(1)
	end)

	it("should return the first of several largest elements", function()
		local first = { level = 2 }
		local second = { level = 2 }

		expect(List.of(first, { level = 1 }, second):Max(byLevel)).toBe(first)
	end)

	it("should compare the largest element so far with each next one, in that order", function()
		local compared: { any } = {}
		local recording = Ordering.new(function(a: number, b: number): number
			table.insert(compared, { a, b })
			return a - b
		end)

		expect(List.of(1, 3, 2):Max(recording)).toBe(3)
		expect(compared).toEqual({ { 1, 3 }, { 3, 2 } })
	end)

	it("should treat a compare result of NaN as a tie", function()
		local byKey = Ordering.new(function(a: any, b: any): number
			return a.key - b.key
		end)
		local first = { key = math.huge }
		local second = { key = math.huge }

		expect(List.of(first, second):Max(byKey)).toBe(first)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():Max()
		end).toThrow("[List.Max] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			List.empty():Max(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("List:MinBy(f, ordering)", function()
	local function length(word: string): number
		return #word
	end

	it("should return the element with the smallest key", function()
		expect(List.of("pear", "fig", "apple"):MinBy(length)).toBe("fig")
		expect(List.of("pear", "fig", "apple"):MinBy(length, Ordering.natural():Reverse())).toBe("apple")
	end)

	it("should return the first of several elements with the smallest key", function()
		expect(List.of("ab", "cd", "ef"):MinBy(length)).toBe("ab")
	end)

	it("should compare the key of each next element with the smallest key so far, in that order", function()
		local compared: { any } = {}
		local recording = Ordering.new(function(a: number, b: number): number
			table.insert(compared, { a, b })
			return a - b
		end)

		expect(List.of(3, 1, 2):MinBy(double, recording)).toBe(1)
		expect(compared).toEqual({ { 2, 6 }, { 4, 2 } })
	end)

	it("should call f once for each element", function()
		local calls = 0
		List.of(3, 1, 2):MinBy(function(value: number)
			calls += 1
			return value
		end)

		expect(calls).toBe(3)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():MinBy(length)
		end).toThrow("[List.MinBy] - empty collection")
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			List.empty():MinBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():MinBy(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			List.empty():MinBy(5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:MaxBy(f, ordering)", function()
	local function length(word: string): number
		return #word
	end

	it("should return the element with the largest key", function()
		expect(List.of("pear", "fig", "apple"):MaxBy(length)).toBe("apple")
		expect(List.of("pear", "fig", "apple"):MaxBy(length, Ordering.natural():Reverse())).toBe("fig")
	end)

	it("should return the first of several elements with the largest key", function()
		expect(List.of("ab", "cd", "e"):MaxBy(length)).toBe("ab")
	end)

	it("should compare the key of each next element with the largest key so far, in that order", function()
		local compared: { any } = {}
		local recording = Ordering.new(function(a: number, b: number): number
			table.insert(compared, { a, b })
			return a - b
		end)

		expect(List.of(1, 3, 2):MaxBy(double, recording)).toBe(3)
		expect(compared).toEqual({ { 6, 2 }, { 4, 6 } })
	end)

	it("should call f once for each element", function()
		local calls = 0
		List.of(3, 1, 2):MaxBy(function(value: number)
			calls += 1
			return value
		end)

		expect(calls).toBe(3)
	end)

	it("should error for the empty list", function()
		expect(function()
			List.empty():MaxBy(length)
		end).toThrow("[List.MaxBy] - empty collection")
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			List.empty():MaxBy(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():MaxBy(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			List.empty():MaxBy(5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:MinOption(ordering)", function()
	it("should return the smallest element in a Some, or None for the empty list", function()
		expect(List.of(3, 1, 2):MinOption() == (Option.some(1) :: any)).toBe(true)
		expect(List.of(3, 1, 2):MinOption(Ordering.natural():Reverse()) == (Option.some(3) :: any)).toBe(true)
		expect(List.empty():MinOption():IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			List.empty():MinOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("List:MaxOption(ordering)", function()
	it("should return the largest element in a Some, or None for the empty list", function()
		expect(List.of(3, 1, 2):MaxOption() == (Option.some(3) :: any)).toBe(true)
		expect(List.of(3, 1, 2):MaxOption(Ordering.natural():Reverse()) == (Option.some(1) :: any)).toBe(true)
		expect(List.empty():MaxOption():IsEmpty()).toBe(true)
	end)

	it("should reject an ordering that is not an Ordering", function()
		expect(function()
			List.empty():MaxOption(5 :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("List:MinByOption(f, ordering)", function()
	local function length(word: string): number
		return #word
	end

	it("should return the element with the smallest key in a Some, or None for the empty list", function()
		expect(List.of("pear", "fig", "kiwi"):MinByOption(length) == (Option.some("fig") :: any)).toBe(true)
		expect(List.of("pear", "fig"):MinByOption(length, Ordering.natural():Reverse()) == (Option.some("pear") :: any)).toBe(
			true
		)
		expect(List.empty():MinByOption(length):IsEmpty()).toBe(true)
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			List.empty():MinByOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():MinByOption(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			List.empty():MinByOption(5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:MaxByOption(f, ordering)", function()
	local function length(word: string): number
		return #word
	end

	it("should return the element with the largest key in a Some, or None for the empty list", function()
		expect(List.of("fig", "pear", "kiwi"):MaxByOption(length) == (Option.some("pear") :: any)).toBe(true)
		expect(List.of("pear", "fig"):MaxByOption(length, Ordering.natural():Reverse()) == (Option.some("fig") :: any)).toBe(
			true
		)
		expect(List.empty():MaxByOption(length):IsEmpty()).toBe(true)
	end)

	it("should reject a bad f or ordering", function()
		expect(function()
			List.empty():MaxByOption(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			List.empty():MaxByOption(length, 5 :: any)
		end).toThrow("Bad ordering")
		expect(function()
			List.empty():MaxByOption(5 :: any, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:ForEach(f)", function()
	it("should call f for every element, in order", function()
		local seen = {}
		List.of("a", "b", "c"):ForEach(function(value: string)
			table.insert(seen, value)
			return nil
		end)

		expect(seen).toEqual({ "a", "b", "c" })
	end)

	it("should not call f for the empty list", function()
		local calls = 0
		List.empty():ForEach(function()
			calls += 1
			return nil
		end)

		expect(calls).toBe(0)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			List.empty():ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("List:MkString(startOrSeparator, separator, finish)", function()
	local list = List.of(1, 2, 3)

	it("should join with nothing, or with a separator", function()
		expect(list:MkString()).toBe("123")
		expect(list:MkString(", ")).toBe("1, 2, 3")
		expect(List.empty():MkString(", ")).toBe("")
	end)

	it("should take a start, a separator and a finish", function()
		expect(list:MkString("[", ", ", "]")).toBe("[1, 2, 3]")
		expect(list:MkString("<", ", ")).toBe("<1, 2, 3")
		expect(list:MkString(nil, ", ", ">")).toBe("1, 2, 3>")
		expect(list:MkString("<", nil, ">")).toBe("<123>")
		expect(List.empty():MkString("[", ", ", "]")).toBe("[]")
	end)

	it("should show elements as Scala does", function()
		local mixed = List.of(Tuple.new(1, Tuple.new(2, 3)) :: any, List.of("a"), Option.some(1), Option.none())

		expect(mixed:MkString(" ")).toBe("(1, (2, 3)) List(a) Some(1) None")
	end)

	it("should reject arguments that are not strings", function()
		expect(function()
			list:MkString(5 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			list:MkString("", 5 :: any)
		end).toThrow("Bad separator")
		expect(function()
			list:MkString("", "", 5 :: any)
		end).toThrow("Bad finish")
		expect(function()
			list:MkString(5 :: any, 5 :: any, 5 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			list:MkString("", 5 :: any, 5 :: any)
		end).toThrow("Bad separator")
	end)
end)

describe("List:ToArray()", function()
	it("should return the elements in order", function()
		expect(List.of(1, 2, 3):ToArray()).toEqual({ 1, 2, 3 })
		expect(List.empty():ToArray()).toEqual({})
	end)

	it("should return a new array every time", function()
		local list = List.of(1, 2, 3)
		local array = list:ToArray()
		table.insert(array, 4)
		array[1] = 100

		expect(list:ToArray()).toEqual({ 1, 2, 3 })
		expect(rawequal(list:ToArray(), list:ToArray())).toBe(false)
		expect(table.isfrozen(list:ToArray())).toBe(false)
	end)
end)

describe("List:ToSet()", function()
	it("should return a set of the elements", function()
		local set = List.of(1, 2, 1, 3):ToSet()

		expect(HashSet.isHashSet(set)).toBe(true)
		expect(set:ToArray()).toEqual({ 1, 2, 3 })
		expect(List.empty():ToSet():IsEmpty()).toBe(true)
	end)

	it("should reject NaN, which a set cannot hold", function()
		expect(function()
			List.of(0 / 0):ToSet()
		end).toThrow("NaN cannot be an element")
	end)
end)

describe("List:ToMap()", function()
	it("should return a map of the pairs", function()
		local map = List.of(Tuple.new("a", 1), Tuple.new("b", 2)):ToMap()

		expect(HashMap.isHashMap(map)).toBe(true)
		expect(map:Keys()).toEqual({ "a", "b" })
		expect(map:Apply("b")).toBe(2)
		expect((List.empty() :: any):ToMap():IsEmpty()).toBe(true)
	end)

	it("should keep the first position and the last value of a repeated key", function()
		local map = List.of(Tuple.new("a", 1), Tuple.new("b", 2), Tuple.new("a", 3)):ToMap()

		expect(map:Keys()).toEqual({ "a", "b" })
		expect(map:Apply("a")).toBe(3)
	end)

	it("should reject an element that is not a tuple of two", function()
		expect(function()
			(List.of("a") :: any):ToMap()
		end).toThrow("[List.ToMap] - expected a Tuple of 2, got a")
		expect(function()
			(List.of(Tuple.new(1, 2), Tuple.new(1, 2, 3)) :: any):ToMap()
		end).toThrow("[List.ToMap] - expected a Tuple of 2, got (1, 2, 3)")
	end)

	it("should reject a nil key or value", function()
		expect(function()
			List.of(Tuple.new(nil, 1)):ToMap()
		end).toThrow("nil cannot be a key")
		expect(function()
			List.of(Tuple.new("a", nil)):ToMap()
		end).toThrow("nil cannot be a value")
	end)
end)

describe("List:To(factory)", function()
	it("should hand the list to the factory", function()
		local list = List.of(1, 2, 1)

		expect(list:To(HashSet):ToArray()).toEqual({ 1, 2 })
		expect(rawequal(list:To(List), list)).toBe(true)
		expect((List.of(Tuple.new("a", 1)) :: any):To(HashMap):Apply("a")).toBe(1)
	end)

	it("should return exactly one value", function()
		local twoResults = {
			from = function()
				return 1, 2
			end,
		}
		local noResult = {
			from = function() end,
		}

		expect(select("#", List.of(1):To(twoResults :: any))).toBe(1)
		expect(select("#", List.of(1):To(noResult :: any))).toBe(1)
	end)

	it("should reject a factory without a from function", function()
		expect(function()
			List.of(1):To(5 :: any)
		end).toThrow("Bad factory")
		expect(function()
			List.of(1):To({} :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("List equality", function()
	it("should be equal for equal elements in the same order", function()
		expect(List.of(1, 2, 3) == List.of(1, 2, 3)).toBe(true)
		expect(List.empty() == List.of()).toBe(true)
		expect(List.of(1, 2, 3) == List.of(1, 3, 2)).toBe(false)
		expect(List.of(1, 2) == List.of(1, 2, 3)).toBe(false)
		expect(List.of(1, 2, 3) == List.of(1, 2)).toBe(false)
		expect(List.of(1) == List.empty()).toBe(false)
	end)

	it("should compare elements by value", function()
		expect(List.of(Tuple.new(1, 2)) == List.of(Tuple.new(1, 2))).toBe(true)
		expect((List.of(List.of(1), List.empty()) :: any) == List.of(List.of(1), List.empty())).toBe(true)
		expect((List.of(List.of(1)) :: any) == List.of(List.of(2))).toBe(false)
		expect(List.of(Option.some(1)) == List.of(Option.some(1))).toBe(true)
	end)

	it("should not be equal to other values", function()
		local array = { 1, 2 }

		expect((List.of(1, 2) :: any) == array).toBe(false)
		expect((List.of(1) :: any) == Option.some(1)).toBe(false)
		expect((List.of(1, 2) :: any) == HashSet.of(1, 2)).toBe(false)
		expect((List.empty() :: any) == Option.none()).toBe(false)
	end)

	it("should be equal to itself, even when it holds NaN", function()
		local list = List.of(0 / 0)

		expect(list == list).toBe(true)
		expect(table.find({ list }, list)).toBe(1)
		expect(List.of(0 / 0) == List.of(0 / 0)).toBe(false)
	end)

	it("should treat a tail both lists share as equal without comparing it", function()
		local rest = List.of(0 / 0)
		local make, comparisons = counter(false)
		local shared = List.of(make(), make())

		expect(List.cons(1, rest) == List.cons(1, rest)).toBe(true)
		expect(List.cons(1, rest) == List.cons(2, rest)).toBe(false)
		expect(List.cons(1, shared) == List.cons(1, shared)).toBe(true)
		expect(rest:Prepended(1):Prepended(2) == rest:Prepended(1):Prepended(2)).toBe(true)
		expect(comparisons()).toBe(0)
	end)

	it("should compare each element once", function()
		local make, comparisons = counter(true)

		expect(List.of(make(), make()) == List.of(make(), make())).toBe(true)
		expect(comparisons()).toBe(2)
	end)

	it("should stop at the first element that differs", function()
		local make, comparisons = counter(false)

		expect(List.of(make(), make(), make()) == List.of(make(), make(), make())).toBe(false)
		expect(comparisons()).toBe(1)
	end)

	it("should compare nothing when the sizes differ", function()
		local make, comparisons = counter(true)

		expect(List.of(make()) == List.of(make(), make())).toBe(false)
		expect(comparisons()).toBe(0)
	end)

	it("should answer false when the metamethod is called with a value that is not a list", function()
		local class: any = List

		expect(class.__eq(List.of(1), 1)).toBe(false)
		expect(class.__eq(List.of(1), nil)).toBe(false)
		expect(class.__eq(List.of(1), { _head = 1, _tail = List.empty(), _size = 1 })).toBe(false)
		expect(class.__eq(List.empty(), { _size = 0 })).toBe(false)
		expect(class.__eq(List.of(1), Option.some(1))).toBe(false)
	end)
end)

describe("tostring(list)", function()
	it("should show the elements", function()
		expect(tostring(List.of(1, 2, 3))).toBe("List(1, 2, 3)")
		expect(tostring(List.empty())).toBe("List()")
		expect(tostring(List.of("a", "b"))).toBe("List(a, b)")
		expect(tostring(List.of(true, false))).toBe("List(true, false)")
	end)

	it("should show nested values as Scala does", function()
		expect(tostring(List.of(List.of(1, 2), List.empty()))).toBe("List(List(1, 2), List())")
		expect(tostring(List.of(Tuple.new(1, Tuple.new(2, 3))))).toBe("List((1, (2, 3)))")
		expect(tostring(List.of(Option.some(1), Option.none()))).toBe("List(Some(1), None)")
	end)
end)

describe("iterating a list", function()
	it("should yield the position and the value of every element, in order", function()
		local seen = {}
		for index, value in List.of("a", "b", "c") do
			table.insert(seen, { index, value })
		end

		expect(seen).toEqual({ { 1, "a" }, { 2, "b" }, { 3, "c" } } :: { { any } })
	end)

	it("should yield nothing for the empty list", function()
		local count = 0
		for _ in List.empty() do
			count += 1
		end

		expect(count).toBe(0)
	end)

	it("should give every loop its own position", function()
		local list = List.of(1, 2, 3)
		local combinations = 0
		for _, outer in list do
			for _, inner in list do
				if outer ~= inner then
					combinations += 1
				end
			end
		end

		expect(combinations).toBe(6)
	end)

	it("should stop when the loop breaks", function()
		local seen = {}
		for index, value in List.of(10, 20, 30) do
			table.insert(seen, value)
			if index == 2 then
				break
			end
		end

		expect(seen).toEqual({ 10, 20 })
	end)

	it("should yield false values", function()
		local seen = {}
		for _, value in List.of(false, true) do
			table.insert(seen, value)
		end

		expect(seen).toEqual({ false, true })
	end)
end)

describe("List of lists", function()
	it("should compare, show and search nested lists by their contents", function()
		local lists = List.of(List.of(1), List.of(2, 3))

		expect((lists :: any) == List.of(List.of(1), List.of(2, 3))).toBe(true)
		expect(tostring(lists)).toBe("List(List(1), List(2, 3))")
		expect(lists:Contains(List.of(2, 3))).toBe(true)
		expect(lists:IndexOf(List.of(2, 3))).toBe(2)
		expect(lists:Diff({ List.of(1) }):Size()).toBe(1)
		expect(lists:SameElements({ List.of(1), List.of(2, 3) })).toBe(true)
	end)

	it("should work as the elements of a set", function()
		local set = HashSet.of(List.of(1, 2), List.of(1, 2), List.of(2))

		expect(set:Size()).toBe(2)
		expect(set:Contains(List.of(1, 2))).toBe(true)
		expect(set:Contains(List.of(2, 1))).toBe(false)
		expect(List.of(List.of(1), List.of(1)):ToSet():Size()).toBe(1)
	end)

	it("should work as the keys of a map", function()
		local map = HashMap.of(List.of("a"), 1, List.of("b"), 2)

		expect(map:Apply(List.of("a"))).toBe(1)
		expect(map:Get(List.of("c")):IsEmpty()).toBe(true)
		expect(map:Updated(List.of("a"), 3):Size()).toBe(2)
		expect(map:Updated(List.of("a"), 3):Apply(List.of("a"))).toBe(3)
	end)

	it("should group by list keys", function()
		local groups = List.of(1, 2, 3, 4):GroupBy(function(value: number)
			return List.of(value % 2)
		end)

		expect(groups:Size()).toBe(2)
		expect(groups:Apply(List.of(1)):ToArray()).toEqual({ 1, 3 })
	end)
end)

describe("List with 100,000 elements", function()
	local size = 100000
	local total = size * (size - 1) / 2
	local long = List.range(0, size)
	local copy = List.range(0, size)

	it("should build a range", function()
		expect(long:Size()).toBe(size)
		expect(long:Head()).toBe(0)
		expect(long:Last()).toBe(size - 1)
	end)

	it("should map", function()
		expect(long:Map(double):Last()).toBe(2 * (size - 1))
	end)

	it("should filter", function()
		expect(long:Filter(isEven):Size()).toBe(size / 2)
	end)

	it("should reverse", function()
		expect(long:Reverse():Head()).toBe(size - 1)
	end)

	it("should fold from either end", function()
		expect(long:FoldLeft(0, add)).toBe(total)
		expect(long:FoldRight(0, add)).toBe(total)
	end)

	it("should compare with ==", function()
		expect(long == copy).toBe(true)
	end)

	it("should show every element with tostring", function()
		local text = tostring(long)

		expect(string.sub(text, 1, 13)).toBe("List(0, 1, 2,")
		expect(string.sub(text, -8)).toBe(", 99999)")
	end)

	it("should yield every element to a generic for", function()
		local count, sum = 0, 0
		local positionsMatch = true
		for index, value in long do
			count += 1
			sum += value
			positionsMatch = positionsMatch and index == value + 1
		end

		expect(count).toBe(size)
		expect(sum).toBe(total)
		expect(positionsMatch).toBe(true)
	end)

	it("should answer queries near the start without walking the whole list", function()
		local isOne = function(value: number): boolean
			return value == 1
		end

		local answersMatch = true
		for _ = 1, 1000 do
			answersMatch = answersMatch
				and long:Apply(2) == 1
				and long:Contains(1)
				and long:IndexOf(1) == 2
				and long:Exists(isOne)
				and long:Find(isOne):NonEmpty()
				and not long:ForAll(isOne)
				and not long:SameElements({ 0 })
				and rawequal(long:Prepended(-1):Tail(), long)
		end

		expect(answersMatch).toBe(true)
	end)
end)

describe("List with 30,000 elements", function()
	local size = 30000
	local total = size * (size - 1) / 2
	local long = List.range(0, size)

	it("should append and concatenate", function()
		expect(long:Appended(-1):Last()).toBe(-1)
		expect(long:Concat(long):Size()).toBe(2 * size)
		expect(long:PrependedAll(long:ToArray()):Size()).toBe(2 * size)
	end)

	it("should sort and read an array", function()
		expect(long:Sorted() == long).toBe(true)
		expect(List.from(long:ToArray()) == long).toBe(true)
	end)

	it("should take and drop from the end", function()
		expect(long:Take(size - 1):Last()).toBe(size - 2)
		expect(long:DropRight(1):Size()).toBe(size - 1)
		expect(long:Init():Size()).toBe(size - 1)
	end)

	it("should update, patch and split near the end", function()
		local first, rest = long:SplitAt(size - 1)

		expect(long:Updated(size, -1):Last()).toBe(-1)
		expect(long:Patch(size, { -1 }, 1):Last()).toBe(-1)
		expect(first:Size()).toBe(size - 1)
		expect(rest:Size()).toBe(1)
	end)

	it("should zip", function()
		expect(long:Zip(long):Size()).toBe(size)
		expect((long:ZipWithIndex():Last() :: any) == Tuple.new(size - 1, size)).toBe(true)
	end)

	it("should group, slide and list the endings", function()
		expect(long:Grouped(1000):Size()).toBe(30)
		expect(long:Sliding(2):Size()).toBe(size - 1)
		expect(long:Tails():Size()).toBe(size + 1)
	end)

	it("should flat map and remove duplicates", function()
		expect(long:FlatMap(function(value: number)
			return { value }
		end):Size()).toBe(size)
		expect(long:Distinct():Size()).toBe(size)
	end)

	it("should scan from either end", function()
		expect(long:ScanLeft(0, add):Last()).toBe(total)
		expect(long:ScanRight(0, add):Head()).toBe(total)
	end)
end)

describe("List in a For comprehension", function()
	it("should give the same result as the FlatMap, WithFilter and Map calls it stands for", function()
		local xs = List.of(1, 2, 3)
		local ys = List.of(2, 3)

		local comprehension = For.new()
			:Bind(xs)
			:Bind(ys)
			:If(function(x: number, y: number)
				return x < y
			end)
			:Let(function(x: number, y: number)
				return x + y
			end)
			:Yield(function(x: number, y: number, sum: number)
				return Tuple.new(x, y, sum)
			end)

		local byHand = xs:FlatMap(function(x: number)
			return ys:WithFilter(function(y: number)
				return x < y
			end)
				:Map(function(y: number)
					return Tuple.new(y, x + y)
				end)
				:Map(function(pair: any)
					return Tuple.new(x, pair[1], pair[2])
				end)
		end)

		expect(List.isList(comprehension)).toBe(true)
		expect(comprehension == byHand).toBe(true)
		expect(tostring(comprehension)).toBe("List((1, 2, 3), (1, 3, 4), (2, 3, 5))")
	end)

	it("should return a list when a later generator is an Option", function()
		local halves = For.new()
			:Bind(List.of(1, 2, 3, 4))
			:Bind(function(x: number)
				return Option.when(x % 2 == 0, function()
					return x / 2
				end)
			end)
			:Yield(function(x: number, half: number)
				return Tuple.new(x, half)
			end)

		expect(List.isList(halves)).toBe(true)
		expect(tostring(halves)).toBe("List((2, 1), (4, 2))")
	end)

	it("should run for its side effects without a yield", function()
		local seen = {}
		For.new():Bind(List.of(1, 2)):Bind(List.of("a", "b")):ForEach(function(x: number, y: string)
			table.insert(seen, tostring(x) .. y)
			return nil
		end)

		expect(seen).toEqual({ "1a", "1b", "2a", "2b" })
	end)
end)
