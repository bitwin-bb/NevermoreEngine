--!strict
--[=[
	A description of the shape of a value, which can test whether a value has that shape and take
	parts out of it in the same step. This is what follows `case` in Scala. [Match] tries patterns
	one after the other to choose what to do with a value; on its own a pattern tests and takes
	apart a single value. Use patterns to tell values apart by their structure, such as an option,
	an either, a list, a tuple or a case class, and to read what is inside.

	https://docs.scala-lang.org/tour/extractor-objects.html

	```lua
	local Message = ScalaEnum.define("Message", {
		{ "Chat", "sender", "text" },
		{ "Kick", "reason" },
		"Ping",
	})

	local command = Pattern.caseClass(Message.Chat, Pattern.var(), Pattern.stringMatch("^/(%a+)$", Pattern.var()))

	print(command:Match(Message.Chat.new("Ada", "/dance"))) --> true Ada dance
	print(command:Match(Message.Chat.new("Ada", "hello"))) --> false
	print(command:Test(Message.Kick.new("spam"))) --> false
	```

	A pattern captures values with [Pattern.var] and [Pattern.bind], and with [Pattern.type],
	[Pattern.isA] and [Pattern.instance] when they are given no inner pattern. [Pattern.Match]
	returns `true` followed by the captured values when the value matches, and `false` alone when it
	does not. The values come in the order in which the parts that capture them are written in the
	pattern, from left to right. How many values a pattern captures is fixed when it is built
	([Pattern.GetCaptureCount]), so a captured `nil` keeps its place: `Pattern.some(Pattern.var())`
	matches `Option.some(nil)` and captures `nil`.

	Wherever a pattern expects another pattern, a value that is not a pattern is a literal, which
	matches the values that are `==` to it. `Pattern.seq(1, Pattern.var())` matches a sequence of two
	elements whose first element is 1. To match `nil`, or a value that is itself a pattern, use
	[Pattern.value].

	Every part of a Scala pattern has a function here:

	| Scala | Pattern |
	| --- | --- |
	| `_` | [Pattern.any] |
	| `x` | [Pattern.var] |
	| `42`, `"text"`, `` `expected` `` | the value itself, or [Pattern.value] |
	| `x @ p` | [Pattern.bind] |
	| `s: String`, `p: Point` | [Pattern.type], [Pattern.isA], [Pattern.instance] |
	| `Some(p)`, `None` | [Pattern.some], [Pattern.none] |
	| `Left(p)`, `Right(p)` | [Pattern.left], [Pattern.right] |
	| `Success(p)`, `Failure(p)` | [Pattern.success], [Pattern.failure] |
	| `head :: tail`, `Nil` | [Pattern.cons], [Pattern.empty] |
	| `Seq(a, b)`, `Seq(a, rest*)` | [Pattern.seq], [Pattern.seqRest] |
	| `(a, b)` | [Pattern.tuple] |
	| `Point(x, y)` | [Pattern.caseClass] |
	| `a \| b` | [Pattern.anyOf] |
	| `Extractor(a, b)` | [Pattern.extractor] |
	| `Regex(a, b)` | [Pattern.stringMatch] |

	Patterns are immutable. Their arguments are checked when they are built, so a pattern can be
	built once, kept in a local and used as often as needed. Any value can be matched against any
	pattern, and a value of another kind simply does not match, also an object whose class raises
	on a missing member, such as Nevermore's `Signal`. Matching only errors when something that it
	calls errors (a function that the pattern was given, except the check of a [Pattern.isA] for a
	table, the `__eq` of a literal, or the computation of an element of a [LazyList]), when an
	extractor returns something it should not,
	or when the Lua pattern of a [Pattern.stringMatch] is invalid or has a different number of
	captures than there are patterns.

	:::info
	Scala checks patterns when it compiles the code, and warns about one that can never match or
	about a `match` that leaves out a case of a sealed type. A pattern here is a value that is built
	while the game runs: its arguments are checked when it is built, and nothing is known about the
	values it will meet.
	:::

	:::info
	Scala gives every variable of a pattern a name. Here a captured value has a position instead, and
	the handler of a [Match.case] receives the captured values as its arguments, in order.
	:::

	:::info
	A sequence is a [List], an [IArray], a [LazyList], a [Range] or a plain Luau array, where Scala's
	`Seq(...)` matches any `Seq`. A [HashSet], a [HashMap], an [Option], a [Tuple], a string and a
	dictionary are not sequences, and an array with a hole is not one either.
	:::

	:::tip
	A table without `__eq` is only `==` to itself, so a plain array used as a literal matches only
	that very array. Match the elements of an array with [Pattern.seq] instead.
	:::

	:::warning
	Matching takes time proportional to the size of the pattern, plus what its parts cost. A literal
	costs a `==`, which compares the fields of a value object such as a case class. [Pattern.seqRest]
	reads a plain array in time proportional to its length, to make sure that it has no hole, and
	copies the rest of a plain array or an [IArray]; the rest of a [List], a [LazyList] or a [Range]
	is not copied. [Pattern.isA], [Pattern.extractor] and [Pattern.stringMatch] cost what their
	function or Lua pattern costs.
	:::

	@class Pattern
]=]

local require = require(script.Parent.loader).load(script)

local CaseClass = require("CaseClass")
local DuckTypeUtils = require("DuckTypeUtils")
local Either = require("Either")
local IArray = require("IArray")
local LazyList = require("LazyList")
local List = require("List")
local Option = require("Option")
local Range = require("Range")
local Try = require("Try")
local Tuple = require("Tuple")

