--!strict
--[=[
	A value that is computed the first time it is read, and remembered from then on. Use it for a
	value that is expensive to make and may never be needed, or that cannot be made yet when the
	code that declares it runs. This is Scala's `lazy val`, as an object.

	https://docs.scala-lang.org/scala3/reference/changes/lazy-vals-init.html

	```lua
	local keyCodesByName = Lazy.new(function()
		local lookup = {}
		for _, keyCode in Enum.KeyCode:GetEnumItems() do
			lookup[keyCode.Name] = keyCode
		end

		return lookup
	end)

	local function findKeyCode(name: string): Enum.KeyCode?
		return keyCodesByName:Get()[name]
	end

	print(findKeyCode("Space")) --> Enum.KeyCode.Space
	```

	The lookup table is built by the first call to `findKeyCode`, and never again. The function
	that computes the value is called its thunk.

	A lazy value prints what it holds, without computing it.

	```lua
	local sum = Lazy.new(function()
		return 1 + 2
	end)

	print(sum) --> Lazy(<not computed>)
	print(sum:Get()) --> 3
	print(sum) --> Lazy(3)
	```

	For a whole sequence that is computed lazily, see [LazyList].

	:::info
	In Scala a `lazy val` is read like any other value, and a value that depends on it is written
	as another `lazy val`. Here the lazy value is an object: read it with [Lazy.Get], pass it
	around, and derive other lazy values from it with [Lazy.Map] and [Lazy.FlatMap], which a
	`lazy val` does not have. Two lazy values are equal only when they are the same object, so
	comparing them never computes anything.
	:::

	:::info
	The value may be `nil`: a thunk that returns `nil` still runs only once. Only the first value a
	thunk returns is kept.
	:::

	:::info
	A lazy value is not a collection: unlike an [Option], a generic `for` loop does not read its
	value. The loop raises no error but runs over the private fields of the table, and `#` is
	always 0. Read it with [Lazy.Get]. A lazy value can be a generator of a [For]
	comprehension that ends in [For.Yield]. The result is another lazy value, and nothing is
	computed until it is read. Such a comprehension cannot have a guard and cannot end in
	[For.ForEach], because a lazy value has no `WithFilter` and no `ForEach`.
	:::

	:::warning
	Nothing is remembered when the thunk errors. The error is passed on to the caller of
	[Lazy.Get] and the next call runs the thunk again, as a Scala `lazy val` does. A thunk that
	reads the value it is computing gets an error, where Scala would wait forever.
	:::

	:::warning
	A thunk should not yield. When it does, [Lazy.Get] yields with it, and until it has finished
	every other thread that reads the value gets an error, where Scala would make that thread wait.
	Use a [Promise] for a value that takes time to load.
	:::

	:::warning
	A thunk that reads another lazy value computes it inside its own computation, and so does the
	result of [Lazy.FlatMap] with the lazy value that its function returns. Computations inside
	each other use the call stack, which runs out with a stack overflow error after some thousands
	of them. A chain of [Lazy.Map] and [Lazy.FlatMap] calls is computed one result after the
	other, however long it is, so build a long computation as a chain.
	:::

	@class Lazy
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local ScalaRunTime = require("ScalaRunTime")

local Lazy = {}
Lazy.ClassName = "Lazy"
Lazy.__index = Lazy

export type Lazy<T> = typeof(setmetatable(
	{} :: {
		_value: T,
		_thunk: ((...any) -> T)?, -- nil once the value is computed
		_source: any, -- Lazy<any>?, whose value the thunk is given
		_evaluatingThread: thread?,
	},
	{} :: typeof({ __index = Lazy })
))

--[[
	Makes the lazy value that Map and FlatMap return. Its thunk is given the value of the source.
]]
local function derive(source: any, thunk: (value: any) -> any): any
	return setmetatable({
		_value = nil :: any,
		_thunk = thunk,
		_source = source,
		_evaluatingThread = nil :: thread?,
	}, Lazy)
end

--[[
	Runs the thunk of a lazy value that is not computed yet, with the value of its source when it
	has one, and remembers the result.
]]
local function evaluate(lazy: any, ...: any): any
	local evaluatingThread = lazy._evaluatingThread
	if evaluatingThread ~= nil then
		-- A thread that was cancelled while its thunk had yielded never gets to report back, so a dead
		-- thread means that attempt failed. A flag would leave the value being evaluated forever.
		local status = coroutine.status(evaluatingThread)
		if status == "suspended" then
			error("[Lazy.Get] - concurrent evaluation")
		elseif status ~= "dead" then
			error("[Lazy.Get] - recursive evaluation")
		end
	end

	lazy._evaluatingThread = coroutine.running()
	local ok, result = pcall(lazy._thunk, ...)
	lazy._evaluatingThread = nil

	if not ok then
		error(result, 0)
	end

	lazy._value = result
	lazy._thunk = nil
	lazy._source = nil

	return result
end

--[=[
	Constructs a lazy value from the thunk that computes it. The thunk is not run until the value is
	first read with [Lazy.Get]. This is Scala's `lazy val x = ...`.

	```lua
	local settings = Lazy.new(function()
		print("loading")
		return { Volume = 0.5 }
	end)

	print(settings:Get().Volume)
	--> loading
	--> 0.5
	print(settings:Get().Volume) --> 0.5
	```

	@param thunk () -> T
	@return Lazy<T>
]=]
function Lazy.new<T>(thunk: () -> T): Lazy<T>
	assert(type(thunk) == "function", "Bad thunk")

	return setmetatable({
		_value = nil :: any,
		_thunk = thunk,
		_source = nil :: any,
		_evaluatingThread = nil :: thread?,
	}, Lazy) :: any
end

--[=[
	Constructs a lazy value that is already computed. Use it to hand a value you already have to
	code that expects a lazy one.

	```lua
	local ready = Lazy.evaluated(5)

	print(ready:IsEvaluated()) --> true
	print(ready:Get()) --> 5
	```

	@param value T
	@return Lazy<T>
]=]
function Lazy.evaluated<T>(value: T): Lazy<T>
	return setmetatable({
		_value = value,
		_thunk = nil :: any,
		_source = nil :: any,
		_evaluatingThread = nil :: thread?,
	}, Lazy) :: any
end

--[=[
	Returns whether a value is a lazy value.

	@param value any
	@return boolean
]=]
function Lazy.isLazy(value: any): boolean
	return DuckTypeUtils.isImplementation(Lazy, value)
end

--[=[
	Returns the value. The first call runs the thunk and remembers what it returned, which may be
	`nil`. Every later call returns the remembered value without running anything.

	```lua
	local calls = 0
	local value = Lazy.new(function()
		calls += 1
		return calls * 10
	end)

	print(value:Get(), value:Get(), calls) --> 10 10 1
	```

	When the thunk errors, the error is passed on as it was thrown and nothing is remembered, so
	the next call runs the thunk again. The same goes for a thunk that yielded and whose thread was
	cancelled before it finished.

	Errors with `[Lazy.Get] - recursive evaluation` when the value is read while its own thunk is
	running: by the thunk itself, by a function that it calls, or by a coroutine that it resumed.

	```lua
	local endless: Lazy.Lazy<number>
	endless = Lazy.new(function()
		return endless:Get() + 1
	end)

	endless:Get() --> error: [Lazy.Get] - recursive evaluation
	```

	Errors with `[Lazy.Get] - concurrent evaluation` when the thunk has yielded and another thread
	reads the value before the thunk has finished.

	@return T
]=]
function Lazy.Get<T>(self: Lazy<T>): T
	if self._thunk == nil then
		return self._value
	end

	local source: any = self._source
	if source == nil then
		return evaluate(self)
	end

	-- A chain made with Map and FlatMap is computed from its start in a loop. Reading every source
	-- from inside the thunk of the next one would nest, and a long chain would overflow the stack.
	-- Nothing else can compute a pending value first, because that takes the value below it, and
	-- reading a value that is being computed errors.
	local pending: { any }? = nil
	while source._source ~= nil do
		local chain: { any } = pending or {}
		table.insert(chain, source)
		pending = chain
		source = source._source
	end

	local value = source:Get()
	if pending then
		for index = #pending, 1, -1 do
			value = evaluate(pending[index], value)
		end
	end

	return evaluate(self, value)
end

--[=[
	Returns true when the value has been computed and is remembered. It is false while the thunk is
	running and after the thunk errored. This never runs the thunk.

	```lua
	local value = Lazy.new(function()
		return 5
	end)

	print(value:IsEvaluated()) --> false
	value:Get()
	print(value:IsEvaluated()) --> true
	```

	@return boolean
]=]
function Lazy.IsEvaluated<T>(self: Lazy<T>): boolean
	return self._thunk == nil
end

--[=[
	Returns a lazy value holding the result of applying `f` to this value. Nothing runs until the
	result is read: reading it reads this value, which computes it when needed, and then calls `f`
	once. Only the first value that `f` returns is kept.

	```lua
	local name = Lazy.new(function()
		print("reading")
		return "quenty"
	end)
	local shout = name:Map(string.upper)

	print(name:IsEvaluated()) --> false
	print(shout:Get())
	--> reading
	--> QUENTY
	print(name:IsEvaluated()) --> true
	```

	When `f` errors, the error is passed on to whoever reads the result and nothing is remembered:
	the next read calls `f` again, with the value this lazy value already holds.

	@param f (value: T) -> U
	@return Lazy<U>
]=]
function Lazy.Map<T, U>(self: Lazy<T>, f: (value: T) -> U): Lazy<U>
	assert(type(f) == "function", "Bad f")

	return derive(self, f)
end

--[=[
	Returns a lazy value that, when it is read, passes this value to `f` and reads the lazy value
	that `f` returns. Nothing runs until the result is read. Use it to combine lazy values without
	computing any of them.

	```lua
	local width = Lazy.new(function()
		return 4
	end)
	local height = Lazy.new(function()
		return 3
	end)

	local area = width:FlatMap(function(w: number)
		return height:Map(function(h: number)
			return w * h
		end)
	end)

	print(width:IsEvaluated(), height:IsEvaluated()) --> false false
	print(area:Get()) --> 12
	```

	Reading the result errors with `Bad f result` when `f` returns something that is not a lazy
	value. After any error, from `f` or from the lazy value it returned, the next read calls `f`
	again.

	@param f (value: T) -> Lazy<U>
	@return Lazy<U>
]=]
function Lazy.FlatMap<T, U>(self: Lazy<T>, f: (value: T) -> Lazy<U>): Lazy<U>
	assert(type(f) == "function", "Bad f")

	return derive(self, function(value: T): U
		local result = f(value)
		assert(Lazy.isLazy(result), "Bad f result")

		return result:Get()
	end)
end

function Lazy.__tostring(self: any): string
	if self._thunk ~= nil then
		return "Lazy(<not computed>)"
	end

	return string.format("Lazy(%s)", ScalaRunTime.stringOf(self._value))
end

return Lazy
