--!strict
--[=[
	A for comprehension: a flat way to write steps that each depend on the results of the steps
	before them, in place of nested `FlatMap` and `Map` calls. It works on every value that has
	those methods, which is called a monad here: an [Option], a [Try], an [Either], a [List], an
	[IArray], a [LazyList], a [HashSet], a [HashMap], an [ObservableMonad], or an object of a class
	of your own.

	https://docs.scala-lang.org/tour/for-comprehensions.html

	Luau has no syntax for a comprehension, so one is built step by step and then run.

	```lua
	local function findRootPosition(player: Player): Option.Option<Vector3>
		return For.new()
			:Bind(Option.of(player.Character))
			:Bind(function(character)
				return Option.of(character:FindFirstChildOfClass("Humanoid"))
			end)
			:If(function(_character, humanoid)
				return humanoid.Health > 0
			end)
			:Bind(function(_character, humanoid)
				return Option.of(humanoid.RootPart)
			end)
			:Yield(function(_character, _humanoid, rootPart)
				return rootPart.Position
			end)
	end

	print(findRootPosition(Players.LocalPlayer))
	```

	The result is a `Some` holding the position when the player has a character, a living humanoid
	and a root part. When any of them is missing the result is `None`, and the steps after the
	missing one never run.

	Each part of Scala's syntax is a method:

	| Scala | Method | What it does |
	| --- | --- | --- |
	| `x <- expr` | [For.Bind] | A generator: binds each value that a monad holds |
	| `if condition` | [For.If] | A guard: skips the values that fail a condition |
	| `x = expr` | [For.Let] | A definition: binds one value computed from the earlier ones |
	| `yield expr` | [For.Yield] | Runs the comprehension and collects a result for every value |
	| no `yield` | [For.ForEach] | Runs the comprehension for its side effects |

	```lua
	local xs = List.of(1, 2, 3)
	local ys = List.of(2, 3)

	-- for { x <- xs; y <- ys if x < y; sum = x + y } yield sum
	local sums = For.new()
		:Bind(xs)
		:Bind(ys)
		:If(function(x, y)
			return x < y
		end)
		:Let(function(x, y)
			return x + y
		end)
		:Yield(function(_x, _y, sum)
			return sum
		end)

	print(sums) --> List(3, 4, 5)
	```

	A comprehension is immutable. Every step returns a new comprehension and leaves the one it was
	called on unchanged, so a comprehension that is partly built can be kept and finished in more
	than one way. Running it does not use it up: every call to [For.Yield] or [For.ForEach] reads
	the generators again. A comprehension converts to a string that lists its steps, such as
	`For(Bind, Bind, If, Let)`.

	A comprehension is run the way Scala translates one, as calls to four methods of the monads:

	- A generator calls `FlatMap` with the rest of the comprehension. The last generator calls `Map`
	with the function given to [For.Yield].
	- A guard calls `WithFilter`.
	- A definition calls `Map` with a function that returns the value that the monad passed on and
	the value of the definition packed into one value, as Scala packs them into a tuple. Definitions
	that directly follow each other share one call.
	- [For.ForEach] calls `ForEach` for every generator, where [For.Yield] calls `FlatMap` and
	`Map`. Its guards and definitions are the same.

	The guards and definitions that follow a generator are applied to its monad in the order in
	which they were written, each to what the one before it returned, and the `FlatMap`, `Map` or
	`ForEach` of the generator is called on what the last of them returned.

	The comprehension above is therefore `xs:FlatMap(...)` around
	`ys:WithFilter(...):Map(...):Map(...)`, in which the first `Map` computes `sum` and the second
	is the `Yield`. This is how Scala 2 translates a comprehension, and Scala 3 before SIP-62. The
	translation of SIP-62, which leaves out some of the `Map` calls, is not used.

	A comprehension costs little more than the same calls written by hand: a few function calls for
	every value, and every `Map` call for definitions makes one small table for each value, where
	Scala makes a tuple.

	:::info
	Scala gives every binding a name. Here bindings have a position: every function receives every
	binding made before it, as arguments in the order in which the steps were written. A binding may
	be `nil`.
	:::

	:::info
	A generator cannot take a value apart with a pattern, as `(a, b) <- pairs` does in Scala. Every
	value that a monad passes on is one binding, so a [Tuple] is one binding. A [HashMap] passes on
	a key and a value, which are two bindings. Its `Map` builds another map, so when the last
	generator is a [HashMap] the function given to [For.Yield] has to return a key and a value. To
	get one value for every entry, convert the map first, as [For.Yield] shows.
	:::

	:::warning
	As in Scala, the generators of one comprehension have to fit together: what a generator produces
	must be something that the `FlatMap` of the generator before it accepts. An option only takes an
	option, a try a try and an either an either. A [List], an [IArray], a [LazyList] and a [HashSet]
	take any collection or option. A [HashMap] takes another map, or a collection or option that
	holds pairs, which are [Tuple]s of two. The first generator decides what the comprehension
	returns.
	:::

	:::warning
	A guard needs `WithFilter`, which an [Either] does not have, as in Scala. A step that needs a
	method that the monad lacks errors when the comprehension gets to it.
	:::

	:::tip
	A plain Luau array has none of these methods. Wrap it in a collection first, as in
	`For.new():Bind(List.from(array))`.
	:::

	@class For
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

type Callback = (...any) -> ...any

-- Bindings in the order in which they were made. The count is kept because a binding may be nil.
type Bindings = { n: number, [number]: any }

-- A guard, or the definitions that directly follow each other
type Clause = {
	guard: Callback?,
	definitions: { Callback }?,
}

-- As in Scala's grammar, a generator includes the guards and definitions up to the next generator
type Generator = {
	expression: any,
	clauses: { Clause },
}

local For = {}
For.ClassName = "For"
For.__index = For

export type For = typeof(setmetatable(
	{} :: {
		_generators: { Generator },
	},
	{} :: typeof({ __index = For })
))

local NO_BINDINGS: Bindings = table.freeze({ n = 0 })

-- The bindings of a generator that are packed for its monad to carry read like the tuple that
-- Scala packs them into. A monad may show what it holds, as a Try does in the error of a guard
-- that fails. There is no __eq on purpose: a packed value is only equal to itself, which keeps it
-- an ordinary element of a HashSet and key of a HashMap, found without a search.
local PACKED_METATABLE = table.freeze({
	__tostring = function(bindings: Bindings): string
		return ScalaRunTime.stringOf(Tuple.new(table.unpack(bindings, 1, bindings.n)))
	end,
})

local function readMember(monad: any, methodName: string): any
	return monad[methodName]
end

-- Only rawget is used: the __index of a strict class raises for a member it lacks
local function classNameOf(value: any): string?
	local name = rawget(value, "ClassName")
	if name == nil then
		local metatable = getmetatable(value)
		if type(metatable) == "table" then
			local class = rawget(metatable, "__index")
			if type(class) == "table" then
				name = rawget(class, "ClassName")
			end
		end
	end

	if type(name) == "string" then
		return name
	end

	return nil
end

-- A hidden metatable (__metatable) may hide a __tostring, so only a visible one is trusted to lack it
local function lacksToString(value: any): boolean
	local metatable = getmetatable(value)
	if metatable == nil then
		return true
	end

	return type(metatable) == "table"
		and rawget(metatable, "__tostring") == nil
		and rawget(metatable, "__metatable") == nil
end

--[[
	Returns how the error of invoke shows a value that is not a monad, and a hint to add after it.
	It never raises. tostring of a table without __tostring is only an address, so such a table is
	named by its class, and a plain table, most often an array, as one.
]]
local function describe(value: any): (string, string)
	if type(value) == "table" and lacksToString(value) then
		local name = classNameOf(value)
		if name then
			return name, ""
		elseif getmetatable(value) == nil then
			return "a plain table", " (wrap an array with List.from)"
		end
	end

	-- Showing the value runs its __tostring, which may raise. Its type is named then, as Match does.
	local ok, rendered = pcall(ScalaRunTime.stringOf, value)
	if not ok then
		return "a value of type " .. typeof(value), ""
	end

	return rendered, ""
end

--[[
	Calls a method of a monad with the callback, and returns what the method returns.
]]
local function invoke(monad: any, methodName: string, callback: Callback): ...any
	-- Only a table is read for the method: indexing an Instance with a name it does not have raises
	-- an error of its own. A comprehension has a ForEach method, but it is not a monad until it is run.
	-- A strict class raises for a member it lacks, so a read that raises finds no method.
	local method = nil
	if type(monad) == "table" and getmetatable(monad) ~= For then
		local ok, member = pcall(readMember, monad, methodName)
		if ok then
			method = member
		end
	end

	if type(method) ~= "function" then
		local rendered, hint = describe(monad)
		error(string.format("[For] - %s does not support %s%s", rendered, methodName, hint))
	end

	return method(monad, callback)
end

--[[
	Returns a function that calls `f` with the first `count` bindings followed by its own arguments.
	Without bindings that is `f` itself.

	The function is called for every value of a monad, so it holds the bindings itself. Unpacking
	them would take a new table for every call, to put the arguments behind them.
]]
local function prepending(f: Callback, bindings: Bindings, count: number): Callback
	if count == 0 then
		return f
	elseif count == 1 then
		local first = bindings[1]

		return function(...: any): ...any
			return f(first, ...)
		end
	elseif count == 2 then
		local first, second = bindings[1], bindings[2]

		return function(...: any): ...any
			return f(first, second, ...)
		end
	end

	-- More bindings are put in front three at a time, the last three by the function returned here
	local callRest = prepending(f, bindings, count - 3)
	local first, second, third = bindings[count - 2], bindings[count - 1], bindings[count]

	return function(...: any): ...any
		return callRest(first, second, third, ...)
	end
end

--[[
	Returns the callback to give to a monad so that `f` is called with every binding made so far.

	The bindings of the generators before this one come first. Those of this generator follow: the
	monad passes its own values to the callback, or the packed bindings once a definition has been
	mapped over it.
]]
local function passing(f: Callback, outer: Bindings, packed: boolean): Callback
	-- Without earlier bindings this is `f` itself, as in Scala's xs.map(x => e)
	local callWithOuter = prepending(f, outer, outer.n)
	if not packed then
		return callWithOuter
	end

	return function(bindings: Bindings): ...any
		return callWithOuter(table.unpack(bindings, 1, bindings.n))
	end
end

--[[
	Returns the callback to give to WithFilter for a guard. A guard passes when the predicate
	returns anything but false or nil, as a condition does in Luau, and the monad is always told
	with a boolean.
]]
local function testing(predicate: Callback, outer: Bindings, packed: boolean): Callback
	local test = passing(predicate, outer, packed)

	return function(...: any): boolean
		if test(...) then
			return true
		end

		return false
	end
end

--[[
	Returns the callback to give to Map for definitions that directly follow each other. It returns
	the bindings of this generator packed into one value for the monad to carry: the values that the
	monad passed on, followed by the value of every definition. This is the tuple of Scala's
	translation. The bindings of the generators before this one are not in it.
]]
local function packing(definitions: { Callback }, outer: Bindings, packed: boolean): Callback
	local count = #definitions

	local define: { Callback } = table.create(count)
	for index, definition in definitions do
		define[index] = prepending(definition, outer, outer.n)
	end

	return function(...: any): ...any
		local passed = select("#", ...)

		local size: number
		local bindings: Bindings
		if packed then
			-- The monad keeps what it passes on and may pass it on again, so it is copied
			local previous: Bindings = (...)
			size = previous.n
			bindings = table.create(size + count) :: any
			table.move(previous, 1, size, 1, bindings)
		else
			size = passed
			bindings = table.create(size + count) :: any
			for index = 1, passed do
				bindings[index] = select(index, ...)
			end
		end

		-- Only the first value that a definition returns is bound
		for index = 1, count do
			bindings[size + index] = define[index](table.unpack(bindings, 1, size + index - 1))
		end

		-- The count is set last: a new field makes Luau fit the table to what it holds by then
		bindings.n = size + count
		table.freeze(setmetatable(bindings :: any, PACKED_METATABLE))

		-- A monad that passes on several values, as a HashMap passes on a key and a value, builds
		-- what it holds from as many results. The bindings are the first, which is read back.
		if passed > 1 then
			return bindings, true
		end

		return bindings
	end
end

--[[
	Runs the comprehension from the generator at `index` on, given the bindings made by the
	generators before it. Returns what the last method called on the monad of that generator
	returns: the one monad that Map or FlatMap makes, or everything that ForEach returns.

	This is Scala's translation. Every guard is a WithFilter and every run of definitions a Map,
	each called on the result of the one before. The last generator then gets Map with the body,
	and every other generator gets FlatMap with the rest of the comprehension. Without a yield both
	are ForEach, and as in Scala the function given to it returns what the body or the rest of the
	comprehension returns: `xs.foreach(x => ys.foreach(y => body))`.
]]
local function run(generators: { Generator }, index: number, outer: Bindings, body: Callback, yields: boolean): ...any
	local generator = generators[index]

	local monad: any = generator.expression
	if type(monad) == "function" then
		monad = monad(table.unpack(outer, 1, outer.n))
	end

	local packed = false
	for _, clause in generator.clauses do
		local guard = clause.guard
		if guard then
			monad = invoke(monad, "WithFilter", testing(guard, outer, packed))
		else
			monad = invoke(monad, "Map", packing(clause.definitions :: { Callback }, outer, packed))
			packed = true
		end
	end

	local isLast = index == #generators

	local callback: Callback
	if isLast then
		callback = passing(body, outer, packed)
	else
		callback = passing(function(...: any): ...any
			return run(generators, index + 1, table.pack(...), body, yields)
		end, outer, packed)
	end

	if yields then
		return (invoke(monad, if isLast then "Map" else "FlatMap", callback))
	end

	return invoke(monad, "ForEach", callback)
end

local function construct(generators: { Generator }): For
	return table.freeze(setmetatable({
		_generators = table.freeze(generators),
	}, For))
end

--[[
	Returns a comprehension in which the last generator has the clauses given.
]]
local function withClauses(generators: { Generator }, clauses: { Clause }): For
	local copy = table.clone(generators)
	local last = #copy
	copy[last] = table.freeze({
		expression = copy[last].expression,
		clauses = table.freeze(clauses),
	})

	return construct(copy)
end

local EMPTY: For = construct({})

--[=[
	Returns a comprehension without steps, to add steps to. Every call returns the same object,
	which is safe to share because a comprehension never changes.

	```lua
	local doubled = For.new():Bind(Option.some(2)):Yield(function(value)
		return value * 2
	end)

	print(doubled) --> Some(4)
	```

	@return For
]=]
function For.new(): For
	return EMPTY
end

--[=[
	Returns whether a value is a comprehension.

	@param value any
	@return boolean
]=]
function For.isFor(value: any): boolean
	return DuckTypeUtils.isImplementation(For, value)
end

--[=[
	Adds a generator, which reads a monad and binds each value it holds. This is Scala's
	`x <- expr`. Returns a new comprehension.

	`generator` is the monad, or a function that returns the monad. A function receives every
	binding made before it, so that a generator can depend on the generators before it. It is called
	each time the comprehension gets to the generator, which is once for every value of the
	generators before it that passes their guards, and never when there is no such value. A monad
	that is given directly is used as it is every time.

	```lua
	local sums = For.new()
		:Bind(List.of(1, 2))
		:Bind(function(x: number)
			return List.of(x * 10, x * 100)
		end)
		:Yield(function(x, y)
			return x + y
		end)

	print(sums) --> List(11, 101, 22, 202)
	```

	Every value that the monad passes on is one binding. Most monads pass on one value at a time. A
	[HashMap] passes on two, a key and a value, and its `Map` needs both back from [For.Yield] (see
	there for one value per entry).

	```lua
	local described = For.new()
		:Bind(HashMap.of("a", 1, "b", 2))
		:Yield(function(key, value)
			return key, string.rep(key, value)
		end)

	print(described) --> HashMap(a -> a, b -> bb)
	```

	The monad has to be a table. Which methods it has is not checked until the comprehension is run.
	Running errors with `[For] - <monad> does not support <method>` when it gets to a generator
	whose monad lacks the method that the next step needs: `FlatMap` when another generator follows,
	`Map` for the last generator and for [For.Let], `WithFilter` for [For.If], and `ForEach` for
	every generator of [For.ForEach]. That is also the error for a function that returns something
	other than a table, and for a monad that raises when the method is read, as a strict class does
	for a member it lacks.

	The value is shown as `tostring` shows it, except for a table without `__tostring`: that is
	named by its `ClassName`, its own or else that of its class (the `__index` table of its
	metatable), such as `Observable`, and a plain table is named as one, with a hint to wrap it. A
	value that raises when it is converted to a string is named by its type:
	`[For] - a value of type table does not support Map`.

	```lua
	For.new():Bind({ 1, 2, 3 }):Yield(print) --> error: [For] - a plain table does not support Map (wrap an array with List.from)
	```

	A comprehension is not a monad, so one that is given as a generator gets that error too. Run it
	with [For.Yield] and give what that returns.

	@param generator M | ((...any) -> M) -- The monad, or a function of the earlier bindings that returns it
	@return For
]=]
function For.Bind(self: For, generator: any): For
	assert(type(generator) == "function" or type(generator) == "table", "Bad generator")

	local generators = table.clone(self._generators)
	table.insert(
		generators,
		table.freeze({
			expression = generator,
			clauses = table.freeze({}),
		})
	)

	return construct(generators)
end

--[=[
	Adds a guard, which skips the values that fail a condition. This is Scala's `if condition`.
	Returns a new comprehension.

	The predicate receives every binding made so far. The steps after the guard only run for the
	values for which it returns true. Any result other than `false` and `nil` counts as true.

	```lua
	local squares = For.new()
		:Bind(List.of(1, 2, 3, 4))
		:If(function(x)
			return x % 2 == 0
		end)
		:Yield(function(x)
			return x * x
		end)

	print(squares) --> List(4, 16)
	```

	A guard runs as a call to the `WithFilter` method of the monad of the generator before it.
	Errors with `[For.If] - a guard must follow a generator` when the comprehension has no generator
	yet.

	@param predicate (...any) -> boolean -- Receives every binding made so far
	@return For
]=]
function For.If(self: For, predicate: (...any) -> boolean): For
	assert(type(predicate) == "function", "Bad predicate")

	local generators = self._generators
	local last = generators[#generators]
	if last == nil then
		error("[For.If] - a guard must follow a generator")
	end

	local clauses = table.clone(last.clauses)
	table.insert(clauses, table.freeze({ guard = predicate }))

	return withClauses(generators, clauses)
end

--[=[
	Adds a definition, which binds one value computed from the bindings made so far. This is Scala's
	`x = expr`. Returns a new comprehension.

	`f` receives every binding made so far. The first value it returns is the new binding, which may
	be `nil`. It is called once for every value that gets to the definition.

	```lua
	local areas = For.new()
		:Bind(List.of(1, 2, 3))
		:Let(function(radius)
			return math.pi * radius ^ 2
		end)
		:If(function(_radius, area)
			return area > 10
		end)
		:Yield(function(radius, area)
			return string.format("%d: %.1f", radius, area)
		end)

	print(areas) --> List(2: 12.6, 3: 28.3)
	```

	A definition runs as a call to the `Map` method of the monad of the generator before it, as it
	does in Scala. Definitions that directly follow each other share one call. The function given to
	`Map` returns the bindings of that generator packed into one value: the values that the monad
	passed on, followed by the value of every definition so far. The monad passes that value on in
	place of its own values. It cannot be changed, it is only equal to itself, and it converts to a
	string as a Scala tuple does, such as `(2, 20)`. When the monad passes on more than one value at
	a time, as a [HashMap] does, the function returns `true` as a second value, so that a `Map` that
	needs a key and a value has both.

	Errors with `[For.Let] - a definition must follow a generator` when the comprehension has no
	generator yet.

	@param f (...any) -> T -- Receives every binding made so far, and returns the value to bind
	@return For
]=]
function For.Let(self: For, f: (...any) -> ...any): For
	assert(type(f) == "function", "Bad f")

	local generators = self._generators
	local last = generators[#generators]
	if last == nil then
		error("[For.Let] - a definition must follow a generator")
	end

	local clauses = table.clone(last.clauses)
	local previous = clauses[#clauses]
	local previousDefinitions = if previous then previous.definitions else nil
	if previousDefinitions then
		-- The Scala compilers compute definitions that directly follow each other in one map
		local definitions = table.clone(previousDefinitions)
		table.insert(definitions, f)
		clauses[#clauses] = table.freeze({ definitions = table.freeze(definitions) })
	else
		table.insert(clauses, table.freeze({ definitions = table.freeze({ f }) }))
	end

	return withClauses(generators, clauses)
end

--[=[
	Runs the comprehension and returns the monad that holds what `f` returns for every combination
	of values that gets through the generators and guards. This is Scala's `yield`.

	`f` receives every binding. Everything it returns is handed to the `Map` method of the last
	generator.

	```lua
	local total = For.new()
		:Bind(Option.some(2))
		:Bind(function(a: number)
			return Option.some(a * 10)
		end)
		:Yield(function(a, b)
			return a + b
		end)

	print(total) --> Some(22)
	```

	The `Map` of a [HashMap] builds a map, so when the last generator is a [HashMap], `f` has to
	return a key and a value. One result errors in the map, where Scala would give one value for
	every entry. To get that, convert the map first: `map:To(List)` gives a list of its entries as
	pairs ([Tuple]s), and `List.from(map:Values())` a list of its values. A plain array, such as
	`map:Keys()`, is not a generator.

	```lua
	local prices = HashMap.of("sword", 30, "shield", 20)

	For.new():Bind(prices):Yield(function(_name: string, price: number)
		return price * 2
	end) --> error: [HashMap.Map] - nil cannot be a value

	print(For.new():Bind(List.from(prices:Values())):Yield(function(price: number)
		return price * 2
	end)) --> List(60, 40)

	print(For.new():Bind(prices:To(List)):Yield(function(entry: Tuple.Tuple<string, number>)
		local name: string, price: number = entry:Unpack()
		return name .. ": " .. price * 2
	end)) --> List(sword: 60, shield: 40)
	```

	The result is the first value that the `FlatMap` called for the first generator returns, or its
	`Map` when it is the only generator. `Yield` reads the first generator and calls its methods
	before it returns. When the other functions of the comprehension are called is up to the monad:
	an option or a list calls them before `Yield` returns, and a lazy monad, such as a [LazyList] or
	an [ObservableMonad], calls them when its result is read.

	Errors with `[For.Yield] - a comprehension needs at least one generator` when the comprehension
	has no generator.

	@param f (...any) -> ...any -- Receives every binding, and returns the result for them
	@return M -- What the first generator returns from `FlatMap` or `Map`
]=]
function For.Yield(self: For, f: (...any) -> ...any): any
	assert(type(f) == "function", "Bad f")

	local generators = self._generators
	if #generators == 0 then
		error("[For.Yield] - a comprehension needs at least one generator")
	end

	return run(generators, 1, NO_BINDINGS, f, true)
end

--[=[
	Runs the comprehension and calls `f` for every combination of values that gets through the
	generators and guards. This is a Scala `for` without `yield`, which is used for its side
	effects.

	`f` receives every binding.

	```lua
	For.new()
		:Bind(List.of("a", "b"))
		:Bind(List.of(1, 2))
		:ForEach(function(letter, number)
			print(letter .. number)
		end)
	--> a1
	--> a2
	--> b1
	--> b2
	```

	Every generator runs as a call to the `ForEach` method of its monad, where [For.Yield] calls
	`FlatMap` and `Map`. Guards and definitions run as they do for [For.Yield], so a definition
	still needs `Map`. As in Scala, the function given to the `ForEach` of a generator returns what
	the `ForEach` of the next generator returns, and the function given to the last one returns
	what `f` returns. A collection or an option ignores what that function returns.

	Returns everything that the `ForEach` of the first generator returns. That is nothing for most
	monads, and the subscription to clean up for an [ObservableMonad].

	Errors with `[For.ForEach] - a comprehension needs at least one generator` when the
	comprehension has no generator.

	:::warning
	What the `ForEach` of a generator after the first returns does not get to the caller of this
	method. It goes to the monad of the generator before it, once for every value of that monad, as
	the result of the function that its `ForEach` was given. When that is something to clean up, as
	the subscription of an [ObservableMonad], it is only cleaned up when that monad does so. When in
	doubt, run a comprehension that has more than one such generator with [For.Yield], and subscribe
	to its result.
	:::

	@param f (...any) -> ...any -- Receives every binding
	@return ...any -- What the first generator returns from `ForEach`
]=]
function For.ForEach(self: For, f: (...any) -> ...any): ...any
	assert(type(f) == "function", "Bad f")

	local generators = self._generators
	if #generators == 0 then
		error("[For.ForEach] - a comprehension needs at least one generator")
	end

	return run(generators, 1, NO_BINDINGS, f, false)
end

function For.__tostring(self: any): string
	local steps = {}
	for _, generator in self._generators do
		table.insert(steps, "Bind")

		for _, clause in generator.clauses do
			if clause.guard then
				table.insert(steps, "If")
			else
				for _ = 1, #clause.definitions do
					table.insert(steps, "Let")
				end
			end
		end
	end

	return string.format("For(%s)", table.concat(steps, ", "))
end

return For