--[[
	What every pattern does with a value: writes what it captures into `captures` after position
	`count`, and returns whether the value matched and the count after its captures. Each kind of
	pattern has one, and finds what it was built with in the fields of the pattern.
]]
type Matcher = (pattern: any, value: any, captures: { any }, count: number) -> (boolean, number)

-- A pattern that captures nothing never writes to the table it is given, so it can share this one
local NO_CAPTURES: { any } = table.freeze({})

local NO_PATTERNS: { any } = table.freeze({})

local function plural(count: number, noun: string): string
	return string.format("%d %s%s", count, noun, if count == 1 then "" else "s")
end

--[[
	Returns the number of elements of a table without a metatable that is an array without a
	hole, and nil when the table is a dictionary (it has keys but a length of 0) or has a hole (a
	nil before an element, or an element after the position its length stops at). Keys that are
	not positions are ignored, as ScalaArrayOps.toArray ignores them.
]]
local function arraySize(value: { any }): number?
	local size = #value
	if size == 0 then
		return if next(value) == nil then 0 else nil
	end

	for index = 1, size do
		if value[index] == nil then
			return nil
		end
	end

	if table.maxn(value) > size then
		for key in value do
			if type(key) == "number" and key > size and key % 1 == 0 then
				return nil
			end
		end
	end

	return size
end

--[[
	Asks the check of a class, such as Option.isOption, whether a value is one of its instances. The
	check compares the metatable, and looks the methods of the class up on any other table
	(DuckTypeUtils). That raises for an object whose class errors on a missing member, as the class
	of Nevermore's Signal does: such an object is not an instance, and matching it is not an error.
]]
local function isInstanceOf(isClass: (value: any) -> boolean, value: any): boolean
	if type(value) ~= "table" then
		return false
	end

	local ok, result = pcall(isClass, value)

	return ok and result
end

--[[
	How a pattern reads a value as a sequence: "array" for a table without a metatable (whose
	elements are still to be checked), "indexed" for an IArray or a Range, "List" or "LazyList".
	Nil for anything that is not a sequence.
]]
local function sequenceKind(value: any): string?
	if type(value) ~= "table" then
		return nil
	end

	local metatable = getmetatable(value)
	if metatable == nil then
		return "array"
	elseif metatable == List then
		return "List"
	elseif metatable == LazyList then
		return "LazyList"
	elseif metatable == IArray or metatable == Range then
		return "indexed"
	elseif type(metatable) ~= "table" then
		return nil
	end

	-- A sequence made by another copy of this package has a class table of its own, which is
	-- recognized by its methods. Looking every method of a class up on the value is slow, so only
	-- the class whose name the metatable holds is checked, and any other value is not a sequence
	-- at once. Read without the metatable, which raises for a missing member in some classes.
	local className = rawget(metatable, "ClassName")
	if className == "List" then
		return if isInstanceOf(List.isList, value) then "List" else nil
	elseif className == "LazyList" then
		return if isInstanceOf(LazyList.isLazyList, value) then "LazyList" else nil
	elseif className == "IArray" then
		return if isInstanceOf(IArray.isIArray, value) then "indexed" else nil
	elseif className == "Range" then
		return if isInstanceOf(Range.isRange, value) then "indexed" else nil
	end

	return nil
end

-- Matches the patterns against the values at the same positions of a table, one after the other
local function matchPositions(patterns: { any }, values: any, captures: { any }, count: number): (boolean, number)
	local current = count
	for index = 1, #patterns do
		local pattern = patterns[index]
		local matched
		matched, current = pattern._matcher(pattern, values[index], captures, current)
		if not matched then
			return false, count
		end
	end

	return true, current
end

-- Matches the patterns against the first elements of an IArray or a Range
local function matchIndexed(patterns: { any }, sequence: any, captures: { any }, count: number): (boolean, number)
	local current = count
	for index = 1, #patterns do
		local pattern = patterns[index]
		local matched
		matched, current = pattern._matcher(pattern, sequence:Apply(index), captures, current)
		if not matched then
			return false, count
		end
	end

	return true, current
end

--[[
	Matches the patterns against the first elements of a List or a LazyList by walking its cells,
	and also returns the cell after the last one matched. Each element is matched as soon as its
	cell is reached, so a LazyList is computed no further than the first element that does not
	match.
]]
local function matchCells(patterns: { any }, list: any, captures: { any }, count: number): (boolean, number, any)
	local current = count
	local cell = list
	for index = 1, #patterns do
		if cell:IsEmpty() then
			return false, count, nil
		end

		local pattern = patterns[index]
		local matched
		matched, current = pattern._matcher(pattern, cell:Head(), captures, current)
		if not matched then
			return false, count, nil
		end

		cell = cell:Tail()
	end

	return true, current, cell
end

