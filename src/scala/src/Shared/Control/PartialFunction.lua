--!strict
--[=[
	A function that is only defined for some of its inputs, and that can be asked whether it is
	defined for a value before it is applied. In Scala this is what a block of `case` clauses is, and
	it is what [Match.cases] builds.

	https://www.scala-lang.org/api/current/scala/PartialFunction.html

	```lua
	local reciprocal = PartialFunction.new(function(value: number)
		return value ~= 0
	end, function(value: number)
		return 1 / value
	end)

	print(reciprocal:IsDefinedAt(0)) --> false
	print(reciprocal:Apply(4)) --> 0.25
	print(reciprocal:ApplyOrElse(0, function()
		return 0
	end)) --> 0
	```

	Partial functions are immutable. Collections use them in `Collect` to filter and map in one pass.

	A partial function gives one result, as a function does in Scala. Of several values that its
	body or a default returns only the first is kept, and a body that returns nothing gives `nil`.

	:::info
	Scala's `lift`, `unlift` and `condOpt` return or take an [Option], which is built on top of this
	class. They live on [Scala] as [Scala.lift], [Scala.unlift] and [Scala.condOpt].
	:::

	:::warning
	A chain of [PartialFunction.AndThen] and [PartialFunction.Compose] calls nests one call per link
	when it is applied, so it fails with a stack overflow error after some thousands of links
	(about 10,000 for a chain of `AndThen` calls): for thousands of steps, build one partial
	function whose body runs them in a loop.
	:::

	@class PartialFunction
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local ScalaRunTime = require("ScalaRunTime")

local PartialFunction = {}
PartialFunction.ClassName = "PartialFunction"
PartialFunction.__index = PartialFunction

export type PartialFunction<A, B> = typeof(setmetatable(
	{} :: {
		_isDefinedAt: (value: A) -> boolean,
		_apply: (value: A) -> B,
		_applyOrElse: ((value: A, default: (value: A) -> B) -> B)?,
		_applyRaises: boolean?,
		_orElseLeft: any,
		_orElseRight: any,
	},
	{} :: typeof({ __index = PartialFunction })
))

local FALLBACK = table.freeze({})

local function returnFallback(): any
	return FALLBACK
end

local function neverDefined(): boolean
	return false
end

local function alwaysDefined(): boolean
	return true
end

--[[
	The message of a MatchError. Showing the value runs its __tostring, which may raise or nest past
	the metamethod limit. As Scala's MatchError does when toString throws, the message then names
	the type of the value, so the caller still learns that the match failed.
]]
local function matchErrorOf(value: any): string
	local ok, rendered = pcall(ScalaRunTime.stringOf, value)
	if not ok then
		rendered = "a value of type " .. typeof(value)
	end

	return string.format("[PartialFunction.Apply] - MatchError: %s", rendered)
end

--[[
	A partial function made by OrElse is a tree whose leaves are the alternatives, and folding a list
	of handlers with OrElse makes it thousands of levels deep. These two walk the tree in a loop,
	trying the leaves from left to right, so neither the depth nor the shape of the chain uses the
	call stack. As in Scala's OrElse.applyOrElse, each alternative is tried after the one before it
	has returned, and only the last one is given the default.
]]
local function orElseIsDefinedAt(root: any, value: any): boolean
	local pending = {}
	local count = 0
	local node = root
	while true do
		while node._orElseLeft ~= nil do
			count += 1
			pending[count] = node._orElseRight
			node = node._orElseLeft
		end

		if node:IsDefinedAt(value) then
			return true
		end

		if count == 0 then
			return false
		end

		node = pending[count]
		pending[count] = nil
		count -= 1
	end
end

local function orElseApplyOrElse(root: any, value: any, default: (value: any) -> any): any
	local pending = {}
	local count = 0
	local node = root
	while true do
		while node._orElseLeft ~= nil do
			count += 1
			pending[count] = node._orElseRight
			node = node._orElseLeft
		end

		if count == 0 then
			return (node:ApplyOrElse(value, default))
		end

		local result = node:ApplyOrElse(value, returnFallback)
		if result ~= FALLBACK then
			return result
		end

		node = pending[count]
		pending[count] = nil
		count -= 1
	end
end

--[[
	Builds a composed partial function whose `apply` applies its parts with `Apply` and so raises
	the MatchError itself, naming the value of the part that did not match. `Apply` calls it
	directly, as Scala's `Combined.apply` and `AndThen.apply` do, because the single step form can
	only hand the outer value to its default.
]]
local function combined<A, B>(
	isDefinedAt: (value: A) -> boolean,
	apply: (value: A) -> B,
	applyOrElse: (value: A, default: (value: A) -> B) -> B
): PartialFunction<A, B>
	return table.freeze(setmetatable({
		_isDefinedAt = isDefinedAt,
		_apply = apply,
		_applyOrElse = applyOrElse,
		_applyRaises = true,
	}, PartialFunction))
end

--[=[
	Constructs a partial function from a domain check and a body.

	The optional `applyOrElse` lets a partial function whose domain check is expensive, such as a
	list of patterns, decide and apply in one step. It must behave exactly like checking
	`isDefinedAt` and then calling either `apply` or `default`.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(half:IsDefinedAt(3)) --> false
	print(half:Apply(8)) --> 4
	```

	@param isDefinedAt (value: A) -> boolean -- Whether the function is defined for the value
	@param apply (value: A) -> B -- The body. Only called for values that `isDefinedAt` accepts
	@param applyOrElse ((value: A, default: (value: A) -> B) -> B)? -- Optional single step form
	@return PartialFunction<A, B>
]=]
function PartialFunction.new<A, B>(
	isDefinedAt: (value: A) -> boolean,
	apply: (value: A) -> B,
	applyOrElse: ((value: A, default: (value: A) -> B) -> B)?
): PartialFunction<A, B>
	assert(type(isDefinedAt) == "function", "Bad isDefinedAt")
	assert(type(apply) == "function", "Bad apply")
	assert(applyOrElse == nil or type(applyOrElse) == "function", "Bad applyOrElse")

	return table.freeze(setmetatable({
		_isDefinedAt = isDefinedAt,
		_apply = apply,
		_applyOrElse = applyOrElse,
	}, PartialFunction))
end

--[=[
	Wraps a function that is defined everywhere.

	```lua
	local double = PartialFunction.fromFunction(function(value: number)
		return value * 2
	end)

	print(double:IsDefinedAt(-1)) --> true
	```

	@param f (value: A) -> B
	@return PartialFunction<A, B>
]=]
function PartialFunction.fromFunction<A, B>(f: (value: A) -> B): PartialFunction<A, B>
	assert(type(f) == "function", "Bad f")

	return PartialFunction.new(alwaysDefined, f)
end

--[=[
	Returns the partial function that is defined nowhere.

	```lua
	print(PartialFunction.empty():IsDefinedAt(1)) --> false
	```

	@return PartialFunction<A, B>
]=]
function PartialFunction.empty<A, B>(): PartialFunction<A, B>
	return PartialFunction.new(neverDefined, function(value: A): B
		error(matchErrorOf(value))
	end)
end

--[=[
	Returns true when the partial function is defined for the value and returns true for it.

	```lua
	local isSmallEven = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value < 10
	end)

	print(PartialFunction.cond(4, isSmallEven)) --> true
	print(PartialFunction.cond(3, isSmallEven)) --> false
	```

	@param value A
	@param partialFunction PartialFunction<A, boolean>
	@return boolean
]=]
function PartialFunction.cond<A>(value: A, partialFunction: PartialFunction<A, boolean>): boolean
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	if partialFunction:ApplyOrElse(value, neverDefined) then
		return true
	end

	return false
end

--[=[
	Returns whether a value is a partial function.

	@param value any
	@return boolean
]=]
function PartialFunction.isPartialFunction(value: any): boolean
	return DuckTypeUtils.isImplementation(PartialFunction, value)
end

--[=[
	Returns whether the function is defined for the value.

	@param value A
	@return boolean
]=]
function PartialFunction.IsDefinedAt<A, B>(self: PartialFunction<A, B>, value: A): boolean
	if self._isDefinedAt(value) then
		return true
	end

	return false
end

--[=[
	Applies the function to the value. Errors with a `MatchError` when the function is not defined
	for it. For a function made by [PartialFunction.AndThen] or [PartialFunction.Compose], the error
	shows the value that the part which did not match received, as in Scala. A value whose
	`tostring` raises, or that is nested too deep to show, is named by its type instead
	(`MatchError: a value of type table`), as Scala's `MatchError` does when `toString` throws.

	@param value A
	@return B
]=]
function PartialFunction.Apply<A, B>(self: PartialFunction<A, B>, value: A): B
	if self._applyRaises then
		return (self._apply(value))
	end

	local applyOrElse = self._applyOrElse
	if applyOrElse then
		local result: any = applyOrElse(value, returnFallback)
		if result == FALLBACK then
			error(matchErrorOf(value))
		end

		return result
	end

	if not self._isDefinedAt(value) then
		error(matchErrorOf(value))
	end

	return (self._apply(value))
end

--[=[
	Applies the function to the value when it is defined for it, and calls `default` with the value
	otherwise. The domain check runs only once.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(half:ApplyOrElse(3, function(value)
		return value
	end)) --> 3
	```

	@param value A
	@param default (value: A) -> B
	@return B
]=]
function PartialFunction.ApplyOrElse<A, B>(self: PartialFunction<A, B>, value: A, default: (value: A) -> B): B
	assert(type(default) == "function", "Bad default")

	local applyOrElse = self._applyOrElse
	if applyOrElse then
		return (applyOrElse(value, default))
	end

	if self._isDefinedAt(value) then
		return (self._apply(value))
	end

	return (default(value))
end

--[=[
	Returns a partial function that falls back to `that` where this one is not defined.

	The alternatives of a chain of `OrElse` calls are tried in order, each once, and each after the
	one before it has returned. The chain is walked in a loop, so a chain of any length, such as one
	made by folding a long list of handlers with `OrElse`, does not overflow the stack.

	```lua
	local evens = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return string.format("%d is even", value)
	end)
	local odds = PartialFunction.new(function(value: number)
		return value % 2 == 1
	end, function(value: number)
		return string.format("%d is odd", value)
	end)
	local describe = evens:OrElse(odds)

	print(describe:Apply(4)) --> 4 is even
	print(describe:Apply(3)) --> 3 is odd
	print(describe:IsDefinedAt(0.5)) --> false
	```

	@param that PartialFunction<A, B>
	@return PartialFunction<A, B>
]=]
function PartialFunction.OrElse<A, B>(self: PartialFunction<A, B>, that: PartialFunction<A, B>): PartialFunction<A, B>
	assert(PartialFunction.isPartialFunction(that), "Bad that")

	local node: any = {
		_orElseLeft = self,
		_orElseRight = that,
	}
	node._isDefinedAt = function(value: A): boolean
		return orElseIsDefinedAt(node, value)
	end
	node._apply = function(value: A): B
		local result = orElseApplyOrElse(node, value, returnFallback)
		if result == FALLBACK then
			error(matchErrorOf(value))
		end

		return result
	end
	node._applyOrElse = function(value: A, default: (value: A) -> B): B
		return orElseApplyOrElse(node, value, default)
	end

	return table.freeze(setmetatable(node, PartialFunction))
end

--[=[
	Returns a partial function that passes this function's result to `f`.

	When `f` is a function the result is defined wherever this function is. When `f` is a partial
	function the result is only defined where this function is defined and `f` is defined for its
	result, which means the domain check applies this function.

	Where the result is not defined, [PartialFunction.Apply] raises a `MatchError` that shows the
	value which was not matched: the input when this function is not defined for it, and this
	function's result when `f` is not defined for that. [PartialFunction.ApplyOrElse] always calls
	`default` with the input.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)
	local halfAsText = half:AndThen(tostring)

	print(halfAsText:Apply(8)) --> 4
	print(halfAsText:IsDefinedAt(3)) --> false
	half:AndThen(half):Apply(6) --> error: [PartialFunction.Apply] - MatchError: 3
	```

	@param f ((value: B) -> C) | PartialFunction<B, C>
	@return PartialFunction<A, C>
]=]
function PartialFunction.AndThen<A, B, C>(
	self: PartialFunction<A, B>,
	f: ((value: B) -> C) | PartialFunction<B, C>
): PartialFunction<A, C>
	if type(f) == "function" then
		local callback: (value: B) -> C = f

		return combined(function(value: A): boolean
			return self:IsDefinedAt(value)
		end, function(value: A): C
			return (callback(self:Apply(value)))
		end, function(value: A, default: (value: A) -> C): C
			local result: any = self:ApplyOrElse(value, returnFallback)
			if result == FALLBACK then
				return (default(value))
			end

			return (callback(result))
		end)
	end

	assert(PartialFunction.isPartialFunction(f), "Bad f")
	local partialFunction: PartialFunction<B, C> = f :: any

	return combined(function(value: A): boolean
		local result: any = self:ApplyOrElse(value, returnFallback)
		if result == FALLBACK then
			return false
		end

		return partialFunction:IsDefinedAt(result)
	end, function(value: A): C
		return partialFunction:Apply(self:Apply(value))
	end, function(value: A, default: (value: A) -> C): C
		local result: any = self:ApplyOrElse(value, returnFallback)
		if result == FALLBACK then
			return (default(value))
		end

		local composed: any = partialFunction:ApplyOrElse(result, returnFallback)
		if composed == FALLBACK then
			return (default(value))
		end

		return composed
	end)
end

--[=[
	Returns a partial function that applies `f` first and passes its result to this function.

	The result is defined for a value when this function is defined for what `f` makes of it. When
	`f` is itself a partial function it also has to be defined for the value.

	Where the result is not defined, [PartialFunction.Apply] raises a `MatchError` that shows the
	value which was not matched: the input when `f` is a partial function that is not defined for
	it, and what `f` made of it when this function is not defined for that.
	[PartialFunction.ApplyOrElse] always calls `default` with the input.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)
	local halfOfLength = half:Compose(function(text: string)
		return #text
	end)

	print(halfOfLength:IsDefinedAt("abc")) --> false
	print(halfOfLength:Apply("abcd")) --> 2
	halfOfLength:Apply("abc") --> error: [PartialFunction.Apply] - MatchError: 3
	```

	@param f ((value: R) -> A) | PartialFunction<R, A>
	@return PartialFunction<R, B>
]=]
function PartialFunction.Compose<A, B, R>(
	self: PartialFunction<A, B>,
	f: ((value: R) -> A) | PartialFunction<R, A>
): PartialFunction<R, B>
	if type(f) == "function" then
		local callback: (value: R) -> A = f

		return combined(function(value: R): boolean
			return self:IsDefinedAt(callback(value))
		end, function(value: R): B
			local intermediate = callback(value)
			return self:Apply(intermediate)
		end, function(value: R, default: (value: R) -> B): B
			local result: any = self:ApplyOrElse(callback(value), returnFallback)
			if result == FALLBACK then
				return (default(value))
			end

			return result
		end)
	end

	assert(PartialFunction.isPartialFunction(f), "Bad f")
	local partialFunction: PartialFunction<R, A> = f :: any

	return combined(function(value: R): boolean
		local intermediate: any = partialFunction:ApplyOrElse(value, returnFallback)
		if intermediate == FALLBACK then
			return false
		end

		return self:IsDefinedAt(intermediate)
	end, function(value: R): B
		return self:Apply(partialFunction:Apply(value))
	end, function(value: R, default: (value: R) -> B): B
		local intermediate: any = partialFunction:ApplyOrElse(value, returnFallback)
		if intermediate == FALLBACK then
			return (default(value))
		end

		local result: any = self:ApplyOrElse(intermediate, returnFallback)
		if result == FALLBACK then
			return (default(value))
		end

		return result
	end)
end

--[=[
	Returns a function that runs `action` on this function's result when it is defined for the
	value, and reports whether it was.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)
	local printHalf = half:RunWith(print)

	print(printHalf(8))
	--> 4
	--> true
	print(printHalf(3)) --> false
	```

	@param action (result: B) -> ()
	@return (value: A) -> boolean
]=]
function PartialFunction.RunWith<A, B>(self: PartialFunction<A, B>, action: (result: B) -> ()): (value: A) -> boolean
	assert(type(action) == "function", "Bad action")

	return function(value: A): boolean
		local result: any = self:ApplyOrElse(value, returnFallback)
		if result == FALLBACK then
			return false
		end

		action(result)
		return true
	end
end

function PartialFunction.__tostring(_self: any): string
	return "<function1>"
end

return PartialFunction
