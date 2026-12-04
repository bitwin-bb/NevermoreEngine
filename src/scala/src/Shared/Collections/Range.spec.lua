--!strict
--[[
	@class Range.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local For = require("For")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local IArray = require("IArray")
local Jest = require("Jest")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local Range = require("Range")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local NAN = 0 / 0
local BILLION = 1e9

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function double(value: number): number
	return value * 2
end

local function add(a: number, b: number): number
	return a + b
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

local function isWhole(value: number): boolean
	return value % 1 == 0
end

local function naive(start: number, stop: number, step: number, inclusive: boolean): { number }
	local result = {}
	local value = start
	while true do
		local before = if step > 0 then value < stop else value > stop
		if not (before or (inclusive and value == stop)) then
			break
		end

		table.insert(result, value)
		value += step
	end

	return result
end

local function sameArray(first: { any }, second: { any }): boolean
	if #first ~= #second then
		return false
	end

	for index = 1, #first do
		if first[index] ~= second[index] then
			return false
		end
	end

	return true
end

type Case = {
	range: Range.Range,
	elements: { number },
}

local function window(low: number, high: number, steps: { number }): { Case }
	local cases: { Case } = {}
	for start = low, high do
		for stop = low, high do
			for _, step in ipairs(steps) do
				table.insert(cases, {
					range = Range.inclusive(start, stop, step),
					elements = naive(start, stop, step, true),
				})
				table.insert(cases, {
					range = Range.exclusive(start, stop, step),
					elements = naive(start, stop, step, false),
				})
			end
		end
	end

	return cases
end

local function keeps(result: any, expected: IArray.IArray<number>): boolean
	if not Range.isRange(result) then
		return false
	end

	if not (isWhole(result:Start()) and isWhole(result:End()) and isWhole(result:Step()) and result:Step() ~= 0) then
		return false
	end

	return result:Size() == expected:Size() and sameArray(result:ToArray(), expected:ToArray())
end

local WINDOW = window(-4, 4, { -3, -2, -1, 1, 2, 3 })
local SMALL_WINDOW = window(-3, 3, { -2, -1, 1, 3 })

local half = PartialFunction.new(isEven, function(value: number)
	return value / 2
end)

describe("Range.inclusive(start, stop, step)", function()
	it("should count from start to stop, both included", function()
		expect(Range.inclusive(1, 5):ToArray()).toEqual({ 1, 2, 3, 4, 5 })
		expect(Range.inclusive(-2, 1):ToArray()).toEqual({ -2, -1, 0, 1 })
	end)

	it("should take a step, and stop at the last element before the bound", function()
		expect(Range.inclusive(1, 9, 2):ToArray()).toEqual({ 1, 3, 5, 7, 9 })
		expect(Range.inclusive(1, 10, 4):ToArray()).toEqual({ 1, 5, 9 })
	end)

	it("should count down with a negative step", function()
		expect(Range.inclusive(5, 1, -1):ToArray()).toEqual({ 5, 4, 3, 2, 1 })
		expect(Range.inclusive(10, 1, -4):ToArray()).toEqual({ 10, 6, 2 })
	end)

	it("should hold one element when start is stop", function()
		expect(Range.inclusive(3, 3):ToArray()).toEqual({ 3 })
		expect(Range.inclusive(3, 3, -2):ToArray()).toEqual({ 3 })
	end)

	it("should be empty when the step goes away from the bound", function()
		expect(Range.inclusive(5, 1):IsEmpty()).toBe(true)
		expect(Range.inclusive(1, 5, -1):IsEmpty()).toBe(true)
	end)

	it("should keep the bounds and the step as they are given", function()
		local range = Range.inclusive(1, 10, 4)

		expect(range:Start()).toBe(1)
		expect(range:End()).toBe(10)
		expect(range:Step()).toBe(4)
		expect(range:IsInclusive()).toBe(true)
	end)

	it("should turn -0 into 0", function()
		local range = Range.inclusive(-0, -0, 1)

		expect(range:Start()).toBe(0)
		expect(range:End()).toBe(0)
		expect(tostring(range)).toBe("Range 0 to 0")
	end)

	it("should be immutable", function()
		local range: any = Range.inclusive(1, 3)

		expect(table.isfrozen(range)).toBe(true)
		expect(function()
			range._start = 5
		end).toThrow()
	end)

	it("should reject a start or stop that is not a whole number", function()
		for _, bad in { 1.5, NAN, math.huge, -math.huge } do
			expect(function()
				Range.inclusive(bad, 5)
			end).toThrow("Bad start")
			expect(function()
				Range.inclusive(1, bad)
			end).toThrow("Bad stop")
		end
		expect(function()
			Range.inclusive("1" :: any, 5)
		end).toThrow("Bad start")
		expect(function()
			Range.inclusive(nil :: any, 5)
		end).toThrow("Bad start")
		expect(function()
			Range.inclusive(1, nil :: any)
		end).toThrow("Bad stop")
	end)

	it("should reject a step that is 0 or not a whole number", function()
		for _, bad in { 0, -0, 0.5, NAN, math.huge, -math.huge } do
			expect(function()
				Range.inclusive(1, 5, bad)
			end).toThrow("Bad step")
		end
		expect(function()
			Range.inclusive(1, 5, "1" :: any)
		end).toThrow("Bad step")
	end)
end)

describe("Range.exclusive(start, stop, step)", function()
	it("should count from start up to stop, leaving stop out", function()
		expect(Range.exclusive(1, 5):ToArray()).toEqual({ 1, 2, 3, 4 })
		expect(Range.exclusive(-2, 1):ToArray()).toEqual({ -2, -1, 0 })
	end)

	it("should take a step", function()
		expect(Range.exclusive(1, 10, 3):ToArray()).toEqual({ 1, 4, 7 })
		expect(Range.exclusive(1, 11, 3):ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(Range.exclusive(0, 10, 5):ToArray()).toEqual({ 0, 5 })
	end)

	it("should count down with a negative step", function()
		expect(Range.exclusive(3, 0, -1):ToArray()).toEqual({ 3, 2, 1 })
		expect(Range.exclusive(10, 1, -3):ToArray()).toEqual({ 10, 7, 4 })
	end)

	it("should hold one element when stop is one step away or less", function()
		expect(Range.exclusive(3, 4):ToArray()).toEqual({ 3 })
		expect(Range.exclusive(3, 5, 5):ToArray()).toEqual({ 3 })
		expect(Range.exclusive(3, 2, -1):ToArray()).toEqual({ 3 })
	end)

	it("should be empty when start is stop or the step goes away from the bound", function()
		expect(Range.exclusive(3, 3):IsEmpty()).toBe(true)
		expect(Range.exclusive(3, 3, -1):IsEmpty()).toBe(true)
		expect(Range.exclusive(5, 1):IsEmpty()).toBe(true)
		expect(Range.exclusive(1, 5, -1):IsEmpty()).toBe(true)
	end)

	it("should keep the bounds and the step as they are given", function()
		local range = Range.exclusive(1, 10, 3)

		expect(range:Start()).toBe(1)
		expect(range:End()).toBe(10)
		expect(range:Step()).toBe(3)
		expect(range:IsInclusive()).toBe(false)
	end)

	it("should reject numbers that are not whole and a step of 0", function()
		expect(function()
			Range.exclusive(0.5, 5)
		end).toThrow("Bad start")
		expect(function()
			Range.exclusive(1, math.huge)
		end).toThrow("Bad stop")
		expect(function()
			Range.exclusive(1, 5, 0)
		end).toThrow("Bad step")
		expect(function()
			Range.exclusive(1, 5, NAN)
		end).toThrow("Bad step")
	end)
end)

describe("Range.isRange(value)", function()
	it("should accept ranges of both kinds", function()
		expect(Range.isRange(Range.inclusive(1, 3))).toBe(true)
		expect(Range.isRange(Range.exclusive(1, 1))).toBe(true)
	end)

	it("should reject other values", function()
		expect(Range.isRange(nil)).toBe(false)
		expect(Range.isRange({ 1, 2, 3 })).toBe(false)
		expect(Range.isRange(IArray.of(1, 2, 3))).toBe(false)
		expect(Range.isRange({ _start = 1, _end = 3, _step = 1, _inclusive = true })).toBe(false)
	end)
end)

describe("Range.ClassName", function()
	it("should name the class", function()
		expect(Range.ClassName).toBe("Range")
		expect((Range.inclusive(1, 3) :: any).ClassName).toBe("Range")
		expect((Range.exclusive(1, 1) :: any).ClassName).toBe("Range")
	end)
end)

describe("Range:Start()", function()
	it("should return the start, also of an empty range", function()
		expect(Range.inclusive(-3, 3):Start()).toBe(-3)
		expect(Range.exclusive(7, 7):Start()).toBe(7)
	end)
end)

describe("Range:End()", function()
	it("should return the bound as it was given, also when it is not an element", function()
		expect(Range.inclusive(1, 10):End()).toBe(10)
		expect(Range.exclusive(1, 10):End()).toBe(10)
		expect(Range.inclusive(1, 10, 4):End()).toBe(10)
		expect(Range.inclusive(5, 1):End()).toBe(1)
	end)
end)

describe("Range:Step()", function()
	it("should return the step, 1 by default", function()
		expect(Range.inclusive(1, 10):Step()).toBe(1)
		expect(Range.inclusive(10, 1, -3):Step()).toBe(-3)
		expect(Range.exclusive(4, 4, -2):Step()).toBe(-2)
	end)
end)

describe("Range:IsInclusive()", function()
	it("should tell the two kinds apart", function()
		expect(Range.inclusive(1, 3):IsInclusive()).toBe(true)
		expect(Range.exclusive(1, 3):IsInclusive()).toBe(false)
		expect(Range.inclusive(5, 1):IsInclusive()).toBe(true)
		expect(Range.exclusive(1, 1):IsInclusive()).toBe(false)
	end)
end)

describe("Range:By(step)", function()
	it("should keep the bounds and the kind and change the step", function()
		local inclusive = Range.inclusive(1, 10):By(3)
		local exclusive = Range.exclusive(1, 10):By(3)

		expect(inclusive:ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(inclusive:IsInclusive()).toBe(true)
		expect(exclusive:ToArray()).toEqual({ 1, 4, 7 })
		expect(exclusive:IsInclusive()).toBe(false)
		expect(exclusive:End()).toBe(10)
	end)

	it("should leave the original unchanged", function()
		local range = Range.inclusive(1, 5)
		range:By(2)

		expect(range:ToArray()).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("should make an empty range when the new step goes away from the bound", function()
		expect(Range.inclusive(1, 5):By(-1):IsEmpty()).toBe(true)
		expect(Range.inclusive(5, 1, -1):By(1):IsEmpty()).toBe(true)
	end)

	it("should fill an empty range when the new step goes towards the bound", function()
		expect(Range.inclusive(5, 1):By(-2):ToArray()).toEqual({ 5, 3, 1 })
		expect(Range.exclusive(5, 1):By(-2):ToArray()).toEqual({ 5, 3 })
	end)

	it("should reject a step that is 0 or not a whole number", function()
		for _, bad in { 0, 1.5, NAN, math.huge } do
			expect(function()
				Range.inclusive(1, 5):By(bad)
			end).toThrow("Bad step")
		end
		expect(function()
			Range.inclusive(1, 5):By(nil :: any)
		end).toThrow("Bad step")
	end)
end)

describe("Range:Size()", function()
	it("should count the elements of both kinds, in both directions", function()
		expect(Range.inclusive(1, 10):Size()).toBe(10)
		expect(Range.exclusive(1, 10):Size()).toBe(9)
		expect(Range.inclusive(10, 1, -1):Size()).toBe(10)
		expect(Range.exclusive(10, 1, -1):Size()).toBe(9)
	end)

	it("should count a step that does not land on the bound", function()
		expect(Range.inclusive(1, 10, 4):Size()).toBe(3)
		expect(Range.exclusive(1, 10, 3):Size()).toBe(3)
		expect(Range.exclusive(1, 11, 3):Size()).toBe(4)
		expect(Range.inclusive(10, 1, -4):Size()).toBe(3)
	end)

	it("should be 0 for an empty range and 1 for one element", function()
		expect(Range.exclusive(1, 1):Size()).toBe(0)
		expect(Range.inclusive(5, 1):Size()).toBe(0)
		expect(Range.inclusive(1, 1):Size()).toBe(1)
		expect(Range.exclusive(1, 2, 7):Size()).toBe(1)
	end)

	it("should be what # gives", function()
		expect(#Range.inclusive(1, 10, 4)).toBe(3)
		expect(#Range.exclusive(1, 1)).toBe(0)
	end)
end)

describe("Range:Length()", function()
	it("should be the same as Size", function()
		expect(Range.inclusive(1, 10, 4):Length()).toBe(3)
		expect(Range.exclusive(1, 1):Length()).toBe(0)
	end)
end)

describe("Range:IsEmpty()", function()
	it("should be true only without elements", function()
		expect(Range.exclusive(1, 1):IsEmpty()).toBe(true)
		expect(Range.inclusive(2, 1):IsEmpty()).toBe(true)
		expect(Range.inclusive(1, 1):IsEmpty()).toBe(false)
	end)
end)

describe("Range:NonEmpty()", function()
	it("should be true only with elements", function()
		expect(Range.exclusive(1, 1):NonEmpty()).toBe(false)
		expect(Range.inclusive(1, 1):NonEmpty()).toBe(true)
	end)
end)

describe("Range:Apply(index)", function()
	local range = Range.inclusive(10, 1, -4)

	it("should return the element at every position", function()
		expect(range:Apply(1)).toBe(10)
		expect(range:Apply(2)).toBe(6)
		expect(range:Apply(3)).toBe(2)
	end)

	it("should reject a position below 1 or above the size", function()
		expect(function()
			range:Apply(0)
		end).toThrow("[Range.Apply] - index out of bounds: 0")
		expect(function()
			range:Apply(-1)
		end).toThrow("[Range.Apply] - index out of bounds: -1")
		expect(function()
			range:Apply(4)
		end).toThrow("[Range.Apply] - index out of bounds: 4")
		expect(function()
			Range.exclusive(1, 1):Apply(1)
		end).toThrow("[Range.Apply] - index out of bounds: 1")
	end)

	it("should reject a fraction, NaN and infinities", function()
		expect(function()
			range:Apply(1.5)
		end).toThrow("[Range.Apply] - index out of bounds: 1.5")
		expect(function()
			range:Apply(NAN)
		end).toThrow("[Range.Apply] - index out of bounds")
		expect(function()
			range:Apply(math.huge)
		end).toThrow("[Range.Apply] - index out of bounds")
		expect(function()
			range:Apply(-math.huge)
		end).toThrow("[Range.Apply] - index out of bounds")
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			range:Apply("1" :: any)
		end).toThrow("Bad index")
		expect(function()
			range:Apply(nil :: any)
		end).toThrow("Bad index")
	end)
end)

describe("Range:Lift(index)", function()
	local range = Range.exclusive(0, 10, 5)

	it("should return a Some of the element at a position", function()
		expect(isSome(range:Lift(1), 0)).toBe(true)
		expect(isSome(range:Lift(2), 5)).toBe(true)
	end)

	it("should return None for a number that is not a position", function()
		for _, index in { 0, 3, 1.5, NAN, math.huge, -math.huge } do
			expect(range:Lift(index):IsEmpty()).toBe(true)
		end
		expect(Range.exclusive(1, 1):Lift(1):IsEmpty()).toBe(true)
	end)

	it("should reject an index that is not a number", function()
		expect(function()
			range:Lift("1" :: any)
		end).toThrow("Bad index")
	end)
end)

describe("Range:Head()", function()
	it("should return the first element", function()
		expect(Range.inclusive(5, 9):Head()).toBe(5)
		expect(Range.exclusive(5, 0, -2):Head()).toBe(5)
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.exclusive(5, 5):Head()
		end).toThrow("[Range.Head] - head of empty Range")
		expect(function()
			Range.inclusive(5, 1):Head()
		end).toThrow("[Range.Head] - head of empty Range")
	end)
end)

describe("Range:HeadOption()", function()
	it("should return a Some of the first element, or None when empty", function()
		expect(isSome(Range.inclusive(5, 9):HeadOption(), 5)).toBe(true)
		expect(Range.exclusive(5, 5):HeadOption():IsEmpty()).toBe(true)
	end)
end)

describe("Range:Last()", function()
	it("should return the last element, which is not always the bound", function()
		expect(Range.inclusive(1, 10):Last()).toBe(10)
		expect(Range.exclusive(1, 10):Last()).toBe(9)
		expect(Range.inclusive(1, 10, 4):Last()).toBe(9)
		expect(Range.exclusive(1, 10, 3):Last()).toBe(7)
		expect(Range.inclusive(10, 1, -4):Last()).toBe(2)
		expect(Range.exclusive(10, 1, -3):Last()).toBe(4)
		expect(Range.inclusive(4, 4):Last()).toBe(4)
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.exclusive(5, 5):Last()
		end).toThrow("[Range.Last] - last of empty Range")
	end)
end)

describe("Range:LastOption()", function()
	it("should return a Some of the last element, or None when empty", function()
		expect(isSome(Range.inclusive(1, 10, 4):LastOption(), 9)).toBe(true)
		expect(Range.inclusive(5, 1):LastOption():IsEmpty()).toBe(true)
	end)
end)

describe("Range:Contains(value)", function()
	local range = Range.inclusive(1, 10, 3)

	it("should find every element", function()
		for _, value in { 1, 4, 7, 10 } do
			expect(range:Contains(value)).toBe(true)
		end
	end)

	it("should not find a number between the steps or outside the bounds", function()
		for _, value in { 0, 2, 3, 5, 9, 11, 13, -2 } do
			expect(range:Contains(value)).toBe(false)
		end
	end)

	it("should leave out the bound of an exclusive range and follow a negative step", function()
		expect(Range.exclusive(1, 10, 3):Contains(10)).toBe(false)
		expect(Range.exclusive(1, 10, 3):Contains(7)).toBe(true)
		expect(Range.inclusive(10, 1, -3):Contains(1)).toBe(true)
		expect(Range.inclusive(10, 1, -3):Contains(4)).toBe(true)
		expect(Range.inclusive(10, 1, -3):Contains(5)).toBe(false)
		expect(Range.inclusive(10, 1, -3):Contains(13)).toBe(false)
		expect(Range.inclusive(10, 1, -3):Contains(-2)).toBe(false)
	end)

	it("should find nothing in an empty range", function()
		expect(Range.exclusive(1, 1):Contains(1)).toBe(false)
		expect(Range.inclusive(5, 1):Contains(3)).toBe(false)
	end)

	it("should be false for a value that is not a whole number", function()
		expect(range:Contains(4.5)).toBe(false)
		expect(range:Contains(NAN)).toBe(false)
		expect(range:Contains(math.huge)).toBe(false)
		expect(Range.inclusive(10, 1, -3):Contains(-math.huge)).toBe(false)
		expect(range:Contains(nil :: any)).toBe(false)
		expect(range:Contains("4" :: any)).toBe(false)
	end)
end)

describe("Range:IndexOf(value, from)", function()
	it("should return the position of an element", function()
		local range = Range.inclusive(0, 100, 2)

		expect(range:IndexOf(0)).toBe(1)
		expect(range:IndexOf(6)).toBe(4)
		expect(range:IndexOf(100)).toBe(51)
		expect(Range.inclusive(10, 1, -3):IndexOf(4)).toBe(3)
	end)

	it("should return nil for a value that is not an element", function()
		local range = Range.exclusive(0, 10, 2)

		expect(range:IndexOf(10)).toBeNil()
		expect(range:IndexOf(3)).toBeNil()
		expect(range:IndexOf(-2)).toBeNil()
		expect(range:IndexOf(NAN)).toBeNil()
		expect(range:IndexOf(math.huge)).toBeNil()
		expect(range:IndexOf(4.5)).toBeNil()
		expect(range:IndexOf(nil :: any)).toBeNil()
		expect(Range.exclusive(1, 1):IndexOf(1)).toBeNil()
	end)

	it("should start the search at position from", function()
		local range = Range.inclusive(1, 10)

		expect(range:IndexOf(3, 3)).toBe(3)
		expect(range:IndexOf(3, 4)).toBeNil()
		expect(range:IndexOf(3, 3.9)).toBe(3)
		expect(range:IndexOf(3, 0)).toBe(3)
		expect(range:IndexOf(3, -5)).toBe(3)
		expect(range:IndexOf(10, 11)).toBeNil()
		expect(range:IndexOf(3, -math.huge)).toBe(3)
		expect(range:IndexOf(3, math.huge)).toBeNil()
	end)

	it("should find what IArray finds for every from", function()
		local range = Range.inclusive(10, 1, -3)
		local elements = IArray.from(range:ToArray())

		for from = -1, 6 do
			for _, value in { 10, 7, 4, 1, 5 } do
				expect(range:IndexOf(value, from)).toBe(elements:IndexOf(value, from))
			end
		end
	end)

	it("should reject a from that is not a number", function()
		expect(function()
			Range.inclusive(1, 10):IndexOf(3, "2" :: any)
		end).toThrow("Bad from")
		expect(function()
			Range.inclusive(1, 10):IndexOf(3, NAN)
		end).toThrow("Bad from")
	end)
end)

describe("Range:Reverse()", function()
	it("should return a range of the elements backwards", function()
		local reversed = Range.inclusive(1, 10, 4):Reverse()

		expect(Range.isRange(reversed)).toBe(true)
		expect(reversed:ToArray()).toEqual({ 9, 5, 1 })
		expect(reversed:Step()).toBe(-4)
		expect(Range.exclusive(10, 1, -3):Reverse():ToArray()).toEqual({ 4, 7, 10 })
	end)

	it("should handle an empty range and one element", function()
		expect(Range.exclusive(1, 1):Reverse():IsEmpty()).toBe(true)
		expect(Range.inclusive(3, 3):Reverse():ToArray()).toEqual({ 3 })
	end)

	it("should give back the same elements when reversed twice", function()
		local range = Range.exclusive(1, 10, 3)

		expect(range:Reverse():Reverse() == range).toBe(true)
	end)

	it("should reverse every range in a window as a sequence does", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local expected = IArray.from(case.range:ToArray()):Reverse()
			if not keeps(case.range:Reverse(), expected) then
				table.insert(mismatches, tostring(case.range))
			end
		end

		expect(mismatches).toEqual({})
	end)
end)

describe("Range:Take(n)", function()
	local range = Range.inclusive(1, 10, 3)

	it("should take the first n elements as a range", function()
		local taken = range:Take(2)

		expect(Range.isRange(taken)).toBe(true)
		expect(taken:ToArray()).toEqual({ 1, 4 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(range:Take(0):IsEmpty()).toBe(true)
		expect(range:Take(-1):IsEmpty()).toBe(true)
		expect(range:Take(-math.huge):IsEmpty()).toBe(true)
		expect(range:Take(4):ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(range:Take(99):ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(range:Take(math.huge):ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(range:Take(2.9):ToArray()).toEqual({ 1, 4 })
		expect(Range.exclusive(1, 1):Take(3):IsEmpty()).toBe(true)
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local iarray = IArray.from(case.range:ToArray())
			for n = -2, iarray:Size() + 2 do
				if not keeps(case.range:Take(n), iarray:Take(n)) then
					table.insert(mismatches, string.format("%s Take(%d)", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should hold, with what Drop(n) keeps, every element in order", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			for n = -2, #case.elements + 2 do
				local joined = case.range:Take(n):ToArray()
				for _, value in case.range:Drop(n) do
					table.insert(joined, value)
				end

				if not sameArray(joined, case.elements) then
					table.insert(mismatches, string.format("%s %d", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should leave the range it was called on unchanged", function()
		range:Take(2)

		expect(range:ToArray()).toEqual({ 1, 4, 7, 10 })
		expect(tostring(range)).toBe("Range 1 to 10 by 3")
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			range:Take(NAN)
		end).toThrow("Bad n")
		expect(function()
			range:Take("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("Range:Drop(n)", function()
	local range = Range.exclusive(1, 10, 3)

	it("should drop the first n elements and keep the kind", function()
		local dropped = range:Drop(1)

		expect(Range.isRange(dropped)).toBe(true)
		expect(dropped:ToArray()).toEqual({ 4, 7 })
		expect(dropped:IsInclusive()).toBe(false)
	end)

	it("should clamp n and round a fraction down", function()
		expect(range:Drop(0):ToArray()).toEqual({ 1, 4, 7 })
		expect(range:Drop(-5):ToArray()).toEqual({ 1, 4, 7 })
		expect(range:Drop(-math.huge):ToArray()).toEqual({ 1, 4, 7 })
		expect(range:Drop(3):IsEmpty()).toBe(true)
		expect(range:Drop(math.huge):IsEmpty()).toBe(true)
		expect(range:Drop(1.9):ToArray()).toEqual({ 4, 7 })
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local iarray = IArray.from(case.range:ToArray())
			for n = -2, iarray:Size() + 2 do
				if not keeps(case.range:Drop(n), iarray:Drop(n)) then
					table.insert(mismatches, string.format("%s Drop(%d)", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			range:Drop(NAN)
		end).toThrow("Bad n")
		expect(function()
			range:Drop(nil :: any)
		end).toThrow("Bad n")
	end)
end)

describe("Range:TakeRight(n)", function()
	local range = Range.inclusive(10, 1, -3)

	it("should take the last n elements as a range", function()
		local taken = range:TakeRight(2)

		expect(Range.isRange(taken)).toBe(true)
		expect(taken:ToArray()).toEqual({ 4, 1 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(range:TakeRight(0):IsEmpty()).toBe(true)
		expect(range:TakeRight(-math.huge):IsEmpty()).toBe(true)
		expect(range:TakeRight(math.huge):ToArray()).toEqual({ 10, 7, 4, 1 })
		expect(range:TakeRight(1.5):ToArray()).toEqual({ 1 })
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local iarray = IArray.from(case.range:ToArray())
			for n = -2, iarray:Size() + 2 do
				if not keeps(case.range:TakeRight(n), iarray:TakeRight(n)) then
					table.insert(mismatches, string.format("%s TakeRight(%d)", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should hold, after what DropRight(n) keeps, every element in order", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			for n = -2, #case.elements + 2 do
				local joined = case.range:DropRight(n):ToArray()
				for _, value in case.range:TakeRight(n) do
					table.insert(joined, value)
				end

				if not sameArray(joined, case.elements) then
					table.insert(mismatches, string.format("%s %d", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			range:TakeRight(NAN)
		end).toThrow("Bad n")
		expect(function()
			range:TakeRight(nil :: any)
		end).toThrow("Bad n")
	end)
end)

describe("Range:DropRight(n)", function()
	local range = Range.inclusive(10, 1, -3)

	it("should drop the last n elements", function()
		local dropped = range:DropRight(1)

		expect(Range.isRange(dropped)).toBe(true)
		expect(dropped:ToArray()).toEqual({ 10, 7, 4 })
	end)

	it("should clamp n and round a fraction down", function()
		expect(range:DropRight(0):ToArray()).toEqual({ 10, 7, 4, 1 })
		expect(range:DropRight(-math.huge):ToArray()).toEqual({ 10, 7, 4, 1 })
		expect(range:DropRight(math.huge):IsEmpty()).toBe(true)
		expect(range:DropRight(2.5):ToArray()).toEqual({ 10, 7 })
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local iarray = IArray.from(case.range:ToArray())
			for n = -2, iarray:Size() + 2 do
				if not keeps(case.range:DropRight(n), iarray:DropRight(n)) then
					table.insert(mismatches, string.format("%s DropRight(%d)", tostring(case.range), n))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should reject an n that is NaN or not a number", function()
		expect(function()
			range:DropRight(NAN)
		end).toThrow("Bad n")
		expect(function()
			range:DropRight("1" :: any)
		end).toThrow("Bad n")
	end)
end)

describe("Range:Tail()", function()
	it("should return every element but the first, keeping the kind", function()
		local tail = Range.exclusive(1, 10, 3):Tail()

		expect(Range.isRange(tail)).toBe(true)
		expect(tail:ToArray()).toEqual({ 4, 7 })
		expect(tail:IsInclusive()).toBe(false)
		expect(Range.inclusive(5, 5):Tail():IsEmpty()).toBe(true)
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			if #case.elements > 0 and not keeps(case.range:Tail(), IArray.from(case.range:ToArray()):Tail()) then
				table.insert(mismatches, tostring(case.range))
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.exclusive(1, 1):Tail()
		end).toThrow("[Range.Tail] - tail of empty Range")
	end)
end)

describe("Range:Init()", function()
	it("should return every element but the last", function()
		local init = Range.inclusive(1, 10, 3):Init()

		expect(Range.isRange(init)).toBe(true)
		expect(init:ToArray()).toEqual({ 1, 4, 7 })
		expect(Range.inclusive(5, 5):Init():IsEmpty()).toBe(true)
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			if #case.elements > 0 and not keeps(case.range:Init(), IArray.from(case.range:ToArray()):Init()) then
				table.insert(mismatches, tostring(case.range))
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.inclusive(2, 1):Init()
		end).toThrow("[Range.Init] - init of empty Range")
	end)
end)

describe("Range:Slice(from, to)", function()
	local range = Range.inclusive(10, 100, 10)

	it("should include both ends", function()
		local slice = range:Slice(2, 4)

		expect(Range.isRange(slice)).toBe(true)
		expect(slice:ToArray()).toEqual({ 20, 30, 40 })
		expect(range:Slice(1, 1):ToArray()).toEqual({ 10 })
		expect(range:Slice(10, 10):ToArray()).toEqual({ 100 })
	end)

	it("should clamp and round down like a sequence", function()
		expect(range:Slice(0, 99):Size()).toBe(10)
		expect(range:Slice(-math.huge, math.huge):Size()).toBe(10)
		expect(range:Slice(9, math.huge):ToArray()).toEqual({ 90, 100 })
		expect(range:Slice(math.huge, 3):IsEmpty()).toBe(true)
		expect(range:Slice(math.huge, math.huge):IsEmpty()).toBe(true)
		expect(range:Slice(-math.huge, -math.huge):IsEmpty()).toBe(true)
		expect(range:Slice(4, 2):IsEmpty()).toBe(true)
		expect(range:Slice(1.9, 2.9):ToArray()).toEqual({ 10, 20 })
		expect(Range.exclusive(1, 1):Slice(1, 2):IsEmpty()).toBe(true)
	end)

	it("should return an empty range of whole numbers for a from past the end", function()
		for _, from in { 12, 1e300, math.huge } do
			local slice = range:Slice(from, 3)

			expect(keeps(slice, IArray.empty())).toBe(true)
			expect(tostring(slice)).toBe("empty Range 110 until 110 by 10")
		end
	end)

	it("should keep what a sequence keeps, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(SMALL_WINDOW) do
			local iarray = IArray.from(case.range:ToArray())
			local size = iarray:Size()
			for from = -1, size + 1 do
				for to = -1, size + 1 do
					if not keeps(case.range:Slice(from, to), iarray:Slice(from, to)) then
						table.insert(mismatches, string.format("%s Slice(%d, %d)", tostring(case.range), from, to))
					end
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should reject a from or to that is NaN or not a number", function()
		expect(function()
			range:Slice(NAN, 2)
		end).toThrow("Bad from")
		expect(function()
			range:Slice(1, NAN)
		end).toThrow("Bad to")
		expect(function()
			range:Slice(1, nil :: any)
		end).toThrow("Bad to")
	end)
end)

describe("Range:Map(f)", function()
	it("should return an IArray of the results, in order", function()
		local result = Range.inclusive(1, 4):Map(function(value: number)
			return value * value
		end)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 1, 4, 9, 16 })
		expect(Range.inclusive(3, 1, -1):Map(tostring):ToArray()).toEqual({ "3", "2", "1" })
	end)

	it("should call f once for each element, in order", function()
		local seen: { number } = {}
		Range.inclusive(10, 1, -4):Map(function(value: number)
			table.insert(seen, value)
			return value
		end)

		expect(seen).toEqual({ 10, 6, 2 })
	end)

	it("should return an empty IArray for an empty range", function()
		expect(Range.exclusive(1, 1):Map(double):IsEmpty()).toBe(true)
	end)

	it("should keep the elements for the identity, and map twice as it maps once with both", function()
		local range = Range.inclusive(9, 1, -2)
		local function increment(value: number): number
			return value + 1
		end

		expect(range:Map(function(value: number)
			return value
		end) == range:ToIArray()).toBe(true)
		expect(range:Map(double):Map(increment) == range:Map(function(value: number)
			return increment(double(value))
		end)).toBe(true)
	end)

	it("should reject a result of nil", function()
		expect(function()
			Range.inclusive(1, 2):Map(function(_value: number): any
				return nil
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Range.exclusive(1, 1):Map(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Range:FlatMap(f)", function()
	it("should join the iterables that f returns into an IArray", function()
		local result = Range.inclusive(1, 3):FlatMap(function(value: number)
			return Range.inclusive(1, value)
		end)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 1, 1, 2, 1, 2, 3 })
	end)

	it("should take any iterable from f", function()
		local result = Range.inclusive(1, 3):FlatMap(function(value: number): any
			if value == 1 then
				return { 1, 1 }
			elseif value == 2 then
				return Option.none()
			end

			return IArray.of(value)
		end)

		expect(result:ToArray()).toEqual({ 1, 1, 3 })
	end)

	it("should return an empty IArray for an empty range, without calling f", function()
		local calls = 0
		local result = Range.inclusive(3, 1):FlatMap(function(value: number)
			calls += 1
			return { value }
		end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should reject a result that is not iterable", function()
		expect(function()
			Range.inclusive(1, 2):FlatMap(function(value: number): any
				return value
			end)
		end).toThrow("expected an array or a collection")
	end)

	it("should reject a plain array with a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			Range.inclusive(1, 2):FlatMap(function(_value: number): any
				return holey
			end)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject an f that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Range.exclusive(1, 1):FlatMap(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Range:Filter(predicate)", function()
	it("should return an IArray of the elements that pass", function()
		local result = Range.inclusive(1, 10):Filter(isEven)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 2, 4, 6, 8, 10 })
		expect(Range.inclusive(1, 9, 2):Filter(isEven):IsEmpty()).toBe(true)
		expect(Range.exclusive(1, 1):Filter(isEven):IsEmpty()).toBe(true)
	end)

	it("should call the predicate once for each element, in order", function()
		local seen: { number } = {}
		Range.exclusive(9, 0, -3):Filter(function(value: number)
			table.insert(seen, value)
			return true
		end)

		expect(seen).toEqual({ 9, 6, 3 })
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Filter(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):Filter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:FilterNot(predicate)", function()
	it("should return an IArray of the elements that fail", function()
		local result = Range.inclusive(1, 6):FilterNot(isEven)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 1, 3, 5 })
		expect(Range.exclusive(1, 1):FilterNot(isEven):IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):FilterNot(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):FilterNot(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:WithFilter(predicate)", function()
	it("should behave like Filter", function()
		local result = Range.inclusive(1, 6):WithFilter(isEven)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 2, 4, 6 })
		expect(Range.exclusive(1, 1):WithFilter(isEven):IsEmpty()).toBe(true)
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):WithFilter(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):WithFilter(true :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:Collect(partialFunction)", function()
	it("should return an IArray of the results where the partial function is defined", function()
		local result = Range.inclusive(1, 6):Collect(half)

		expect(IArray.isIArray(result)).toBe(true)
		expect(result:ToArray()).toEqual({ 1, 2, 3 })
		expect(Range.inclusive(1, 9, 2):Collect(half):IsEmpty()).toBe(true)
		expect(Range.exclusive(1, 1):Collect(half):IsEmpty()).toBe(true)
	end)

	it("should reject a result of nil", function()
		local nothing = PartialFunction.new(isEven, function(_value: number): any
			return nil
		end)

		expect(function()
			Range.inclusive(1, 4):Collect(nothing)
		end).toThrow("nil cannot be an element")
	end)

	it("should reject a plain function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Collect(double :: any)
		end).toThrow("Bad partialFunction")
		expect(function()
			Range.exclusive(1, 1):Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)
end)

describe("Range:ForEach(f)", function()
	it("should call f with every element, in order", function()
		local seen: { number } = {}
		Range.exclusive(10, 1, -3):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 10, 7, 4 })
	end)

	it("should not call f for an empty range", function()
		local calls = 0
		Range.inclusive(5, 1):ForEach(function()
			calls += 1
		end)

		expect(calls).toBe(0)
	end)

	it("should return nothing, whatever f returns", function()
		expect(countResults(Range.inclusive(1, 2):ForEach(double :: any))).toBe(0)
	end)

	it("should reject an f that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Range.exclusive(1, 1):ForEach(5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Range:FoldLeft(zero, f)", function()
	it("should combine from the first element to the last", function()
		local function join(text: string, value: number): string
			return text .. tostring(value) .. " "
		end

		expect(Range.inclusive(1, 3):FoldLeft("", join)).toBe("1 2 3 ")
		expect(Range.inclusive(1, 10, 3):FoldLeft("", join)).toBe("1 4 7 10 ")
		expect(Range.exclusive(10, 0, -4):FoldLeft("", join)).toBe("10 6 2 ")
		expect(Range.inclusive(1, 3):FoldLeft(10, function(total: number, value: number)
			return total - value
		end)).toBe(4)
	end)

	it("should return zero for an empty range", function()
		expect(Range.exclusive(1, 1):FoldLeft(7, add)).toBe(7)
	end)

	it("should return exactly one value", function()
		local function both(total: number, value: number)
			return total + value, "extra"
		end

		expect(countResults(Range.inclusive(1, 3):FoldLeft(0, both :: any))).toBe(1)
		expect(countResults(Range.exclusive(1, 1):FoldLeft(0, both :: any))).toBe(1)
		expect(Range.inclusive(1, 3):FoldLeft(0, both :: any)).toBe(6)
	end)

	it("should reject an f that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Range.exclusive(1, 1):FoldLeft(0, 5 :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Range:Sum()", function()
	it("should add the elements", function()
		expect(Range.inclusive(1, 100):Sum()).toBe(5050)
		expect(Range.inclusive(1, 10, 4):Sum()).toBe(15)
		expect(Range.exclusive(10, 1, -3):Sum()).toBe(21)
		expect(Range.inclusive(-3, 3):Sum()).toBe(0)
		expect(Range.inclusive(-5, -1):Sum()).toBe(-15)
		expect(Range.inclusive(7, 7):Sum()).toBe(7)
	end)

	it("should be 0 for an empty range", function()
		expect(Range.exclusive(1, 1):Sum()).toBe(0)
		expect(Range.inclusive(5, 1):Sum()).toBe(0)
		expect(Range.exclusive(-3, -3):Sum()).toBe(0)
		expect(Range.inclusive(-1, -5):Sum()).toBe(0)
	end)

	it("should agree with adding the elements one by one, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local total = 0
			for _, value in case.elements do
				total += value
			end

			if case.range:Sum() ~= total then
				table.insert(mismatches, tostring(case.range))
			end
		end

		expect(mismatches).toEqual({})
	end)
end)

describe("Range:Product()", function()
	it("should multiply the elements", function()
		expect(Range.inclusive(1, 5):Product()).toBe(120)
		expect(Range.inclusive(-3, -1):Product()).toBe(-6)
		expect(Range.inclusive(-2, 2):Product()).toBe(0)
		expect(Range.inclusive(2, 8, 3):Product()).toBe(80)
		expect(Range.exclusive(8, 0, -3):Product()).toBe(80)
	end)

	it("should be 1 for an empty range", function()
		expect(Range.exclusive(1, 1):Product()).toBe(1)
		expect(Range.inclusive(-1, -5):Product()).toBe(1)
	end)

	it("should agree with multiplying the elements one by one, for every range in a window", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local total = 1
			for _, value in case.elements do
				total *= value
			end

			local product = case.range:Product()
			if product ~= total or 1 / product ~= 1 / total then
				table.insert(mismatches, tostring(case.range))
			end
		end

		expect(mismatches).toEqual({})
	end)
end)

describe("Range:Min(ordering)", function()
	it("should return the smallest element in both directions", function()
		expect(Range.inclusive(1, 10, 4):Min()).toBe(1)
		expect(Range.inclusive(10, 1, -4):Min()).toBe(2)
		expect(Range.inclusive(3, 3):Min()).toBe(3)
	end)

	it("should use the ordering given, keeping the first of equal elements", function()
		local byRemainder = Ordering.by(function(value: number)
			return value % 3
		end)

		expect(Range.inclusive(1, 9):Min(byRemainder)).toBe(3)
		expect(Range.inclusive(1, 9, 2):Min(Ordering.by(function(value: number)
			return -value
		end))).toBe(9)
		expect(Range.inclusive(1, 9):Min(Ordering.natural():Reverse())).toBe(9)
		expect(Range.inclusive(9, 1, -2):Min(Ordering.natural():Reverse())).toBe(9)
		expect(Range.inclusive(1, 9):Min(Ordering.natural())).toBe(1)
		expect(Range.inclusive(9, 1, -2):Min(Ordering.natural())).toBe(1)
	end)

	it("should compare the smallest element so far with the next one, as IArray does", function()
		local calls: { string } = {}
		local recording = Ordering.new(function(a: number, b: number)
			table.insert(calls, a .. " " .. b)
			return a - b
		end)
		local alwaysAfter = Ordering.new(function(_a: number, _b: number)
			return 1
		end)
		local range = Range.inclusive(1, 3)

		expect(Range.inclusive(3, 1, -1):Min(recording)).toBe(1)
		expect(calls).toEqual({ "3 2", "2 1" })
		expect(range:Min(alwaysAfter)).toBe(IArray.from(range:ToArray()):Min(alwaysAfter))
		expect(range:Min(alwaysAfter)).toBe(3)
	end)

	it("should not compare a single element", function()
		local calls = 0
		local counting = Ordering.new(function(a: number, b: number)
			calls += 1
			return a - b
		end)

		expect(Range.inclusive(4, 4):Min(counting)).toBe(4)
		expect(calls).toBe(0)
	end)

	it("should let an error of the ordering through", function()
		local broken = Ordering.new(function(_a: number, _b: number): any
			return "less"
		end)

		expect(function()
			Range.inclusive(1, 3):Min(broken)
		end).toThrow("compare must return a number")
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.exclusive(1, 1):Min()
		end).toThrow("[Range.Min] - empty collection")
		expect(function()
			Range.exclusive(1, 1):Min(Ordering.natural():Reverse())
		end).toThrow("[Range.Min] - empty collection")
		expect(function()
			Range.exclusive(1, 1):Min(Ordering.by(double))
		end).toThrow("[Range.Min] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Min(add :: any)
		end).toThrow("Bad ordering")
		expect(function()
			Range.exclusive(1, 1):Min(add :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Range:Max(ordering)", function()
	it("should return the largest element in both directions", function()
		expect(Range.inclusive(1, 10, 4):Max()).toBe(9)
		expect(Range.inclusive(10, 1, -4):Max()).toBe(10)
	end)

	it("should use the ordering given, keeping the first of equal elements", function()
		local byRemainder = Ordering.by(function(value: number)
			return value % 3
		end)

		expect(Range.inclusive(1, 9):Max(byRemainder)).toBe(2)
		expect(Range.inclusive(1, 9, 2):Max(byRemainder)).toBe(5)
		expect(Range.inclusive(9, 1, -2):Max(byRemainder)).toBe(5)
		expect(Range.inclusive(1, 9):Max(Ordering.natural():Reverse())).toBe(1)
		expect(Range.inclusive(9, 1, -2):Max(Ordering.natural():Reverse())).toBe(1)
		expect(Range.inclusive(9, 1, -2):Max(Ordering.natural())).toBe(9)
	end)

	it("should compare the largest element so far with the next one, as IArray does", function()
		local calls: { string } = {}
		local recording = Ordering.new(function(a: number, b: number)
			table.insert(calls, a .. " " .. b)
			return a - b
		end)
		local alwaysBefore = Ordering.new(function(_a: number, _b: number)
			return -1
		end)
		local range = Range.inclusive(3, 1, -1)

		expect(Range.inclusive(1, 3):Max(recording)).toBe(3)
		expect(calls).toEqual({ "1 2", "2 3" })
		expect(range:Max(alwaysBefore)).toBe(IArray.from(range:ToArray()):Max(alwaysBefore))
		expect(range:Max(alwaysBefore)).toBe(1)
	end)

	it("should not compare a single element", function()
		local calls = 0
		local counting = Ordering.new(function(a: number, b: number)
			calls += 1
			return a - b
		end)

		expect(Range.exclusive(4, 0, -9):Max(counting)).toBe(4)
		expect(calls).toBe(0)
	end)

	it("should let an error of the ordering through", function()
		local broken = Ordering.new(function(_a: number, _b: number): any
			return "more"
		end)

		expect(function()
			Range.inclusive(1, 3):Max(broken)
		end).toThrow("compare must return a number")
	end)

	it("should error for an empty range", function()
		expect(function()
			Range.inclusive(5, 1):Max()
		end).toThrow("[Range.Max] - empty collection")
		expect(function()
			Range.inclusive(5, 1):Max(Ordering.natural():Reverse())
		end).toThrow("[Range.Max] - empty collection")
		expect(function()
			Range.inclusive(5, 1):Max(Ordering.by(double))
		end).toThrow("[Range.Max] - empty collection")
	end)

	it("should reject an ordering that is not an Ordering, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Max({} :: any)
		end).toThrow("Bad ordering")
		expect(function()
			Range.inclusive(5, 1):Max({} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Range:Exists(predicate)", function()
	it("should be true when an element passes", function()
		expect(Range.inclusive(1, 3):Exists(isEven)).toBe(true)
		expect(Range.inclusive(1, 9, 2):Exists(isEven)).toBe(false)
		expect(Range.exclusive(1, 1):Exists(isEven)).toBe(false)
	end)

	it("should read every element up to the last one and no further", function()
		local function isFour(value: number): boolean
			return value == 4
		end

		expect(Range.inclusive(1, 4):Exists(isFour)).toBe(true)
		expect(Range.inclusive(1, 3):Exists(isFour)).toBe(false)
		expect(Range.inclusive(-8, 4, 3):Exists(isFour)).toBe(true)
		expect(Range.inclusive(-8, 3, 3):Exists(isFour)).toBe(false)
	end)

	it("should stop at the first element that passes", function()
		local calls = 0
		Range.inclusive(1, 10):Exists(function(value: number)
			calls += 1
			return value == 3
		end)

		expect(calls).toBe(3)
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Exists(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):Exists(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:ForAll(predicate)", function()
	it("should be true when every element passes", function()
		expect(Range.inclusive(2, 10, 2):ForAll(isEven)).toBe(true)
		expect(Range.inclusive(2, 5):ForAll(isEven)).toBe(false)
		expect(Range.exclusive(1, 1):ForAll(isEven)).toBe(true)
	end)

	it("should read every element up to the last one and no further", function()
		local function isBelowFive(value: number): boolean
			return value < 5
		end

		expect(Range.inclusive(2, 5):ForAll(isBelowFive)).toBe(false)
		expect(Range.inclusive(2, 4):ForAll(isBelowFive)).toBe(true)
		expect(Range.inclusive(-7, 5, 3):ForAll(isBelowFive)).toBe(false)
		expect(Range.inclusive(-7, 4, 3):ForAll(isBelowFive)).toBe(true)
	end)

	it("should stop at the first element that fails", function()
		local calls = 0
		Range.inclusive(2, 10):ForAll(function(value: number)
			calls += 1
			return isEven(value)
		end)

		expect(calls).toBe(2)
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):ForAll(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):ForAll(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:Count(predicate)", function()
	it("should count the elements that pass", function()
		expect(Range.inclusive(1, 10):Count(isEven)).toBe(5)
		expect(Range.inclusive(1, 9, 2):Count(isEven)).toBe(0)
		expect(Range.exclusive(1, 1):Count(isEven)).toBe(0)
		expect(Range.inclusive(2, 8, 2):Count(isEven)).toBe(4)
		expect(Range.inclusive(1, 10, 3):Count(function(value: number)
			return value > 5
		end)).toBe(2)
	end)

	it("should call the predicate once for each element, in order", function()
		local seen: { number } = {}
		Range.inclusive(7, 1, -3):Count(function(value: number)
			table.insert(seen, value)
			return false
		end)

		expect(seen).toEqual({ 7, 4, 1 })
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Count(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):Count(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:Find(predicate)", function()
	it("should return a Some of the first element that passes, or None", function()
		expect(isSome(Range.inclusive(1, 10):Find(isEven), 2)).toBe(true)
		expect(isSome(Range.inclusive(10, 1, -1):Find(isEven), 10)).toBe(true)
		expect(Range.inclusive(1, 9, 2):Find(isEven):IsEmpty()).toBe(true)
		expect(Range.exclusive(1, 1):Find(isEven):IsEmpty()).toBe(true)
	end)

	it("should read every element up to the last one and no further", function()
		local function isFive(value: number): boolean
			return value == 5
		end

		expect(isSome(Range.inclusive(1, 5):Find(isFive), 5)).toBe(true)
		expect(Range.inclusive(1, 4):Find(isFive):IsEmpty()).toBe(true)
		expect(isSome(Range.inclusive(-7, 5, 3):Find(isFive), 5)).toBe(true)
		expect(Range.inclusive(-7, 4, 3):Find(isFive):IsEmpty()).toBe(true)
	end)

	it("should stop at the first element that passes", function()
		local calls = 0
		Range.inclusive(1, 10):Find(function(value: number)
			calls += 1
			return value == 4
		end)

		expect(calls).toBe(4)
	end)

	it("should reject a predicate that is not a function, also for an empty range", function()
		expect(function()
			Range.inclusive(1, 2):Find(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			Range.exclusive(1, 1):Find(5 :: any)
		end).toThrow("Bad predicate")
	end)
end)

describe("Range:SameElements(other)", function()
	it("should compare with any iterable, element by element", function()
		expect(Range.inclusive(1, 3):SameElements({ 1, 2, 3 })).toBe(true)
		expect(Range.inclusive(1, 3):SameElements(IArray.of(1, 2, 3))).toBe(true)
		expect(Range.inclusive(1, 3):SameElements(IArray.of(3, 2, 1))).toBe(false)
		expect(Range.inclusive(1, 3):SameElements({ 1, 2 })).toBe(false)
		expect(Range.inclusive(1, 3):SameElements({ 1, 2, 3, 4 })).toBe(false)
		expect(Range.inclusive(1, 3):SameElements({ 1, 2, 4 })).toBe(false)
		expect(Range.inclusive(1, 3):SameElements({ 9, 2, 3 })).toBe(false)
		expect(Range.exclusive(1, 1):SameElements({})).toBe(true)
		expect(Range.inclusive(1, 10, 3):SameElements({ 1, 4, 7, 10 })).toBe(true)
		expect(Range.inclusive(10, 1, -3):SameElements(IArray.of(10, 7, 4, 1))).toBe(true)
	end)

	it("should compare with another range by its elements", function()
		expect(Range.inclusive(1, 3):SameElements(Range.exclusive(1, 4))).toBe(true)
		expect(Range.inclusive(1, 3):SameElements(Range.inclusive(1, 4))).toBe(false)
		expect(Range.exclusive(1, 1):SameElements(Range.inclusive(9, 0))).toBe(true)
	end)

	it("should reject an other that is not iterable or has a hole", function()
		local holey: { any } = { 1, nil, 3 }

		expect(function()
			Range.inclusive(1, 3):SameElements(5)
		end).toThrow("expected an array or a collection")
		expect(function()
			Range.inclusive(1, 3):SameElements(holey)
		end).toThrow("nil cannot be an element")
	end)
end)

describe("Range:MkString(startOrSeparator, separator, finish)", function()
	local range = Range.inclusive(1, 3)

	it("should join with nothing, a separator, or a start, separator and end", function()
		expect(range:MkString()).toBe("123")
		expect(range:MkString(", ")).toBe("1, 2, 3")
		expect(range:MkString("[", ", ", "]")).toBe("[1, 2, 3]")
		expect(Range.inclusive(-1, -3, -1):MkString(" ")).toBe("-1 -2 -3")
		expect(Range.inclusive(10, 1, -3):MkString(",")).toBe("10,7,4,1")
	end)

	it("should read a missing part of the three argument form as empty", function()
		expect(range:MkString("[", ", ")).toBe("[1, 2, 3")
		expect(range:MkString("[", nil, "]")).toBe("[123]")
		expect(range:MkString(nil, "-", nil)).toBe("1-2-3")
	end)

	it("should join an empty range and a range of one element", function()
		expect(Range.exclusive(1, 1):MkString(", ")).toBe("")
		expect(Range.exclusive(1, 1):MkString("[", ", ", "]")).toBe("[]")
		expect(Range.inclusive(5, 5):MkString(", ")).toBe("5")
		expect(Range.inclusive(5, 5):MkString("[", ", ", "]")).toBe("[5]")
	end)

	it("should reject arguments that are not strings, also for an empty range", function()
		expect(function()
			range:MkString(1 :: any)
		end).toThrow("Bad startOrSeparator")
		expect(function()
			range:MkString("[", 1 :: any)
		end).toThrow("Bad separator")
		expect(function()
			range:MkString("[", ", ", 1 :: any)
		end).toThrow("Bad finish")
		expect(function()
			Range.exclusive(1, 1):MkString("[", ", ", 1 :: any)
		end).toThrow("Bad finish")
	end)
end)

describe("Range:ToArray()", function()
	it("should return a new array that can be changed, every time", function()
		local range = Range.inclusive(1, 3)
		local array = range:ToArray()
		array[1] = 10

		expect(array).toEqual({ 10, 2, 3 })
		expect(range:ToArray()).toEqual({ 1, 2, 3 })
		expect(rawequal(range:ToArray(), range:ToArray())).toBe(false)
		expect(table.isfrozen(range:ToArray())).toBe(false)
	end)

	it("should return a new empty array for an empty range, every time", function()
		local range = Range.exclusive(1, 1)
		local array = range:ToArray()
		table.insert(array, 5)

		expect(range:ToArray()).toEqual({})
		expect(table.isfrozen(range:ToArray())).toBe(false)
	end)
end)

describe("Range:ToIArray()", function()
	it("should return an IArray of the elements", function()
		local iarray = Range.exclusive(0, 12, 4):ToIArray()

		expect(IArray.isIArray(iarray)).toBe(true)
		expect(iarray:ToArray()).toEqual({ 0, 4, 8 })
		expect(Range.exclusive(1, 1):ToIArray():IsEmpty()).toBe(true)
	end)
end)

describe("Range:To(factory)", function()
	it("should hand itself to the factory", function()
		local range = Range.inclusive(1, 3)
		local received
		local result = range:To({
			from = function(source: any)
				received = source
				return "built"
			end,
		})

		expect(result).toBe("built")
		expect(rawequal(received, range)).toBe(true)
	end)

	it("should be read by the collections of the package, because a range is iterable", function()
		expect(Range.inclusive(1, 3):To(IArray) == IArray.of(1, 2, 3)).toBe(true)
		expect(Range.inclusive(3, 1, -1):To(HashSet) == HashSet.of(3, 2, 1)).toBe(true)
		expect(IArray.from(Range.exclusive(0, 6, 2)) == IArray.of(0, 2, 4)).toBe(true)
		expect(IArray.concat(Range.inclusive(1, 2), Range.inclusive(5, 6)):ToArray()).toEqual({ 1, 2, 5, 6 })
		expect(Range.exclusive(1, 1):To(IArray):IsEmpty()).toBe(true)
	end)

	it("should return exactly one value", function()
		local both = {
			from = function(_source: any)
				return "built", "extra"
			end,
		}

		expect(countResults(Range.inclusive(1, 3):To(both :: any))).toBe(1)
	end)

	it("should reject a factory without from", function()
		expect(function()
			Range.inclusive(1, 3):To({} :: any)
		end).toThrow("Bad factory")
		expect(function()
			Range.inclusive(1, 3):To({ from = 5 } :: any)
		end).toThrow("Bad factory")
		expect(function()
			Range.inclusive(1, 3):To(nil :: any)
		end).toThrow("Bad factory")
	end)
end)

describe("Range equality", function()
	it("should compare the elements, not the bounds or the kind", function()
		expect(Range.inclusive(1, 3) == Range.exclusive(1, 4)).toBe(true)
		expect(Range.inclusive(1, 5, 2) == Range.inclusive(1, 6, 2)).toBe(true)
		expect(Range.inclusive(10, 1, -3) == Range.exclusive(10, 0, -3)).toBe(true)
		expect(Range.inclusive(1, 3) == Range.inclusive(1, 4)).toBe(false)
		expect(Range.inclusive(1, 3) == Range.inclusive(0, 3)).toBe(false)
		expect(Range.inclusive(1, 3) ~= Range.exclusive(1, 4)).toBe(false)
	end)

	it("should compare the step only when there is more than one element", function()
		expect(Range.inclusive(1, 5, 2) == Range.inclusive(1, 5, 4)).toBe(false)
		expect(Range.inclusive(1, 1) == Range.inclusive(1, 1, -5)).toBe(true)
		expect(Range.exclusive(1, 3, 2) == Range.inclusive(1, 1)).toBe(true)
	end)

	it("should make every empty range equal", function()
		expect(Range.exclusive(1, 1) == Range.inclusive(9, 0)).toBe(true)
		expect(Range.inclusive(1, 5, -1) == Range.exclusive(-3, -3, 7)).toBe(true)
		expect(Range.exclusive(1, 1) == Range.inclusive(1, 1)).toBe(false)
		expect(Range.inclusive(1, 1) == Range.exclusive(1, 1)).toBe(false)
	end)

	it("should agree with comparing the elements, for every pair of ranges in a window", function()
		local cases = window(-2, 2, { -2, -1, 1, 2 })
		local mismatches: { string } = {}
		for _, first in ipairs(cases) do
			for _, second in ipairs(cases) do
				local equal = sameValue(first.range, second.range)
				if equal ~= sameArray(first.elements, second.elements) then
					table.insert(mismatches, string.format("%s == %s", tostring(first.range), tostring(second.range)))
				end
			end
		end

		expect(mismatches).toEqual({})
	end)

	it("should not equal an IArray, a plain array or another value", function()
		expect(sameValue(Range.inclusive(1, 3), IArray.of(1, 2, 3))).toBe(false)
		expect(sameValue(Range.inclusive(1, 3), { 1, 2, 3 })).toBe(false)
		expect(sameValue(Range.exclusive(1, 1), IArray.empty())).toBe(false)
	end)

	it("should answer false when the metamethod is called with a value that is not a range", function()
		local class: any = Range

		expect(class.__eq(Range.inclusive(1, 3), { 1, 2, 3 })).toBe(false)
		expect(class.__eq(Range.inclusive(1, 3), nil)).toBe(false)
		expect(class.__eq(Range.exclusive(1, 1), { _start = 1, _end = 1, _step = 1, _inclusive = false })).toBe(false)
	end)

	it("should make a range equal to itself", function()
		local range = Range.inclusive(1, 3)

		expect(range == range).toBe(true)
		expect(table.find({ range }, range)).toBe(1)
	end)

	it("should find ranges by value in a set and a map", function()
		local set = HashSet.of(Range.inclusive(1, 3), Range.exclusive(1, 4), Range.inclusive(1, 4))
		local map = HashMap.of(Range.inclusive(1, 3), "small")

		expect(set:Size()).toBe(2)
		expect(isSome(map:Get(Range.exclusive(1, 4)), "small")).toBe(true)
	end)
end)

describe("tostring(range)", function()
	it("should read as Scala prints it", function()
		expect(tostring(Range.inclusive(1, 10))).toBe("Range 1 to 10")
		expect(tostring(Range.exclusive(1, 10))).toBe("Range 1 until 10")
		expect(tostring(Range.inclusive(1, 9, 2))).toBe("Range 1 to 9 by 2")
		expect(tostring(Range.exclusive(1, 1))).toBe("empty Range 1 until 1")
		expect(tostring(Range.inclusive(1, 10, 2))).toBe("inexact Range 1 to 10 by 2")
	end)

	it("should show the step unless it is 1", function()
		expect(tostring(Range.inclusive(10, 1, -1))).toBe("Range 10 to 1 by -1")
		expect(tostring(Range.exclusive(0, 12, 4))).toBe("Range 0 until 12 by 4")
		expect(tostring(Range.inclusive(-5, 5))).toBe("Range -5 to 5")
	end)

	it("should call a range that does not land on its bound inexact", function()
		expect(tostring(Range.exclusive(1, 10, 2))).toBe("inexact Range 1 until 10 by 2")
		expect(tostring(Range.inclusive(10, 1, -2))).toBe("inexact Range 10 to 1 by -2")
		expect(tostring(Range.inclusive(10, 2, -2))).toBe("Range 10 to 2 by -2")
		expect(tostring(Range.exclusive(1, 10, 3))).toBe("Range 1 until 10 by 3")
	end)

	it("should call a range empty before inexact", function()
		expect(tostring(Range.inclusive(10, 1))).toBe("empty Range 10 to 1")
		expect(tostring(Range.inclusive(1, 10, -3))).toBe("empty Range 1 to 10 by -3")
		expect(tostring(Range.exclusive(5, 5, 2))).toBe("empty Range 5 until 5 by 2")
	end)

	it("should show what Take, Drop, Reverse and By return", function()
		local range = Range.inclusive(1, 10)

		expect(tostring(range:Take(3))).toBe("Range 1 to 3")
		expect(tostring(range:Drop(7))).toBe("Range 8 to 10")
		expect(tostring(range:Drop(10))).toBe("empty Range 10 until 10")
		expect(tostring(range:Take(0))).toBe("empty Range 1 until 1")
		expect(tostring(range:Reverse())).toBe("Range 10 to 1 by -1")
		expect(tostring(range:By(3))).toBe("Range 1 to 10 by 3")
		expect(tostring(Range.exclusive(1, 10):Drop(2))).toBe("Range 3 until 10")
	end)

	it("should show what Slice, TakeRight, DropRight, Tail and Init return, as Scala does", function()
		local range = Range.inclusive(1, 10)
		local empty = Range.inclusive(5, 1)

		expect(tostring(range:Slice(2, 4))).toBe("Range 2 to 4")
		expect(tostring(range:Slice(1, 3))).toBe("Range 1 to 3")
		expect(tostring(Range.exclusive(1, 10):Slice(3, 99))).toBe("Range 3 until 10")
		expect(tostring(range:Slice(5, 3))).toBe("empty Range 5 until 5")
		expect(tostring(empty:Slice(1, 2))).toBe("empty Range 5 to 1")
		expect(tostring(empty:Slice(2, 3))).toBe("empty Range 5 to 1")
		expect(tostring(range:TakeRight(3))).toBe("Range 8 to 10")
		expect(tostring(range:TakeRight(0))).toBe("empty Range 1 until 1")
		expect(tostring(Range.exclusive(1, 10):DropRight(2))).toBe("Range 1 to 7")
		expect(tostring(Range.exclusive(1, 10):Tail())).toBe("Range 2 until 10")
		expect(tostring(Range.inclusive(5, 5):Tail())).toBe("empty Range 5 until 5")
		expect(tostring(range:Init())).toBe("Range 1 to 9")
		expect(tostring(Range.inclusive(5, 5, 3):Init())).toBe("empty Range 5 until 5 by 3")
		expect(tostring(Range.exclusive(1, 10):Slice(3, 9))).toBe("Range 3 until 10")
		expect(tostring(range:Slice(6, 5))).toBe("empty Range 6 until 6")
	end)

	it("should keep the range as it is where Scala does", function()
		expect(tostring(Range.exclusive(1, 10):Take(9))).toBe("Range 1 until 10")
		expect(tostring(Range.exclusive(1, 10):Take(math.huge))).toBe("Range 1 until 10")
		expect(tostring(Range.inclusive(1, 10, 4):Take(3))).toBe("inexact Range 1 to 10 by 4")
		expect(tostring(Range.inclusive(5, 1):Drop(0))).toBe("empty Range 5 to 1")
		expect(tostring(Range.inclusive(5, 1):DropRight(0))).toBe("empty Range 5 to 1")
		expect(tostring(Range.inclusive(5, 1):Slice(0, 3))).toBe("empty Range 5 to 1")
		expect(tostring(Range.exclusive(2, 1, 3):Slice(-1, 1))).toBe("empty Range 2 until 1 by 3")
		expect(tostring(Range.exclusive(1, 1):Reverse())).toBe("empty Range 1 until 1")
		expect(tostring(Range.inclusive(3, 3):Reverse())).toBe("Range 3 to 3 by -1")
	end)
end)

describe("iterating a Range", function()
	it("should yield every position and element, in order", function()
		local indexes: { number } = {}
		local values: { number } = {}
		for index, value in Range.inclusive(10, 1, -4) do
			table.insert(indexes, index)
			table.insert(values, value)
		end

		expect(indexes).toEqual({ 1, 2, 3 })
		expect(values).toEqual({ 10, 6, 2 })
	end)

	it("should not yield for an empty range", function()
		local visits = 0
		for _ in Range.exclusive(1, 1) do
			visits += 1
		end

		expect(visits).toBe(0)
	end)

	it("should run nested loops independently", function()
		local range = Range.inclusive(1, 2)
		local seen: { number } = {}
		for _, outer in range do
			for _, inner in range do
				table.insert(seen, outer * 10 + inner)
			end
		end

		expect(seen).toEqual({ 11, 12, 21, 22 })
	end)
end)

describe("Ranges in a window", function()
	it("should hold the elements that counting by the step gives, for every range", function()
		local mismatches: { string } = {}
		for _, case in ipairs(WINDOW) do
			local range = case.range
			local elements = case.elements
			local size = #elements
			local fine = sameArray(range:ToArray(), elements)
				and range:Size() == size
				and #range == size
				and range:IsEmpty() == (size == 0)

			for index = 0, size + 1 do
				fine = fine and sameValue(range:Lift(index), Option.of(elements[index]))
			end

			for index = 1, size do
				fine = fine and range:Apply(index) == elements[index]
			end

			for _, index in { 0, size + 1, 0.5, size + 0.5 } do
				local ok, message = pcall(range.Apply, range, index)
				fine = fine
					and not ok
					and string.find(
							tostring(message),
							"[Range.Apply] - index out of bounds: " .. tostring(index),
							1,
							true
						)
						~= nil
			end

			for value = -8, 8 do
				fine = fine and range:Contains(value) == (table.find(elements, value) ~= nil)
				fine = fine and range:IndexOf(value) == table.find(elements, value)
				fine = fine and not range:Contains(value + 0.5) and range:IndexOf(value + 0.5) == nil
			end

			local evens: { number } = {}
			for _, value in elements do
				if isEven(value) then
					table.insert(evens, value)
				end
			end

			fine = fine
				and range:Count(isEven) == #evens
				and range:Exists(isEven) == (#evens > 0)
				and range:ForAll(isEven) == (#evens == size)
				and sameValue(range:Find(isEven), Option.of(evens[1]))
				and range:MkString(",") == table.concat(elements, ",")
				and range:SameElements(elements)
				and sameArray(range:Filter(isEven):ToArray(), evens)

			if size > 0 then
				local smallest = math.min(table.unpack(elements))
				local largest = math.max(table.unpack(elements))
				fine = fine
					and range:Head() == elements[1]
					and range:Last() == elements[size]
					and range:Min() == smallest
					and range:Max() == largest
					and range:Min(Ordering.natural():Reverse()) == largest
					and range:Max(Ordering.natural():Reverse()) == smallest
			end

			if not fine then
				table.insert(mismatches, tostring(range))
			end
		end

		expect(mismatches).toEqual({})
	end)
end)

describe("Range with a billion elements", function()
	local range = Range.inclusive(1, BILLION)

	it("should answer by arithmetic", function()
		expect(range:Size()).toBe(BILLION)
		expect(#range).toBe(BILLION)
		expect(range:Sum()).toBe(500000000500000000)
		expect(range:Apply(5e8)).toBe(5e8)
		expect(range:Last()).toBe(BILLION)
		expect(range:Min()).toBe(1)
		expect(range:Max()).toBe(BILLION)
		expect(range:Min(Ordering.natural())).toBe(1)
		expect(range:Max(Ordering.natural())).toBe(BILLION)
		expect(range:Min(Ordering.natural():Reverse())).toBe(BILLION)
		expect(range:Max(Ordering.natural():Reverse())).toBe(1)
		expect(range:Min(Ordering.natural():Reverse():Reverse())).toBe(1)
		expect(range:Reverse():Min()).toBe(1)
		expect(range:Reverse():Max(Ordering.natural():Reverse())).toBe(1)
		expect(range:IndexOf(5e8)).toBe(5e8)
	end)

	it("should find its elements and nothing else", function()
		expect(range:Contains(1)).toBe(true)
		expect(range:Contains(5e8)).toBe(true)
		expect(range:Contains(BILLION)).toBe(true)
		expect(range:Contains(0)).toBe(false)
		expect(range:Contains(BILLION + 1)).toBe(false)
		expect(range:Contains(5e8 + 0.5)).toBe(false)
		expect(Range.inclusive(0, BILLION, 7):Contains(7e8)).toBe(true)
		expect(Range.inclusive(0, BILLION, 7):Contains(7e8 + 1)).toBe(false)
	end)

	it("should take, drop, slice and reverse without walking the elements", function()
		expect(tostring(range:Take(3))).toBe("Range 1 to 3")
		expect(range:Drop(BILLION - 2):ToArray()).toEqual({ 999999999, 1000000000 })
		expect(range:TakeRight(2):ToArray()).toEqual({ 999999999, 1000000000 })
		expect(range:DropRight(BILLION - 1):ToArray()).toEqual({ 1 })
		expect(range:Slice(5e8, 5e8 + 2):ToArray()).toEqual({ 5e8, 5e8 + 1, 5e8 + 2 })
		expect(range:Reverse():Head()).toBe(BILLION)
		expect(range:Tail():Size()).toBe(BILLION - 1)
		expect(range:Init():Last()).toBe(BILLION - 1)
	end)

	it("should stop walking at the answer", function()
		expect(range:Exists(function(value: number)
			return value == 3
		end)).toBe(true)
		expect(range:ForAll(function(value: number)
			return value < 3
		end)).toBe(false)
		expect(isSome(range:Find(isEven), 2)).toBe(true)
		expect(range:SameElements({ 1, 2, 3 })).toBe(false)
	end)

	it("should check its arguments before it makes an IArray", function()
		expect(function()
			range:Map(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			range:FlatMap(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			range:Filter(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			range:FilterNot(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			range:WithFilter(true :: any)
		end).toThrow("Bad predicate")
		expect(function()
			range:Collect(double :: any)
		end).toThrow("Bad partialFunction")
	end)

	it("should compare and print by its bounds", function()
		expect(range == Range.exclusive(1, BILLION + 1)).toBe(true)
		expect(range == Range.inclusive(1, BILLION - 1)).toBe(false)
		expect(range:SameElements(Range.exclusive(1, BILLION + 1))).toBe(true)
		expect(range:SameElements(Range.inclusive(1, BILLION - 1))).toBe(false)
		expect(tostring(range)).toBe("Range 1 to 1000000000")
	end)
end)

describe("Range with 100,000 elements", function()
	local range = Range.inclusive(1, 100000)

	it("should be walked by a loop, not by recursion", function()
		local total = 0
		range:ForEach(function(value: number)
			total += value
		end)

		local visits = 0
		for index, value in range do
			if index == value then
				visits += 1
			end
		end

		expect(total).toBe(5000050000)
		expect(visits).toBe(100000)
		expect(range:FoldLeft(0, add)).toBe(5000050000)
		expect(range:Count(isEven)).toBe(50000)
		expect(range:ForAll(function(value: number)
			return value > 0
		end)).toBe(true)
		expect(range
			:Find(function(value: number)
				return value > 100000
			end)
			:IsEmpty()).toBe(true)
		expect(range:Map(double):Last()).toBe(200000)
		expect(#range:ToArray()).toBe(100000)
		expect(range:SameElements(range:ToIArray())).toBe(true)
	end)
end)

describe("Range in a For comprehension", function()
	it("should run two generators with a guard as a FlatMap around a WithFilter and a Map", function()
		local result = For.new()
			:Bind(Range.inclusive(1, 3))
			:Bind(function(x: number)
				return Range.inclusive(x, 3)
			end)
			:If(function(x: number, y: number)
				return (x + y) % 2 == 0
			end)
			:Yield(function(x: number, y: number)
				return Tuple.new(x, y)
			end)

		local byHand = Range.inclusive(1, 3):FlatMap(function(x: number)
			return Range.inclusive(x, 3)
				:WithFilter(function(y: number)
					return (x + y) % 2 == 0
				end)
				:Map(function(y: number)
					return Tuple.new(x, y)
				end)
		end)

		expect(IArray.isIArray(result)).toBe(true)
		expect(tostring(result)).toBe("IArray((1, 1), (1, 3), (2, 2), (3, 3))")
		expect(result == byHand).toBe(true)
	end)

	it("should run a generator with a definition and a yield as Maps", function()
		local numbers = Range.exclusive(0, 10, 3)

		local result = For.new()
			:Bind(numbers)
			:Let(function(x: number)
				return x * x
			end)
			:Yield(function(x: number, square: number)
				return square - x
			end)

		local byHand = numbers
			:Map(function(x: number)
				return Tuple.new(x, x * x)
			end)
			:Map(function(bindings: any)
				return bindings[2] - bindings[1]
			end)

		expect(result:ToArray()).toEqual({ 0, 6, 30, 72 })
		expect(result == byHand).toBe(true)
	end)

	it("should call ForEach for a comprehension without a yield", function()
		local seen: { string } = {}
		For.new():Bind(Range.inclusive(1, 2)):Bind(Range.inclusive(3, 1, -2)):ForEach(function(x: number, y: number)
			table.insert(seen, string.format("%d%d", x, y))
		end)

		expect(seen).toEqual({ "13", "11", "23", "21" })
	end)

	it("should be empty when a generator is empty, without calling what follows", function()
		local calls = 0
		local result = For.new()
			:Bind(Range.inclusive(1, 2))
			:Bind(Range.exclusive(5, 5))
			:Yield(function(x: number, _y: number)
				calls += 1
				return x
			end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)
end)