-- Matches the one pattern a pattern is built around against a value
local function matchInner(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local inner = pattern._inner

	return inner._matcher(inner, value, captures, count)
end

local function matchAny(_pattern: any, _value: any, _captures: { any }, count: number): (boolean, number)
	return true, count
end

local function matchVar(_pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	-- Written even when the value is nil, which replaces whatever an earlier attempt left there
	captures[count + 1] = value

	return true, count + 1
end

local function matchValue(pattern: any, value: any, _captures: { any }, count: number): (boolean, number)
	return pattern._data == value, count
end

local function matchBind(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local matched, current = matchInner(pattern, value, captures, count + 1)
	if not matched then
		return false, count
	end

	captures[count + 1] = value

	return true, current
end

local function matchType(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if typeof(value) ~= pattern._data then
		return false, count
	end

	return matchInner(pattern, value, captures, count)
end

local function matchIsA(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	-- A check such as Option.isOption raises for an object whose class errors on a missing member
	local predicate = pattern._data
	local passes = if type(value) == "table" then isInstanceOf(predicate, value) else predicate(value)
	if not passes then
		return false, count
	end

	return matchInner(pattern, value, captures, count)
end

local function matchInstance(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if typeof(value) ~= "Instance" or not value:IsA(pattern._data) then
		return false, count
	end

	return matchInner(pattern, value, captures, count)
end

local function matchSome(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(Option.isOption, value) or value:IsEmpty() then
		return false, count
	end

	return matchInner(pattern, value:Get(), captures, count)
end

local function matchNone(_pattern: any, value: any, _captures: { any }, count: number): (boolean, number)
	if isInstanceOf(Option.isOption, value) and value:IsEmpty() then
		return true, count
	end

	return false, count
end

local function matchLeft(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(Either.isEither, value) or not value:IsLeft() then
		return false, count
	end

	return matchInner(pattern, value:Merge(), captures, count)
end

local function matchRight(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(Either.isEither, value) or not value:IsRight() then
		return false, count
	end

	return matchInner(pattern, value:Merge(), captures, count)
end

local function matchSuccess(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(Try.isTry, value) or not value:IsSuccess() then
		return false, count
	end

	return matchInner(pattern, value:Get(), captures, count)
end

local function matchFailure(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(Try.isTry, value) or not value:IsFailure() then
		return false, count
	end

	return matchInner(pattern, value:Failed():Get(), captures, count)
end

local function matchCons(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if not isInstanceOf(List.isList, value) or value:IsEmpty() then
		return false, count
	end

	local head = pattern._patterns[1]
	local matched, current = head._matcher(head, value:Head(), captures, count)
	if not matched then
		return false, count
	end

	local tail = pattern._patterns[2]
	matched, current = tail._matcher(tail, value:Tail(), captures, current)
	if not matched then
		return false, count
	end

	return true, current
end

local function matchEmpty(_pattern: any, value: any, _captures: { any }, count: number): (boolean, number)
	local kind = sequenceKind(value)
	if kind == "array" then
		return next(value) == nil, count
	elseif kind ~= nil then
		return value:IsEmpty(), count
	end

	return false, count
end

local function matchSeq(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local patterns = pattern._patterns
	local size = #patterns
	local kind = sequenceKind(value)

	if kind == "array" then
		-- A different length means a different size or a hole, and neither matches
		if #value ~= size or arraySize(value) ~= size then
			return false, count
		end

		return matchPositions(patterns, value, captures, count)
	elseif kind == "indexed" then
		if value:Size() ~= size then
			return false, count
		end

		return matchIndexed(patterns, value, captures, count)
	elseif kind == "List" then
		if value:Size() ~= size then
			return false, count
		end

		local matched, current = matchCells(patterns, value, captures, count)

		return matched, current
	elseif kind == "LazyList" then
		-- Its size is not known without computing it, so the elements are matched as they come
		local matched, current, rest = matchCells(patterns, value, captures, count)
		if not matched or not rest:IsEmpty() then
			return false, count
		end

		return true, current
	end

	return false, count
end

local function matchSeqRest(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local patterns = pattern._patterns
	local size = #patterns
	local kind = sequenceKind(value)
	local matched: boolean
	local current: number
	local rest: any

	if kind == "array" then
		local total = arraySize(value)
		if total == nil or total < size then
			return false, count
		end

		matched, current = matchPositions(patterns, value, captures, count)
		if matched then
			rest = table.move(value, size + 1, total, 1, table.create(total - size))
		end
	elseif kind == "indexed" then
		if value:Size() < size then
			return false, count
		end

		matched, current = matchIndexed(patterns, value, captures, count)
		if matched then
			rest = if size == 0 then value else value:Drop(size)
		end
	elseif kind == "List" then
		if value:Size() < size then
			return false, count
		end

		matched, current, rest = matchCells(patterns, value, captures, count)
	elseif kind == "LazyList" then
		matched, current, rest = matchCells(patterns, value, captures, count)
	else
		return false, count
	end

	if not matched then
		return false, count
	end

	matched, current = matchInner(pattern, rest, captures, current)
	if not matched then
		return false, count
	end

	return true, current
end

local function matchTuple(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local patterns = pattern._patterns
	if not Tuple.isTuple(value) or value.n ~= #patterns then
		return false, count
	end

	return matchPositions(patterns, value, captures, count)
end

local function matchCaseClass(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local companion = pattern._data
	if not companion.isInstance(value) then
		return false, count
	end

	local fieldNames = companion.FieldNames
	local patterns = pattern._patterns
	local current = count
	for index = 1, #patterns do
		local field = patterns[index]
		local matched
		matched, current = field._matcher(field, value[fieldNames[index]], captures, current)
		if not matched then
			return false, count
		end
	end

	return true, current
end

local function matchAnyOf(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local alternatives = pattern._patterns
	for index = 1, #alternatives do
		local alternative = alternatives[index]

		-- An alternative captures nothing, so it leaves the count as it was
		if alternative._matcher(alternative, value, captures, count) then
			return true, count
		end
	end

	return false, count
end

local function matchExtractor(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	local result = pattern._data(value)
	local patterns = pattern._patterns
	local size = #patterns

	if size == 0 and type(result) == "boolean" then
		return result, count
	end

	assert(isInstanceOf(Option.isOption, result), "Bad unapply result")
	if result:IsEmpty() then
		return false, count
	elseif size == 0 then
		return true, count
	elseif size == 1 then
		local only = patterns[1]

		return only._matcher(only, result:Get(), captures, count)
	end

	local fields = result:Get()
	assert(Tuple.isTuple(fields) and fields.n == size, "Bad unapply result")

	return matchPositions(patterns, fields, captures, count)
end

local function matchString(pattern: any, value: any, captures: { any }, count: number): (boolean, number)
	if type(value) ~= "string" then
		return false, count
	end

	local luaPattern = pattern._data
	local patterns = pattern._patterns
	local size = #patterns
	if size == 0 then
		return string.find(value, luaPattern) ~= nil, count
	end

	local found = table.pack(string.match(value, luaPattern))
	if found[1] == nil then
		return false, count
	elseif found.n ~= size then
		error(
			string.format(
				"[Pattern.stringMatch] - expected %s for %s, got %d",
				plural(found.n, "pattern"),
				luaPattern,
				size
			)
		)
	end

	return matchPositions(patterns, found, captures, count)
end

local Pattern = {}
Pattern.ClassName = "Pattern"
Pattern.__index = Pattern

export type Pattern = typeof(setmetatable(
	{} :: {
		_matcher: Matcher,
		_captureCount: number,
		_data: any,
		_inner: any,
		_patterns: { any },
	},
	{} :: typeof({ __index = Pattern })
))

local function newPattern(matcher: Matcher, captureCount: number, data: any, inner: any, patterns: { any }?): Pattern
	return table.freeze(setmetatable({
		_matcher = matcher,
		_captureCount = captureCount,
		_data = data,
		_inner = inner,
		_patterns = patterns or NO_PATTERNS,
	}, Pattern)) :: any
end

local ANY = newPattern(matchAny, 0, nil, nil, nil)
local VAR = newPattern(matchVar, 1, nil, nil, nil)
local NONE = newPattern(matchNone, 0, nil, nil, nil)
local EMPTY = newPattern(matchEmpty, 0, nil, nil, nil)

-- Reads a value where a pattern expects another pattern. Nil is an error with the message given.
local function toPattern(value: any, message: string): Pattern
	assert(value ~= nil, message)

	return Pattern.from(value)
end

-- The optional inner pattern of type, isA and instance, which captures the value when it is absent
local function toInnerPattern(inner: any): Pattern
	if inner == nil then
		return VAR
	end

	return Pattern.from(inner)
end

-- Reads `count` values where a pattern expects other patterns, and adds up what they capture
local function toPatterns(values: { any }, count: number): ({ Pattern }, number)
	local patterns = table.create(count)
	local captureCount = 0
	for index = 1, count do
		local pattern = toPattern(values[index], "Bad pattern")
		patterns[index] = pattern
		captureCount += pattern._captureCount
	end

	return table.freeze(patterns), captureCount
end

--[=[
	Returns the pattern that matches every value and captures nothing. This is Scala's `_`. Every
	call returns the same object.

	```lua
	print(Pattern.any():Match(nil)) --> true
	print(Pattern.tuple(Pattern.any(), Pattern.var()):Match(Tuple.new("skip", "keep"))) --> true keep
	```

	@return Pattern
]=]
function Pattern.any(): Pattern
	return ANY
end

--[=[
	Returns the pattern that matches every value and captures it. This is a variable in a Scala
	pattern, such as the `x` of `case Some(x)`. Every call returns the same object.

	```lua
	print(Pattern.var():Match(5)) --> true 5
	print(Pattern.some(Pattern.var()):Match(Option.some("sword"))) --> true sword
	```

	@return Pattern
]=]
function Pattern.var(): Pattern
	return VAR
end

--[=[
	Returns a pattern that matches the values that are `==` to `literal`, and captures nothing. This
	is a literal in a Scala pattern, such as the `42` of `case 42`, or a stable identifier such as
	`` case `expected` ``.

	Where a pattern expects another pattern, any value that is not a pattern is already read as a
	literal. This function is needed for `nil`, for a literal that is itself a pattern, and to match
	a literal on its own.

	```lua
	print(Pattern.value(nil):Test(nil)) --> true
	print(Pattern.value(nil):Test(false)) --> false
	print(Pattern.value(Tuple.new(1, 2)):Test(Tuple.new(1, 2))) --> true
	print(Pattern.value(0 / 0):Test(0 / 0)) --> false
	```

	Values are compared with `==`. A value object such as a [Tuple], an [Option] or an instance of a
	case class matches the ones that are equal to it, a table without `__eq` matches only itself,
	values of different types never match (`1` does not match `"1"`), and NaN matches nothing.

	@param literal any
	@return Pattern
]=]
function Pattern.value(literal: any): Pattern
	return newPattern(matchValue, 0, literal, nil, nil)
end

--[=[
	Returns a pattern that matches what `pattern` matches, and captures the whole value before the
	values that `pattern` captures. This is Scala's `name @ pattern`.

	```lua
	local wrapped = Pattern.bind(Pattern.some(Pattern.var()))

	print(wrapped:Match(Option.some(5))) --> true Some(5) 5
	print(wrapped:Match(Option.none())) --> false
	```

	@param pattern Pattern
	@return Pattern
]=]
function Pattern.bind(pattern: any): Pattern
	local inner = toPattern(pattern, "Bad pattern")

	return newPattern(matchBind, 1 + inner._captureCount, nil, inner, nil)
end

--[=[
	Returns a pattern that matches a value whose `typeof` is `typeName` and that `inner` matches.
	Without `inner` it captures the value, as `s: String` does in Scala.

	```lua
	print(Pattern.type("string"):Match("hello")) --> true hello
	print(Pattern.type("string"):Match(5)) --> false
	print(Pattern.type("number", Pattern.any()):Match(5)) --> true
	print(Pattern.type("Vector3"):Test(Vector3.new(1, 2, 3))) --> true
	```

	@param typeName string -- What `typeof` returns for the values to match, such as `"number"`
	@param inner Pattern? -- Matched against the value as well. Defaults to [Pattern.var]
	@return Pattern
]=]
function Pattern.type(typeName: string, inner: any?): Pattern
	assert(type(typeName) == "string", "Bad typeName")

	local innerPattern = toInnerPattern(inner)

	return newPattern(matchType, innerPattern._captureCount, typeName, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a value that passes `check` and that `inner` matches. Without
	`inner` it captures the value. This is a typed pattern of Scala, such as `p: Point`.

	`check` is read in this order:

	- A function is a predicate, such as [Option.isOption]. A value passes when it returns a truthy
	value.
	- A table that holds an `isInstance` function itself, such as the companion of a case class or
	an enum, is asked with it. A function that the table only finds through its metatable does not
	count.
	- Any other table is a class. A value passes when its metatable is that table.

	```lua
	local Point = CaseClass.define("Point", { "x", "y" })

	print(Pattern.isA(Option.isOption):Test(Option.none())) --> true
	print(Pattern.isA(Point):Match(Point.new(1, 2))) --> true Point(1, 2)
	print(Pattern.isA(Message):Test(Message.Ping)) --> true
	print(Pattern.isA(List, Pattern.any()):Match(List.of(1))) --> true
	```

	The predicate is called once each time a value is matched, and only its first result counts.
	When it raises for a table, the table does not match: a check such as [Option.isOption] looks
	the methods of its class up on the value, which raises for an object whose class errors on a
	missing member, such as Nevermore's `Signal`. An error for any other value is raised.

	@param check ((value: any) -> boolean) | table -- A predicate, a companion or an enum, or a class
	@param inner Pattern? -- Matched against the value as well. Defaults to [Pattern.var]
	@return Pattern
]=]
function Pattern.isA(check: any, inner: any?): Pattern
	assert(type(check) == "function" or type(check) == "table", "Bad check")

	local predicate: (value: any) -> any
	if type(check) == "function" then
		predicate = check
	else
		-- Read without the metatable, which raises for a missing member in some classes, such as the
		-- class of Nevermore's Signal, that are meant to be matched by their metatable
		local isInstance = rawget(check, "isInstance")
		if type(isInstance) == "function" then
			predicate = isInstance
		else
			predicate = function(value: any): boolean
				return getmetatable(value) == check
			end
		end
	end

	local innerPattern = toInnerPattern(inner)

	return newPattern(matchIsA, innerPattern._captureCount, predicate, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a Roblox `Instance` whose `IsA(className)` is true and that `inner`
	matches. Without `inner` it captures the instance.

	```lua
	local part = Instance.new("Part")

	print(Pattern.instance("BasePart"):Test(part)) --> true
	print(Pattern.instance("Model"):Test(part)) --> false
	print(Pattern.instance("BasePart"):Test({ ClassName = "Part" })) --> false
	```

	@param className string
	@param inner Pattern? -- Matched against the instance as well. Defaults to [Pattern.var]
	@return Pattern
]=]
function Pattern.instance(className: string, inner: any?): Pattern
	assert(type(className) == "string", "Bad className")

	local innerPattern = toInnerPattern(inner)

	return newPattern(matchInstance, innerPattern._captureCount, className, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a `Some` whose value `inner` matches. This is Scala's `Some(p)`.

	```lua
	local anything = Pattern.some(Pattern.var())

	print(anything:Match(Option.some(5))) --> true 5
	print(anything:Match(Option.some(nil))) --> true nil
	print(anything:Match(Option.none())) --> false
	print(Pattern.some(5):Test(Option.some(5))) --> true
	```

	@param inner Pattern
	@return Pattern
]=]
function Pattern.some(inner: any): Pattern
	local innerPattern = toPattern(inner, "Bad inner")

	return newPattern(matchSome, innerPattern._captureCount, nil, innerPattern, nil)
end

--[=[
	Returns the pattern that matches `None`. This is Scala's `None`. Every call returns the same
	object.

	```lua
	print(Pattern.none():Test(Option.none())) --> true
	print(Pattern.none():Test(Option.some(nil))) --> false
	print(Pattern.none():Test(nil)) --> false
	```

	@return Pattern
]=]
function Pattern.none(): Pattern
	return NONE
end

--[=[
	Returns a pattern that matches a `Left` whose value `inner` matches. This is Scala's `Left(p)`.

	```lua
	local problem = Pattern.left(Pattern.var())

	print(problem:Match(Either.left("not found"))) --> true not found
	print(problem:Match(Either.right(5))) --> false
	```

	@param inner Pattern
	@return Pattern
]=]
function Pattern.left(inner: any): Pattern
	local innerPattern = toPattern(inner, "Bad inner")

	return newPattern(matchLeft, innerPattern._captureCount, nil, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a `Right` whose value `inner` matches. This is Scala's
	`Right(p)`.

	```lua
	local result = Pattern.right(Pattern.var())

	print(result:Match(Either.right(5))) --> true 5
	print(result:Match(Either.left("not found"))) --> false
	```

	@param inner Pattern
	@return Pattern
]=]
function Pattern.right(inner: any): Pattern
	local innerPattern = toPattern(inner, "Bad inner")

	return newPattern(matchRight, innerPattern._captureCount, nil, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a `Success` whose value `inner` matches. This is Scala's
	`Success(p)`.

	```lua
	local loaded = Pattern.success(Pattern.var())

	print(loaded:Match(Try.success(5))) --> true 5
	print(loaded:Match(Try.failure("timed out"))) --> false
	```

	@param inner Pattern
	@return Pattern
]=]
function Pattern.success(inner: any): Pattern
	local innerPattern = toPattern(inner, "Bad inner")

	return newPattern(matchSuccess, innerPattern._captureCount, nil, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a `Failure` whose error `inner` matches. The error is the value
	that was thrown, as [Try] holds it. This is Scala's `Failure(p)`.

	```lua
	local failed = Pattern.failure(Pattern.var())

	print(failed:Match(Try.failure("timed out"))) --> true timed out
	print(failed:Match(Try.success(5))) --> false
	```

	@param inner Pattern
	@return Pattern
]=]
function Pattern.failure(inner: any): Pattern
	local innerPattern = toPattern(inner, "Bad inner")

	return newPattern(matchFailure, innerPattern._captureCount, nil, innerPattern, nil)
end

--[=[
	Returns a pattern that matches a [List] that is not empty, whose first element `head` matches
	and whose rest `tail` matches. This is Scala's `head :: tail`. The rest is the list's own tail,
	so matching it takes no copy.

	```lua
	local firstAndRest = Pattern.cons(Pattern.var(), Pattern.var())

	print(firstAndRest:Match(List.of(1, 2, 3))) --> true 1 List(2, 3)
	print(firstAndRest:Match(List.of(1))) --> true 1 List()
	print(firstAndRest:Match(List.empty())) --> false
	```

	Only a [List] matches. Use [Pattern.seqRest] for the other sequences.

	@param head Pattern
	@param tail Pattern
	@return Pattern
]=]
function Pattern.cons(head: any, tail: any): Pattern
	local headPattern = toPattern(head, "Bad head")
	local tailPattern = toPattern(tail, "Bad tail")

	return newPattern(
		matchCons,
		headPattern._captureCount + tailPattern._captureCount,
		nil,
		nil,
		table.freeze({ headPattern, tailPattern })
	)
end

--[=[
	Returns the pattern that matches an empty sequence: an empty [List], [IArray], [LazyList] or
	[Range], or an empty table. This is Scala's `Nil`, or `Seq()`. Every call returns the same object.

	```lua
	print(Pattern.empty():Test(List.empty())) --> true
	print(Pattern.empty():Test({})) --> true
	print(Pattern.empty():Test(Range.exclusive(1, 1))) --> true
	print(Pattern.empty():Test(Option.none())) --> false
	```

	A [LazyList] is computed up to its first element and no further.

	@return Pattern
]=]
function Pattern.empty(): Pattern
	return EMPTY
end

--[=[
	Returns a pattern that matches a sequence of exactly as many elements as there are patterns,
	whose elements the patterns match in order. This is Scala's `Seq(a, b, c)`. A sequence is a
	[List], an [IArray], a [LazyList], a [Range] or a plain array.

	```lua
	local origin = Pattern.seq(0, 0)
	local pair = Pattern.seq(Pattern.var(), Pattern.var())

	print(origin:Test({ 0, 0 })) --> true
	print(pair:Match(List.of("a", "b"))) --> true a b
	print(pair:Match(IArray.of(1, 2, 3))) --> false
	```

	The size of a sequence is compared before any element is matched, except for a [LazyList], whose
	size is not known until it is computed. Its elements are matched as they are computed, and it is
	computed no further than needed: up to the first element that does not match, or one element
	past the last pattern. So a pattern can be matched against an infinite list.

	```lua
	print(Pattern.seq(1, 2):Test(LazyList.from(1))) --> false
	print(Pattern.seq(1, 2):Test(LazyList.from(1):Take(2))) --> true
	```

	@param ... Pattern
	@return Pattern
]=]
function Pattern.seq(...: any): Pattern
	local patterns, captureCount = toPatterns({ ... }, select("#", ...))

	return newPattern(matchSeq, captureCount, nil, nil, patterns)
end

--[=[
	Returns a pattern that matches a sequence of at least as many elements as `patterns` holds,
	whose first elements `patterns` match in order and whose remaining elements `rest` matches. This
	is Scala's `Seq(a, b, rest*)`.

	The remaining elements are handed to `rest` as the same kind of sequence: a [List] or a
	[LazyList] gives the rest of its own cells, which matching neither copies nor computes, an
	[IArray] and a [Range] what their `Drop` returns, and a plain array a new array.

	```lua
	local give = Pattern.seqRest({ "give", Pattern.var() }, Pattern.var())

	local matched, target, items = give:Match({ "give", "Ada", "sword", "shield" })
	print(matched, target, table.concat(items, ", ")) --> true Ada sword, shield
	print(give:Match(List.of("give", "Ada", "sword"))) --> true Ada List(sword)
	print(give:Match({ "give" })) --> false
	```

	As with [Pattern.seq], the size of a sequence is compared before any element is matched, except
	for a [LazyList]. That is computed up to the last element that `patterns` matches and no
	further, so the rest of an infinite list can be matched too.

	```lua
	print(Pattern.seqRest({ 1, 2 }, Pattern.var()):Match(LazyList.from(1))) --> true LazyList(<not computed>)
	```

	@param patterns { Pattern } -- The patterns of the first elements, as an array
	@param rest Pattern -- Matched against the remaining elements
	@return Pattern
]=]
function Pattern.seqRest(patterns: { any }, rest: any): Pattern
	assert(
		type(patterns) == "table" and getmetatable(patterns :: any) == nil and arraySize(patterns) ~= nil,
		"Bad patterns"
	)

	local restPattern = toPattern(rest, "Bad rest")
	local leading, captureCount = toPatterns(patterns, #patterns)

	return newPattern(matchSeqRest, captureCount + restPattern._captureCount, nil, restPattern, leading)
end

--[=[
	Returns a pattern that matches a [Tuple] of exactly as many fields as there are patterns, whose
	fields the patterns match in order. This is Scala's `(a, b)`.

	```lua
	local gold = Pattern.tuple("gold", Pattern.var())

	print(gold:Match(Tuple.new("gold", 50))) --> true 50
	print(gold:Match(Tuple.new("gems", 50))) --> false
	print(gold:Match(Tuple.new("gold", 50, "extra"))) --> false
	```

	@param ... Pattern
	@return Pattern
]=]
function Pattern.tuple(...: any): Pattern
	local patterns, captureCount = toPatterns({ ... }, select("#", ...))

	return newPattern(matchTuple, captureCount, nil, nil, patterns)
end

--[=[
	Returns a pattern that matches an instance of the case class that `companion` belongs to, whose
	fields the patterns match in order. This is Scala's `Point(x, y)`. The companion of a class case
	of a [ScalaEnum], such as `Message.Chat`, is a case class companion too.

	There has to be one pattern for each field, which is checked when the pattern is built.

	```lua
	local Point = CaseClass.define("Point", { "x", "y" })
	local onXAxis = Pattern.caseClass(Point, Pattern.var(), 0)

	print(onXAxis:Match(Point.new(5, 0))) --> true 5
	print(onXAxis:Match(Point.new(5, 1))) --> false
	print(Pattern.caseClass(Message.Kick, Pattern.var()):Match(Message.Kick.new("spam"))) --> true spam
	Pattern.caseClass(Point, Pattern.var()) --> error: [Pattern.caseClass] - expected 2 patterns for Point, got 1
	```

	A singleton case of an enum and a case object have no fields: match them with the value itself,
	as a literal (`Message.Ping`).

	@param companion CaseClassCompanion<T>
	@param ... Pattern -- One pattern for each field
	@return Pattern
]=]
function Pattern.caseClass(companion: any, ...: any): Pattern
	assert(isInstanceOf(CaseClass.isCompanion, companion), "Bad companion")

	local count = select("#", ...)
	local patterns, captureCount = toPatterns({ ... }, count)
	if count ~= companion.Arity then
		error(
			string.format(
				"[Pattern.caseClass] - expected %s for %s, got %d",
				plural(companion.Arity, "pattern"),
				companion.Name,
				count
			)
		)
	end

	return newPattern(matchCaseClass, captureCount, companion, nil, patterns)
end

--[=[
	Returns a pattern that matches what any of the patterns matches, trying them in order. This is
	Scala's `a | b`.

	As in Scala, an alternative cannot capture a value, because the others would not capture it.
	That is an error when the pattern is built, and so is a call without alternatives.

	```lua
	local primary = Pattern.anyOf("red", "green", "blue")

	print(primary:Test("green")) --> true
	print(primary:Test("pink")) --> false
	Pattern.anyOf(Pattern.var(), 1) --> error: [Pattern.anyOf] - alternative 1 captures 1 value, but an alternative cannot capture
	```

	@param ... Pattern -- At least one alternative
	@return Pattern
]=]
function Pattern.anyOf(...: any): Pattern
	local count = select("#", ...)
	local alternatives = toPatterns({ ... }, count)
	if count == 0 then
		error("[Pattern.anyOf] - expected at least 1 alternative, got 0")
	end

	for index = 1, count do
		local captureCount = alternatives[index]._captureCount
		if captureCount > 0 then
			error(
				string.format(
					"[Pattern.anyOf] - alternative %d captures %s, but an alternative cannot capture",
					index,
					plural(captureCount, "value")
				)
			)
		end
	end

	return newPattern(matchAnyOf, 0, nil, nil, alternatives)
end

--[=[
	Returns a pattern that asks `unapply` whether a value matches and what to take out of it, and
	matches what it takes out against the patterns. This is a Scala extractor object, whose
	`unapply` method does the same.

	What `unapply` returns depends on the number of patterns:

	- With none, it returns a boolean, or an [Option] that is a `Some` when the value matches.
	- With one, it returns an [Option]: `None` when the value does not match, or a `Some` whose
	value the pattern matches.
	- With several, it returns an [Option] of a [Tuple] with one field for each pattern.

	```lua
	local function parseNumber(value: any): Option.Option<number>
		return Option.of(tonumber(value))
	end

	local number = Pattern.extractor(parseNumber, Pattern.var())

	print(number:Match("42")) --> true 42
	print(number:Match("lots")) --> false
	```

	```lua
	local function fullName(value: any): Option.Option<any>
		local first, last = string.match(tostring(value), "^(%a+) (%a+)$")
		if first == nil then
			return Option.none()
		end

		return Option.some(Tuple.new(first, last))
	end

	print(Pattern.extractor(fullName, Pattern.var(), Pattern.var()):Match("Ada Lovelace")) --> true Ada Lovelace
	print(Pattern.extractor(fullName):Test("Ada")) --> false
	```

	`unapply` is called once each time a value is matched, and only its first result counts.
	Anything else than what is listed above is an error when the value is matched: `Bad unapply
	result`.

	@param unapply (value: any) -> boolean | Option<any>
	@param ... Pattern -- Matched against what `unapply` takes out of the value
	@return Pattern
]=]
function Pattern.extractor(unapply: (value: any) -> any, ...: any): Pattern
	assert(type(unapply) == "function", "Bad unapply")

	local patterns, captureCount = toPatterns({ ... }, select("#", ...))

	return newPattern(matchExtractor, captureCount, unapply, nil, patterns)
end

--[=[
	Returns a pattern that matches a string in which `luaPattern` is found, as `string.match` finds
	it, and whose captures the patterns match in order. When the Lua pattern has no captures, the
	whole match is matched against the one pattern. Without patterns it only tests whether the
	string matches. This is how Scala matches a string with a regular expression, as in
	`case Regex(a, b)`.

	```lua
	local setting = Pattern.stringMatch("^(%a+)=(%d+)$", Pattern.var(), Pattern.var())

	print(setting:Match("speed=16")) --> true speed 16
	print(setting:Match("speed")) --> false
	print(Pattern.stringMatch("%d+", Pattern.var()):Match("level 12")) --> true 12
	print(Pattern.stringMatch("^/"):Test("/dance")) --> true
	```

	The captures are what `string.match` returns, which are strings, or numbers for the position
	captures `()`. Only strings match: a number is not converted.

	The number of patterns has to be the number of values that `string.match` returns. Which that is
	can only be known once a string matches, so a different number is an error then, and not when
	the pattern is built.

	```lua
	Pattern.stringMatch("^(%a+)=(%d+)$", Pattern.var()):Match("speed=16") --> error: [Pattern.stringMatch] - expected 2 patterns for ^(%a+)=(%d+)$, got 1
	```

	An invalid Lua pattern is not detected when the pattern is built. Luau errors with its own
	message when matching a string reaches the invalid part of the Lua pattern, and a string that
	fails to match before that part does not match.

	```lua
	local unclosed = Pattern.stringMatch("a[")

	print(unclosed:Test("b")) --> false
	unclosed:Test("a") --> error: malformed pattern (missing ']')
	```

	:::info
	In Scala, `case Regex(a, b)` only matches a string that the regular expression matches as a
	whole, unless it is made `unanchored`, and a regular expression with another number of groups
	than patterns does not match. A Lua pattern is found anywhere in the string, as `string.match`
	finds it: start it with `^` and end it with `$` to match the whole string. Another number of
	captures than patterns is an error here.
	:::

	@param luaPattern string
	@param ... Pattern -- One pattern for each value that `string.match` returns
	@return Pattern
]=]
function Pattern.stringMatch(luaPattern: string, ...: any): Pattern
	assert(type(luaPattern) == "string", "Bad luaPattern")

	local patterns, captureCount = toPatterns({ ... }, select("#", ...))

	return newPattern(matchString, captureCount, luaPattern, nil, patterns)
end

--[=[
	Returns whether a value is a pattern.

	```lua
	print(Pattern.isPattern(Pattern.var())) --> true
	print(Pattern.isPattern(5)) --> false
	```

	@param value any
	@return boolean
]=]
function Pattern.isPattern(value: any): boolean
	return DuckTypeUtils.isImplementation(Pattern, value)
end

--[=[
	Returns the value itself when it is a pattern, and [Pattern.value] of it otherwise. This is how
	every pattern reads the patterns it is given, and how a [Match.case] reads its pattern.

	```lua
	local pattern = Pattern.var()

	print(Pattern.from(pattern) == pattern) --> true
	print(Pattern.from(5):Test(5)) --> true
	print(Pattern.from(nil):Test(nil)) --> true
	```

	```lua
	local quit = Match.case("quit", function()
		return "Goodbye"
	end)

	print(Match.of("quit", { quit })) --> Goodbye
	```

	@param value any
	@return Pattern
]=]
function Pattern.from(value: any): Pattern
	if isInstanceOf(Pattern.isPattern, value) then
		return value
	end

	return Pattern.value(value)
end

--[=[
	Returns whether the value matches the pattern.

	```lua
	print(Pattern.some(Pattern.any()):Test(Option.some(1))) --> true
	print(Pattern.some(Pattern.any()):Test(Option.none())) --> false
	```

	@param value any
	@return boolean
]=]
function Pattern.Test(self: Pattern, value: any): boolean
	local captures = if self._captureCount == 0 then NO_CAPTURES else table.create(self._captureCount)
	local matched = self._matcher(self, value, captures, 0)

	return matched
end

--[=[
	Matches the value against the pattern. Returns `true` followed by the values the pattern
	captures when the value matches, and `false` alone when it does not.

	There are always as many captured values as [Pattern.GetCaptureCount] says, in the order in
	which the parts that capture them are written (the value of a [Pattern.bind] comes before the
	values of its pattern), and a captured `nil` keeps its place. Nothing that a part of the pattern
	captured before another part failed to match is returned.

	```lua
	local both = Pattern.tuple(Pattern.var(), Pattern.var())

	print(both:Match(Tuple.new(1, 2))) --> true 1 2
	print(both:Match(Tuple.new(nil, 2))) --> true nil 2
	print(both:Match(Tuple.new(1))) --> false
	print(select("#", both:Match(Tuple.new(nil, nil)))) --> 3
	```

	@param value any
	@return boolean -- Whether the value matches
	@return ...any -- The captured values, when it does
]=]
function Pattern.Match(self: Pattern, value: any): (boolean, ...any)
	local captureCount = self._captureCount
	if captureCount == 0 then
		return (self._matcher(self, value, NO_CAPTURES, 0))
	end

	local captures = table.create(captureCount)
	local matched, count = self._matcher(self, value, captures, 0)
	if not matched then
		return false
	end

	return true, table.unpack(captures, 1, count)
end

--[=[
	Returns how many values the pattern captures when a value matches it. This is fixed when the
	pattern is built.

	```lua
	print(Pattern.any():GetCaptureCount()) --> 0
	print(Pattern.tuple(Pattern.var(), Pattern.some(Pattern.var())):GetCaptureCount()) --> 2
	print(Pattern.bind(Pattern.var()):GetCaptureCount()) --> 2
	```

	@return number
]=]
function Pattern.GetCaptureCount(self: Pattern): number
	return self._captureCount
end

--[[
	Matches the value and writes what the pattern captures into `captures`, after position `count`.
	Returns whether the value matched and the count after the captures. Positions after `count` may
	hold anything when the value does not match.

	Package-private: Match calls it as well. It is the one call to a private member from another
	module, which is allowed because Pattern and Match ship together.
]]
function Pattern._matchInto(self: Pattern, value: any, captures: { any }, count: number): (boolean, number)
	return self._matcher(self, value, captures, count)
end

return Pattern
