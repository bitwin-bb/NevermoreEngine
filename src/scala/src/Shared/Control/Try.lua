--!strict
--[=[
	The result of running code that may throw an error: a `Success` that holds the value the code
	returned, or a `Failure` that holds the error it threw. Use it in place of `pcall` when the
	outcome should be passed around, transformed and recovered from as a value, rather than checked
	on the spot.

	https://www.scala-lang.org/api/current/scala/util/Try.html

	```lua
	local function loadCoins(key: string): number
		return Try.of(function()
			return coinStore:GetAsync(key)
		end)
			:Map(function(saved)
				return saved or 0
			end)
			:Recover(function(err)
				warn("Could not load coins:", err)
				return 0
			end)
			:Get()
	end

	player:SetAttribute("Coins", loadCoins(tostring(player.UserId)))
	```

	Tries are immutable and compare by value, so `Try.success(1) == Try.success(1)`. Two tries are
	equal when both are a `Success` or both are a `Failure`, and what they hold is `==`. A try is
	also always equal to itself, even when it holds NaN, as it is in Scala.

	A try holds one value, which may be `nil`: a function that returns nothing gives
	`Success(nil)`, and of several values that a function returns only the first is kept. In the
	same way [Try.Fold] and [Try.GetOrElseLazy] return exactly one value, whatever the function
	they call returns.

	:::info
	There are no exception classes. A `Failure` holds exactly what was thrown, which is usually a
	string that starts with the script and the line, but can be any value, such as a table or
	`nil`. As with `pcall`, the stack trace is not kept. Where Scala matches on the class of an
	exception, [Try.Recover] and [Try.RecoverWith] take a [PartialFunction] over the error value, or
	a plain function that handles every error.
	:::

	:::info
	As in Scala, whatever is thrown by the function given to [Try.Map], [Try.FlatMap], [Try.Filter],
	[Try.Collect], [Try.Recover], [Try.RecoverWith], [Try.Transform] or [Try.OrElseLazy] is caught
	and becomes a `Failure`, while [Try.ForEach] and [Try.GetOrElseLazy] let it through. [Try.Fold]
	hands what its `ifSuccess` throws to its `ifFailure`.
	:::

	:::warning
	Only what a function throws is caught. Passing a value of the wrong kind, such as something that
	is not a function, or a function that should return a try and returns something else, is always
	an error.
	:::

	:::info
	Where Scala takes an argument by name, [Try.of] takes a function, and [Try.GetOrElse] and
	[Try.OrElse] have a second form that takes a function: [Try.GetOrElseLazy] and
	[Try.OrElseLazy]. The first form takes an ordinary value, which is computed before the call
	whether the try is a `Success` or a `Failure`, so an error thrown while computing it is not
	caught.
	:::

	:::info
	Scala's `Either.toTry` builds a try, which is built on top of [Either]. Use [Try.fromEither].
	:::

	:::info
	A try is not a collection: unlike an [Option], it has no `__iter` and no `__len`, so a generic
	`for` loop walks its private fields, without an error, and `#` gives `0`. Do not rely on either.
	Use [Try.ForEach], [Try.Fold] or [Try.ToOption] instead, and in place of
	Scala's `toSeq` use `try:ToOption():To(List)`. A try can be a generator of a [For]
	comprehension, with or without a guard: a guard calls [Try.WithFilter], so a `Success` whose
	value fails it becomes a `Failure`.
	:::

	@class Try
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local Either = require("Either")
local Option = require("Option")
local PartialFunction = require("PartialFunction")
local ScalaRunTime = require("ScalaRunTime")

local FALLBACK = table.freeze({})

local function returnFallback(): any
	return FALLBACK
end

-- The error of the Failure that Filter and Collect make of a value they turn down. Rendering the
-- value runs its __tostring, which may throw. Scala builds this message inside its try block, so
-- what is thrown then becomes the error instead of escaping.
local function rejectionOf(message: string, value: any): any
	local ok, rendered = pcall(ScalaRunTime.stringOf, value)
	if not ok then
		return rendered
	end

	return string.format(message, rendered)
end

-- Applies what Recover and RecoverWith were given, a function or a partial function, to an error.
-- Returns FALLBACK where a partial function is not defined.
local function applyRecovery(f: any, err: any): any
	if type(f) == "function" then
		return (f(err))
	end

	return (f:ApplyOrElse(err, returnFallback))
end

local Try = {}
Try.ClassName = "Try"
Try.__index = Try

export type Try<T> = typeof(setmetatable(
	{} :: {
		_isSuccess: boolean,
		_value: T,
		_error: any,
	},
	{} :: typeof({ __index = Try })
))

--[=[
	Runs `f` with the given arguments and returns a `Success` holding the first value it returned,
	or a `Failure` holding the error when it threw one. A function that returns nothing gives
	`Success(nil)`. This is Scala's `Try(...)`.

	```lua
	local function parse(text: string): number
		return tonumber(text) or error(string.format("%q is not a number", text), 0)
	end

	print(Try.of(parse, "12")) --> Success(12)
	print(Try.of(parse, "twelve")) --> Failure("twelve" is not a number)
	```

	The function runs under `pcall`, so it may yield.

	@param f (...any) -> T
	@param ... any -- Arguments to call `f` with
	@return Try<T>
]=]
function Try.of<T>(f: ((...any) -> T) | ((...any) -> ()), ...: any): Try<T>
	assert(type(f) == "function", "Bad f")

	-- The second type of f is what lets a function that returns nothing pass the type checker
	local ok, result = pcall(f :: (...any) -> T, ...)
	if ok then
		return Try.success(result)
	end

	return Try.failure(result)
end

--[=[
	Constructs a `Success` holding the value.

	```lua
	print(Try.success(5)) --> Success(5)
	```

	@param value T
	@return Try<T>
]=]
function Try.success<T>(value: T): Try<T>
	return table.freeze(setmetatable({
		_isSuccess = true,
		_value = value,
		_error = nil :: any,
	}, Try)) :: any
end

--[=[
	Constructs a `Failure` holding the error. Nothing is thrown.

	```lua
	print(Try.failure("out of stock")) --> Failure(out of stock)
	```

	@param err any -- The error, which is usually a string
	@return Try<T>
]=]
function Try.failure<T>(err: any): Try<T>
	return table.freeze(setmetatable({
		_isSuccess = false,
		_value = nil :: any,
		_error = err,
	}, Try)) :: any
end

--[=[
	Constructs a try from an either: a `Success` holding the value of a `Right`, or a `Failure`
	holding the value of a `Left` as its error. This is Scala's `either.toTry`.

	```lua
	print(Try.fromEither(Either.right(5))) --> Success(5)
	print(Try.fromEither(Either.left("out of stock"))) --> Failure(out of stock)
	```

	@param either Either<any, T>
	@return Try<T>
]=]
function Try.fromEither<T>(either: Either.Either<any, T>): Try<T>
	assert(Either.isEither(either), "Bad either")

	if either:IsRight() then
		return Try.success(either:Merge())
	end

	return Try.failure(either:Merge())
end

--[=[
	Returns whether a value is a try.

	```lua
	print(Try.isTry(Try.success(5))) --> true
	print(Try.isTry(5)) --> false
	```

	@param value any
	@return boolean
]=]
function Try.isTry(value: any): boolean
	return DuckTypeUtils.isImplementation(Try, value)
end

--[=[
	Returns true when the try is a `Success`.

	```lua
	print(Try.success(5):IsSuccess()) --> true
	print(Try.failure("out of stock"):IsSuccess()) --> false
	```

	@return boolean
]=]
function Try.IsSuccess<T>(self: Try<T>): boolean
	return self._isSuccess
end

--[=[
	Returns true when the try is a `Failure`.

	```lua
	print(Try.failure("out of stock"):IsFailure()) --> true
	print(Try.success(5):IsFailure()) --> false
	```

	@return boolean
]=]
function Try.IsFailure<T>(self: Try<T>): boolean
	return not self._isSuccess
end

--[=[
	Returns the value of a `Success`. For a `Failure` it throws the error held, which is the value
	that was caught with nothing added to it.

	Prefer [Try.GetOrElse], [Try.Fold] or [Try.Recover], which handle a `Failure`.

	```lua
	print(Try.success(5):Get()) --> 5
	Try.failure("out of stock"):Get() --> error: out of stock
	```

	@return T
]=]
function Try.Get<T>(self: Try<T>): T
	if not self._isSuccess then
		error(self._error, 0)
	end

	return self._value
end

--[=[
	Returns the value of a `Success`, or `default` when the try is a `Failure`.

	```lua
	print(Try.success(5):GetOrElse(0)) --> 5
	print(Try.failure("out of stock"):GetOrElse(0)) --> 0
	```

	@param default T
	@return T
]=]
function Try.GetOrElse<T>(self: Try<T>, default: T): T
	if self._isSuccess then
		return self._value
	end

	return default
end

--[=[
	Returns the value of a `Success`, or the result of `default` when the try is a `Failure`. The
	default is only computed when it is needed. An error thrown by `default` is not caught.

	```lua
	local function defaultVolume()
		print("computing the default")
		return 0.5
	end

	print(Try.success(0.8):GetOrElseLazy(defaultVolume)) --> 0.8
	print(Try.failure("no setting"):GetOrElseLazy(defaultVolume))
	--> computing the default
	--> 0.5
	```

	@param default () -> T
	@return T
]=]
function Try.GetOrElseLazy<T>(self: Try<T>, default: () -> T): T
	assert(type(default) == "function", "Bad default")

	if self._isSuccess then
		return self._value
	end

	return (default())
end

--[=[
	Returns this try when it is a `Success`, and `alternative` when it is a `Failure`.

	```lua
	print(Try.failure("out of stock"):OrElse(Try.success(1))) --> Success(1)
	print(Try.success(2):OrElse(Try.success(1))) --> Success(2)
	```

	@param alternative Try<T>
	@return Try<T>
]=]
function Try.OrElse<T>(self: Try<T>, alternative: Try<T>): Try<T>
	assert(Try.isTry(alternative), "Bad alternative")

	if self._isSuccess then
		return self
	end

	return alternative
end

--[=[
	Returns this try when it is a `Success`, and the result of `alternative` when it is a
	`Failure`. The alternative is only computed when it is needed. When `alternative` throws, the
	result is a `Failure` holding what it threw.

	```lua
	local function readBackup()
		print("reading the backup")
		return Try.success("backup save")
	end

	print(Try.success("save"):OrElseLazy(readBackup)) --> Success(save)
	print(Try.failure("corrupt"):OrElseLazy(readBackup))
	--> reading the backup
	--> Success(backup save)
	```

	@param alternative () -> Try<T>
	@return Try<T>
]=]
function Try.OrElseLazy<T>(self: Try<T>, alternative: () -> Try<T>): Try<T>
	assert(type(alternative) == "function", "Bad alternative")

	if self._isSuccess then
		return self
	end

	local ok, result = pcall(alternative)
	if not ok then
		return Try.failure(result)
	end

	assert(Try.isTry(result), "Bad alternative result")

	return result
end

--[=[
	Returns a `Success` holding the result of applying `f` to the value of a `Success`, and this
	try when it is a `Failure`. When `f` throws, the result is a `Failure` holding what it threw.

	```lua
	print(Try.success(2):Map(function(value: number)
		return value * 10
	end)) --> Success(20)

	print(Try.success(2):Map(function()
		error("too large", 0)
	end)) --> Failure(too large)
	```

	@param f (value: T) -> U
	@return Try<U>
]=]
function Try.Map<T, U>(self: Try<T>, f: (value: T) -> U): Try<U>
	assert(type(f) == "function", "Bad f")

	if not self._isSuccess then
		return self :: any
	end

	local ok, result = pcall(f, self._value)
	if not ok then
		return Try.failure(result)
	end

	return Try.success(result)
end

--[=[
	Returns the try that `f` makes of the value of a `Success`, and this try when it is a
	`Failure`. When `f` throws, the result is a `Failure` holding what it threw. Use it to chain
	steps that may each fail: the chain stops at the first `Failure`.

	```lua
	local function parse(text: string)
		return Try.of(function()
			return tonumber(text) or error(string.format("%q is not a number", text), 0)
		end)
	end

	local function reciprocal(value: number)
		if value == 0 then
			return Try.failure("cannot divide by zero")
		end

		return Try.success(1 / value)
	end

	print(parse("4"):FlatMap(reciprocal)) --> Success(0.25)
	print(parse("0"):FlatMap(reciprocal)) --> Failure(cannot divide by zero)
	print(parse("four"):FlatMap(reciprocal)) --> Failure("four" is not a number)
	```

	@param f (value: T) -> Try<U>
	@return Try<U>
]=]
function Try.FlatMap<T, U>(self: Try<T>, f: (value: T) -> Try<U>): Try<U>
	assert(type(f) == "function", "Bad f")

	if not self._isSuccess then
		return self :: any
	end

	local ok, result = pcall(f, self._value)
	if not ok then
		return Try.failure(result)
	end

	assert(Try.isTry(result), "Bad f result")

	return result
end

--[=[
	Returns this try when it is a `Success` whose value passes the predicate. A `Success` whose
	value fails it becomes a `Failure` whose error says so, and a `Failure` is returned unchanged.
	When the predicate throws, the result is a `Failure` holding what it threw.

	```lua
	local function isPositive(value: number)
		return value > 0
	end

	print(Try.success(5):Filter(isPositive)) --> Success(5)
	print(Try.success(-5):Filter(isPositive)) --> Failure([Try.Filter] - Predicate does not hold for -5)
	```

	@param predicate (value: T) -> boolean
	@return Try<T>
]=]
function Try.Filter<T>(self: Try<T>, predicate: (value: T) -> boolean): Try<T>
	assert(type(predicate) == "function", "Bad predicate")

	if not self._isSuccess then
		return self
	end

	local ok, result = pcall(predicate, self._value)
	if not ok then
		return Try.failure(result)
	end

	if result then
		return self
	end

	return Try.failure(rejectionOf("[Try.Filter] - Predicate does not hold for %s", self._value))
end

--[=[
	The same as [Try.Filter]. This is what a guard in a [For] comprehension calls.

	@param predicate (value: T) -> boolean
	@return Try<T>
]=]
function Try.WithFilter<T>(self: Try<T>, predicate: (value: T) -> boolean): Try<T>
	return Try.Filter(self, predicate)
end

--[=[
	Returns a `Success` holding the result of the partial function when the try is a `Success`
	whose value the partial function is defined for. A `Success` whose value it is not defined for
	becomes a `Failure` whose error says so, and a `Failure` is returned unchanged. When the
	partial function throws, the result is a `Failure` holding what it threw.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(Try.success(8):Collect(half)) --> Success(4)
	print(Try.success(3):Collect(half)) --> Failure([Try.Collect] - Predicate does not hold for 3)
	```

	@param partialFunction PartialFunction<T, U>
	@return Try<U>
]=]
function Try.Collect<T, U>(self: Try<T>, partialFunction: PartialFunction.PartialFunction<T, U>): Try<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	if not self._isSuccess then
		return self :: any
	end

	local ok, result: any = pcall(partialFunction.ApplyOrElse, partialFunction, self._value, returnFallback)
	if not ok then
		return Try.failure(result)
	end

	if result == FALLBACK then
		return Try.failure(rejectionOf("[Try.Collect] - Predicate does not hold for %s", self._value))
	end

	return Try.success(result)
end

--[=[
	Turns a `Failure` into a `Success` holding the result of applying `f` to its error. A `Success`
	is returned unchanged.

	When `f` is a function it is applied to every error. When `f` is a [PartialFunction] it is only
	applied to the errors it is defined for, and any other `Failure` is returned unchanged. When
	`f` throws, the result is a `Failure` holding what it threw.

	```lua
	local whenMissing = PartialFunction.new(function(err)
		return err == "missing"
	end, function()
		return 0
	end)

	print(Try.failure("missing"):Recover(whenMissing)) --> Success(0)
	print(Try.failure("corrupt"):Recover(whenMissing)) --> Failure(corrupt)
	print(Try.failure("corrupt"):Recover(function()
		return 0
	end)) --> Success(0)
	```

	@param f ((err: any) -> T) | PartialFunction<any, T>
	@return Try<T>
]=]
function Try.Recover<T>(self: Try<T>, f: ((err: any) -> T) | PartialFunction.PartialFunction<any, T>): Try<T>
	assert(type(f) == "function" or PartialFunction.isPartialFunction(f), "Bad f")

	if self._isSuccess then
		return self
	end

	local ok, result = pcall(applyRecovery, f, self._error)
	if not ok then
		return Try.failure(result)
	end

	if result == FALLBACK then
		return self
	end

	return Try.success(result)
end

--[=[
	Turns a `Failure` into the try that `f` makes of its error. A `Success` is returned unchanged.
	Use it to fall back on something that may itself fail.

	When `f` is a function it is applied to every error. When `f` is a [PartialFunction] it is only
	applied to the errors it is defined for, and any other `Failure` is returned unchanged. When
	`f` throws, the result is a `Failure` holding what it threw.

	```lua
	local function readBackup(err: string)
		print("reading the backup because the save is", err)
		return Try.success("backup save")
	end

	print(Try.success("save"):RecoverWith(readBackup)) --> Success(save)
	print(Try.failure("corrupt"):RecoverWith(readBackup))
	--> reading the backup because the save is corrupt
	--> Success(backup save)
	print(Try.failure("corrupt"):RecoverWith(function(err: string)
		return Try.failure(err .. ", and there is no backup")
	end)) --> Failure(corrupt, and there is no backup)
	```

	@param f ((err: any) -> Try<T>) | PartialFunction<any, Try<T>>
	@return Try<T>
]=]
function Try.RecoverWith<T>(self: Try<T>, f: ((err: any) -> Try<T>) | PartialFunction.PartialFunction<any, Try<T>>): Try<T>
	assert(type(f) == "function" or PartialFunction.isPartialFunction(f), "Bad f")

	if self._isSuccess then
		return self
	end

	local ok, result = pcall(applyRecovery, f, self._error)
	if not ok then
		return Try.failure(result)
	end

	if result == FALLBACK then
		return self
	end

	assert(Try.isTry(result), "Bad f result")

	return result
end

--[=[
	Returns the try that `ifSuccess` makes of the value of a `Success`, or the try that
	`ifFailure` makes of the error of a `Failure`. When the function that is called throws, the
	result is a `Failure` holding what it threw.

	```lua
	local function describe(attempt: Try.Try<number>)
		return attempt:Transform(function(value: number)
			return Try.success(string.format("got %d", value))
		end, function(err: string)
			return Try.success(string.format("failed with %s", err))
		end)
	end

	print(describe(Try.success(5))) --> Success(got 5)
	print(describe(Try.failure("out of stock"))) --> Success(failed with out of stock)
	```

	@param ifSuccess (value: T) -> Try<U>
	@param ifFailure (err: any) -> Try<U>
	@return Try<U>
]=]
function Try.Transform<T, U>(self: Try<T>, ifSuccess: (value: T) -> Try<U>, ifFailure: (err: any) -> Try<U>): Try<U>
	assert(type(ifSuccess) == "function", "Bad ifSuccess")
	assert(type(ifFailure) == "function", "Bad ifFailure")

	if self._isSuccess then
		local ok, result = pcall(ifSuccess, self._value)
		if not ok then
			return Try.failure(result)
		end

		assert(Try.isTry(result), "Bad ifSuccess result")

		return result
	end

	local ok, result = pcall(ifFailure, self._error)
	if not ok then
		return Try.failure(result)
	end

	assert(Try.isTry(result), "Bad ifFailure result")

	return result
end

--[=[
	Removes one level of nesting from a `Success` that holds a try. A `Failure` is returned
	unchanged.

	```lua
	print(Try.success(Try.success(1)):Flatten()) --> Success(1)
	print(Try.success(Try.failure("out of stock")):Flatten()) --> Failure(out of stock)
	print(Try.failure("out of stock"):Flatten()) --> Failure(out of stock)
	```

	@return Try<T>
]=]
function Try.Flatten<T>(self: Try<Try<T>>): Try<T>
	if not self._isSuccess then
		return self :: any
	end

	local inner = self._value
	assert(Try.isTry(inner), "Bad nested try")

	return inner
end

--[=[
	Calls `f` with the value of a `Success`. An error thrown by `f` is not caught.

	```lua
	Try.success(5):ForEach(print) --> 5
	Try.failure("out of stock"):ForEach(print) -- prints nothing
	```

	@param f (value: T) -> ()
]=]
function Try.ForEach<T>(self: Try<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	if self._isSuccess then
		f(self._value)
	end
end

--[=[
	Returns the result of applying `ifFailure` to the error of a `Failure`, or of applying
	`ifSuccess` to the value of a `Success`. When `ifSuccess` throws, `ifFailure` is called with
	what it threw. An error thrown by `ifFailure` is not caught.

	```lua
	local function describe(attempt: Try.Try<number>)
		return attempt:Fold(function(err: string)
			return string.format("failed with %s", err)
		end, function(value: number)
			return string.format("got %d", value)
		end)
	end

	print(describe(Try.success(5))) --> got 5
	print(describe(Try.failure("out of stock"))) --> failed with out of stock
	```

	@param ifFailure (err: any) -> U
	@param ifSuccess (value: T) -> U
	@return U
]=]
function Try.Fold<T, U>(self: Try<T>, ifFailure: (err: any) -> U, ifSuccess: (value: T) -> U): U
	assert(type(ifFailure) == "function", "Bad ifFailure")
	assert(type(ifSuccess) == "function", "Bad ifSuccess")

	-- Every path returns only the first result of the function it calls
	if not self._isSuccess then
		return (ifFailure(self._error))
	end

	local ok, result = pcall(ifSuccess, self._value)
	if not ok then
		return (ifFailure(result))
	end

	return result
end

--[=[
	Exchanges failure and success: a `Failure` becomes a `Success` holding its error, and a
	`Success` becomes a `Failure`. Use it to work on the error with the methods that work on a
	value.

	```lua
	print(Try.failure("out of stock"):Failed()) --> Success(out of stock)
	print(Try.success(5):Failed()) --> Failure([Try.Failed] - Success.failed)
	```

	@return Try<any>
]=]
function Try.Failed<T>(self: Try<T>): Try<any>
	if self._isSuccess then
		return Try.failure("[Try.Failed] - Success.failed")
	end

	return Try.success(self._error)
end

--[=[
	Returns a `Some` holding the value of a `Success`, and `None` for a `Failure`. The error is
	dropped.

	```lua
	print(Try.success(5):ToOption()) --> Some(5)
	print(Try.failure("out of stock"):ToOption()) --> None
	```

	@return Option<T>
]=]
function Try.ToOption<T>(self: Try<T>): Option.Option<T>
	if self._isSuccess then
		return Option.some(self._value)
	end

	return Option.none()
end

--[=[
	Returns a `Right` holding the value of a `Success`, or a `Left` holding the error of a
	`Failure`.

	```lua
	print(Try.success(5):ToEither()) --> Right(5)
	print(Try.failure("out of stock"):ToEither()) --> Left(out of stock)
	```

	@return Either<any, T>
]=]
function Try.ToEither<T>(self: Try<T>): Either.Either<any, T>
	if self._isSuccess then
		return Either.right(self._value)
	end

	return Either.left(self._error)
end

function Try.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. Without this a try that holds NaN
	-- would not be equal to itself, which it is in Scala.
	if rawequal(self, other) then
		return true
	end

	if not Try.isTry(other) or self._isSuccess ~= other._isSuccess then
		return false
	end

	if self._isSuccess then
		return self._value == other._value
	end

	return self._error == other._error
end

function Try.__tostring(self: any): string
	if self._isSuccess then
		return string.format("Success(%s)", ScalaRunTime.stringOf(self._value))
	end

	return string.format("Failure(%s)", ScalaRunTime.stringOf(self._error))
end

return Try
