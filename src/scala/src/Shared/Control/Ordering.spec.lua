--!strict
--[[
	@class Ordering.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Option = require("Option")
local Ordering = require("Ordering")
local ScalaArrayOps = require("ScalaArrayOps")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

type Entry = { name: string, score: number }

local NAN = 0 / 0
local COMPARE_ERROR = "[Ordering.Compare] - compare must return a number"

local natural: Ordering.Ordering<any> = Ordering.natural()

local function subtract(a: number, b: number): number
	return a - b
end

local function length(text: string): number
	return #text
end

local function identity(value: number): number
	return value
end

local function scoreOf(entry: Entry): number
	return entry.score
end

local function nameOf(entry: Entry): string
	return entry.name
end

local function scoreDifference(a: Entry, b: Entry): number
	return a.score - b.score
end

local function namesOf(values: { any }): { string }
	local names = table.create(#values)
	for index, value in values do
		names[index] = value.name
	end

	return names
end

local function withSpare(value: number): (number, string)
	return value, "spare"
end

local function nothing(): () end

local function subtractWithSpare(a: number, b: number): (number, string)
	return a - b, "spare"
end

local function returning(result: any): Ordering.Ordering<number>
	return Ordering.new(function(_a: number, _b: number): any
		return result
	end)
end

local function countingArguments(counts: { number }): Ordering.Ordering<any>
	return Ordering.new(function(...: any): number
		table.insert(counts, select("#", ...))
		return 0
	end)
end

local Version = {}

function Version.__lt(a: any, b: any): boolean
	if a.major ~= b.major then
		return a.major < b.major
	end

	return a.minor < b.minor
end

local function version(major: number, minor: number): any
	return setmetatable({ major = major, minor = minor }, Version)
end

describe("Ordering.new(compare)", function()
	it("should order values with the compare function", function()
		local ordering = Ordering.new(subtract)

		expect(ordering:Compare(1, 2)).toBeLessThan(0)
		expect(ordering:Compare(2, 2)).toBe(0)
		expect(ordering:Compare(3, 2)).toBeGreaterThan(0)
	end)

	it("should pass the two values to the compare function in order", function()
		local seen: { any } = {}
		local ordering = Ordering.new(function(a: string, b: string)
			table.insert(seen, a)
			table.insert(seen, b)
			return 0
		end)

		ordering:Compare("first", "second")

		expect(seen).toEqual({ "first", "second" })
	end)

	it("should not call the compare function until a comparison is made", function()
		local calls = 0
		local ordering = Ordering.new(function(a: number, b: number)
			calls += 1
			return a - b
		end)

		expect(calls).toBe(0)

		ordering:Compare(1, 2)

		expect(calls).toBe(1)
	end)

	it("should order with a compare function that subtracts, two equal infinities included", function()
		local ordering = Ordering.new(subtract)

		expect(ordering:Compare(math.huge, math.huge)).toBe(0)
		expect(ordering:Compare(-math.huge, -math.huge)).toBe(0)
		expect(ordering:Compare(-math.huge, math.huge)).toBeLessThan(0)
		expect(ordering:Compare(math.huge, 1)).toBeGreaterThan(0)
		expect(ordering:Equiv(math.huge, math.huge)).toBe(true)
		expect(ordering:Equiv(math.huge, -math.huge)).toBe(false)
	end)

	it("should be immutable", function()
		local ordering: any = Ordering.new(subtract)

		expect(table.isfrozen(ordering)).toBe(true)
		expect(function()
			ordering._compare = nil
		end).toThrow()
	end)

	it("should reject a compare that is not a function", function()
		expect(function()
			Ordering.new(5 :: any)
		end).toThrow("Bad compare")
		expect(function()
			Ordering.new(nil :: any)
		end).toThrow("Bad compare")
		expect(function()
			Ordering.new(natural :: any)
		end).toThrow("Bad compare")
	end)
end)

describe("Ordering.natural()", function()
	it("should order numbers from low to high", function()
		expect(natural:Compare(1, 2)).toBe(-1)
		expect(natural:Compare(2, 2)).toBe(0)
		expect(natural:Compare(3, 2)).toBe(1)
		expect(natural:Compare(-1, 1)).toBe(-1)
		expect(natural:Compare(0.25, 0.125)).toBe(1)
	end)

	it("should order the infinities at the two ends", function()
		expect(natural:Compare(-math.huge, math.huge)).toBe(-1)
		expect(natural:Compare(math.huge, 1e308)).toBe(1)
		expect(natural:Compare(-math.huge, -1e308)).toBe(-1)
		expect(natural:Compare(math.huge, math.huge)).toBe(0)
		expect(natural:Compare(-math.huge, -math.huge)).toBe(0)
	end)

	it("should treat 0 and -0 as equivalent", function()
		expect(natural:Compare(0, -0)).toBe(0)
		expect(natural:Compare(-0, 0)).toBe(0)
	end)

	it("should order strings byte by byte", function()
		expect(natural:Compare("apple", "banana")).toBe(-1)
		expect(natural:Compare("b", "a")).toBe(1)
		expect(natural:Compare("a", "a")).toBe(0)
		expect(natural:Compare("", "a")).toBe(-1)
		expect(natural:Compare("", "")).toBe(0)
		expect(natural:Compare("ab", "abc")).toBe(-1)
		expect(natural:Compare("Z", "a")).toBe(-1)
		expect(natural:Compare("10", "9")).toBe(-1)
	end)

	it("should order strings by the value of their bytes, zero bytes included", function()
		expect(natural:Compare("z", "\u{E9}")).toBe(-1)
		expect(natural:Compare("\u{E9}", "\u{1F600}")).toBe(-1)
		expect(natural:Compare("a", "a\0")).toBe(-1)
		expect(natural:Compare("a\0c", "a\0b")).toBe(1)
		expect(natural:Compare("a\0b", "a\0b")).toBe(0)
	end)

	it("should order objects that define __lt", function()
		expect(natural:Compare(version(1, 9), version(2, 0))).toBe(-1)
		expect(natural:Compare(version(2, 1), version(2, 0))).toBe(1)
		expect(natural:Compare(version(2, 0), version(2, 0))).toBe(0)
	end)

	it("should order objects with __lt alone and never call their __eq", function()
		local equalityChecks = 0
		local Money = {}

		function Money.__lt(a: any, b: any): boolean
			return a.amount < b.amount
		end

		function Money.__eq(a: any, b: any): boolean
			equalityChecks += 1
			return a.amount == b.amount
		end

		local function money(amount: number): any
			return setmetatable({ amount = amount }, Money)
		end

		expect(natural:Compare(money(1), money(2))).toBe(-1)
		expect(natural:Compare(money(2), money(1))).toBe(1)
		expect(natural:Compare(money(2), money(2))).toBe(0)
		expect(natural:Equiv(money(2), money(2))).toBe(true)
		expect(equalityChecks).toBe(0)
	end)

	it("should apply the rule for NaN to numbers only", function()
		local Money = {}

		function Money.__lt(a: any, b: any): boolean
			return a.amount < b.amount
		end

		function Money.__eq(a: any, b: any): boolean
			return a.amount == b.amount
		end

		local function money(amount: number): any
			return setmetatable({ amount = amount }, Money)
		end

		local unknown = money(NAN)

		expect(natural:Compare(unknown, money(1))).toBe(0)
		expect(natural:Compare(money(1), unknown)).toBe(0)
		expect(natural:Compare(unknown, unknown)).toBe(0)
		expect(natural:Compare(unknown, money(NAN))).toBe(0)
	end)

	it("should agree with the < operator", function()
		local samples: { { any } } = {
			{ -math.huge, -2.5, -1, 0, 0.5, 1, 1e308, math.huge },
			{ "", "A", "a", "ab", "abc", "b", "~" },
			{ version(0, 1), version(1, 0), version(1, 1), version(2, 0) },
		}
		local disagreements = 0

		for _, values in samples do
			for _, a in values do
				for _, b in values do
					local expected = if a < b then -1 elseif b < a then 1 else 0
					if natural:Compare(a, b) ~= expected then
						disagreements += 1
					end
				end
			end
		end

		expect(disagreements).toBe(0)
	end)

	it("should put NaN after every other number", function()
		expect(natural:Compare(NAN, 1)).toBe(1)
		expect(natural:Compare(1, NAN)).toBe(-1)
		expect(natural:Compare(NAN, math.huge)).toBe(1)
		expect(natural:Compare(math.huge, NAN)).toBe(-1)
		expect(natural:Compare(-math.huge, NAN)).toBe(-1)
		expect(natural:Lt(1, NAN)).toBe(true)
		expect(natural:Gt(NAN, 1)).toBe(true)
	end)

	it("should treat NaN as equivalent to itself", function()
		expect(natural:Compare(NAN, NAN)).toBe(0)
		expect(natural:Equiv(NAN, NAN)).toBe(true)
	end)

	it("should pick NaN as the larger of two numbers", function()
		local largest = natural:Max(1, NAN)

		expect(largest ~= largest).toBe(true)
		expect(natural:Min(1, NAN)).toBe(1)
		expect(natural:Min(NAN, 1)).toBe(1)
	end)

	it("should be a total order over numbers", function()
		local values = { -math.huge, -1, -0, 0, 0.5, 1, math.huge, NAN }
		local asymmetric = 0
		local intransitive = 0

		for _, a in values do
			for _, b in values do
				if natural:Compare(a, b) + natural:Compare(b, a) ~= 0 then
					asymmetric += 1
				end

				for _, c in values do
					if natural:Lteq(a, b) and natural:Lteq(b, c) and not natural:Lteq(a, c) then
						intransitive += 1
					end
				end
			end
		end

		expect(asymmetric).toBe(0)
		expect(intransitive).toBe(0)
	end)

	it("should sort numbers that include NaN", function()
		local values = { 3, NAN, 1, math.huge, NAN, -2 }

		table.sort(values, function(a: number, b: number)
			return natural:Lt(a, b)
		end)

		expect({ values[1], values[2], values[3], values[4] }).toEqual({ -2, 1, 3, math.huge })
		expect(values[5] ~= values[5]).toBe(true)
		expect(values[6] ~= values[6]).toBe(true)
	end)

	it("should let the error from Luau through for values that cannot be compared", function()
		expect(function()
			natural:Compare(1, "a")
		end).toThrow("attempt to compare")
		expect(function()
			natural:Compare(true, false)
		end).toThrow("attempt to compare")
		expect(function()
			natural:Compare(true, true)
		end).toThrow("attempt to compare")
		expect(function()
			natural:Compare({}, {})
		end).toThrow("attempt to compare")
		expect(function()
			natural:Compare(nil, nil)
		end).toThrow("attempt to compare")
		expect(function()
			natural:Compare(NAN, "a")
		end).toThrow("attempt to compare")
	end)

	it("should always return the same object", function()
		expect(rawequal(Ordering.natural(), Ordering.natural())).toBe(true)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(natural :: any)).toBe(true)
	end)
end)

describe("Ordering.by(f, ordering)", function()
	it("should order values by their key with the natural ordering", function()
		local byLength = Ordering.by(length)

		expect(byLength:Compare("fig", "pear")).toBe(-1)
		expect(byLength:Compare("pear", "fig")).toBe(1)
		expect(byLength:Compare("pear", "bear")).toBe(0)
	end)

	it("should order the keys with the given ordering", function()
		local longestFirst = Ordering.by(length, Ordering.natural():Reverse())

		expect(longestFirst:Compare("fig", "pear")).toBe(1)
		expect(longestFirst:Compare("pear", "fig")).toBe(-1)
		expect(longestFirst:Compare("pear", "bear")).toBe(0)
	end)

	it("should call f once for each value in a comparison", function()
		local seen: { any } = {}
		local byLength = Ordering.by(function(text: string)
			table.insert(seen, text)
			return #text
		end)

		expect(#seen).toBe(0)

		byLength:Compare("fig", "pear")
		table.sort(seen)

		expect(seen).toEqual({ "fig", "pear" })
	end)

	it("should compare only the first value that f returns", function()
		local counts: { number } = {}
		local ordering = Ordering.by(withSpare, countingArguments(counts))

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should compare nil as the key of a value when f returns nothing", function()
		local counts: { number } = {}
		local ordering = Ordering.by(nothing :: any, countingArguments(counts))

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should find values equivalent when the ordering of the keys returns NaN", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local byScore = Ordering.by(scoreOf, Ordering.new(subtract))

		expect(byScore:Compare(first, second)).toBe(0)
		expect(byScore:Equiv(first, second)).toBe(true)
		expect(rawequal(byScore:Max(first, second), first)).toBe(true)
		expect(rawequal(byScore:Min(first, second), first)).toBe(true)
	end)

	it("should order booleans when f turns them into numbers", function()
		local falseFirst = Ordering.by(function(flag: boolean)
			return if flag then 1 else 0
		end)

		expect(falseFirst:Compare(false, true)).toBe(-1)
		expect(falseFirst:Compare(true, false)).toBe(1)
		expect(falseFirst:Compare(false, false)).toBe(0)
		expect(falseFirst:Max(false, true)).toBe(true)
		expect(falseFirst:Max(true, false)).toBe(true)
		expect(falseFirst:Min(false, true)).toBe(false)
		expect(falseFirst:Min(true, false)).toBe(false)
	end)

	it("should use the natural ordering when the ordering is nil", function()
		local byLength = Ordering.by(length, nil)

		expect(byLength:Compare("fig", "pear")).toBe(-1)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(Ordering.by(length) :: any)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Ordering.by(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Ordering.by(nil :: any, natural)
		end).toThrow("Bad f")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			Ordering.by(length, subtract :: any)
		end).toThrow("Bad ordering")
		expect(function()
			Ordering.by(length, {} :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Ordering.fromLessThan(lessThan)", function()
	local function isShorter(a: string, b: string): boolean
		return #a < #b
	end

	it("should order a value before the ones it is less than", function()
		local ordering = Ordering.fromLessThan(isShorter)

		expect(ordering:Compare("a", "bb")).toBe(-1)
		expect(ordering:Compare("bb", "a")).toBe(1)
	end)

	it("should treat values as equivalent when neither is less than the other", function()
		local ordering = Ordering.fromLessThan(isShorter)

		expect(ordering:Compare("aa", "bb")).toBe(0)
		expect(ordering:Equiv("aa", "bb")).toBe(true)
	end)

	it("should call lessThan once when a is less than b", function()
		local seen: { any } = {}
		local ordering = Ordering.fromLessThan(function(a: string, b: string)
			table.insert(seen, a)
			table.insert(seen, b)
			return #a < #b
		end)

		expect(#seen).toBe(0)

		ordering:Compare("a", "bb")

		expect(seen).toEqual({ "a", "bb" })
	end)

	it("should call lessThan again with the values swapped otherwise", function()
		local seen: { any } = {}
		local ordering = Ordering.fromLessThan(function(a: string, b: string)
			table.insert(seen, a)
			table.insert(seen, b)
			return #a < #b
		end)

		ordering:Compare("bb", "a")

		expect(seen).toEqual({ "bb", "a", "a", "bb" })
	end)

	it("should treat any truthy result as less than", function()
		local ordering = Ordering.fromLessThan(function(a: string, b: string): any
			return string.find(b, a, 1, true)
		end)

		expect(ordering:Compare("a", "b")).toBe(0)
		expect(ordering:Compare("ell", "hello")).toBe(-1)
		expect(ordering:Compare("hello", "ell")).toBe(1)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(Ordering.fromLessThan(isShorter) :: any)).toBe(true)
	end)

	it("should reject a lessThan that is not a function", function()
		expect(function()
			Ordering.fromLessThan(5 :: any)
		end).toThrow("Bad lessThan")
		expect(function()
			Ordering.fromLessThan(nil :: any)
		end).toThrow("Bad lessThan")
	end)
end)

describe("Ordering.option(ordering)", function()
	it("should sort None before every Some", function()
		local ordering = Ordering.option()

		expect(ordering:Compare(Option.none(), Option.some(1))).toBe(-1)
		expect(ordering:Compare(Option.some(1), Option.none())).toBe(1)
		expect(ordering:Compare(Option.none(), Option.some(-math.huge))).toBe(-1)
	end)

	it("should treat two Nones as equivalent", function()
		local ordering = Ordering.option()

		expect(ordering:Compare(Option.none(), Option.none())).toBe(0)
	end)

	it("should order two Somes by the values they hold", function()
		local ordering = Ordering.option()

		expect(ordering:Compare(Option.some(1), Option.some(2))).toBe(-1)
		expect(ordering:Compare(Option.some(2), Option.some(1))).toBe(1)
		expect(ordering:Compare(Option.some(2), Option.some(2))).toBe(0)
	end)

	it("should order the values held with the given ordering", function()
		local ordering = Ordering.option(Ordering.by(length))

		expect(ordering:Compare(Option.some("fig"), Option.some("pear"))).toBe(-1)
		expect(ordering:Compare(Option.some("pear"), Option.some("bear"))).toBe(0)
	end)

	it("should keep None first when the ordering of the values is reversed", function()
		local ordering = Ordering.option(Ordering.natural():Reverse())

		expect(ordering:Compare(Option.some(1), Option.some(2))).toBe(1)
		expect(ordering:Compare(Option.none(), Option.some(1))).toBe(-1)
		expect(ordering:Compare(Option.some(1), Option.none())).toBe(1)
	end)

	it("should sort None last when the option ordering itself is reversed", function()
		local ordering = Ordering.option():Reverse()

		expect(ordering:Compare(Option.none(), Option.some(1))).toBe(1)
		expect(ordering:Compare(Option.some(1), Option.some(2))).toBe(1)
	end)

	it("should not compare values when either side is None", function()
		local calls = 0
		local ordering = Ordering.option(Ordering.new(function(a: number, b: number)
			calls += 1
			return a - b
		end))

		ordering:Compare(Option.none(), Option.some(1))
		ordering:Compare(Option.some(1), Option.none())
		ordering:Compare(Option.none(), Option.none())

		expect(calls).toBe(0)

		ordering:Compare(Option.some(1), Option.some(2))

		expect(calls).toBe(1)
	end)

	it("should treat a Some that holds nil as a Some", function()
		local seen: { any } = {}
		local ordering = Ordering.option(Ordering.new(function(a: any, b: any)
			table.insert(seen, a == nil)
			table.insert(seen, b == nil)
			return 0
		end))

		expect(ordering:Compare(Option.none(), Option.some(nil))).toBe(-1)
		expect(ordering:Compare(Option.some(nil), Option.none())).toBe(1)
		expect(#seen).toBe(0)
		expect(ordering:Compare(Option.some(nil), Option.some(nil))).toBe(0)
		expect(seen).toEqual({ true, true })
	end)

	it("should order options that hold options", function()
		local ordering: Ordering.Ordering<any> = Ordering.option(Ordering.option())

		expect(ordering:Compare(Option.none(), Option.some(Option.none()))).toBe(-1)
		expect(ordering:Compare(Option.some(Option.none()), Option.some(Option.some(1)))).toBe(-1)
		expect(ordering:Compare(Option.some(Option.some(2)), Option.some(Option.some(1)))).toBe(1)
		expect(ordering:Compare(Option.some(Option.none()), Option.some(Option.none()))).toBe(0)
		expect(function()
			ordering:Compare(Option.some(1), Option.some(Option.some(1)))
		end).toThrow("[Ordering.option] - expected an Option, got number")
	end)

	it("should put NaN last among the Somes with the natural ordering", function()
		local ordering = Ordering.option()

		expect(ordering:Compare(Option.some(NAN), Option.some(math.huge))).toBe(1)
		expect(ordering:Compare(Option.none(), Option.some(NAN))).toBe(-1)
		expect(ordering:Compare(Option.some(NAN), Option.some(NAN))).toBe(0)
	end)

	it("should find two Somes equivalent when the ordering of the values returns NaN", function()
		local ordering = Ordering.option(Ordering.new(subtract))

		expect(ordering:Compare(Option.some(math.huge), Option.some(math.huge))).toBe(0)
		expect(ordering:Equiv(Option.some(math.huge), Option.some(math.huge))).toBe(true)
		expect(ordering:Compare(Option.none(), Option.some(math.huge))).toBe(-1)
		expect(ordering:Compare(Option.some(1), Option.some(math.huge))).toBeLessThan(0)
	end)

	it("should reject values that are not options", function()
		local ordering: Ordering.Ordering<any> = Ordering.option()

		expect(function()
			ordering:Compare(1, Option.some(1))
		end).toThrow("[Ordering.option] - expected an Option, got number")
		expect(function()
			ordering:Compare(Option.some(1), "one")
		end).toThrow("[Ordering.option] - expected an Option, got string")
		expect(function()
			ordering:Compare(nil, Option.none())
		end).toThrow("[Ordering.option] - expected an Option, got nil")
		expect(function()
			ordering:Compare(Option.none(), {})
		end).toThrow("[Ordering.option] - expected an Option, got table")
		expect(function()
			ordering:Compare(Option.none(), Tuple.new(1))
		end).toThrow("[Ordering.option] - expected an Option, got table")
	end)

	it("should reject values that are not options when it is part of another ordering", function()
		local reversed: Ordering.Ordering<any> = Ordering.option():Reverse()
		local byKey = Ordering.by(identity, Ordering.option() :: any)

		expect(function()
			reversed:Compare(1, Option.none())
		end).toThrow("[Ordering.option] - expected an Option, got number")
		expect(function()
			byKey:Compare(1, 2)
		end).toThrow("[Ordering.option] - expected an Option, got number")
	end)

	it("should be immutable", function()
		expect(table.isfrozen(Ordering.option() :: any)).toBe(true)
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			Ordering.option(subtract :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Ordering.tuple(...)", function()
	it("should let the first field decide", function()
		local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural())

		expect(ordering:Compare(Tuple.new(1, "z"), Tuple.new(2, "a"))).toBe(-1)
		expect(ordering:Compare(Tuple.new(2, "a"), Tuple.new(1, "z"))).toBe(1)
	end)

	it("should break ties with the later fields", function()
		local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural(), Ordering.natural())

		expect(ordering:Compare(Tuple.new(1, "a", 5), Tuple.new(1, "b", 0))).toBe(-1)
		expect(ordering:Compare(Tuple.new(1, "a", 5), Tuple.new(1, "a", 0))).toBe(1)
	end)

	it("should treat tuples as equivalent when every field is", function()
		local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural())

		expect(ordering:Compare(Tuple.new(1, "a"), Tuple.new(1, "a"))).toBe(0)
		expect(ordering:Equiv(Tuple.new(1, "a"), Tuple.new(1, "a"))).toBe(true)
	end)

	it("should order each field with its own ordering", function()
		local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural():Reverse())

		expect(ordering:Compare(Tuple.new(1, "a"), Tuple.new(2, "a"))).toBe(-1)
		expect(ordering:Compare(Tuple.new(1, "a"), Tuple.new(1, "b"))).toBe(1)
		expect(ordering:Compare(Tuple.new(1, "b"), Tuple.new(1, "a"))).toBe(-1)
	end)

	it("should not compare the later fields once a field decides", function()
		local firstCalls = 0
		local secondCalls = 0
		local ordering = Ordering.tuple(
			Ordering.new(function(a: number, b: number)
				firstCalls += 1
				return a - b
			end),
			Ordering.new(function(a: number, b: number)
				secondCalls += 1
				return a - b
			end)
		)

		ordering:Compare(Tuple.new(1, 5), Tuple.new(2, 5))

		expect(firstCalls).toBe(1)
		expect(secondCalls).toBe(0)

		ordering:Compare(Tuple.new(1, 5), Tuple.new(1, 6))

		expect(firstCalls).toBe(2)
		expect(secondCalls).toBe(1)
	end)

	it("should let a later field decide when an earlier field compares as NaN", function()
		local ordering = Ordering.tuple(Ordering.new(subtract), Ordering.natural())

		expect(ordering:Compare(Tuple.new(math.huge, "a"), Tuple.new(math.huge, "b"))).toBe(-1)
		expect(ordering:Compare(Tuple.new(math.huge, "b"), Tuple.new(math.huge, "a"))).toBe(1)
		expect(ordering:Compare(Tuple.new(math.huge, "a"), Tuple.new(math.huge, "a"))).toBe(0)
		expect(ordering:Compare(Tuple.new(1, "b"), Tuple.new(math.huge, "a"))).toBeLessThan(0)
	end)

	it("should let a later field decide when an earlier field compares as negative zero", function()
		local ordering = Ordering.tuple(returning(-0), Ordering.natural())

		expect(ordering:Compare(Tuple.new(1, "a"), Tuple.new(2, "b"))).toBe(-1)
		expect(ordering:Compare(Tuple.new(1, "b"), Tuple.new(2, "a"))).toBe(1)
	end)

	it("should find tuples equivalent when every field compares as NaN", function()
		local ordering = Ordering.tuple(returning(NAN), returning(NAN))

		expect(ordering:Compare(Tuple.new(1, 2), Tuple.new(3, 4))).toBe(0)
		expect(ordering:Equiv(Tuple.new(1, 2), Tuple.new(3, 4))).toBe(true)
	end)

	it("should error when the ordering of a field that is compared does not return a number", function()
		local firstBroken = Ordering.tuple(returning("1"), Ordering.natural())
		local lastBroken = Ordering.tuple(Ordering.natural(), returning("1"))

		expect(function()
			firstBroken:Compare(Tuple.new(1, "a"), Tuple.new(1, "b"))
		end).toThrow(COMPARE_ERROR)
		expect(function()
			lastBroken:Compare(Tuple.new(1, 1), Tuple.new(1, 2))
		end).toThrow(COMPARE_ERROR)
		expect(lastBroken:Compare(Tuple.new(1, 1), Tuple.new(2, 2))).toBe(-1)
	end)

	it("should order tuples of one field", function()
		local ordering = Ordering.tuple(Ordering.natural())

		expect(ordering:Compare(Tuple.new(1), Tuple.new(2))).toBe(-1)
		expect(ordering:Compare(Tuple.new(2), Tuple.new(2))).toBe(0)
	end)

	it("should treat empty tuples as equivalent when given no orderings", function()
		local ordering = Ordering.tuple()

		expect(ordering:Compare(Tuple.new(), Tuple.new())).toBe(0)
		expect(function()
			ordering:Compare(Tuple.new(1), Tuple.new(1))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 0, got a Tuple of 1")
	end)

	it("should order fields that hold other values with an ordering", function()
		local ordering = Ordering.tuple(Ordering.option(), Ordering.tuple(Ordering.natural()))

		expect(ordering:Compare(Tuple.new(Option.none(), Tuple.new(9)), Tuple.new(Option.some(1), Tuple.new(0)))).toBe(
			-1
		)
		expect(ordering:Compare(Tuple.new(Option.some(1), Tuple.new(9)), Tuple.new(Option.some(1), Tuple.new(0)))).toBe(
			1
		)
	end)

	it("should hand fields that are nil to the ordering of that field", function()
		local nilFirst = Ordering.new(function(a: number?, b: number?): number
			if a == nil or b == nil then
				return if a == b then 0 elseif a == nil then -1 else 1
			end

			return a - b
		end)
		local ordering = Ordering.tuple(nilFirst, Ordering.natural())

		expect(ordering:Compare(Tuple.new(nil, 1), Tuple.new(5, 0))).toBe(-1)
		expect(ordering:Compare(Tuple.new(5, 0), Tuple.new(nil, 1))).toBe(1)
		expect(ordering:Compare(Tuple.new(nil, 1), Tuple.new(nil, 2))).toBe(-1)
		expect(ordering:Compare(Tuple.new(1, nil), Tuple.new(2, nil))).toBe(-1)
		expect(function()
			ordering:Compare(Tuple.new(1, nil), Tuple.new(1, nil))
		end).toThrow("attempt to compare")
		expect(function()
			ordering:Compare(Tuple.new(1), Tuple.new(1, nil))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 2, got a Tuple of 1")
	end)

	it("should reject values that are not tuples", function()
		local ordering: Ordering.Ordering<any> = Ordering.tuple(Ordering.natural())

		expect(function()
			ordering:Compare(1, Tuple.new(1))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 1, got number")
		expect(function()
			ordering:Compare(Tuple.new(1), { 1 })
		end).toThrow("[Ordering.tuple] - expected a Tuple of 1, got table")
		expect(function()
			ordering:Compare(nil, Tuple.new(1))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 1, got nil")
		expect(function()
			ordering:Compare(Tuple.new(1), Option.some(1))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 1, got table")
	end)

	it("should reject tuples that do not have one field per ordering", function()
		local ordering = Ordering.tuple(Ordering.natural(), Ordering.natural())

		expect(function()
			ordering:Compare(Tuple.new(1), Tuple.new(1, 2))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 2, got a Tuple of 1")
		expect(function()
			ordering:Compare(Tuple.new(1, 2), Tuple.new(1, 2, 3))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 2, got a Tuple of 3")
		expect(function()
			ordering:Compare(Tuple.new(), Tuple.new(1, 2))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 2, got a Tuple of 0")
	end)

	it("should check both tuples before it compares any field", function()
		local calls = 0
		local ordering = Ordering.tuple(Ordering.new(function(a: number, b: number)
			calls += 1
			return a - b
		end))

		expect(function()
			ordering:Compare(Tuple.new(1), Tuple.new(2, 3))
		end).toThrow("[Ordering.tuple] - expected a Tuple of 1, got a Tuple of 2")
		expect(calls).toBe(0)
	end)

	it("should be immutable", function()
		expect(table.isfrozen(Ordering.tuple(Ordering.natural()) :: any)).toBe(true)
	end)

	it("should reject arguments that are not orderings", function()
		expect(function()
			Ordering.tuple(Ordering.natural(), subtract :: any)
		end).toThrow("Bad ordering")
		expect(function()
			Ordering.tuple(Ordering.natural(), nil :: any, Ordering.natural())
		end).toThrow("Bad ordering")
		expect(function()
			Ordering.tuple(Ordering.natural(), nil :: any)
		end).toThrow("Bad ordering")
		expect(function()
			Ordering.tuple(nil :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Ordering.isOrdering(value)", function()
	it("should accept orderings", function()
		expect(Ordering.isOrdering(Ordering.natural())).toBe(true)
		expect(Ordering.isOrdering(Ordering.new(subtract))).toBe(true)
		expect(Ordering.isOrdering(Ordering.by(length))).toBe(true)
		expect(Ordering.isOrdering(Ordering.natural():Reverse())).toBe(true)
		expect(Ordering.isOrdering(Ordering.option())).toBe(true)
		expect(Ordering.isOrdering(Ordering.tuple())).toBe(true)
	end)

	it("should reject other values", function()
		expect(Ordering.isOrdering(nil)).toBe(false)
		expect(Ordering.isOrdering(1)).toBe(false)
		expect(Ordering.isOrdering("Ordering")).toBe(false)
		expect(Ordering.isOrdering(subtract)).toBe(false)
		expect(Ordering.isOrdering({})).toBe(false)
		expect(Ordering.isOrdering({ _compare = subtract })).toBe(false)
		expect(Ordering.isOrdering(Option.some(1))).toBe(false)
		expect(Ordering.isOrdering(Tuple.new(1))).toBe(false)
	end)
end)

describe("Ordering:Compare(a, b)", function()
	it("should return a negative number, zero or a positive number", function()
		local byLength = Ordering.new(function(a: string, b: string)
			return #a - #b
		end)

		expect(byLength:Compare("fig", "pear")).toBeLessThan(0)
		expect(byLength:Compare("pear", "bear")).toBe(0)
		expect(byLength:Compare("pear", "fig")).toBeGreaterThan(0)
	end)

	it("should read any negative number as before and any positive number as after", function()
		expect(returning(-0.25):Lt(1, 2)).toBe(true)
		expect(returning(-math.huge):Lt(1, 2)).toBe(true)
		expect(returning(0.25):Gt(1, 2)).toBe(true)
		expect(returning(math.huge):Gt(1, 2)).toBe(true)
	end)

	it("should return plain zero when the compare function returns negative zero", function()
		local negated = Ordering.new(function(a: number, b: number)
			return -(a - b)
		end)

		expect(returning(-0):Equiv(1, 2)).toBe(true)
		expect(1 / returning(-0):Compare(1, 2)).toBe(math.huge)
		expect(1 / negated:Compare(2, 2)).toBe(math.huge)
		expect(1 / negated:OrElse(negated):Compare(2, 2)).toBe(math.huge)
		expect(1 / negated:Reverse():Compare(2, 2)).toBe(math.huge)
	end)

	it("should error when the compare function does not return a number", function()
		local results: { any } = { "1", true, false, {}, subtract }

		for _, result in results do
			expect(function()
				returning(result):Compare(1, 2)
			end).toThrow(COMPARE_ERROR)
		end
	end)

	it("should error when the compare function returns nothing", function()
		expect(function()
			returning(nil):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
	end)

	it("should error when the compare function returns no value at all", function()
		local silent: Ordering.Ordering<number> = Ordering.new(nothing :: any)

		expect(function()
			silent:Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			silent:Reverse():Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			silent:OrElse(Ordering.natural()):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.tuple(silent, Ordering.natural()):Compare(Tuple.new(1, 1), Tuple.new(1, 2))
		end).toThrow(COMPARE_ERROR)
	end)

	it("should read a compare function that returns NaN as a tie", function()
		expect(returning(NAN):Compare(1, 2)).toBe(0)
		expect(returning(-NAN):Compare(1, 2)).toBe(0)
		expect(Ordering.new(subtract):Compare(math.huge, math.huge)).toBe(0)
		expect(Ordering.new(subtract):Compare(-math.huge, -math.huge)).toBe(0)
	end)

	it("should read NaN as a tie in every ordering built from the compare function", function()
		local tied = returning(NAN)

		expect(tied:Reverse():Compare(1, 2)).toBe(0)
		expect(tied:On(identity):Compare(1, 2)).toBe(0)
		expect(Ordering.by(identity, tied):Compare(1, 2)).toBe(0)
		expect(tied:OrElse(tied):Compare(1, 2)).toBe(0)
		expect(tied:OrElseBy(identity, tied):Compare(1, 2)).toBe(0)
		expect(Ordering.option(tied):Compare(Option.some(1), Option.some(2))).toBe(0)
		expect(Ordering.tuple(tied, tied):Compare(Tuple.new(1, 1), Tuple.new(2, 2))).toBe(0)
	end)

	it("should sort like the compare function itself when that returns NaN for equal infinities", function()
		type Ranked = { name: string, rank: number }

		local a: Ranked = { name = "a", rank = math.huge }
		local b: Ranked = { name = "b", rank = math.huge }
		local low: Ranked = { name = "low", rank = 1 }
		local c: Ranked = { name = "c", rank = math.huge }
		local function byRank(x: Ranked, y: Ranked): number
			return x.rank - y.rank
		end
		local ordering = Ordering.new(byRank)

		local direct = ScalaArrayOps.sorted({ a, b, low, c }, byRank)
		local throughOrdering = ScalaArrayOps.sorted({ a, b, low, c }, function(x: Ranked, y: Ranked)
			return ordering:Compare(x, y)
		end)

		expect(namesOf(direct)).toEqual({ "low", "a", "b", "c" })
		expect(namesOf(throughOrdering)).toEqual({ "low", "a", "b", "c" })
	end)

	it("should keep tied elements in order through every ordering built from such a compare function", function()
		local a: Entry = { name = "a", score = math.huge }
		local b: Entry = { name = "b", score = math.huge }
		local low: Entry = { name = "low", score = 1 }
		local c: Entry = { name = "c", score = math.huge }
		local ordering = Ordering.new(scoreDifference)
		local function sortedNames(sorting: Ordering.Ordering<Entry>): { string }
			return namesOf(ScalaArrayOps.sorted({ a, b, low, c }, function(x: Entry, y: Entry)
				return sorting:Compare(x, y)
			end))
		end

		expect(sortedNames(Ordering.by(scoreOf, Ordering.new(subtract)))).toEqual({ "low", "a", "b", "c" })
		expect(sortedNames(Ordering.new(subtract):On(scoreOf))).toEqual({ "low", "a", "b", "c" })
		expect(sortedNames(ordering:Reverse())).toEqual({ "a", "b", "c", "low" })
		expect(sortedNames(ordering:OrElse(Ordering.by(nameOf):Reverse()))).toEqual({ "low", "c", "b", "a" })
		expect(sortedNames(ordering:OrElseBy(nameOf, Ordering.natural():Reverse()))).toEqual({ "low", "c", "b", "a" })
	end)

	it("should sort every array like the compare function it wraps", function()
		type Ranked = { rank: number }

		local ranks = { 1, math.huge, -math.huge, NAN }
		local base = #ranks
		local compares: { (a: Ranked, b: Ranked) -> number } = {
			function(a: Ranked, b: Ranked): number
				return a.rank - b.rank
			end,
			function(a: Ranked, b: Ranked): number
				return -(a.rank - b.rank)
			end,
			function(a: Ranked, b: Ranked): number
				return (a.rank - b.rank) * math.huge
			end,
			function(_a: Ranked, _b: Ranked): number
				return NAN
			end,
		}
		local sorts = 0
		local differences = 0

		for _, compare in compares do
			local ordering = Ordering.new(compare)
			local function throughOrdering(a: Ranked, b: Ranked): number
				return ordering:Compare(a, b)
			end

			for size = 0, 5 do
				for code = 0, base ^ size - 1 do
					local array: { Ranked } = table.create(size)
					local rest = code
					for index = 1, size do
						array[index] = { rank = ranks[rest % base + 1] }
						rest //= base
					end

					local direct = ScalaArrayOps.sorted(array, compare)
					local wrapped = ScalaArrayOps.sorted(array, throughOrdering)
					sorts += 1
					for index = 1, size do
						if not rawequal(direct[index], wrapped[index]) then
							differences += 1
						end
					end
				end
			end
		end

		expect(sorts).toBe(5460)
		expect(differences).toBe(0)
	end)

	it("should check a compare function that other orderings are built from", function()
		local broken = returning("1")

		expect(function()
			broken:Reverse():Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:On(identity):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:OrElse(Ordering.natural()):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.new(subtract):OrElse(broken):Compare(1, 1)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:OrElseBy(identity):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.new(subtract):OrElseBy(identity, broken):Compare(1, 1)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.by(identity, broken):Compare(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.option(broken):Compare(Option.some(1), Option.some(2))
		end).toThrow(COMPARE_ERROR)
		expect(function()
			Ordering.tuple(broken):Compare(Tuple.new(1), Tuple.new(2))
		end).toThrow(COMPARE_ERROR)
	end)

	it("should be checked by every method that compares", function()
		local broken = returning("1")

		expect(function()
			broken:Lt(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Gt(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Lteq(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Gteq(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Equiv(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Max(1, 2)
		end).toThrow(COMPARE_ERROR)
		expect(function()
			broken:Min(1, 2)
		end).toThrow(COMPARE_ERROR)
	end)

	it("should let an error thrown by the compare function through", function()
		local ordering = Ordering.new(function(_a: number, _b: number): number
			error("the compare function failed")
		end)

		expect(function()
			ordering:Compare(1, 2)
		end).toThrow("the compare function failed")
	end)

	it("should compare again after the compare function has thrown", function()
		local failing = true
		local ordering = Ordering.new(function(a: number, b: number): number
			if failing then
				error("the compare function failed")
			end

			return a - b
		end)
		local reversed = ordering:Reverse()

		expect(function()
			reversed:Compare(1, 2)
		end).toThrow("the compare function failed")

		failing = false

		expect(ordering:Compare(1, 2)).toBeLessThan(0)
		expect(reversed:Compare(1, 2)).toBeGreaterThan(0)
	end)

	it("should call the compare function with the two values and nothing else", function()
		local counts: { number } = {}
		local counting = countingArguments(counts)
		local loose: any = counting

		counting:Compare(1, 2)
		counting:Reverse():Compare(1, 2)
		counting:On(identity):Compare(1, 2)
		counting:OrElse(counting):Compare(1, 2)
		counting:OrElseBy(identity, counting):Compare(1, 2)
		Ordering.by(identity, counting):Compare(1, 2)
		Ordering.option(counting):Compare(Option.some(1), Option.some(2))
		Ordering.tuple(counting, counting):Compare(Tuple.new(1, 1), Tuple.new(2, 2))
		loose:Compare(1, 2, 3)
		loose:Lt(1, 2, 3)

		expect(counts).toEqual({ 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2 })
	end)

	it("should return only the first value that the compare function returns", function()
		local ordering = Ordering.new(function(a: number, b: number): ...any
			return a - b, "spare"
		end :: any)

		expect(select("#", ordering:Compare(1, 2))).toBe(1)
		expect(select("#", ordering:Compare(2, 2))).toBe(1)
		expect(select("#", ordering:Reverse():Compare(1, 2))).toBe(1)
		expect(ordering:Reverse():Compare(1, 2)).toBe(1)
	end)

	it("should return exactly one value from every ordering built from such a compare function", function()
		local spare: Ordering.Ordering<number> = Ordering.new(subtractWithSpare :: any)

		expect(select("#", spare:On(identity):Compare(1, 2))).toBe(1)
		expect(select("#", Ordering.by(identity, spare):Compare(1, 2))).toBe(1)
		expect(select("#", spare:OrElse(spare):Compare(1, 2))).toBe(1)
		expect(select("#", spare:OrElse(spare):Compare(2, 2))).toBe(1)
		expect(select("#", spare:OrElseBy(identity, spare):Compare(1, 2))).toBe(1)
		expect(select("#", spare:OrElseBy(identity, spare):Compare(2, 2))).toBe(1)
		expect(select("#", Ordering.option(spare):Compare(Option.some(1), Option.some(2)))).toBe(1)
		expect(select("#", Ordering.tuple(spare, spare):Compare(Tuple.new(1, 1), Tuple.new(1, 2)))).toBe(1)
		expect(spare:OrElse(spare):Compare(1, 2)).toBe(-1)
		expect(Ordering.tuple(spare, spare):Compare(Tuple.new(1, 1), Tuple.new(1, 2))).toBe(-1)
	end)

	it("should let a compare function compare with the ordering it belongs to", function()
		type Node = { value: number, next: Node? }

		local ordering: Ordering.Ordering<Node>
		ordering = Ordering.new(function(a: Node, b: Node): number
			if a.value ~= b.value then
				return a.value - b.value
			end

			local nextA, nextB = a.next, b.next
			if nextA and nextB then
				return ordering:Compare(nextA, nextB)
			end

			return if nextA then 1 elseif nextB then -1 else 0
		end)

		local short: Node = { value = 1, next = { value = 2 } }
		local long: Node = { value = 1, next = { value = 2, next = { value = 0 } } }
		local high: Node = { value = 1, next = { value = 3 } }

		expect(ordering:Compare(short, long)).toBe(-1)
		expect(ordering:Compare(high, long)).toBe(1)
		expect(ordering:Compare(short, short)).toBe(0)
		expect(rawequal(ordering:Max(short, high), high)).toBe(true)
	end)

	it("should let the compare function yield", function()
		local ordering = Ordering.new(function(a: number, b: number): number
			coroutine.yield("waiting")

			return a - b
		end)
		local thread = coroutine.create(function(): number
			return ordering:Reverse():OrElse(Ordering.natural()):Compare(1, 2)
		end)

		local _, first = coroutine.resume(thread)

		expect(first).toBe("waiting")
		expect(coroutine.status(thread)).toBe("suspended")

		local _, second = coroutine.resume(thread)

		expect(second).toBe(1)
		expect(coroutine.status(thread)).toBe("dead")
	end)
end)

describe("Ordering:Lt(a, b)", function()
	it("should be true only when a sorts before b", function()
		expect(natural:Lt(1, 2)).toBe(true)
		expect(natural:Lt(2, 2)).toBe(false)
		expect(natural:Lt(3, 2)).toBe(false)
	end)

	it("should follow the ordering rather than the < operator", function()
		local descending = Ordering.natural():Reverse()

		expect(descending:Lt(2, 1)).toBe(true)
		expect(descending:Lt(1, 2)).toBe(false)
	end)

	it("should be false when the compare function returns NaN", function()
		expect(returning(NAN):Lt(1, 2)).toBe(false)
		expect(Ordering.new(subtract):Lt(math.huge, math.huge)).toBe(false)
	end)

	it("should sort with table.sort when the compare function returns NaN for equal infinities", function()
		local ordering = Ordering.new(subtract)
		local values = { math.huge, 1, math.huge, -math.huge, 3, math.huge }

		table.sort(values, function(a: number, b: number)
			return ordering:Lt(a, b)
		end)

		expect(values).toEqual({ -math.huge, 1, 3, math.huge, math.huge, math.huge })
	end)

	it("should sort an array when used as the comparator of table.sort", function()
		local leaderboard = Ordering.by(scoreOf):Reverse():OrElseBy(nameOf)
		local entries: { Entry } = {
			{ name = "Bo", score = 20 },
			{ name = "Cy", score = 35 },
			{ name = "Al", score = 20 },
			{ name = "Di", score = 5 },
		}

		table.sort(entries, function(a: Entry, b: Entry)
			return leaderboard:Lt(a, b)
		end)

		local names = {}
		for index, entry in entries do
			names[index] = entry.name
		end

		expect(names).toEqual({ "Cy", "Al", "Bo", "Di" })
	end)
end)

describe("Ordering:Gt(a, b)", function()
	it("should be true only when a sorts after b", function()
		expect(natural:Gt(1, 2)).toBe(false)
		expect(natural:Gt(2, 2)).toBe(false)
		expect(natural:Gt(3, 2)).toBe(true)
	end)

	it("should follow the ordering rather than the > operator", function()
		local byLength = Ordering.by(length)

		expect(byLength:Gt("pear", "zip")).toBe(true)
		expect(byLength:Gt("zip", "pear")).toBe(false)
	end)

	it("should be false when the compare function returns NaN", function()
		expect(returning(NAN):Gt(1, 2)).toBe(false)
		expect(Ordering.new(subtract):Gt(math.huge, math.huge)).toBe(false)
	end)
end)

describe("Ordering:Lteq(a, b)", function()
	it("should be true when a sorts before b or is equivalent to it", function()
		expect(natural:Lteq(1, 2)).toBe(true)
		expect(natural:Lteq(2, 2)).toBe(true)
		expect(natural:Lteq(3, 2)).toBe(false)
	end)

	it("should be true for different values the ordering finds equivalent", function()
		local byLength = Ordering.by(length)

		expect(byLength:Lteq("pear", "bear")).toBe(true)
		expect(byLength:Lteq("bear", "pear")).toBe(true)
	end)

	it("should be true when the compare function returns NaN", function()
		expect(returning(NAN):Lteq(1, 2)).toBe(true)
		expect(Ordering.new(subtract):Lteq(math.huge, math.huge)).toBe(true)
	end)
end)

describe("Ordering:Gteq(a, b)", function()
	it("should be true when a sorts after b or is equivalent to it", function()
		expect(natural:Gteq(1, 2)).toBe(false)
		expect(natural:Gteq(2, 2)).toBe(true)
		expect(natural:Gteq(3, 2)).toBe(true)
	end)

	it("should be true for different values the ordering finds equivalent", function()
		local byLength = Ordering.by(length)

		expect(byLength:Gteq("pear", "bear")).toBe(true)
		expect(byLength:Gteq("bear", "pear")).toBe(true)
	end)

	it("should be true when the compare function returns NaN", function()
		expect(returning(NAN):Gteq(1, 2)).toBe(true)
		expect(Ordering.new(subtract):Gteq(math.huge, math.huge)).toBe(true)
	end)
end)

describe("Ordering:Equiv(a, b)", function()
	it("should be true only when neither value sorts before the other", function()
		expect(natural:Equiv(1, 2)).toBe(false)
		expect(natural:Equiv(2, 2)).toBe(true)
		expect(natural:Equiv(3, 2)).toBe(false)
	end)

	it("should not be the same as ==", function()
		local byLength = Ordering.by(length)

		expect(byLength:Equiv("pear", "bear")).toBe(true)
		expect(byLength:Equiv("pear", "fig")).toBe(false)
	end)

	it("should be true when the compare function returns NaN", function()
		expect(returning(NAN):Equiv(1, 2)).toBe(true)
		expect(Ordering.new(subtract):Equiv(math.huge, math.huge)).toBe(true)
	end)
end)

describe("Ordering:Max(a, b)", function()
	it("should return the value that sorts last", function()
		expect(natural:Max(1, 2)).toBe(2)
		expect(natural:Max(2, 1)).toBe(2)
		expect(natural:Max("apple", "banana")).toBe("banana")
		expect(natural:Max(2, 2)).toBe(2)
	end)

	it("should return a when the values are equivalent", function()
		local first: Entry = { name = "first", score = 1 }
		local second: Entry = { name = "second", score = 1 }
		local byScore = Ordering.by(scoreOf)

		expect(rawequal(byScore:Max(first, second), first)).toBe(true)
		expect(rawequal(byScore:Max(second, first), second)).toBe(true)
	end)

	it("should return a when the compare function returns NaN", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local ordering = Ordering.new(scoreDifference)

		expect(rawequal(ordering:Max(first, second), first)).toBe(true)
		expect(rawequal(ordering:Max(second, first), second)).toBe(true)
		expect(returning(NAN):Max(1, 2)).toBe(1)
		expect(returning(NAN):Max(2, 1)).toBe(2)
	end)

	it("should follow the ordering", function()
		local byLength = Ordering.by(length)

		expect(byLength:Max("zip", "pear")).toBe("pear")
		expect(byLength:Max("pear", "zip")).toBe("pear")
	end)

	it("should return a value that is false or nil", function()
		local equivalent: Ordering.Ordering<any> = returning(0)
		local falseLast = Ordering.by(function(flag: boolean)
			return if flag then 0 else 1
		end)

		expect(equivalent:Max(false, true)).toBe(false)
		expect(equivalent:Max(nil, 1)).toBeNil()
		expect(falseLast:Max(false, true)).toBe(false)
		expect(falseLast:Max(true, false)).toBe(false)
	end)
end)

describe("Ordering:Min(a, b)", function()
	it("should return the value that sorts first", function()
		expect(natural:Min(1, 2)).toBe(1)
		expect(natural:Min(2, 1)).toBe(1)
		expect(natural:Min("apple", "banana")).toBe("apple")
		expect(natural:Min(2, 2)).toBe(2)
	end)

	it("should return a when the values are equivalent", function()
		local first: Entry = { name = "first", score = 1 }
		local second: Entry = { name = "second", score = 1 }
		local byScore = Ordering.by(scoreOf)

		expect(rawequal(byScore:Min(first, second), first)).toBe(true)
		expect(rawequal(byScore:Min(second, first), second)).toBe(true)
	end)

	it("should return a when the compare function returns NaN", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local ordering = Ordering.new(scoreDifference)

		expect(rawequal(ordering:Min(first, second), first)).toBe(true)
		expect(rawequal(ordering:Min(second, first), second)).toBe(true)
		expect(returning(NAN):Min(1, 2)).toBe(1)
		expect(returning(NAN):Min(2, 1)).toBe(2)
	end)

	it("should follow the ordering", function()
		local byLength = Ordering.by(length)

		expect(byLength:Min("zip", "pear")).toBe("zip")
		expect(byLength:Min("pear", "zip")).toBe("zip")
	end)

	it("should return a value that is false or nil", function()
		local equivalent: Ordering.Ordering<any> = returning(0)
		local falseFirst = Ordering.by(function(flag: boolean)
			return if flag then 1 else 0
		end)

		expect(equivalent:Min(false, true)).toBe(false)
		expect(equivalent:Min(nil, 1)).toBeNil()
		expect(falseFirst:Min(false, true)).toBe(false)
		expect(falseFirst:Min(true, false)).toBe(false)
	end)
end)

describe("Ordering:Reverse()", function()
	it("should flip the order", function()
		local descending = Ordering.natural():Reverse()

		expect(descending:Compare(1, 2)).toBe(1)
		expect(descending:Compare(3, 2)).toBe(-1)
		expect(descending:Lt(3, 2)).toBe(true)
		expect(descending:Gt(1, 2)).toBe(true)
	end)

	it("should keep equivalent values equivalent", function()
		local longestFirst = Ordering.by(length):Reverse()

		expect(longestFirst:Compare("pear", "bear")).toBe(0)
		expect(longestFirst:Equiv("pear", "bear")).toBe(true)
	end)

	it("should keep a tie that the compare function gives as NaN", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local reversed = Ordering.new(scoreDifference):Reverse()

		expect(reversed:Compare(first, second)).toBe(0)
		expect(reversed:Equiv(first, second)).toBe(true)
		expect(reversed:Lt(first, second)).toBe(false)
		expect(reversed:Gt(first, second)).toBe(false)
		expect(rawequal(reversed:Max(first, second), first)).toBe(true)
		expect(rawequal(reversed:Min(first, second), first)).toBe(true)
		expect(returning(NAN):Reverse():Compare(1, 2)).toBe(0)
	end)

	it("should compare like the original ordering with the two values swapped", function()
		local words = { "", "a", "bb", "cc", "ddd" }
		local byLength = Ordering.by(length)
		local reversed = byLength:Reverse()

		for _, a in words do
			for _, b in words do
				expect(reversed:Compare(a, b)).toBe(byLength:Compare(b, a))
			end
		end
	end)

	it("should call the compare function with the two values swapped", function()
		local seen: { any } = {}
		local ordering = Ordering.new(function(a: number, b: number)
			table.insert(seen, a)
			table.insert(seen, b)
			return a - b
		end)

		ordering:Reverse():Compare(1, 2)

		expect(seen).toEqual({ 2, 1 })
	end)

	it("should return the original ordering when reversed twice", function()
		local ordering = Ordering.new(subtract)

		expect(rawequal(ordering:Reverse():Reverse(), ordering)).toBe(true)
		expect(rawequal(natural:Reverse():Reverse(), natural)).toBe(true)
	end)

	it("should return the same ordering every time", function()
		local ordering = Ordering.new(subtract)

		expect(rawequal(ordering:Reverse(), ordering:Reverse())).toBe(true)
		expect(rawequal(ordering:Reverse(), ordering)).toBe(false)
		expect(rawequal(natural:Reverse(), Ordering.natural():Reverse())).toBe(true)
	end)

	it("should order like one reversal after three", function()
		local once = Ordering.new(subtract):Reverse()
		local thrice = once:Reverse():Reverse()

		expect(rawequal(thrice, once)).toBe(true)
		expect(thrice:Compare(1, 2)).toBeGreaterThan(0)
		expect(thrice:Compare(2, 1)).toBeLessThan(0)
	end)

	it("should swap Max and Min and still return a for equivalent values", function()
		local first: Entry = { name = "first", score = 1 }
		local second: Entry = { name = "second", score = 1 }
		local lowest: Entry = { name = "lowest", score = 0 }
		local reversed = Ordering.by(scoreOf):Reverse()

		expect(rawequal(reversed:Max(first, lowest), lowest)).toBe(true)
		expect(rawequal(reversed:Min(first, lowest), first)).toBe(true)
		expect(rawequal(reversed:Max(first, second), first)).toBe(true)
		expect(rawequal(reversed:Min(second, first), second)).toBe(true)
	end)

	it("should leave the original ordering as it was", function()
		local ordering = Ordering.new(subtract)

		ordering:Reverse()

		expect(ordering:Compare(1, 2)).toBeLessThan(0)
		expect(ordering:Compare(2, 1)).toBeGreaterThan(0)
	end)

	it("should return an immutable ordering", function()
		expect(table.isfrozen(Ordering.new(subtract):Reverse() :: any)).toBe(true)
		expect(table.isfrozen(natural:Reverse() :: any)).toBe(true)
	end)

	it("should sort an array in the opposite order", function()
		local descending = Ordering.natural():Reverse()
		local values = { 3, 1, 4, 1, 5, 9, 2, 6 }

		table.sort(values, function(a: number, b: number)
			return descending:Lt(a, b)
		end)

		expect(values).toEqual({ 9, 6, 5, 4, 3, 2, 1, 1 })
	end)
end)

describe("Ordering:On(f)", function()
	it("should compare what f makes of each value", function()
		local byLength = Ordering.natural():On(length)

		expect(byLength:Compare("fig", "pear")).toBe(-1)
		expect(byLength:Compare("pear", "fig")).toBe(1)
		expect(byLength:Compare("pear", "bear")).toBe(0)
	end)

	it("should compare with this ordering", function()
		local longestFirst = Ordering.natural():Reverse():On(length)

		expect(longestFirst:Compare("fig", "pear")).toBe(1)
		expect(longestFirst:Compare("pear", "fig")).toBe(-1)
	end)

	it("should order like Ordering.by(f, ordering)", function()
		local words = { "", "a", "bb", "cc", "ddd" }
		local descending = Ordering.natural():Reverse()
		local on = descending:On(length)
		local by = Ordering.by(length, descending)

		for _, a in words do
			for _, b in words do
				expect(on:Compare(a, b)).toBe(by:Compare(a, b))
			end
		end
	end)

	it("should order like one On of the composed function after two", function()
		local entries: { Entry } = {
			{ name = "a", score = 1 },
			{ name = "bbb", score = 2 },
			{ name = "cc", score = 3 },
			{ name = "dd", score = 4 },
		}
		local twice = Ordering.natural():On(length):On(nameOf)
		local once = Ordering.natural():On(function(entry: Entry)
			return length(nameOf(entry))
		end)

		for _, a in entries do
			for _, b in entries do
				expect(twice:Compare(a, b)).toBe(once:Compare(a, b))
			end
		end
	end)

	it("should call f once for each value in a comparison", function()
		local seen: { any } = {}
		local byLength = Ordering.natural():On(function(text: string)
			table.insert(seen, text)
			return #text
		end)

		expect(#seen).toBe(0)

		byLength:Compare("fig", "pear")
		table.sort(seen)

		expect(seen).toEqual({ "fig", "pear" })
	end)

	it("should compare only the first value that f returns", function()
		local counts: { number } = {}
		local ordering = countingArguments(counts):On(withSpare)

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should compare nil in place of a value when f returns nothing", function()
		local counts: { number } = {}
		local ordering = countingArguments(counts):On(nothing :: any)

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should find values equivalent when this ordering returns NaN for what f makes of them", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local byScore = Ordering.new(subtract):On(scoreOf)

		expect(byScore:Compare(first, second)).toBe(0)
		expect(byScore:Equiv(first, second)).toBe(true)
		expect(rawequal(byScore:Max(first, second), first)).toBe(true)
		expect(rawequal(byScore:Min(first, second), first)).toBe(true)
	end)

	it("should leave the original ordering as it was", function()
		local ordering = Ordering.new(subtract)

		ordering:On(length)

		expect(ordering:Compare(1, 2)).toBeLessThan(0)
	end)

	it("should return an immutable ordering", function()
		expect(table.isfrozen(natural:On(length) :: any)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			natural:On(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			natural:On(nil :: any)
		end).toThrow("Bad f")
	end)
end)

describe("Ordering:OrElse(other)", function()
	it("should use this ordering where it tells the values apart", function()
		local ordering = Ordering.by(length):OrElse(Ordering.natural())

		expect(ordering:Compare("zip", "pear")).toBe(-1)
		expect(ordering:Compare("pear", "zip")).toBe(1)
	end)

	it("should break ties with the other ordering", function()
		local ordering = Ordering.by(length):OrElse(Ordering.natural())

		expect(ordering:Compare("bear", "pear")).toBe(-1)
		expect(ordering:Compare("pear", "bear")).toBe(1)
	end)

	it("should find values equivalent only when both orderings do", function()
		local ordering = Ordering.by(length):OrElse(Ordering.natural())

		expect(ordering:Compare("pear", "pear")).toBe(0)
		expect(ordering:Equiv("pear", "bear")).toBe(false)
	end)

	it("should not ask the other ordering unless there is a tie", function()
		local calls = 0
		local counted = Ordering.new(function(a: string, b: string)
			calls += 1
			return natural:Compare(a, b)
		end)
		local ordering = Ordering.by(length):OrElse(counted)

		ordering:Compare("zip", "pear")

		expect(calls).toBe(0)

		ordering:Compare("bear", "pear")

		expect(calls).toBe(1)
	end)

	it("should ask the other ordering when this one returns NaN", function()
		local calls = 0
		local byName = Ordering.new(function(a: Entry, b: Entry)
			calls += 1
			return natural:Compare(a.name, b.name)
		end)
		local ordering = Ordering.new(scoreDifference):OrElse(byName)
		local al: Entry = { name = "Al", score = math.huge }
		local bo: Entry = { name = "Bo", score = math.huge }
		local zed: Entry = { name = "Zed", score = 1 }

		expect(ordering:Compare(al, bo)).toBe(-1)
		expect(ordering:Compare(bo, al)).toBe(1)
		expect(ordering:Compare(al, al)).toBe(0)
		expect(calls).toBe(3)
		expect(ordering:Compare(zed, al)).toBeLessThan(0)
		expect(calls).toBe(3)
	end)

	it("should find values equivalent when the other ordering returns NaN", function()
		local ordering = natural:OrElse(returning(NAN))

		expect(ordering:Compare(1, 1)).toBe(0)
		expect(ordering:Equiv(1, 1)).toBe(true)
		expect(ordering:Compare(1, 2)).toBe(-1)
	end)

	it("should apply chained tie breakers in order", function()
		local first: Entry = { name = "b", score = 1 }
		local second: Entry = { name = "a", score = 2 }
		local third: Entry = { name = "a", score = 1 }
		local byNameThenScore = Ordering.by(nameOf):OrElse(Ordering.by(scoreOf))
		local byScoreThenName = Ordering.by(scoreOf):OrElse(Ordering.by(nameOf))

		expect(byNameThenScore:Compare(first, second)).toBe(1)
		expect(byNameThenScore:Compare(second, third)).toBe(1)
		expect(byScoreThenName:Compare(first, second)).toBe(-1)
		expect(byScoreThenName:Compare(first, third)).toBe(1)
	end)

	it("should be associative", function()
		local tuples = {
			Tuple.new(1, 1, 1),
			Tuple.new(1, 1, 2),
			Tuple.new(1, 2, 1),
			Tuple.new(2, 1, 1),
			Tuple.new(2, 2, 2),
		}
		local function field(index: number)
			return Ordering.by(function(tuple: any): number
				return tuple[index]
			end)
		end
		local left = field(1):OrElse(field(2)):OrElse(field(3))
		local right = field(1):OrElse(field(2):OrElse(field(3)))

		for _, a in tuples do
			for _, b in tuples do
				expect(left:Compare(a, b)).toBe(right:Compare(a, b))
			end
		end
	end)

	it("should leave both orderings as they were", function()
		local byLength = Ordering.by(length)
		local alphabetical = Ordering.natural()

		byLength:OrElse(alphabetical)

		expect(byLength:Compare("pear", "bear")).toBe(0)
		expect(alphabetical:Compare("zip", "pear")).toBe(1)
	end)

	it("should return an immutable ordering", function()
		expect(table.isfrozen(Ordering.by(length):OrElse(Ordering.natural()) :: any)).toBe(true)
	end)

	it("should reject an other that is not an ordering", function()
		expect(function()
			natural:OrElse(subtract :: any)
		end).toThrow("Bad other")
		expect(function()
			natural:OrElse(nil :: any)
		end).toThrow("Bad other")
	end)
end)

describe("Ordering:OrElseBy(f, ordering)", function()
	it("should use this ordering where it tells the values apart", function()
		local ordering = Ordering.by(scoreOf):OrElseBy(nameOf)
		local low: Entry = { name = "z", score = 1 }
		local high: Entry = { name = "a", score = 2 }

		expect(ordering:Compare(low, high)).toBe(-1)
		expect(ordering:Compare(high, low)).toBe(1)
	end)

	it("should break ties by the key with the natural ordering", function()
		local ordering = Ordering.by(scoreOf):OrElseBy(nameOf)
		local al: Entry = { name = "Al", score = 1 }
		local bo: Entry = { name = "Bo", score = 1 }

		expect(ordering:Compare(al, bo)).toBe(-1)
		expect(ordering:Compare(bo, al)).toBe(1)
		expect(ordering:Compare(al, al)).toBe(0)
	end)

	it("should order the keys with the given ordering", function()
		local ordering = Ordering.by(scoreOf):OrElseBy(nameOf, Ordering.natural():Reverse())
		local al: Entry = { name = "Al", score = 1 }
		local bo: Entry = { name = "Bo", score = 1 }

		expect(ordering:Compare(al, bo)).toBe(1)
		expect(ordering:Compare(bo, al)).toBe(-1)
	end)

	it("should not call f unless there is a tie", function()
		local seen: { any } = {}
		local ordering = Ordering.by(scoreOf):OrElseBy(function(entry: Entry)
			table.insert(seen, entry.name)
			return entry.name
		end)
		local al: Entry = { name = "Al", score = 1 }
		local bo: Entry = { name = "Bo", score = 1 }
		local cy: Entry = { name = "Cy", score = 2 }

		ordering:Compare(al, cy)

		expect(#seen).toBe(0)

		ordering:Compare(al, bo)
		table.sort(seen)

		expect(seen).toEqual({ "Al", "Bo" })
	end)

	it("should compare only the first value that f returns", function()
		local counts: { number } = {}
		local ordering = returning(0):OrElseBy(withSpare, countingArguments(counts))

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should compare nil as the key of a value when f returns nothing", function()
		local counts: { number } = {}
		local ordering = returning(0):OrElseBy(nothing :: any, countingArguments(counts))

		expect(ordering:Compare(1, 2)).toBe(0)
		expect(counts).toEqual({ 2 })
	end)

	it("should break the tie by the key when this ordering returns NaN", function()
		local ordering = Ordering.new(scoreDifference):OrElseBy(nameOf)
		local al: Entry = { name = "Al", score = math.huge }
		local bo: Entry = { name = "Bo", score = math.huge }
		local zed: Entry = { name = "Zed", score = 1 }

		expect(ordering:Compare(al, bo)).toBe(-1)
		expect(ordering:Compare(bo, al)).toBe(1)
		expect(ordering:Compare(al, al)).toBe(0)
		expect(ordering:Compare(zed, al)).toBeLessThan(0)
	end)

	it("should find values equivalent when the ordering of the keys returns NaN", function()
		local first: Entry = { name = "first", score = math.huge }
		local second: Entry = { name = "second", score = math.huge }
		local ordering = Ordering.by(scoreOf):OrElseBy(scoreOf, Ordering.new(subtract))

		expect(ordering:Compare(first, second)).toBe(0)
		expect(ordering:Equiv(first, second)).toBe(true)
	end)

	it("should use the natural ordering when the ordering is nil", function()
		local ordering = Ordering.by(scoreOf):OrElseBy(nameOf, nil)
		local al: Entry = { name = "Al", score = 1 }
		local bo: Entry = { name = "Bo", score = 1 }

		expect(ordering:Compare(al, bo)).toBe(-1)
	end)

	it("should order like OrElse(Ordering.by(f, ordering))", function()
		local entries: { Entry } = {
			{ name = "a", score = 1 },
			{ name = "b", score = 1 },
			{ name = "a", score = 2 },
			{ name = "c", score = 0 },
		}
		local descending = Ordering.natural():Reverse()
		local orElseBy = Ordering.by(scoreOf):OrElseBy(nameOf, descending)
		local orElse = Ordering.by(scoreOf):OrElse(Ordering.by(nameOf, descending))

		for _, a in entries do
			for _, b in entries do
				expect(orElseBy:Compare(a, b)).toBe(orElse:Compare(a, b))
			end
		end
	end)

	it("should leave the original ordering as it was", function()
		local byScore = Ordering.by(scoreOf)
		local al: Entry = { name = "Al", score = 1 }
		local bo: Entry = { name = "Bo", score = 1 }

		byScore:OrElseBy(nameOf)

		expect(byScore:Compare(al, bo)).toBe(0)
	end)

	it("should return an immutable ordering", function()
		expect(table.isfrozen(Ordering.by(scoreOf):OrElseBy(nameOf) :: any)).toBe(true)
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			natural:OrElseBy(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should reject an ordering that is not an ordering", function()
		expect(function()
			natural:OrElseBy(identity, subtract :: any)
		end).toThrow("Bad ordering")
	end)
end)

describe("Ordering equality", function()
	it("should only equal the same ordering", function()
		local ordering = Ordering.new(subtract)
		local same = ordering

		expect(ordering == same).toBe(true)
		expect(ordering == Ordering.new(subtract)).toBe(false)
		expect(Ordering.by(length) == Ordering.by(length)).toBe(false)
		expect((natural :: any) == Ordering.natural()).toBe(true)
	end)

	it("should equal its reverse reversed, and never its reverse", function()
		local ordering = Ordering.new(subtract)

		expect(ordering:Reverse():Reverse() == ordering).toBe(true)
		expect(ordering:Reverse() == ordering:Reverse()).toBe(true)
		expect(ordering:Reverse() == ordering).toBe(false)
	end)
end)

describe("Ordering as a collection", function()
	it("should have none of the members that make a value iterable", function()
		local class: any = Ordering

		expect(class.ToArray).toBeNil()
		expect(class.Size).toBeNil()
		expect(class.To).toBeNil()
		expect(class.__iter).toBeNil()
		expect(class.__len).toBeNil()
	end)
end)
