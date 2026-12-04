--!strict
--[=[
	Chooses what to do with a value by its shape, as Scala's `match` does. A match is a list of
	cases, each a [Pattern] with a handler, and with a guard where [Match.caseIf] gives one. The
	cases are tried in order. The first case whose pattern matches the value, and whose guard
	passes, gives the result: its handler is called with the values the pattern captured. Use it to
	take an [Option], an [Either], a list or the cases of an enum apart and compute something
	different for each, in one expression.

	https://docs.scala-lang.org/tour/pattern-matching.html

	```lua
	local Shape = ScalaEnum.define("Shape", {
		{ "Circle", "radius" },
		{ "Rectangle", "width", "height" },
		"Dot",
	})

	local circle = Pattern.caseClass(Shape.Circle, Pattern.var())
	local rectangle = Pattern.caseClass(Shape.Rectangle, Pattern.var(), Pattern.var())

	local function area(shape: any): number
		return Match.of(shape, {
			Match.case(circle, function(radius: number)
				return math.pi * radius ^ 2
			end),
			Match.caseIf(rectangle, function(width: number, height: number)
				return width == height
			end, function(side: number)
				return side * side
			end),
			Match.case(rectangle, function(width: number, height: number)
				return width * height
			end),
			Match.case(Pattern.any(), function()
				return 0
			end),
		})
	end

	print(area(Shape.Rectangle.new(3, 3))) --> 9
	print(area(Shape.Rectangle.new(2, 5))) --> 10
	print(string.format("%.2f", area(Shape.Circle.new(1)))) --> 3.14
	print(area(Shape.Dot)) --> 0
	```

	Every part of a Scala `match` has a function here:

	| Scala | Match |
	| --- | --- |
	| `value match { case p => result }` | `Match.of(value, { Match.case(p, handler) })` |
	| `case p if condition => result` | [Match.caseIf] |
	| `case _ => result` | `Match.case(Pattern.any(), handler)` |
	| `{ case p => result }`, a function made of cases | [Match.cases], which returns a [PartialFunction] |
	| `MatchError` | the error of [Match.of] or of [PartialFunction.Apply] |

	When no case matches, [Match.of] errors with a `MatchError` that shows the value. End the list
	with a case of [Pattern.any] to give every other value a result.

	A match can also be run only for what its handlers do, such as printing or sending a message.
	Such a handler needs no `return`, also in strict mode, and the match then gives `nil`.

	```lua
	local function announce(found: any)
		Match.of(found, {
			Match.case(Pattern.some(Pattern.var()), function(name: string)
				print("found " .. name)
			end),
			Match.case(Pattern.none(), function()
				print("nothing found")
			end),
		})
	end

	announce(Option.some("Ada")) --> found Ada
	announce(Option.none()) --> nothing found
	print(Match.of(1, { Match.case(1, function() end) })) --> nil
	```

	:::info
	Scala checks a `match` when it compiles it, and warns when a value of a sealed type, such as an
	enum, could reach the end of the cases. Nothing here is checked before the match runs: a value
	that no case matches is an error when it is matched. The `Match` method of an enum value
	([ScalaEnum]) does check, on every call, that every case of the enum has a handler or that
	there is a default one.
	:::

	:::info
	A Scala `case` names the variables of its pattern, and the code after `=>` reads them by name.
	Here the handler receives the captured values as its arguments, in the order of the
	[Pattern.var]s of the pattern, and a guard receives the same values.
	:::

	:::tip
	A table of cases written inside a function builds its patterns and cases each time the function
	runs. Build the cases once, outside, when a match runs often: [Match.cases] turns them into a
	[PartialFunction] that can be kept and applied as often as needed.
	:::

	:::warning
	A match takes time proportional to the number of cases it tries, plus the cost of their
	patterns and guards. [Match.of] also reads the whole list of cases each time, to check it. Each
	pattern is matched at most once for each value, and no case after the one that applies is
	tried.
	:::

	@class Match
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local PartialFunction = require("PartialFunction")
local Pattern = require("Pattern")
local ScalaRunTime = require("ScalaRunTime")

--[=[
	One case of a match: a [Pattern], the guard of [Match.caseIf] if it has one, and a handler.
	[Match.case] and [Match.caseIf] make one, and [Match.of] and [Match.cases] take a list of them.
	A case is frozen. It has no methods of its own: it only means something in a list of cases.

	@class MatchCase
]=]
local MatchCase = {}
MatchCase.ClassName = "MatchCase"
MatchCase.__index = MatchCase

export type MatchCase<U = any> = typeof(setmetatable(
	{} :: {
		_pattern: Pattern.Pattern,
		_guard: ((...any) -> any)?,
		_handler: (...any) -> U,
	},
	{} :: typeof({ __index = MatchCase })
))

--[[
	Matches the value against the pattern and asks the guard, with the captured values written into
	`captures` from position 1. Returns whether the case applies and how many values it captured.
]]
function MatchCase._test(self: MatchCase, value: any, captures: { any }): (boolean, number)
	-- The one call to a private member of another module: Pattern and Match ship together
	local matched, count = self._pattern:_matchInto(value, captures, 0)
	if not matched then
		return false, 0
	end

	local guard = self._guard
	if guard ~= nil and not guard(table.unpack(captures, 1, count)) then
		return false, 0
	end

	return true, count
end

local Match = {}

--[[
	Every case has the type MatchCase<any>, whatever its handler returns, so that one list can hold
	cases whose handlers return different types (a value from one, nothing from another). A list
	typed with the result of its first case rejects the next case in strict mode.
]]
local function newCase(pattern: any, guard: ((...any) -> any)?, handler: (...any) -> ...any): MatchCase
	return table.freeze(setmetatable({
		_pattern = Pattern.from(pattern),
		_guard = guard,
		_handler = handler,
	}, MatchCase)) :: any
end

--[[
	Checks that `cases` is a plain array of cases without a hole, and returns how many values the
	case that captures the most captures, which is the size of the table the captures go into.
]]
local function checkCases(cases: any): number
	assert(type(cases) == "table" and getmetatable(cases) == nil, "Bad cases")

	local count = #cases
	assert(count > 0 or next(cases) == nil, "Bad cases")

	local mostCaptures = 0
	for index = 1, count do
		local case = cases[index]
		assert(Match.isCase(case), "Bad cases")
		mostCaptures = math.max(mostCaptures, case._pattern:GetCaptureCount())
	end

	-- A case after the position the length stops at means there is a hole before it
	if table.maxn(cases) > count then
		for key in cases do
			assert(not (type(key) == "number" and key > count and key % 1 == 0), "Bad cases")
		end
	end

	return mostCaptures
end

--[[
	The message of a MatchError. Showing the value runs its __tostring, which may raise or nest past
	the metamethod limit. As Scala's MatchError does when toString throws, the message then names
	the type of the value, so the caller still learns that the match failed.
]]
local function matchErrorOf(method: string, value: any): string
	local ok, rendered = pcall(ScalaRunTime.stringOf, value)
	if not ok then
		rendered = "a value of type " .. typeof(value)
	end

	return string.format("[%s] - MatchError: %s", method, rendered)
end

-- Returns the first of the cases that applies to the value, and how many values it captured
local function findCase(cases: { any }, count: number, value: any, captures: { any }): (any, number)
	for index = 1, count do
		local case = cases[index]
		local applies, captureCount = case:_test(value, captures)
		if applies then
			return case, captureCount
		end
	end

	return nil, 0
end

--[=[
	Returns a case that applies to the values that `pattern` matches, and calls `handler` with the
	values the pattern captures. This is Scala's `case pattern => result`.

	```lua
	local greet = Match.case(Pattern.some(Pattern.var()), function(name: string)
		return "Hello, " .. name
	end)
	local quit = Match.case("quit", function()
		return "Goodbye"
	end)

	print(Match.of(Option.some("Ada"), { greet, quit })) --> Hello, Ada
	print(Match.of("quit", { greet, quit })) --> Goodbye
	```

	A `pattern` that is not a [Pattern] is a literal, as [Pattern.from] reads it. To match `nil`,
	use `Pattern.value(nil)`.

	@param pattern Pattern -- Or a literal
	@param handler (...any) -> ...any -- Receives the captured values and returns the result, or nothing
	@return MatchCase
]=]
function Match.case(pattern: any, handler: (...any) -> ...any): MatchCase
	assert(pattern ~= nil, "Bad pattern")
	assert(type(handler) == "function", "Bad handler")

	return newCase(pattern, nil, handler)
end

--[=[
	Returns a case that applies to the values that `pattern` matches and for which `guard` returns
	true, and calls `handler` with the values the pattern captures. This is Scala's
	`case pattern if condition => result`.

	```lua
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

	print(classify(-5), classify(0), classify(3)) --> negative zero positive
	```

	The guard receives the same values as the handler. It is only called when the pattern matches,
	and when it returns `false` or `nil` the next case is tried.

	@param pattern Pattern -- Or a literal
	@param guard (...any) -> boolean -- Receives the captured values and decides whether the case applies
	@param handler (...any) -> ...any -- Receives the captured values and returns the result, or nothing
	@return MatchCase
]=]
function Match.caseIf(pattern: any, guard: (...any) -> boolean, handler: (...any) -> ...any): MatchCase
	assert(pattern ~= nil, "Bad pattern")
	assert(type(guard) == "function", "Bad guard")
	assert(type(handler) == "function", "Bad handler")

	return newCase(pattern, guard, handler)
end

--[=[
	Matches `value` against the cases in order, and returns what the handler of the first case that
	applies returns. Errors with a `MatchError` when no case applies. This is Scala's
	`value match { ... }`.

	```lua
	local function report(result: any): string
		return Match.of(result, {
			Match.case(Pattern.success(Pattern.var()), function(level: number)
				return "loaded level " .. level
			end),
			Match.case(Pattern.failure(Pattern.var()), function(problem: string)
				return "failed: " .. problem
			end),
		})
	end

	print(report(Try.success(3))) --> loaded level 3
	print(report(Try.failure("timed out"))) --> failed: timed out
	report(Option.some(1)) --> error: [Match.of] - MatchError: Some(1)
	```

	The pattern of each case is matched once, and no case after the one that applies is tried. Only
	the first value the handler returns is returned, and a handler that returns nothing gives `nil`.
	The `MatchError` shows the value as [ScalaRunTime.stringOf] does. A value that cannot be shown,
	because its `__tostring` raises or it is nested too deep, is named by its type instead
	(`MatchError: a value of type table`), as Scala's `MatchError` does when `toString` throws.

	`cases` has to be an array of cases without a hole, which is checked before any case is tried.
	It may be empty, and then every value is an error.

	The handlers of one match may return values of different types, such as a value from one case
	and `nil` from another, so the result is typed `any`. In strict mode, annotate the variable
	that receives it: `local area: number = Match.of(shape, cases)`.

	@param value any
	@param cases { MatchCase }
	@return any -- What the handler of the case that applies returns
]=]
function Match.of(value: any, cases: { MatchCase }): any
	local captures = table.create(checkCases(cases))
	local case, count = findCase(cases, #cases, value, captures)
	if case == nil then
		error(matchErrorOf("Match.of", value))
	end

	return (case._handler(table.unpack(captures, 1, count)))
end

--[=[
	Returns a [PartialFunction] that is defined for the values that one of the cases applies to, and
	that returns what the handler of the first case that applies returns. This is a Scala anonymous
	function made of cases, such as `{ case Some(x) => x }`, and what `collect` takes.

	```lua
	local command = Match.cases({
		Match.case(Pattern.stringMatch("^/kick (%a+)$", Pattern.var()), function(name: string)
			return "kick " .. name
		end),
		Match.case("/help", function()
			return "help"
		end),
	})

	print(command:Apply("/kick Bob")) --> kick Bob
	print(command:IsDefinedAt("hello")) --> false
	print(List.of("/help", "hello", "/kick Bob"):Collect(command)) --> List(help, kick Bob)
	```

	[PartialFunction.IsDefinedAt] matches the patterns and asks the guards, but never calls a
	handler. [PartialFunction.Apply], [PartialFunction.ApplyOrElse] and the methods that use them,
	such as `Collect`, match each pattern once for each value. A value that no case applies to is a
	`MatchError` of [PartialFunction.Apply].

	The partial function keeps its own copy of the list, so changing `cases` afterwards does not
	change it. `cases` has to be an array of cases without a hole. It may be empty, and then the
	partial function is defined nowhere.

	As with [Match.of], the handlers may return values of different types, so the results are
	typed `any`.

	@param cases { MatchCase }
	@return PartialFunction<any, any>
]=]
function Match.cases(cases: { MatchCase }): PartialFunction.PartialFunction<any, any>
	local mostCaptures = checkCases(cases)
	local count = #cases
	local ownCases = table.freeze(table.move(cases, 1, count, 1, table.create(count)))

	local function isDefinedAt(value: any): boolean
		return findCase(ownCases, count, value, table.create(mostCaptures)) ~= nil
	end

	local function applyOrElse(value: any, default: (value: any) -> any): any
		local captures = table.create(mostCaptures)
		local case, captureCount = findCase(ownCases, count, value, captures)
		if case == nil then
			return (default(value))
		end

		return (case._handler(table.unpack(captures, 1, captureCount)))
	end

	-- PartialFunction applies through applyOrElse, so this only guards against a direct call
	local function apply(value: any): any
		return applyOrElse(value, function(unmatched: any): any
			error(matchErrorOf("PartialFunction.Apply", unmatched))
		end)
	end

	return PartialFunction.new(isDefinedAt, apply, applyOrElse)
end

--[=[
	Returns whether a value is a case, as [Match.case] and [Match.caseIf] return.

	```lua
	print(Match.isCase(Match.case(1, function()
		return "one"
	end))) --> true
	print(Match.isCase(Pattern.var())) --> false
	```

	@param value any
	@return boolean
]=]
function Match.isCase(value: any): boolean
	return DuckTypeUtils.isImplementation(MatchCase, value)
end

return Match
