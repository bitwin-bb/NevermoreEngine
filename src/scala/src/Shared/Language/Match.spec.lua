--!strict
--[[
	@class Match.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local Jest = require("Jest")
local List = require("List")
local Match = require("Match")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local Pattern = require("Pattern")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaEnum = require("ScalaEnum")
local Try = require("Try")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local Expr = ScalaEnum.define("Expr", {
	{ "Num", "value" },
	{ "Add", "left", "right" },
	{ "Mul", "left", "right" },
	{ "Neg", "operand" },
})

local function countingPattern(matches: boolean): (any, () -> number)
	local calls = 0
	local pattern = Pattern.extractor(function(_value: any)
		calls += 1
		return matches
	end)

	return pattern, function()
		return calls
	end
end

local function logStep(log: { string }, name: string, result: boolean): (value: any) -> boolean
	return function(_value: any): boolean
		table.insert(log, name)
		return result
	end
end

local function loggedCases(log: { string }): { Match.MatchCase }
	local function handler(name: string): () -> string
		return function(): string
			table.insert(log, name)
			return name
		end
	end

	return {
		Match.caseIf(
			Pattern.extractor(logStep(log, "pattern 1", true)),
			logStep(log, "guard 1", false),
			handler("handler 1")
		),
		Match.case(Pattern.extractor(logStep(log, "pattern 2", false)), handler("handler 2")),
		Match.caseIf(
			Pattern.extractor(logStep(log, "pattern 3", true)),
			logStep(log, "guard 3", true),
			handler("handler 3")
		),
		Match.caseIf(
			Pattern.extractor(logStep(log, "pattern 4", true)),
			logStep(log, "guard 4", true),
			handler("handler 4")
		),
	}
end

local function longCases(count: number): { Match.MatchCase }
	local miss = Match.case("miss", function()
		return "miss"
	end)
	local cases: { Match.MatchCase } = table.create(count, miss)
	cases[count] = Match.case(Pattern.type("number"), function(value: number)
		return value
	end)

	return cases
end

local function evaluate(expression: any): number
	return Match.of(expression, {
		Match.case(Pattern.caseClass(Expr.Num, Pattern.var()), function(value: number)
			return value
		end),
		Match.case(Pattern.caseClass(Expr.Add, Pattern.var(), Pattern.var()), function(left: any, right: any)
			return evaluate(left) + evaluate(right)
		end),
		Match.case(Pattern.caseClass(Expr.Mul, Pattern.var(), Pattern.var()), function(left: any, right: any)
			return evaluate(left) * evaluate(right)
		end),
		Match.case(Pattern.caseClass(Expr.Neg, Pattern.var()), function(operand: any)
			return -evaluate(operand)
		end),
	})
end

local function simplify(expression: any): any
	return Match.of(expression, {
		Match.case(Pattern.caseClass(Expr.Mul, Expr.Num.new(1), Pattern.var()), function(other: any)
			return simplify(other)
		end),
		Match.case(Pattern.caseClass(Expr.Add, Pattern.var(), Expr.Num.new(0)), function(other: any)
			return simplify(other)
		end),
		Match.case(Pattern.caseClass(Expr.Neg, Pattern.caseClass(Expr.Neg, Pattern.var())), function(inner: any)
			return simplify(inner)
		end),
		Match.case(Pattern.any(), function()
			return expression
		end),
	})
end

local function sum(list: any): number
	return Match.of(list, {
		Match.case(Pattern.empty(), function()
			return 0
		end),
		Match.case(Pattern.cons(Pattern.var(), Pattern.var()), function(head: number, tail: any)
			return head + sum(tail)
		end),
	})
end

describe("Match.case(pattern, handler)", function()
	it("should return a frozen case", function()
		local case: any = Match.case(1, function()
			return "one"
		end)

		expect(Match.isCase(case)).toBe(true)
		expect(case.ClassName).toBe("MatchCase")
		expect(table.isfrozen(case)).toBe(true)
		expect(function()
			case._handler = nil
		end).toThrow()
	end)

	it("should call the handler with the captured values in order", function()
		local result = Match.of(Tuple.new(1, 2), {
			Match.case(Pattern.tuple(Pattern.var(), Pattern.var()), function(first: number, second: number)
				return first * 10 + second
			end),
		})

		expect(result).toBe(12)
	end)

	it("should keep the place of a captured nil", function()
		local function countArguments(...: any): number
			return select("#", ...)
		end

		expect(Match.of(Tuple.new(nil, nil), {
			Match.case(Pattern.tuple(Pattern.var(), Pattern.var()), countArguments),
		})).toBe(2)
		expect(Match.of(Option.some(nil), {
			Match.case(Pattern.some(Pattern.var()), countArguments),
		})).toBe(1)
		expect(Match.of(Tuple.new(nil, "b"), {
			Match.case(Pattern.tuple(Pattern.var(), Pattern.var()), function(first: any, second: any)
				return tostring(first) .. " " .. tostring(second)
			end),
		})).toBe("nil b")
	end)

	it("should call the handler without arguments when the pattern captures nothing", function()
		expect(Match.of(5, {
			Match.case(Pattern.any(), function(...: any)
				return select("#", ...)
			end),
		})).toBe(0)
	end)

	it("should read a value that is not a pattern as a literal", function()
		local key = {}
		local cases = {
			Match.case("quit", function()
				return "quit"
			end),
			Match.case(key, function()
				return "key"
			end),
			Match.case(Pattern.value(nil), function()
				return "nil"
			end),
			Match.case(Pattern.any(), function()
				return "other"
			end),
		}

		expect(Match.of("quit", cases)).toBe("quit")
		expect(Match.of(key, cases)).toBe("key")
		expect(Match.of({}, cases)).toBe("other")
		expect(Match.of(nil, cases)).toBe("nil")
		expect(Match.of("Quit", cases)).toBe("other")
	end)

	it("should match false as a literal, and never NaN", function()
		local cases = {
			Match.case(false, function()
				return "false"
			end),
			Match.case(0 / 0, function()
				return "nan"
			end),
			Match.case(Pattern.any(), function()
				return "other"
			end),
		}

		expect(Match.of(false, cases)).toBe("false")
		expect(Match.of(nil, cases)).toBe("other")
		expect(Match.of(0 / 0, cases)).toBe("other")
	end)

	it("should not match the pattern or call the handler when it is built", function()
		local pattern, calls = countingPattern(true)
		local handled = 0

		Match.case(pattern, function()
			handled += 1
			return nil
		end)

		expect(calls()).toBe(0)
		expect(handled).toBe(0)
	end)

	it("should reject a nil pattern", function()
		expect(function()
			Match.case(nil, function()
				return nil
			end)
		end).toThrow("Bad pattern")
	end)

	it("should reject a handler that is not a function", function()
		expect(function()
			Match.case(1, nil :: any)
		end).toThrow("Bad handler")
		expect(function()
			Match.case(1, "handler" :: any)
		end).toThrow("Bad handler")
	end)

	it("should take a handler that returns nothing, and give nil", function()
		local seen: { number } = {}
		local result = Match.of(Option.some(4), {
			Match.case(Pattern.some(Pattern.var()), function(value: number)
				table.insert(seen, value)
			end),
		})

		expect(result).toBeNil()
		expect(seen).toEqual({ 4 })
	end)
end)

describe("Match.caseIf(pattern, guard, handler)", function()
	local function classify(number: number): string
		return Match.of(number, {
			Match.caseIf(Pattern.var(), function(value: number)
				return value < 0
			end, function()
				return "negative"
			end),
			Match.case(0, function()
				return "zero"
			end),
			Match.case(Pattern.any(), function()
				return "positive"
			end),
		})
	end

	it("should return a frozen case", function()
		local case: any = Match.caseIf(1, function()
			return true
		end, function()
			return "one"
		end)

		expect(Match.isCase(case)).toBe(true)
		expect(case.ClassName).toBe("MatchCase")
		expect(table.isfrozen(case)).toBe(true)
	end)

	it("should apply when the pattern matches and the guard passes", function()
		expect(classify(-5)).toBe("negative")
		expect(classify(0)).toBe("zero")
		expect(classify(3)).toBe("positive")
	end)

	it("should give the guard the same values as the handler", function()
		local guardArguments: any, handlerArguments: any
		local result = Match.of(Tuple.new(1, nil), {
			Match.caseIf(Pattern.tuple(Pattern.var(), Pattern.var()), function(...: any)
				guardArguments = table.pack(...)
				return true
			end, function(...: any)
				handlerArguments = table.pack(...)
				return "handled"
			end),
		})

		expect(result).toBe("handled")
		expect(guardArguments).toEqual({ n = 2, 1 })
		expect(handlerArguments).toEqual({ n = 2, 1 })
	end)

	it("should not call the guard when the pattern does not match", function()
		local guarded = 0
		local result = Match.of(Option.none(), {
			Match.caseIf(Pattern.some(Pattern.var()), function()
				guarded += 1
				return true
			end, function()
				return "some"
			end),
			Match.case(Pattern.none(), function()
				return "none"
			end),
		})

		expect(result).toBe("none")
		expect(guarded).toBe(0)
	end)

	it("should try the next case without calling the handler when the guard fails", function()
		local handled = 0
		local result = Match.of(4, {
			Match.caseIf(Pattern.var(), function(value: number)
				return value % 2 == 1
			end, function()
				handled += 1
				return "odd"
			end),
			Match.case(Pattern.var(), function(value: number)
				return "even " .. value
			end),
		})

		expect(result).toBe("even 4")
		expect(handled).toBe(0)
	end)

	it("should read only the first result of the guard, as truthy or falsy", function()
		local function check(guard: any): string
			return Match.of(1, {
				Match.caseIf(Pattern.any(), guard, function()
					return "passed"
				end),
				Match.case(Pattern.any(), function()
					return "failed"
				end),
			})
		end

		expect(check(function()
			return nil
		end)).toBe("failed")
		expect(check(function()
			return false, true
		end)).toBe("failed")
		expect(check(function()
			return 0
		end)).toBe("passed")
		expect(check(function()
			return "yes"
		end)).toBe("passed")
	end)

	it("should let an error of the guard through", function()
		expect(function()
			Match.of(1, {
				Match.caseIf(Pattern.any(), function(): boolean
					error("guard failed")
				end, function()
					return nil
				end),
			})
		end).toThrow("guard failed")
	end)

	it("should reject a nil pattern, guard or handler", function()
		local function pass(): boolean
			return true
		end

		expect(function()
			Match.caseIf(nil, nil :: any, nil :: any)
		end).toThrow("Bad pattern")
		expect(function()
			Match.caseIf(1, nil :: any, nil :: any)
		end).toThrow("Bad guard")
		expect(function()
			Match.caseIf(1, "guard" :: any, pass)
		end).toThrow("Bad guard")
		expect(function()
			Match.caseIf(1, pass, nil :: any)
		end).toThrow("Bad handler")
	end)

	it("should take a handler that returns nothing, and give nil", function()
		local seen: { number } = {}
		local log = Match.cases({
			Match.caseIf(Pattern.var(), function(value: number)
				return value > 0
			end, function(value: number)
				table.insert(seen, value)
			end),
			Match.case(Pattern.any(), function() end),
		})

		expect(log:Apply(3)).toBeNil()
		expect(log:Apply(-1)).toBeNil()
		expect(seen).toEqual({ 3 })
	end)
end)

describe("Match.of(value, cases)", function()
	it("should return the result of the first case that applies", function()
		local result = Match.of(Option.some(5), {
			Match.case(Pattern.none(), function()
				return "none"
			end),
			Match.case(Pattern.some(Pattern.var()), function(value: number)
				return "some " .. value
			end),
			Match.case(Pattern.any(), function()
				return "anything"
			end),
		})

		expect(result).toBe("some 5")
	end)

	it("should match each pattern once, in order, and stop at the case that applies", function()
		local first, firstCalls = countingPattern(false)
		local second, secondCalls = countingPattern(true)
		local third, thirdCalls = countingPattern(true)
		local result = Match.of(1, {
			Match.case(first, function()
				return "first"
			end),
			Match.case(second, function()
				return "second"
			end),
			Match.case(third, function()
				return "third"
			end),
		})

		expect(result).toBe("second")
		expect(firstCalls()).toBe(1)
		expect(secondCalls()).toBe(1)
		expect(thirdCalls()).toBe(0)
	end)

	it("should match a pattern, then ask its guard, then call one handler, each once", function()
		local log: { string } = {}

		expect(Match.of(1, loggedCases(log))).toBe("handler 3")
		expect(log).toEqual({ "pattern 1", "guard 1", "pattern 2", "pattern 3", "guard 3", "handler 3" })
	end)

	it("should raise a MatchError that shows the value when no case applies", function()
		local cases = {
			Match.case(1, function()
				return "one"
			end),
		}

		expect(function()
			Match.of(Tuple.new(1, Tuple.new(2, 3)), cases)
		end).toThrow("[Match.of] - MatchError: (1, (2, 3))")
		expect(function()
			Match.of(Option.some("x"), cases)
		end).toThrow("[Match.of] - MatchError: Some(x)")
		expect(function()
			Match.of(nil, cases)
		end).toThrow("[Match.of] - MatchError: nil")
		expect(function()
			Match.of(Expr.Num.new(Tuple.new(1, 2)), cases)
		end).toThrow("[Match.of] - MatchError: Num((1, 2))")
		expect(function()
			Match.of({}, cases)
		end).toThrow("[Match.of] - MatchError: table: ")
	end)

	it("should raise a MatchError for every value with an empty list", function()
		expect(function()
			Match.of(2, {})
		end).toThrow("[Match.of] - MatchError: 2")
	end)

	it("should raise a MatchError that names the type of a value that cannot be shown", function()
		local raising = setmetatable({}, {
			__tostring = function(): string
				error("tostring failed")
			end,
		})
		local deep: any = 1
		for _ = 1, 250 do
			deep = Option.some(deep)
		end

		expect(function()
			Match.of(raising, {})
		end).toThrow("[Match.of] - MatchError: a value of type table")
		expect(function()
			Match.of(deep, {})
		end).toThrow("[Match.of] - MatchError: a value of type table")
	end)

	it("should return only the first result of the handler", function()
		local twoResults: any = function()
			return 1, 2
		end
		local noResult: any = function() end
		local two = { Match.case(Pattern.any(), twoResults) }
		local none = { Match.case(Pattern.any(), noResult) }

		expect(Match.of(1, two)).toBe(1)
		expect(select("#", Match.of(1, two))).toBe(1)
		expect(select("#", Match.of(1, none))).toBe(1)
		expect(Match.of(1, none)).toBeNil()
	end)

	it("should not pass the captures of a case that did not apply to the next one", function()
		local function arguments(...: any): any
			return table.pack(...)
		end

		local overwritten = Match.of(Tuple.new("a", nil), {
			Match.case(Pattern.tuple(Pattern.var(), 5), arguments),
			Match.case(Pattern.tuple(Pattern.any(), Pattern.var()), arguments),
		})
		local fewer = Match.of(Tuple.new("a", "b", 6), {
			Match.case(Pattern.tuple(Pattern.var(), Pattern.var(), 5), arguments),
			Match.case(Pattern.tuple(Pattern.var(), Pattern.any(), Pattern.any()), arguments),
		})
		local refused = Match.of(Tuple.new("a", "b"), {
			Match.caseIf(Pattern.tuple(Pattern.var(), Pattern.var()), function()
				return false
			end, arguments),
			Match.case(Pattern.tuple(Pattern.any(), Pattern.any()), arguments),
		})

		expect(overwritten).toEqual({ n = 1 })
		expect(fewer).toEqual({ n = 1, "a" })
		expect(refused).toEqual({ n = 0 })
	end)

	it("should check the whole list before it tries a case", function()
		local pattern, calls = countingPattern(true)

		expect(function()
			Match.of(1, {
				Match.case(pattern, function()
					return "first"
				end),
				"not a case" :: any,
			})
		end).toThrow("Bad cases")
		expect(calls()).toBe(0)
	end)

	it("should reject cases that are not an array of cases", function()
		local case = Match.case(1, function()
			return "one"
		end)
		local holey: { any } = { case, nil, case }
		local pastLength: { any } = { case, case, [4] = case }

		for _, cases in ipairs({ 5, "cases", case, { Pattern.var() }, holey, pastLength, { first = case } } :: { any }) do
			expect(function()
				Match.of(1, cases)
			end).toThrow("Bad cases")
		end
		expect(function()
			Match.of(1, nil :: any)
		end).toThrow("Bad cases")
		expect(function()
			Match.of(1, setmetatable({ case }, {}) :: any)
		end).toThrow("Bad cases")
	end)

	it("should ignore the keys of the list that are not positions", function()
		local cases: { [any]: any } = {
			Match.case(1, function()
				return "one"
			end),
			n = 1,
			[1.5] = "half",
			[0] = "zero",
		}

		expect(Match.of(1, cases :: any)).toBe("one")
		expect(Match.cases(cases :: any):Apply(1)).toBe("one")
	end)

	it("should let an error of a handler through", function()
		expect(function()
			Match.of(1, {
				Match.case(1, function(): string
					error("handler failed")
				end),
			})
		end).toThrow("handler failed")
	end)

	it("should let a value thrown by a pattern, a guard or a handler through unchanged", function()
		local thrown = { reason = "stop" }
		local function throw(_value: any): any
			error(thrown)
		end
		local lists: { { Match.MatchCase } } = {
			{ Match.case(Pattern.extractor(throw), throw) },
			{ Match.caseIf(Pattern.any(), throw, throw) },
			{ Match.case(Pattern.any(), throw) },
		}

		for _, cases in ipairs(lists) do
			local ok, problem = pcall(Match.of, 1, cases)

			expect(ok).toBe(false)
			expect(rawequal(problem, thrown)).toBe(true)
		end
	end)

	it("should match again from inside a pattern", function()
		local doubled = Pattern.extractor(function(value: any)
			return Option.some(Match.of(value, {
				Match.case(Pattern.var(), function(inner: number)
					return inner * 2
				end),
			}))
		end, Pattern.var())
		local result = Match.of(Tuple.new(1, 2, 3), {
			Match.case(
				Pattern.tuple(Pattern.var(), doubled, Pattern.var()),
				function(first: number, second: number, third: number)
					return first * 100 + second * 10 + third
				end
			),
		})

		expect(result).toBe(143)
	end)

	it("should let a guard and a handler yield inside a coroutine", function()
		local thread = coroutine.create(function()
			return Match.of(Option.some(2), {
				Match.caseIf(Pattern.some(Pattern.var()), function(value: number)
					return coroutine.yield("guard") == value
				end, function(value: number)
					return value + coroutine.yield("handler")
				end),
			})
		end)

		local firstOk, first = coroutine.resume(thread)
		local secondOk, second = coroutine.resume(thread, 2)
		local thirdOk, result = coroutine.resume(thread, 40)

		expect({ firstOk, secondOk, thirdOk }).toEqual({ true, true, true })
		expect({ first, second, result }).toEqual({ "guard", "handler", 42 } :: { any })
		expect(coroutine.status(thread)).toBe("dead")
	end)

	it("should take cases whose handlers return values of different types", function()
		local cases = {
			Match.case(Pattern.some(Pattern.var()), function(value: number)
				return value
			end),
			Match.case(Pattern.none(), function()
				return nil
			end),
			Match.case(Pattern.any(), function()
				return "other"
			end),
		}
		local doubled: number = Match.of(Option.some(2), cases) * 2

		expect(doubled).toBe(4)
		expect(Match.of(Option.none(), cases)).toBeNil()
		expect(Match.of(5, cases)).toBe("other")
	end)

	it("should try a long list of cases", function()
		local cases = longCases(30000)

		expect(Match.of(5, cases)).toBe(5)
		expect(function()
			Match.of("other", cases)
		end).toThrow("[Match.of] - MatchError: other")
	end)

	it("should evaluate an expression tree of enum cases", function()
		local expression = Expr.Add.new(Expr.Num.new(1), Expr.Mul.new(Expr.Num.new(2), Expr.Neg.new(Expr.Num.new(3))))

		expect(evaluate(expression)).toBe(-5)
		expect(evaluate(Expr.Num.new(4))).toBe(4)
	end)

	it("should simplify an expression with nested patterns and literals", function()
		local expression =
			Expr.Mul.new(Expr.Num.new(1), Expr.Add.new(Expr.Neg.new(Expr.Neg.new(Expr.Num.new(7))), Expr.Num.new(0)))

		expect(simplify(expression) == Expr.Num.new(7)).toBe(true)
		expect(
			simplify(Expr.Mul.new(Expr.Num.new(2), Expr.Num.new(3))) == Expr.Mul.new(Expr.Num.new(2), Expr.Num.new(3))
		).toBe(true)
		expect(function()
			evaluate("not an expression")
		end).toThrow("[Match.of] - MatchError: not an expression")
	end)

	it("should sum a list with cons and empty", function()
		expect(sum(List.of(1, 2, 3, 4))).toBe(10)
		expect(sum(List.empty())).toBe(0)
	end)

	it("should take options, eithers and tries apart", function()
		local function describeValue(value: any): string
			return Match.of(value, {
				Match.case(Pattern.some(Pattern.var()), function(inner: any)
					return "some " .. tostring(inner)
				end),
				Match.case(Pattern.none(), function()
					return "none"
				end),
				Match.case(Pattern.right(Pattern.var()), function(inner: any)
					return "right " .. tostring(inner)
				end),
				Match.case(Pattern.left(Pattern.var()), function(inner: any)
					return "left " .. tostring(inner)
				end),
				Match.case(Pattern.success(Pattern.var()), function(inner: any)
					return "success " .. tostring(inner)
				end),
				Match.case(Pattern.failure(Pattern.var()), function(problem: any)
					return "failure " .. tostring(problem)
				end),
			})
		end

		expect(describeValue(Option.some(1))).toBe("some 1")
		expect(describeValue(Option.none())).toBe("none")
		expect(describeValue(Either.right("loaded"))).toBe("right loaded")
		expect(describeValue(Either.left("missing"))).toBe("left missing")
		expect(describeValue(Try.success(2))).toBe("success 2")
		expect(describeValue(Try.failure("timed out"))).toBe("failure timed out")
	end)

	it("should take strings apart with Lua patterns", function()
		local function command(line: string): string
			return Match.of(line, {
				Match.case(
					Pattern.stringMatch("^/give (%a+) (%d+)$", Pattern.var(), Pattern.var()),
					function(name: string, amount: string)
						return name .. " gets " .. amount
					end
				),
				Match.case(Pattern.stringMatch("^/(%a+)$", Pattern.var()), function(name: string)
					return "command " .. name
				end),
				Match.case(Pattern.any(), function()
					return "chat"
				end),
			})
		end

		expect(command("/give Ada 5")).toBe("Ada gets 5")
		expect(command("/give Ada lots")).toBe("chat")
		expect(command("/dance")).toBe("command dance")
		expect(command("hello")).toBe("chat")
	end)

	it("should match again from a guard or a handler", function()
		local function depth(value: any): number
			return Match.of(value, {
				Match.caseIf(Pattern.some(Pattern.var()), function(inner: any)
					return depth(inner) >= 0
				end, function(inner: any)
					return 1 + depth(inner)
				end),
				Match.case(Pattern.any(), function()
					return 0
				end),
			})
		end

		expect(depth(Option.some(Option.some(Option.some(1))))).toBe(3)
	end)
end)

describe("Match.cases(cases)", function()
	local function lengthOf(): any
		return Match.cases({
			Match.case(Pattern.type("string"), function(text: string)
				return #text
			end),
			Match.case(Pattern.seqRest({}, Pattern.var()), function(sequence: any)
				return Match.of(sequence, {
					Match.case(Pattern.isA(List.isList), function(list: any)
						return list:Size()
					end),
					Match.case(Pattern.any(), function()
						return #sequence
					end),
				})
			end),
		})
	end

	it("should return a partial function defined where a case applies", function()
		local length = lengthOf()

		expect(PartialFunction.isPartialFunction(length)).toBe(true)
		expect(length:IsDefinedAt("abc")).toBe(true)
		expect(length:IsDefinedAt({ 1, 2 })).toBe(true)
		expect(length:IsDefinedAt(5)).toBe(false)
		expect(length:Apply("abc")).toBe(3)
		expect(length:Apply(List.of(1, 2))).toBe(2)
		expect(length:Apply({ 1, 2, 3, 4 })).toBe(4)
	end)

	it("should match the patterns and ask the guards for IsDefinedAt, but never call a handler", function()
		local pattern, calls = countingPattern(true)
		local guarded, handled = 0, 0
		local partialFunction = Match.cases({
			Match.caseIf(pattern, function()
				guarded += 1
				return true
			end, function()
				handled += 1
				return "handled"
			end),
		})

		expect(partialFunction:IsDefinedAt(1)).toBe(true)
		expect(calls()).toBe(1)
		expect(guarded).toBe(1)
		expect(handled).toBe(0)
	end)

	it("should answer false for IsDefinedAt when every guard refuses", function()
		local partialFunction = Match.cases({
			Match.caseIf(Pattern.var(), function(value: number)
				return value > 0
			end, function()
				return "positive"
			end),
		})

		expect(partialFunction:IsDefinedAt(1)).toBe(true)
		expect(partialFunction:IsDefinedAt(-1)).toBe(false)
	end)

	it("should match each pattern once for Apply, ApplyOrElse and every Collect", function()
		local first, firstCalls = countingPattern(false)
		local second, secondCalls = countingPattern(true)
		local third, thirdCalls = countingPattern(true)
		local handled = 0
		local partialFunction = Match.cases({
			Match.case(first, function()
				return "first"
			end),
			Match.case(second, function()
				handled += 1
				return "second"
			end),
			Match.case(third, function()
				return "third"
			end),
		})

		expect(partialFunction:Apply(1)).toBe("second")
		expect({ firstCalls(), secondCalls(), thirdCalls(), handled }).toEqual({ 1, 1, 0, 1 })

		expect(partialFunction:ApplyOrElse(1, function()
			return "default"
		end)).toBe("second")
		expect({ firstCalls(), secondCalls(), thirdCalls(), handled }).toEqual({ 2, 2, 0, 2 })

		expect(List.of(1, 2, 3):Collect(partialFunction):ToArray()).toEqual({ "second", "second", "second" })
		expect({ firstCalls(), secondCalls(), thirdCalls(), handled }).toEqual({ 5, 5, 0, 5 })

		expect(Option.some(1):Collect(partialFunction):Get()).toBe("second")
		expect({ firstCalls(), secondCalls(), thirdCalls(), handled }).toEqual({ 6, 6, 0, 6 })

		expect(ScalaArrayOps.collect({ 1, 2 }, partialFunction)).toEqual({ "second", "second" })
		expect({ firstCalls(), secondCalls(), thirdCalls(), handled }).toEqual({ 8, 8, 0, 8 })
	end)

	it("should match a pattern, then ask its guard, then call one handler, each once", function()
		local log: { string } = {}
		local partialFunction = Match.cases(loggedCases(log))
		local applied = { "pattern 1", "guard 1", "pattern 2", "pattern 3", "guard 3", "handler 3" }

		expect(partialFunction:IsDefinedAt(1)).toBe(true)
		expect(log).toEqual({ "pattern 1", "guard 1", "pattern 2", "pattern 3", "guard 3" })

		table.clear(log)
		expect(partialFunction:Apply(1)).toBe("handler 3")
		expect(log).toEqual(applied)

		table.clear(log)
		expect(partialFunction:ApplyOrElse(1, function()
			return "default"
		end)).toBe("handler 3")
		expect(log).toEqual(applied)
	end)

	it("should call the default of ApplyOrElse with the value when no case applies", function()
		local received: any
		local partialFunction = Match.cases({
			Match.case(1, function()
				return "one"
			end),
		})
		local result = partialFunction:ApplyOrElse(2, function(value: any)
			received = value
			return "default"
		end)

		expect(result).toBe("default")
		expect(received).toBe(2)
	end)

	it("should raise a MatchError from Apply when no case applies", function()
		local partialFunction = Match.cases({
			Match.case(1, function()
				return "one"
			end),
		})

		expect(function()
			partialFunction:Apply(Tuple.new(1, Tuple.new(2, 3)))
		end).toThrow("[PartialFunction.Apply] - MatchError: (1, (2, 3))")
		expect(function()
			partialFunction:Apply(nil)
		end).toThrow("[PartialFunction.Apply] - MatchError: nil")
	end)

	it("should raise a MatchError that names the type of a value that cannot be shown from its own apply", function()
		local partialFunction: any = Match.cases({})
		local raising = setmetatable({}, {
			__tostring = function(): string
				error("tostring failed")
			end,
		})

		expect(function()
			partialFunction._apply(raising)
		end).toThrow("[PartialFunction.Apply] - MatchError: a value of type table")
		expect(function()
			partialFunction._apply(Option.some("x"))
		end).toThrow("[PartialFunction.Apply] - MatchError: Some(x)")
	end)

	it("should be defined nowhere with an empty list", function()
		local partialFunction = Match.cases({})

		expect(partialFunction:IsDefinedAt(1)).toBe(false)
		expect(partialFunction:ApplyOrElse(1, function()
			return "default"
		end)).toBe("default")
		expect(function()
			partialFunction:Apply(1)
		end).toThrow("[PartialFunction.Apply] - MatchError: 1")
	end)

	it("should return only the first result of the handler and of the default", function()
		local twoResults: any = function()
			return 1, 2
		end
		local noResult: any = function() end
		local partialFunction = Match.cases({
			Match.case(1, twoResults),
			Match.case(2, noResult),
		})

		expect(partialFunction:Apply(1)).toBe(1)
		expect(select("#", partialFunction:Apply(1))).toBe(1)
		expect(select("#", partialFunction:Apply(2))).toBe(1)
		expect(partialFunction:Apply(2)).toBeNil()
		expect(select("#", partialFunction:ApplyOrElse(1, noResult))).toBe(1)
		expect(select("#", partialFunction:ApplyOrElse(3, twoResults))).toBe(1)
		expect(partialFunction:ApplyOrElse(3, twoResults)).toBe(1)
	end)

	it("should keep its own copy of the cases", function()
		local cases = {
			Match.case(1, function()
				return "one"
			end),
		}
		local partialFunction = Match.cases(cases)

		cases[1] = Match.case(1, function()
			return "changed"
		end)
		table.insert(
			cases,
			Match.case(2, function()
				return "two"
			end)
		)

		expect(partialFunction:Apply(1)).toBe("one")
		expect(partialFunction:IsDefinedAt(2)).toBe(false)
	end)

	it("should check the cases when it is built", function()
		local pattern, calls = countingPattern(true)
		local case = Match.case(pattern, function()
			return "case"
		end)
		local holey: { any } = { case, nil, case }

		expect(function()
			Match.cases(nil :: any)
		end).toThrow("Bad cases")
		expect(function()
			Match.cases(case :: any)
		end).toThrow("Bad cases")
		expect(function()
			Match.cases(holey)
		end).toThrow("Bad cases")
		expect(function()
			Match.cases({ case, Pattern.var() } :: { any })
		end).toThrow("Bad cases")
		expect(calls()).toBe(0)
	end)

	it("should collect the values of options", function()
		local values = Match.cases({
			Match.case(Pattern.some(Pattern.var()), function(value: number)
				return value
			end),
		})

		expect(List.of(Option.some(1), Option.none(), Option.some(3)):Collect(values):ToArray()).toEqual({ 1, 3 })
	end)

	it("should give a result for each case of an option", function()
		local describeOption = Match.cases({
			Match.case(Pattern.some(Pattern.var()), function(value: any)
				return "got " .. tostring(value)
			end),
			Match.case(Pattern.none(), function()
				return "nothing"
			end),
		})

		expect(describeOption:Apply(Option.some(1))).toBe("got 1")
		expect(describeOption:Apply(Option.none())).toBe("nothing")
		expect(describeOption:IsDefinedAt(1)).toBe(false)
	end)

	it("should fall back to another partial function with OrElse", function()
		local numbers = Match.cases({
			Match.case(Pattern.type("number"), function(value: number)
				return value * 2
			end),
		})
		local strings = Match.cases({
			Match.case(Pattern.stringMatch("^%d+$"), function()
				return -1
			end),
		})
		local either = numbers:OrElse(strings)

		expect(either:Apply(4)).toBe(8)
		expect(either:Apply("12")).toBe(-1)
		expect(either:IsDefinedAt("twelve")).toBe(false)
	end)

	it("should match again from a guard or a handler", function()
		local depth: any
		depth = Match.cases({
			Match.caseIf(Pattern.some(Pattern.var()), function(inner: any)
				return depth:IsDefinedAt(inner) and depth:Apply(inner) >= 0
			end, function(inner: any)
				return 1 + depth:Apply(inner)
			end),
			Match.case(Pattern.any(), function()
				return 0
			end),
		})

		expect(depth:Apply(Option.some(Option.some(Option.some(1))))).toBe(3)
	end)

	it("should match again from inside a pattern", function()
		local nested: any
		nested = Match.cases({
			Match.caseIf(
				Pattern.tuple(
					Pattern.var(),
					Pattern.extractor(function(rest: any)
						if not nested:IsDefinedAt(rest) then
							return Option.none()
						end

						return Option.some(nested:Apply(rest))
					end, Pattern.var())
				),
				function(first: number)
					return first ~= 3
				end,
				function(first: number, rest: number)
					return first * 10 + rest
				end
			),
			Match.case(Pattern.type("number"), function(value: number)
				return value
			end),
		})

		expect(nested:Apply(Tuple.new(1, Tuple.new(2, 3)))).toBe(33)
		expect(nested:IsDefinedAt(Tuple.new(1, Tuple.new(3, 4)))).toBe(false)
	end)

	it("should let a thrown value through and match as before afterwards", function()
		local thrown = { reason = "stop" }
		local raising = true
		local partialFunction = Match.cases({
			Match.caseIf(Pattern.tuple(Pattern.var(), Pattern.var()), function()
				if raising then
					error(thrown)
				end

				return true
			end, function(first: number, second: number)
				return first + second
			end),
		})

		local ok, problem = pcall(function()
			return partialFunction:IsDefinedAt(Tuple.new(1, 2))
		end)

		expect(ok).toBe(false)
		expect(rawequal(problem, thrown)).toBe(true)

		raising = false
		expect(partialFunction:Apply(Tuple.new(3, 4))).toBe(7)
	end)

	it("should let a pattern yield inside a coroutine", function()
		local partialFunction = Match.cases({
			Match.case(
				Pattern.extractor(function(value: any)
					return coroutine.yield("pattern") == value
				end),
				function()
					return "matched"
				end
			),
		})
		local thread = coroutine.create(function()
			return partialFunction:Apply(5)
		end)

		local firstOk, first = coroutine.resume(thread)
		local secondOk, result = coroutine.resume(thread, 5)

		expect({ firstOk, secondOk }).toEqual({ true, true })
		expect({ first, result }).toEqual({ "pattern", "matched" })
	end)

	it("should take cases whose handlers return values of different types", function()
		local describeValue = Match.cases({
			Match.case(Pattern.type("number"), function(value: number)
				return value * 2
			end),
			Match.case(Pattern.type("string"), function(text: string)
				return "text " .. text
			end),
			Match.case(Pattern.value(nil), function()
				return nil
			end),
		})
		local doubled: number = describeValue:Apply(4) + 1

		expect(doubled).toBe(9)
		expect(describeValue:Apply("a")).toBe("text a")
		expect(describeValue:IsDefinedAt(nil)).toBe(true)
		expect(describeValue:Apply(nil)).toBeNil()
		expect(describeValue:IsDefinedAt(true)).toBe(false)
	end)

	it("should try a long list of cases", function()
		local partialFunction = Match.cases(longCases(30000))

		expect(partialFunction:Apply(5)).toBe(5)
		expect(partialFunction:IsDefinedAt("other")).toBe(false)
	end)
end)

describe("Match.isCase(value)", function()
	it("should be true for the cases that case and caseIf return", function()
		expect(Match.isCase(Match.case(1, function()
			return nil
		end))).toBe(true)
		expect(Match.isCase(Match.caseIf(1, function()
			return true
		end, function()
			return nil
		end))).toBe(true)
	end)

	it("should be false for anything else", function()
		local values: { any } = {
			Pattern.var(),
			{},
			{ _handler = function() end },
			Match.cases({}),
			function() end,
			5,
			"case",
		}
		for _, value in ipairs(values) do
			expect(Match.isCase(value)).toBe(false)
		end
		expect(Match.isCase(nil)).toBe(false)
	end)
end)
