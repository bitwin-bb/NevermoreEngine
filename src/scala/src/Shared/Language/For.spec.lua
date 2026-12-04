--!strict
--[[
	@class For.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Either = require("Either")
local For = require("For")
local HashMap = require("HashMap")
local Jest = require("Jest")
local Lazy = require("Lazy")
local List = require("List")
local Option = require("Option")
local Try = require("Try")
local Tuple = require("Tuple")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function identity(...: any): ...any
	return ...
end

local function add(a: number, b: number): number
	return a + b
end

local function isEven(value: number): boolean
	return value % 2 == 0
end

local function always(): boolean
	return true
end

local function nothing() end

local function sequence(count: number): { number }
	local values = table.create(count)
	for index = 1, count do
		values[index] = index
	end

	return values
end

local function counting(count: number): For.For
	local comprehension = For.new()
	for index = 1, count do
		comprehension = comprehension:Bind(Option.some(index))
	end

	return comprehension
end

local Many = {}
Many.__index = Many

local function many(log: { string }, name: string, values: { any }): any
	return setmetatable({
		_log = log,
		_name = name,
		_values = values,
	}, Many)
end

function Many.Map(self: any, f: (...any) -> ...any): any
	local name = self._name .. ".map"
	table.insert(self._log, name)

	local values = {}
	for _, value in self._values do
		table.insert(values, (f(value)))
	end

	return many(self._log, name, values)
end

function Many.FlatMap(self: any, f: (...any) -> ...any): any
	local name = self._name .. ".flatMap"
	table.insert(self._log, name)

	local values = {}
	for _, value in self._values do
		for _, inner in f(value)._values do
			table.insert(values, inner)
		end
	end

	return many(self._log, name, values)
end

function Many.WithFilter(self: any, predicate: (...any) -> ...any): any
	local name = self._name .. ".withFilter"
	table.insert(self._log, name)

	local values = {}
	for _, value in self._values do
		if predicate(value) == true then
			table.insert(values, value)
		end
	end

	return many(self._log, name, values)
end

function Many.ForEach(self: any, f: (...any) -> ...any): (string, number)
	local name = self._name .. ".foreach"
	table.insert(self._log, name)

	for _, value in self._values do
		f(value)
	end

	return name, #self._values
end

local Entries = {}
Entries.__index = Entries

local function entries(list: { { any } }): any
	return setmetatable({
		_entries = list,
	}, Entries)
end

function Entries.Map(self: any, f: (...any) -> ...any): any
	local mapped = {}
	for _, entry in self._entries do
		local key, value = f(entry[1], entry[2])
		assert(key ~= nil and value ~= nil, "Entries.Map needs a key and a value")
		table.insert(mapped, { key, value })
	end

	return entries(mapped)
end

function Entries.FlatMap(self: any, f: (...any) -> ...any): any
	local joined = {}
	for _, entry in self._entries do
		for _, inner in f(entry[1], entry[2])._entries do
			table.insert(joined, inner)
		end
	end

	return entries(joined)
end

function Entries.WithFilter(self: any, predicate: (...any) -> ...any): any
	local kept = {}
	for _, entry in self._entries do
		if predicate(entry[1], entry[2]) == true then
			table.insert(kept, entry)
		end
	end

	return entries(kept)
end

function Entries.ForEach(self: any, f: (...any) -> ...any)
	for _, entry in self._entries do
		f(entry[1], entry[2])
	end
end

local function holding(results: { any }, ...: any): any
	local held = table.pack(...)
	local holder = {}

	function holder.Map(_self: any, f: (...any) -> ...any): any
		local result = table.pack(f(table.unpack(held, 1, held.n)))
		table.insert(results, result)

		return holding(results, table.unpack(result, 1, result.n))
	end

	function holder.FlatMap(_self: any, f: (...any) -> ...any): any
		return (f(table.unpack(held, 1, held.n)))
	end

	function holder.WithFilter(self: any, predicate: (...any) -> ...any): any
		local result = table.pack(predicate(table.unpack(held, 1, held.n)))
		table.insert(results, result)

		return self
	end

	function holder.ForEach(_self: any, f: (...any) -> ...any)
		table.insert(results, table.pack(f(table.unpack(held, 1, held.n))))
	end

	return holder
end

local function named(name: string, methods: { [string]: any }): any
	return setmetatable(methods, {
		__tostring = function()
			return name
		end,
	})
end

describe("For.new()", function()
	it("should return a comprehension without steps", function()
		expect(For.isFor(For.new())).toBe(true)
		expect(tostring(For.new())).toBe("For()")
	end)

	it("should always return the same object", function()
		expect(rawequal(For.new(), For.new())).toBe(true)
	end)

	it("should be immutable", function()
		local comprehension: any = For.new()

		expect(table.isfrozen(comprehension)).toBe(true)
		expect(table.isfrozen(comprehension._generators)).toBe(true)
		expect(function()
			comprehension._generators = {}
		end).toThrow()
	end)

	it("should not be changed by adding steps to it", function()
		local extended = For.new():Bind(Option.some(1))

		expect(tostring(extended)).toBe("For(Bind)")
		expect(tostring(For.new())).toBe("For()")
		expect(function()
			For.new():Yield(identity)
		end).toThrow("[For.Yield]")
	end)
end)

describe("For.isFor(value)", function()
	it("should accept comprehensions", function()
		expect(For.isFor(For.new())).toBe(true)
		expect(For.isFor(For.new():Bind(Option.some(1)):If(always):Let(nothing))).toBe(true)
	end)

	it("should reject other values", function()
		expect(For.isFor(nil)).toBe(false)
		expect(For.isFor(1)).toBe(false)
		expect(For.isFor("For")).toBe(false)
		expect(For.isFor({})).toBe(false)
		expect(For.isFor({ _generators = {} })).toBe(false)
		expect(For.isFor(Option.some(1))).toBe(false)
		expect(For.isFor(many({}, "xs", {}))).toBe(false)
	end)
end)

describe("For:Bind(generator)", function()
	it("should bind the value that a monad holds", function()
		local result = For.new():Bind(Option.some(5)):Yield(function(value: number)
			return value + 1
		end)

		expect(result == Option.some(6)).toBe(true)
	end)

	it("should bind each value of a monad that holds several", function()
		local result = For.new():Bind(many({}, "xs", { 1, 2, 3 })):Yield(function(value: number)
			return value * 2
		end)

		expect(result._values).toEqual({ 2, 4, 6 })
	end)

	it("should call a function with every earlier binding to get the monad", function()
		local received: { any } = {}
		local result = For.new()
			:Bind(Option.some("a"))
			:Bind(function(...: any)
				table.insert(received, { ... })
				return Option.some("b")
			end)
			:Bind(function(...: any)
				table.insert(received, { ... })
				return Option.some("c")
			end)
			:Yield(function(first: string, second: string, third: string)
				return first .. second .. third
			end)

		expect(result == Option.some("abc")).toBe(true)
		expect(received).toEqual({ { "a" }, { "a", "b" } })
	end)

	it("should call a function with any number of earlier bindings", function()
		for count = 0, 9 do
			local received: { any } = {}
			local result = counting(count)
				:Bind(function(...: any)
					table.insert(received, { ... })
					return Option.some("last")
				end)
				:Yield(function(...: any)
					return select("#", ...)
				end)

			expect(received).toEqual({ sequence(count) })
			expect(result == Option.some(count + 1)).toBe(true)
		end
	end)

	it("should let a generator depend on the generators before it", function()
		local result = For.new()
			:Bind(many({}, "xs", { 1, 2 }))
			:Bind(function(x: number)
				return many({}, "ys", { x * 10, x * 100 })
			end)
			:Yield(add)

		expect(result._values).toEqual({ 11, 101, 22, 202 })
	end)

	it("should call the function of the first generator without arguments", function()
		local count = -1
		local result = For.new()
			:Bind(function(...: any)
				count = select("#", ...)
				return Option.some(1)
			end)
			:Yield(identity)

		expect(count).toBe(0)
		expect(result == Option.some(1)).toBe(true)
	end)

	it("should use the first value that a function returns", function()
		local result = For.new()
			:Bind(function()
				return Option.some(1), Option.some(2)
			end)
			:Yield(identity)

		expect(result == Option.some(1)).toBe(true)
	end)

	it("should use a monad that is given directly every time", function()
		local log = {}
		local result = For.new():Bind(many(log, "xs", { 1, 2 })):Bind(many(log, "ys", { 10 })):Yield(add)

		expect(result._values).toEqual({ 11, 12 })
		expect(log).toEqual({ "xs.flatMap", "ys.map", "ys.map" })
	end)

	it("should not call a monad that can be called", function()
		local calls = 0
		local callable = setmetatable({
			Map = function(_self: any, f: (...any) -> ...any): any
				return (f(5))
			end,
		}, {
			__call = function()
				calls += 1
			end,
		})

		expect(For.new():Bind(callable):Yield(identity)).toBe(5)
		expect(calls).toBe(0)
	end)

	it("should bind every value that the monad passes on", function()
		local received: { any } = {}
		local result = For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 } }))
			:Bind(function(...: any)
				table.insert(received, { ... })
				return entries({ { "inner", true } })
			end)
			:Yield(function(key: string, value: number, innerKey: string, innerValue: boolean)
				return key .. innerKey, innerValue and value * 2
			end)

		expect(received).toEqual({ { "a", 1 }, { "b", 2 } } :: { { any } })
		expect(result._entries).toEqual({ { "ainner", 2 }, { "binner", 4 } } :: { { any } })
	end)

	it("should bind a value that is nil", function()
		local counts = {}
		local result = For.new()
			:Bind(Option.some(nil))
			:Bind(function(...: any)
				table.insert(counts, select("#", ...))
				return Option.some(2)
			end)
			:Yield(function(...: any)
				table.insert(counts, select("#", ...))
				local first, second = ...
				return first == nil and second == 2
			end)

		expect(counts).toEqual({ 1, 2 })
		expect(result == Option.some(true)).toBe(true)
	end)

	it("should bind a value that is false", function()
		local received: { any } = {}
		local function record(...: any): boolean
			table.insert(received, { ... })
			return false
		end

		local result = For.new()
			:Bind(Option.some(false))
			:Let(record)
			:Bind(function(...: any)
				return Option.some(record(...))
			end)
			:Yield(record)

		expect(received).toEqual({ { false }, { false, false }, { false, false, false } })
		expect(result == Option.some(false)).toBe(true)
	end)

	it("should bind every value that the monad passes on when the values are nil", function()
		local counts = {}
		local function count(...: any): boolean
			table.insert(counts, select("#", ...))
			return true
		end

		For.new()
			:Bind(holding({}, nil, nil))
			:If(count)
			:Let(function(...: any)
				count(...)
				return nil
			end)
			:If(count)
			:Bind(function(...: any)
				count(...)
				return holding({}, nil)
			end)
			:Yield(count)

		expect(counts).toEqual({ 2, 2, 3, 3, 4 })
	end)

	it("should bind nothing for a monad that passes nothing on", function()
		local counts = {}
		local result = For.new()
			:Bind(holding({}))
			:Bind(function(...: any)
				table.insert(counts, select("#", ...))
				return Option.some("a")
			end)
			:Yield(function(...: any)
				table.insert(counts, select("#", ...))
				return ...
			end)

		expect(counts).toEqual({ 0, 1 })
		expect(result == Option.some("a")).toBe(true)
	end)

	it("should not call the function when an earlier generator is empty", function()
		local calls = 0
		local result = For.new()
			:Bind(Option.none())
			:Bind(function()
				calls += 1
				return Option.some(1)
			end)
			:Yield(identity)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should call the function once for every value of the generator before it", function()
		local received = {}
		local result = For.new()
			:Bind(many({}, "xs", { 1, 2, 3 }))
			:Bind(function(x: number)
				table.insert(received, x)
				return many({}, "ys", { x * 10 })
			end)
			:Yield(add)

		expect(received).toEqual({ 1, 2, 3 })
		expect(result._values).toEqual({ 11, 22, 33 })
	end)

	it("should return a new comprehension and leave the original unchanged", function()
		local one = For.new():Bind(Option.some(1))
		local two = one:Bind(Option.some(2))

		expect(rawequal(one, two)).toBe(false)
		expect(table.isfrozen(two :: any)).toBe(true)
		expect(tostring(one)).toBe("For(Bind)")
		expect(tostring(two)).toBe("For(Bind, Bind)")
		expect(one:Yield(identity) == Option.some(1)).toBe(true)
		expect(two:Yield(add) == Option.some(3)).toBe(true)
	end)

	it("should return a comprehension that is immutable all the way down", function()
		local guarded = For.new():Bind(Option.some(1)):If(always)
		local defined = guarded:Let(nothing)
		local definedTwice = defined:Let(nothing)
		local comprehensions: { any } = { guarded, defined, definedTwice, definedTwice:Bind(Option.some(2)) }

		local definitions = 0
		for _, comprehension in comprehensions do
			expect(table.isfrozen(comprehension._generators)).toBe(true)
			for _, generator in comprehension._generators do
				expect(table.isfrozen(generator)).toBe(true)
				expect(table.isfrozen(generator.clauses)).toBe(true)
				for _, clause in generator.clauses do
					expect(table.isfrozen(clause)).toBe(true)
					if clause.definitions then
						definitions += #clause.definitions
						expect(table.isfrozen(clause.definitions)).toBe(true)
					end
				end
			end
		end

		expect(definitions).toBe(5)
	end)

	it("should let one comprehension be continued in several ways", function()
		local base = For.new():Bind(Option.some(1))
		local withTen = base:Bind(Option.some(10))
		local withHundred = base:Bind(Option.some(100))

		expect(withTen:Yield(add) == Option.some(11)).toBe(true)
		expect(withHundred:Yield(add) == Option.some(101)).toBe(true)
		expect(base:Yield(identity) == Option.some(1)).toBe(true)
	end)

	it("should error when the monad does not support the method that the next step needs", function()
		local lonely = named("Lonely", {})

		expect(function()
			For.new():Bind(lonely):Bind(Option.some(1)):Yield(identity)
		end).toThrow("[For] - Lonely does not support FlatMap")
		expect(function()
			For.new():Bind(lonely):Yield(identity)
		end).toThrow("[For] - Lonely does not support Map")
		expect(function()
			For.new():Bind(lonely):ForEach(nothing)
		end).toThrow("[For] - Lonely does not support ForEach")
	end)

	it("should error for a method that is not a function", function()
		local broken = named("Broken", { Map = 5 })

		expect(function()
			For.new():Bind(broken):Yield(identity)
		end).toThrow("[For] - Broken does not support Map")
	end)

	it("should error for a monad that raises when a method it lacks is read", function()
		local strict = setmetatable({}, {
			__index = function(_self: any, key: string)
				error(string.format("Attempt to get Strict::%s (not a valid member)", key))
			end,
			__tostring = function()
				return "Strict"
			end,
		})

		expect(function()
			For.new():Bind(strict):Yield(identity)
		end).toThrow("[For] - Strict does not support Map")
		expect(function()
			For.new():Bind(strict):Bind(Option.some(1)):Yield(identity)
		end).toThrow("[For] - Strict does not support FlatMap")
		expect(function()
			For.new():Bind(strict):If(always):Yield(identity)
		end).toThrow("[For] - Strict does not support WithFilter")
		expect(function()
			For.new():Bind(strict):ForEach(nothing)
		end).toThrow("[For] - Strict does not support ForEach")
	end)

	it("should name the type of a monad that raises when it is converted to a string", function()
		local unprintable = setmetatable({}, {
			__tostring = function(): string
				error("tostring boom")
			end,
		})

		expect(function()
			For.new():Bind(unprintable):Yield(identity)
		end).toThrow("[For] - a value of type table does not support Map")
		expect(function()
			For.new()
				:Bind(function()
					return unprintable
				end)
				:Bind(Option.some(1))
				:Yield(identity)
		end).toThrow("[For] - a value of type table does not support FlatMap")
	end)

	it("should show a tuple that is not a monad in parentheses", function()
		expect(function()
			For.new():Bind(Tuple.new(1, Tuple.new(2, 3))):Yield(identity)
		end).toThrow("[For] - (1, (2, 3)) does not support Map")
	end)

	it("should name a plain table and say how to wrap an array", function()
		expect(function()
			For.new():Bind({ 1, 2, 3 }):Yield(identity)
		end).toThrow("[For] - a plain table does not support Map (wrap an array with List.from)")
		expect(function()
			For.new():Bind({}):Bind(Option.some(1)):Yield(identity)
		end).toThrow("[For] - a plain table does not support FlatMap (wrap an array with List.from)")
		expect(function()
			For.new()
				:Bind(Option.some(1))
				:Bind(function()
					return { 1, 2 }
				end)
				:ForEach(nothing)
		end).toThrow("[For] - a plain table does not support ForEach (wrap an array with List.from)")
	end)

	it("should name an object without __tostring by the ClassName of its class", function()
		local Observable = {}
		Observable.ClassName = "Observable"
		Observable.__index = Observable
		local observable = setmetatable({ _source = {} }, Observable)

		expect(function()
			For.new():Bind(observable):Yield(identity)
		end).toThrow("[For] - Observable does not support Map")
		expect(function()
			For.new():Bind(observable):If(always):Yield(identity)
		end).toThrow("[For] - Observable does not support WithFilter")
	end)

	it("should name a table by a ClassName of its own before that of its class", function()
		local Base = {}
		Base.ClassName = "Base"
		Base.__index = Base

		expect(function()
			For.new():Bind(setmetatable({ ClassName = "Own" }, Base)):Yield(identity)
		end).toThrow("[For] - Own does not support Map")
		expect(function()
			For.new():Bind({ ClassName = "Signal" }):Yield(identity)
		end).toThrow("[For] - Signal does not support Map")
	end)

	it("should keep the string of an object that has __tostring over its ClassName", function()
		local Shown = {}
		Shown.ClassName = "Hidden"
		Shown.__index = Shown
		Shown.__tostring = function(): string
			return "Shown"
		end

		expect(function()
			For.new():Bind(setmetatable({}, Shown)):Yield(identity)
		end).toThrow("[For] - Shown does not support Map")
	end)

	it("should show an object without a string ClassName as tostring does", function()
		local Numbered = {}
		Numbered.ClassName = 5
		Numbered.__index = Numbered
		local numbered = setmetatable({}, Numbered)
		local anonymous = setmetatable({}, {})

		expect(function()
			For.new():Bind(numbered):Yield(identity)
		end).toThrow(string.format("[For] - %s does not support Map", tostring(numbered)))
		expect(function()
			For.new():Bind(anonymous):Yield(identity)
		end).toThrow(string.format("[For] - %s does not support Map", tostring(anonymous)))
	end)

	it("should not read ClassName through an __index function", function()
		local read: { any } = {}
		local strict = setmetatable({}, {
			__index = function(_self: any, key: any)
				table.insert(read, key)
				error(string.format("Attempt to get Strict::%s (not a valid member)", tostring(key)))
			end,
		})
		local Inner = setmetatable({}, {
			__index = function(_self: any, key: any)
				table.insert(read, key)
				return "Inner"
			end,
		})
		local inherited = setmetatable({}, { __index = Inner })

		expect(function()
			For.new():Bind(strict):Yield(identity)
		end).toThrow(string.format("[For] - %s does not support Map", tostring(strict)))
		expect(function()
			For.new():Bind(inherited):ForEach(nothing)
		end).toThrow(string.format("[For] - %s does not support ForEach", tostring(inherited)))
		expect(table.find(read, "ClassName")).toBe(nil)
	end)

	it("should reject a generator that is neither a function nor a table", function()
		expect(function()
			For.new():Bind(5)
		end).toThrow("Bad generator")
		expect(function()
			For.new():Bind(nil)
		end).toThrow("Bad generator")
		expect(function()
			For.new():Bind("text")
		end).toThrow("Bad generator")
		expect(function()
			For.new():Bind(true)
		end).toThrow("Bad generator")
		expect(function()
			For.new():Bind(newproxy(true))
		end).toThrow("Bad generator")
	end)

	it("should reject a generator that the comprehension would not get to", function()
		expect(function()
			For.new():Bind(Option.none()):Bind(5)
		end).toThrow("Bad generator")
	end)

	it("should error when a function returns something that is not a monad", function()
		local function running(value: any): () -> ()
			return function()
				For.new()
					:Bind(Option.some(1))
					:Bind(function()
						return value
					end)
					:Yield(identity)
			end
		end

		expect(running(5)).toThrow("[For] - 5 does not support Map")
		expect(running(nil)).toThrow("[For] - nil does not support Map")
		expect(running("text")).toThrow("[For] - text does not support Map")
		expect(running(false)).toThrow("[For] - false does not support Map")
		expect(running(identity)).toThrow("does not support Map")
		expect(function()
			For.new()
				:Bind(function()
					return "text"
				end)
				:Bind(Option.some(1))
				:Yield(identity)
		end).toThrow("[For] - text does not support FlatMap")
		expect(function()
			For.new()
				:Bind(function()
					return true
				end)
				:ForEach(nothing)
		end).toThrow("[For] - true does not support ForEach")
	end)

	it("should not index a value that is not a table", function()
		local indexed = 0
		local proxy = newproxy(true)
		local metatable = getmetatable(proxy)
		metatable.__index = function()
			indexed += 1
			return nil
		end
		metatable.__tostring = function()
			return "Proxy"
		end

		expect(function()
			For.new()
				:Bind(function()
					return proxy
				end)
				:Yield(identity)
		end).toThrow("[For] - Proxy does not support Map")
		expect(indexed).toBe(0)
	end)

	it("should not use a comprehension that has not been run as a monad", function()
		local evaluations = 0
		local inner = For.new():Bind(function()
			evaluations += 1
			return Option.some(1)
		end)

		expect(function()
			For.new():Bind(inner):Yield(identity)
		end).toThrow("[For] - For(Bind) does not support Map")
		expect(function()
			For.new():Bind(inner):Bind(Option.some(2)):Yield(identity)
		end).toThrow("[For] - For(Bind) does not support FlatMap")
		expect(function()
			For.new():Bind(inner):If(always):Yield(identity)
		end).toThrow("[For] - For(Bind) does not support WithFilter")
		expect(function()
			For.new():Bind(inner):ForEach(nothing)
		end).toThrow("[For] - For(Bind) does not support ForEach")
		expect(function()
			For.new()
				:Bind(Option.some(2))
				:Bind(function()
					return inner
				end)
				:ForEach(nothing)
		end).toThrow("[For] - For(Bind) does not support ForEach")
		expect(evaluations).toBe(0)
	end)

	it("should use the result of a comprehension that has been run", function()
		local inner = For.new():Bind(Option.some(1)):Yield(function(value: number)
			return value + 1
		end)
		local seen = {}
		For.new():Bind(inner):ForEach(function(value: number)
			table.insert(seen, value)
		end)

		expect(seen).toEqual({ 2 })
	end)

	it("should not check the methods of a monad before the comprehension is run", function()
		local comprehension = For.new():Bind({}):Bind({})

		expect(tostring(comprehension)).toBe("For(Bind, Bind)")
	end)

	it("should not check the methods of a monad that the comprehension does not get to", function()
		local result = For.new():Bind(Option.none()):Bind({}):Yield(identity)

		expect(result:IsEmpty()).toBe(true)
	end)
end)

describe("For:If(predicate)", function()
	it("should keep the values that pass and skip the others", function()
		local result = For.new():Bind(many({}, "xs", { 1, 2, 3, 4 })):If(isEven):Yield(identity)

		expect(result._values).toEqual({ 2, 4 })
	end)

	it("should turn a Some that fails into None", function()
		local comprehension = For.new():Bind(Option.some(4))

		expect(comprehension:If(isEven):Yield(identity) == Option.some(4)).toBe(true)
		expect(comprehension
			:If(function(value: number)
				return value > 4
			end)
			:Yield(identity)
			:IsEmpty()).toBe(true)
	end)

	it("should turn a Success that fails into a Failure that shows its bindings", function()
		local comprehension = For.new():Bind(Try.success(2)):Let(function(value: number)
			return value + 1
		end)

		local passed = comprehension
			:If(function(a: number, b: number)
				return a < b
			end)
			:Yield(add)
		local failed = comprehension
			:If(function(a: number, b: number)
				return a > b
			end)
			:Yield(add)

		expect(passed == Try.success(5)).toBe(true)
		expect(failed:IsFailure()).toBe(true)
		expect(tostring(failed)).toContain("Predicate does not hold for (2, 3)")
	end)

	it("should error for an Either, which has no WithFilter", function()
		expect(function()
			For.new():Bind(Either.right(1)):If(always):Yield(identity)
		end).toThrow("[For] - Right(1) does not support WithFilter")
	end)

	it("should receive every binding made so far", function()
		local received: { any } = {}
		For.new()
			:Bind(Option.some("a"))
			:If(function(...: any)
				table.insert(received, { ... })
				return true
			end)
			:Bind(Option.some("b"))
			:If(function(...: any)
				table.insert(received, { ... })
				return true
			end)
			:Let(function()
				return "c"
			end)
			:If(function(...: any)
				table.insert(received, { ... })
				return true
			end)
			:Yield(identity)

		expect(received).toEqual({ { "a" }, { "a", "b" }, { "a", "b", "c" } })
	end)

	it("should receive the bindings of any number of generators", function()
		for count = 1, 10 do
			local received: { any } = {}
			local function record(...: any): boolean
				table.insert(received, { ... })
				return true
			end

			local result = counting(count)
				:If(record)
				:Let(function()
					return count + 1
				end)
				:If(record)
				:Yield(function(...: any)
					return select("#", ...)
				end)
			local rejected = counting(count)
				:If(function(...: any)
					return select("#", ...) ~= count
				end)
				:Yield(identity)

			expect(received).toEqual({ sequence(count), sequence(count + 1) })
			expect(result == Option.some(count + 1)).toBe(true)
			expect(rejected:IsEmpty()).toBe(true)
		end
	end)

	it("should receive a binding that is nil", function()
		local counts = {}
		local result = For.new()
			:Bind(Option.some(nil))
			:If(function(...: any)
				table.insert(counts, select("#", ...))
				return true
			end)
			:Let(nothing)
			:If(function(...: any)
				table.insert(counts, select("#", ...))
				return true
			end)
			:Yield(function()
				return "kept"
			end)

		expect(counts).toEqual({ 1, 2 })
		expect(result == Option.some("kept")).toBe(true)
	end)

	it("should count any result but false and nil as true", function()
		local function passes(result: any): boolean
			local filtered = For.new()
				:Bind(many({}, "xs", { 1 }))
				:If((function()
					return result
				end) :: any)
				:Yield(identity)

			return #filtered._values == 1
		end

		expect(passes(true)).toBe(true)
		expect(passes(1)).toBe(true)
		expect(passes(0)).toBe(true)
		expect(passes("")).toBe(true)
		expect(passes(false)).toBe(false)
		expect(passes(nil)).toBe(false)
	end)

	it("should always give the monad one boolean", function()
		local results = {}
		For.new()
			:Bind(holding(results, 1))
			:If((function()
				return "yes", "extra"
			end) :: any)
			:If((function()
				return nil
			end) :: any)
			:If(nothing :: any)
			:Yield(identity)

		expect(results[1].n).toBe(1)
		expect(results[1][1]).toBe(true)
		expect(results[2].n).toBe(1)
		expect(results[2][1]).toBe(false)
		expect(results[3].n).toBe(1)
		expect(results[3][1]).toBe(false)
	end)

	it("should check the guards in order and stop at the first that fails", function()
		local calls = {}
		local result = For.new()
			:Bind(Option.some(3))
			:If(function()
				table.insert(calls, "first")
				return true
			end)
			:If(function()
				table.insert(calls, "second")
				return false
			end)
			:If(function()
				table.insert(calls, "third")
				return true
			end)
			:Yield(identity)

		expect(calls).toEqual({ "first", "second" })
		expect(result:IsEmpty()).toBe(true)
	end)

	it("should not run the steps after it for a value that fails", function()
		local calls = 0
		local result = For.new()
			:Bind(Option.some(3))
			:If(isEven)
			:Let(function()
				calls += 1
				return 0
			end)
			:Bind(function()
				calls += 1
				return Option.some(1)
			end)
			:Yield(function(...: any)
				calls += 1
				return ...
			end)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should filter a monad that passes on a key and a value", function()
		local result = For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 }, { "c", 3 } }))
			:If(function(key: string, value: number)
				return key ~= "a" and value < 3
			end)
			:Yield(identity)

		expect(result._entries).toEqual({ { "b", 2 } } :: { { any } })
	end)

	it("should error when it does not follow a generator", function()
		expect(function()
			For.new():If(isEven)
		end).toThrow("[For.If] - a guard must follow a generator")
	end)

	it("should reject a predicate that is not a function", function()
		expect(function()
			For.new():Bind(Option.some(1)):If(5 :: any)
		end).toThrow("Bad predicate")
		expect(function()
			For.new():Bind(Option.some(1)):If(nil :: any)
		end).toThrow("Bad predicate")
		expect(function()
			For.new():If(5 :: any)
		end).toThrow("Bad predicate")
	end)

	it("should error when the monad does not support WithFilter", function()
		local unfiltered = named("Unfiltered", {
			Map = function(self: any): any
				return self
			end,
		})

		expect(function()
			For.new():Bind(unfiltered):If(always):Yield(identity)
		end).toThrow("[For] - Unfiltered does not support WithFilter")
	end)

	it("should error when what WithFilter returns does not support the next step", function()
		local filtered = named("Filtered", {})
		local source = named("Source", {
			WithFilter = function(): any
				return filtered
			end,
		})

		expect(function()
			For.new():Bind(source):If(always):Yield(identity)
		end).toThrow("[For] - Filtered does not support Map")
	end)

	it("should return a new comprehension and leave the original unchanged", function()
		local base = For.new():Bind(Option.some(3))
		local guarded = base:If(isEven)

		expect(rawequal(base, guarded)).toBe(false)
		expect(table.isfrozen(guarded :: any)).toBe(true)
		expect(tostring(base)).toBe("For(Bind)")
		expect(tostring(guarded)).toBe("For(Bind, If)")
		expect(base:Yield(identity) == Option.some(3)).toBe(true)
		expect(guarded:Yield(identity):IsEmpty()).toBe(true)
	end)
end)

describe("For:Let(f)", function()
	it("should bind a value computed from the earlier bindings", function()
		local result = For.new()
			:Bind(Option.some(2))
			:Let(function(value: number)
				return value * 10
			end)
			:Yield(add)

		expect(result == Option.some(22)).toBe(true)
	end)

	it("should receive every binding made so far", function()
		local received: { any } = {}
		local function record(binding: string): (...any) -> string
			return function(...: any): string
				table.insert(received, { ... })
				return binding
			end
		end

		For.new()
			:Bind(Option.some("a"))
			:Let(record("b"))
			:Let(record("c"))
			:If(always)
			:Let(record("d"))
			:Bind(Option.some("e"))
			:Let(record("f"))
			:Yield(record("g"))

		expect(received).toEqual({
			{ "a" },
			{ "a", "b" },
			{ "a", "b", "c" },
			{ "a", "b", "c", "d", "e" },
			{ "a", "b", "c", "d", "e", "f" },
		})
	end)

	it("should receive the bindings of any number of generators", function()
		for count = 1, 10 do
			local received: { any } = {}
			local function record(binding: number): (...any) -> number
				return function(...: any): number
					table.insert(received, { ... })
					return binding
				end
			end

			local result = counting(count)
				:Let(record(count + 1))
				:Let(record(count + 2))
				:If(always)
				:Let(record(count + 3))
				:Yield(function(...: any)
					table.insert(received, { ... })
					return select("#", ...)
				end)

			expect(received).toEqual({
				sequence(count),
				sequence(count + 1),
				sequence(count + 2),
				sequence(count + 3),
			})
			expect(result == Option.some(count + 3)).toBe(true)
		end
	end)

	it("should bind only the first value that f returns", function()
		local count = -1
		local result = For.new()
			:Bind(Option.some(1))
			:Let(function()
				return 2, 3
			end)
			:Yield(function(...: any)
				count = select("#", ...)
				local _first, second = ...
				return second
			end)

		expect(count).toBe(2)
		expect(result == Option.some(2)).toBe(true)
	end)

	it("should bind nil when f returns nil or nothing", function()
		local counts = {}
		local result = For.new()
			:Bind(Option.some(1))
			:Let(function()
				return nil
			end)
			:Let(nothing)
			:Yield(function(...: any)
				table.insert(counts, select("#", ...))
				local first, second, third = ...
				return first == 1 and second == nil and third == nil
			end)

		expect(counts).toEqual({ 3 })
		expect(result == Option.some(true)).toBe(true)
	end)

	it("should call f once for every value that gets to it", function()
		local received = {}
		local result = For.new()
			:Bind(many({}, "xs", { 1, 2, 3, 4 }))
			:If(isEven)
			:Let(function(x: number)
				table.insert(received, x)
				return x * 10
			end)
			:If(function(_x: number, tens: number)
				return tens > 20
			end)
			:Yield(add)

		expect(received).toEqual({ 2, 4 })
		expect(result._values).toEqual({ 44 })
	end)

	it("should not call f when the generator is empty", function()
		local calls = 0
		local result = For.new()
			:Bind(Option.none())
			:Let(function()
				calls += 1
				return 1
			end)
			:Yield(identity)

		expect(result:IsEmpty()).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should pass its binding on to the generators after it", function()
		local result = For.new()
			:Bind(many({}, "xs", { 1, 2 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Bind(function(_x: number, tens: number)
				return many({}, "ys", { tens + 1, tens + 2 })
			end)
			:Yield(function(x: number, tens: number, y: number)
				return string.format("%d %d %d", x, tens, y)
			end)

		expect(result._values).toEqual({ "1 10 11", "1 10 12", "2 20 21", "2 20 22" })
	end)

	it("should work for a monad that passes on a key and a value", function()
		local result = For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 }, { "c", 3 } }))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:If(function(_key: string, _value: number, tens: number)
				return tens > 10
			end)
			:Let(function(key: string, _value: number, tens: number)
				return key .. tostring(tens)
			end)
			:Yield(function(key: string, value: number, tens: number, label: string)
				return key, string.format("%d %d %s", value, tens, label)
			end)

		expect(result._entries).toEqual({ { "b", "2 20 b20" }, { "c", "3 30 c30" } })
	end)

	it("should pass the binding of a key and value monad on to the generators after it", function()
		local result = For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 } }))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:Bind(function(key: string, _value: number, tens: number)
				return entries({ { key .. "x", tens }, { key .. "y", tens + 1 } })
			end)
			:Yield(function(_key: string, _value: number, _tens: number, innerKey: string, innerValue: number)
				return innerKey, innerValue
			end)

		expect(result._entries).toEqual({ { "ax", 10 }, { "ay", 11 }, { "bx", 20 }, { "by", 21 } } :: { { any } })
	end)

	it("should work for a key and value monad that follows another generator", function()
		local result = For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 } }))
			:Bind(function(key: string, value: number)
				return entries({ { key .. "x", value * 10 } })
			end)
			:Let(function(key: string, value: number, innerKey: string, innerValue: number)
				return string.format("%s%d %s%d", key, value, innerKey, innerValue)
			end)
			:If(function(_key: string, _value: number, _innerKey: string, _innerValue: number, label: string)
				return label ~= "a1 ax10"
			end)
			:Yield(function(_key: string, _value: number, innerKey: string, _innerValue: number, label: string)
				return innerKey, label
			end)

		expect(result._entries).toEqual({ { "bx", "b2 bx20" } })
	end)

	it("should return one value to Map, and true as a second to a monad that passes on several", function()
		local function returned(...: any): any
			local results = {}
			For.new():Bind(holding(results, ...)):Let(nothing):If(always):Let(nothing):Yield(nothing)

			return results
		end

		local forNone = returned()
		expect(forNone[1].n).toBe(1)
		expect(forNone[3].n).toBe(1)

		local forOne = returned("a")
		expect(forOne[1].n).toBe(1)
		expect(forOne[3].n).toBe(1)

		local forTwo = returned("a", "b")
		expect(forTwo[1].n).toBe(2)
		expect(forTwo[1][2]).toBe(true)
		expect(forTwo[3].n).toBe(2)
		expect(forTwo[3][2]).toBe(true)

		local forThree = returned("a", "b", "c")
		expect(forThree[1].n).toBe(2)
		expect(forThree[1][2]).toBe(true)
		expect(forThree[3].n).toBe(2)
		expect(forThree[3][2]).toBe(true)
	end)

	it("should leave the bindings that a monad holds unchanged", function()
		local function twice(values: { any }): any
			local monad = {}
			monad.values = values

			function monad.Map(_self: any, f: (...any) -> ...any): any
				local mapped = {}
				for index, value in values do
					f(value)
					mapped[index] = f(value)
				end

				return twice(mapped)
			end

			function monad.WithFilter(self: any): any
				return self
			end

			return monad
		end

		local counts = {}
		local result = For.new()
			:Bind(twice({ 1, 2 }))
			:Let(function(x: number)
				return x * 10
			end)
			:If(always)
			:Let(function(_x: number, tens: number)
				return tens + 1
			end)
			:Yield(function(...: any)
				table.insert(counts, select("#", ...))
				local x, tens, more = ...
				return x + tens + more
			end)

		expect(result.values).toEqual({ 22, 43 })
		expect(counts).toEqual({ 3, 3, 3, 3 })
	end)

	it("should carry the bindings in a value that the monad cannot change", function()
		local function meddling(values: { any }): any
			local monad = {}
			monad.values = values

			function monad.Map(_self: any, f: (...any) -> ...any): any
				local mapped = {}
				for index, value in values do
					local result = f(value)
					if type(result) == "table" then
						pcall(function()
							result[1] = "changed"
						end)
					end
					mapped[index] = result
				end

				return meddling(mapped)
			end

			return monad
		end

		local result = For.new()
			:Bind(meddling({ 1 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Yield(add)

		expect(result.values).toEqual({ 11 })
	end)

	it("should carry the bindings in a value that is only equal to itself", function()
		local results = {}
		local comprehension = For.new():Bind(holding(results, 1)):Let(function()
			return 2
		end)
		comprehension:Yield(nothing)
		comprehension:Yield(nothing)

		local first, second = results[1][1], results[3][1]

		expect(tostring(first)).toBe("(1, 2)")
		expect(tostring(second)).toBe("(1, 2)")
		expect(first == first).toBe(true)
		expect(first == second).toBe(false)
	end)

	it("should carry the bindings of its generator in a value that reads like a tuple", function()
		local shown = {}
		local function showing(value: any): any
			local monad = {}

			function monad.Map(_self: any, f: (...any) -> ...any): any
				local result = f(value)
				table.insert(shown, tostring(result))

				return showing(result)
			end

			function monad.FlatMap(_self: any, f: (...any) -> ...any): any
				return (f(value))
			end

			function monad.WithFilter(self: any): any
				return self
			end

			return monad
		end

		For.new()
			:Bind(showing("outer"))
			:Bind(showing(Tuple.new(2, 3)))
			:Let(function()
				return nil
			end)
			:Let(function()
				return "four"
			end)
			:If(always)
			:Let(function()
				return 5
			end)
			:Yield(function()
				return "done"
			end)

		expect(shown).toEqual({ "((2, 3), nil, four)", "((2, 3), nil, four, 5)", "done" })
	end)

	it("should show a tuple inside a tuple among the bindings with its own parentheses", function()
		local results = {}
		For.new()
			:Bind(holding(results, Tuple.new(1, Tuple.new(2, 3)), Tuple.new()))
			:Let(function()
				return Tuple.new("a")
			end)
			:Yield(nothing)

		expect(tostring(results[1][1])).toBe("((1, (2, 3)), (), (a))")
	end)

	it("should error when it does not follow a generator", function()
		expect(function()
			For.new():Let(nothing)
		end).toThrow("[For.Let] - a definition must follow a generator")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			For.new():Bind(Option.some(1)):Let(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():Bind(Option.some(1)):Let(nil :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():Let(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should error when the monad does not support Map", function()
		local unmapped = named("Unmapped", {
			ForEach = nothing,
		})

		expect(function()
			For.new():Bind(unmapped):Let(nothing):ForEach(nothing)
		end).toThrow("[For] - Unmapped does not support Map")
	end)

	it("should return a new comprehension and leave the original unchanged", function()
		local base = For.new():Bind(Option.some(3))
		local defined = base:Let(function(value: number)
			return value * 2
		end)

		expect(rawequal(base, defined)).toBe(false)
		expect(table.isfrozen(defined :: any)).toBe(true)
		expect(tostring(base)).toBe("For(Bind)")
		expect(tostring(defined)).toBe("For(Bind, Let)")
		expect(base:Yield(identity) == Option.some(3)).toBe(true)
		expect(defined:Yield(add) == Option.some(9)).toBe(true)
	end)

	it("should not add a definition to the comprehension it is called on", function()
		local function third(_first: any, _second: any, value: any): any
			return value
		end

		local base = For.new():Bind(Option.some(1)):Let(function()
			return "first"
		end)
		local left = base:Let(function()
			return "left"
		end)
		local right = base:Let(function()
			return "right"
		end)

		expect(tostring(base)).toBe("For(Bind, Let)")
		expect(tostring(left)).toBe("For(Bind, Let, Let)")
		expect(tostring(right)).toBe("For(Bind, Let, Let)")
		expect(base:Yield(function(...: any)
			return select("#", ...)
		end) == Option.some(2)).toBe(true)
		expect(left:Yield(third) == Option.some("left")).toBe(true)
		expect(right:Yield(third) == Option.some("right")).toBe(true)
	end)
end)

describe("For:Yield(f)", function()
	it("should call f with every binding, in the order of the steps", function()
		local received: { any } = {}
		For.new()
			:Bind(Option.some("a"))
			:Bind(Option.some("b"))
			:Let(function()
				return "c"
			end)
			:Bind(Option.some("d"))
			:Yield(function(...: any)
				table.insert(received, { ... })
				return nil
			end)

		expect(received).toEqual({ { "a", "b", "c", "d" } })
	end)

	it("should call f for every combination of values, in order", function()
		local result = For.new()
			:Bind(many({}, "xs", { 1, 2 }))
			:Bind(many({}, "ys", { "a", "b" }))
			:Yield(function(x: number, y: string)
				return tostring(x) .. y
			end)

		expect(result._values).toEqual({ "1a", "1b", "2a", "2b" })
	end)

	it("should call f with the bindings of any number of generators", function()
		for count = 1, 10 do
			local received: { any } = {}
			local result = counting(count):Yield(function(...: any)
				table.insert(received, { ... })
				return select("#", ...)
			end)

			expect(received).toEqual({ sequence(count) })
			expect(result == Option.some(count)).toBe(true)
		end
	end)

	it("should call f with bindings that are nil in any position", function()
		for count = 1, 10 do
			for remainder = 0, 1 do
				local comprehension = For.new()
				for index = 1, count do
					comprehension = comprehension:Bind(Option.some(if index % 2 == remainder then index else nil))
				end

				local received = {}
				local result = comprehension:Yield(function(...: any)
					for index = 1, select("#", ...) do
						received[index] = (select(index, ...))
					end

					return select("#", ...)
				end)

				expect(result == Option.some(count)).toBe(true)
				for index = 1, count do
					if index % 2 == remainder then
						expect(received[index]).toBe(index)
					else
						expect(received[index]).toBeNil()
					end
				end
			end
		end
	end)

	it("should return what the Map of a single generator returns", function()
		local mapped = {}
		local monad = {
			Map = function(): any
				return mapped
			end,
		}

		expect(rawequal(For.new():Bind(monad):Yield(identity), mapped)).toBe(true)
	end)

	it("should return what the FlatMap of the first generator returns", function()
		local joined = {}
		local monad = {
			FlatMap = function(): any
				return joined
			end,
		}

		expect(rawequal(For.new():Bind(monad):Bind(Option.some(1)):Yield(identity), joined)).toBe(true)
	end)

	it("should return exactly one value", function()
		local generous = {
			Map = function(): (string, string)
				return "first", "second"
			end,
		}
		local silent = {
			Map = nothing,
		}

		local fromGenerous = table.pack(For.new():Bind(generous):Yield(identity))
		local fromSilent = table.pack(For.new():Bind(silent):Yield(identity))

		expect(fromGenerous.n).toBe(1)
		expect(fromGenerous[1]).toBe("first")
		expect(fromSilent.n).toBe(1)
		expect(fromSilent[1]).toBeNil()
	end)

	it("should give FlatMap exactly one value", function()
		local results = {}
		local outer = {
			FlatMap = function(_self: any, f: (...any) -> ...any): any
				table.insert(results, table.pack(f(1)))
				return nil
			end,
		}
		local generous = {
			Map = function(): (string, string)
				return "first", "second"
			end,
		}

		For.new():Bind(outer):Bind(generous):Yield(identity)

		expect(results[1].n).toBe(1)
		expect(results[1][1]).toBe("first")
	end)

	it("should hand everything that f returns to Map", function()
		local function returned(f: (...any) -> ...any): number
			local results = {}
			For.new():Bind(holding(results, 1)):Yield(f)

			return results[1].n
		end

		expect(returned(nothing)).toBe(0)
		expect(returned(function(value: number)
			return value
		end)).toBe(1)
		expect(returned(function(value: number)
			return value, value, value
		end)).toBe(3)
	end)

	it("should hand everything that f returns to Map after a definition and after a generator", function()
		local function triple(...: any): (number, number, number)
			return select("#", ...), 2, 3
		end

		local afterDefinition = {}
		For.new():Bind(holding(afterDefinition, 1)):Let(nothing):Yield(triple)

		local afterGenerator = {}
		For.new():Bind(holding({}, 1)):Bind(holding(afterGenerator, 2)):Yield(triple)

		expect(afterDefinition[2].n).toBe(3)
		expect(afterDefinition[2][1]).toBe(2)
		expect(afterGenerator[1].n).toBe(3)
		expect(afterGenerator[1][1]).toBe(2)
	end)

	it("should let a key and value monad build its entries from what f returns", function()
		local result = For.new():Bind(entries({ { "a", 1 }, { "b", 2 } })):Yield(function(key: string, value: number)
			return string.upper(key), value * 2
		end)

		expect(result._entries).toEqual({ { "A", 2 }, { "B", 4 } } :: { { any } })
	end)

	it("should error in the Map of a HashMap when f returns one value", function()
		local prices = HashMap.of("sword", 30, "shield", 20)

		expect(function()
			For.new():Bind(prices):Yield(function(_name: string, price: number)
				return price * 2
			end)
		end).toThrow("[HashMap.Map] - nil cannot be a value")
		expect(function()
			For.new():Bind(List.of(1)):Bind(prices):Yield(function(_x: number, _name: string, price: number)
				return price
			end)
		end).toThrow("[HashMap.Map] - nil cannot be a value")
	end)

	it("should yield one value per entry of a HashMap converted to a List", function()
		local prices = HashMap.of("sword", 30, "shield", 20)

		local values = For.new():Bind(List.from(prices:Values())):Yield(function(price: number)
			return price * 2
		end)
		local labels = For.new():Bind(prices:To(List)):Yield(function(entry: any)
			local name, price = entry:Unpack()
			return name .. price
		end)

		expect(values:ToArray()).toEqual({ 60, 40 })
		expect(labels:ToArray()).toEqual({ "sword30", "shield20" })
	end)

	it("should not take the plain array of the keys of a HashMap as a generator", function()
		local keys = HashMap.of("sword", 30):Keys()

		expect(function()
			For.new():Bind(keys):Yield(identity)
		end).toThrow("[For] - a plain table does not support Map (wrap an array with List.from)")
	end)

	it("should not call f when a generator is empty", function()
		local calls = 0
		local function count(...: any): ...any
			calls += 1
			return ...
		end

		expect(For.new():Bind(Option.none()):Yield(count):IsEmpty()).toBe(true)
		expect(For.new():Bind(Option.some(1)):Bind(Option.none()):Yield(count):IsEmpty()).toBe(true)
		expect(For.new():Bind(Option.none()):Bind(Option.some(1)):Yield(count):IsEmpty()).toBe(true)
		expect(#For.new():Bind(many({}, "xs", {})):Bind(many({}, "ys", { 1 })):Yield(count)._values).toBe(0)
		expect(calls).toBe(0)
	end)

	it("should read the generators again every time it is run", function()
		local evaluations = 0
		local comprehension = For.new():Bind(function()
			evaluations += 1
			return Option.some(evaluations)
		end)

		expect(comprehension:Yield(identity) == Option.some(1)).toBe(true)
		expect(comprehension:Yield(identity) == Option.some(2)).toBe(true)
		expect(evaluations).toBe(2)
	end)

	it("should run again from inside one of its own functions", function()
		local comprehension = For.new():Bind(many({}, "xs", { 1, 2 })):Bind(many({}, "ys", { 10, 20 })):Let(add)

		local result = comprehension:Yield(function(x: number, y: number, sum: number)
			local inner = comprehension:Yield(function(_x: number, _y: number, innerSum: number)
				return innerSum
			end)

			return string.format("%d + %d = %d of %s", x, y, sum, table.concat(inner._values, " "))
		end)

		expect(result._values).toEqual({
			"1 + 10 = 11 of 11 21 12 22",
			"1 + 20 = 21 of 11 21 12 22",
			"2 + 10 = 12 of 11 21 12 22",
			"2 + 20 = 22 of 11 21 12 22",
		})
	end)

	it("should let a lazy monad call the functions when its result is read", function()
		local function later(compute: () -> any): any
			local monad = {}

			function monad.Read(): any
				return compute()
			end

			function monad.Map(_self: any, f: (...any) -> ...any): any
				return later(function()
					return (f(compute()))
				end)
			end

			function monad.FlatMap(_self: any, f: (...any) -> ...any): any
				return later(function()
					return f(compute()).Read()
				end)
			end

			function monad.WithFilter(_self: any, predicate: (...any) -> ...any): any
				return later(function()
					local value = compute()
					assert(predicate(value) == true, "the guard failed")

					return value
				end)
			end

			return monad
		end

		local calls = {}
		local result = For.new()
			:Bind(later(function()
				table.insert(calls, "first")
				return 2
			end))
			:Bind(function(x: number)
				table.insert(calls, "second")
				return later(function()
					table.insert(calls, "second value")
					return x * 10
				end)
			end)
			:If(function(x: number, y: number)
				table.insert(calls, "guard")
				return x < y
			end)
			:Let(function(x: number, y: number)
				table.insert(calls, "definition")
				return x + y
			end)
			:Yield(function(x: number, y: number, sum: number)
				table.insert(calls, "yield")
				return string.format("%d %d %d", x, y, sum)
			end)

		expect(calls).toEqual({})
		expect(result.Read()).toBe("2 20 22")
		expect(calls).toEqual({ "first", "second", "second value", "guard", "definition", "yield" })
		expect(result.Read()).toBe("2 20 22")
		expect(#calls).toBe(12)
	end)

	it("should not read a Lazy before its result is read", function()
		local reads = 0
		local function reading(value: number): Lazy.Lazy<number>
			return Lazy.new(function()
				reads += 1
				return value
			end)
		end

		local sum = For.new()
			:Bind(reading(2))
			:Bind(function(a: number)
				return reading(a * 10)
			end)
			:Let(add)
			:Yield(function(a: number, b: number, c: number)
				return a + b + c
			end)

		expect(reads).toBe(0)
		expect(sum:IsEvaluated()).toBe(false)
		expect(sum:Get()).toBe(44)
		expect(reads).toBe(2)
	end)

	it("should run the right side of an Either and stop at the first Left", function()
		local function half(value: number): Either.Either<string, number>
			if value % 2 == 0 then
				return Either.right(value / 2)
			end

			return Either.left(string.format("%d is odd", value))
		end

		local function quarter(value: number): any
			return For.new()
				:Bind(half(value))
				:Bind(half)
				:Let(add)
				:Yield(function(first: number, second: number, sum: number)
					return string.format("%d %d %d", first, second, sum)
				end)
		end

		expect(quarter(8) == Either.right("4 2 6")).toBe(true)
		expect(quarter(6) == Either.left("3 is odd")).toBe(true)
		expect(quarter(5) == Either.left("5 is odd")).toBe(true)
	end)

	it("should leave what its functions raise to the monad that calls them", function()
		local function fail(): any
			error("failed", 0)
		end

		local comprehension = For.new():Bind(Try.success(1))

		expect(comprehension:If(fail):Yield(identity) == Try.failure("failed")).toBe(true)
		expect(comprehension:Let(fail):Yield(identity) == Try.failure("failed")).toBe(true)
		expect(comprehension:Bind(fail):Yield(identity) == Try.failure("failed")).toBe(true)
		expect(comprehension:Yield(fail) == Try.failure("failed")).toBe(true)
		expect(function()
			For.new():Bind(fail):Yield(identity)
		end).toThrow("failed")
		expect(function()
			comprehension:ForEach(fail)
		end).toThrow("failed")
	end)

	it("should run again after one of its functions raised an error", function()
		local failing = true
		local comprehension = For.new()
			:Bind(many({}, "xs", { 1, 2, 3 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Bind(function(x: number)
				if failing and x == 2 then
					error("failed half way")
				end

				return many({}, "ys", { x })
			end)

		local function sum(x: number, tens: number, y: number): number
			return x + tens + y
		end

		expect(function()
			comprehension:Yield(sum)
		end).toThrow("failed half way")

		failing = false

		expect(comprehension:Yield(sum)._values).toEqual({ 12, 24, 36 })
	end)

	it("should let its functions yield", function()
		local thread = coroutine.create(function(): any
			return For.new()
				:Bind(function()
					return Option.some(coroutine.yield("first generator"))
				end)
				:If(function()
					return coroutine.yield("guard")
				end)
				:Let(function()
					return coroutine.yield("definition")
				end)
				:Bind(function()
					return Option.some(coroutine.yield("second generator"))
				end)
				:Yield(function(a: number, b: number, c: number)
					return a + b + c + coroutine.yield("yield")
				end)
		end)

		local function resume(value: any): any
			local ok, result = coroutine.resume(thread, value)
			assert(ok, result)

			return result
		end

		local steps = { resume(nil), resume(1), resume(true), resume(10), resume(100) }
		local result = resume(1000)

		expect(steps).toEqual({ "first generator", "guard", "definition", "second generator", "yield" })
		expect(result == Option.some(1111)).toBe(true)
		expect(coroutine.status(thread)).toBe("dead")
	end)

	it("should give the same result as the calls it stands for", function()
		local option = Option.some(3)
		local function increment(value: number)
			return Option.some(value + 1)
		end

		local comprehension = For.new()
			:Bind(option)
			:Bind(increment)
			:If(function(a: number, b: number)
				return a < b
			end)
			:Yield(add)
		local byHand = option:FlatMap(function(a: number)
			return increment(a)
				:WithFilter(function(b: number)
					return a < b
				end)
				:Map(function(b: number)
					return a + b
				end)
		end)

		expect(comprehension == byHand).toBe(true)
		expect(comprehension == Option.some(7)).toBe(true)
	end)

	it("should return an equal monad when it yields the value of one generator", function()
		local option = Option.some(3)

		expect(For.new():Bind(option):Yield(identity) == option).toBe(true)
		expect(For.new():Bind(Option.none()):Yield(identity) == Option.none()).toBe(true)
	end)

	it("should give the same result when a comprehension is the generator of another", function()
		local option = Option.some(3)
		local function increment(value: number)
			return Option.some(value + 1)
		end
		local function tenfold(value: number)
			return Option.some(value * 10)
		end

		local flat = For.new()
			:Bind(option)
			:Bind(increment)
			:Bind(function(_x: number, y: number)
				return tenfold(y)
			end)
			:Yield(function(_x: number, _y: number, z: number)
				return z
			end)
		local nested = For.new()
			:Bind(For.new():Bind(option):Bind(increment):Yield(function(_x: number, y: number)
				return y
			end))
			:Bind(tenfold)
			:Yield(function(_y: number, z: number)
				return z
			end)

		expect(flat == Option.some(40)).toBe(true)
		expect(nested == flat).toBe(true)
	end)

	it("should run four generators deep", function()
		local result = For.new()
			:Bind(many({}, "as", { 1, 2 }))
			:Bind(many({}, "bs", { 10, 20 }))
			:Bind(many({}, "cs", { 100 }))
			:Bind(many({}, "ds", { 1000, 2000 }))
			:Yield(function(a: number, b: number, c: number, d: number)
				return a + b + c + d
			end)

		expect(result._values).toEqual({ 1111, 2111, 1121, 2121, 1112, 2112, 1122, 2122 })
	end)

	it("should run over 30,000 values", function()
		local result = For.new()
			:Bind(many({}, "xs", sequence(30000)))
			:Let(function(x: number)
				return x * 2
			end)
			:If(function(_x: number, double: number)
				return double % 3 == 0
			end)
			:Yield(add)

		expect(#result._values).toBe(10000)
		expect(result._values[1]).toBe(9)
		expect(result._values[10000]).toBe(90000)
	end)

	it("should error without a generator", function()
		expect(function()
			For.new():Yield(identity)
		end).toThrow("[For.Yield] - a comprehension needs at least one generator")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			For.new():Bind(Option.some(1)):Yield(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():Bind(Option.some(1)):Yield(nil :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():Yield(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should leave the comprehension unchanged", function()
		local comprehension = For.new():Bind(Option.some(1)):Let(function()
			return 2
		end)
		comprehension:Yield(add)

		expect(tostring(comprehension)).toBe("For(Bind, Let)")
		expect(comprehension:Yield(add) == Option.some(3)).toBe(true)
	end)
end)

describe("For:ForEach(f)", function()
	it("should call f for every combination of values, in order", function()
		local seen = {}
		For.new()
			:Bind(many({}, "xs", { 1, 2 }))
			:Bind(many({}, "ys", { "a", "b" }))
			:ForEach(function(x: number, y: string)
				table.insert(seen, tostring(x) .. y)
			end)

		expect(seen).toEqual({ "1a", "1b", "2a", "2b" })
	end)

	it("should call f with every binding, in the order of the steps", function()
		local received: { any } = {}
		For.new()
			:Bind(Option.some("a"))
			:Bind(function(...: any)
				table.insert(received, { ... })
				return Option.some("b")
			end)
			:Let(function()
				return "c"
			end)
			:Bind(Option.some("d"))
			:ForEach(function(...: any)
				table.insert(received, { ... })
			end)

		expect(received).toEqual({ { "a" }, { "a", "b", "c", "d" } })
	end)

	it("should call f with the bindings of any number of generators", function()
		for count = 1, 10 do
			local received: { any } = {}
			local function record(...: any)
				table.insert(received, { ... })
			end

			counting(count):ForEach(record)
			counting(count)
				:Let(function()
					return count + 1
				end)
				:ForEach(record)

			expect(received).toEqual({ sequence(count), sequence(count + 1) })
		end
	end)

	it("should run the guards and definitions", function()
		local seen = {}
		For.new()
			:Bind(many({}, "xs", { 1, 2, 3, 4 }))
			:If(isEven)
			:Let(function(x: number)
				return x * 10
			end)
			:ForEach(function(x: number, tens: number)
				table.insert(seen, x + tens)
			end)

		expect(seen).toEqual({ 22, 44 })
	end)

	it("should call f with the key and the value of a monad that passes on both", function()
		local seen = {}
		For.new()
			:Bind(entries({ { "a", 1 }, { "b", 2 } }))
			:Let(function(_key: string, value: number)
				return value * 10
			end)
			:ForEach(function(key: string, value: number, tens: number)
				table.insert(seen, string.format("%s %d %d", key, value, tens))
			end)

		expect(seen).toEqual({ "a 1 10", "b 2 20" })
	end)

	it("should return what the ForEach of the first generator returns", function()
		local log = {}
		local results =
			table.pack(For.new():Bind(many(log, "xs", { 1, 2 })):Bind(many(log, "ys", { 3 })):ForEach(nothing))

		expect(results.n).toBe(2)
		expect(results[1]).toBe("xs.foreach")
		expect(results[2]).toBe(2)
	end)

	it("should return nothing when the ForEach of the first generator returns nothing", function()
		expect(select("#", For.new():Bind(Option.some(1)):ForEach(nothing))).toBe(0)
		expect(select("#", For.new():Bind(Option.none()):ForEach(nothing))).toBe(0)
	end)

	it("should hand everything that f returns to the ForEach of the last generator", function()
		local function triple(...: any): (number, number, number)
			return select("#", ...), 2, 3
		end

		local alone = {}
		For.new():Bind(holding(alone, 1)):ForEach(triple)

		local afterDefinition = {}
		For.new():Bind(holding(afterDefinition, 1)):Let(nothing):ForEach(triple)

		local afterGenerator = {}
		For.new():Bind(holding({}, 1)):Bind(holding(afterGenerator, 2)):ForEach(triple)

		local silent = {}
		For.new():Bind(holding(silent, 1)):ForEach(nothing)

		expect(alone[1].n).toBe(3)
		expect(alone[1][1]).toBe(1)
		expect(afterDefinition[2].n).toBe(3)
		expect(afterDefinition[2][1]).toBe(2)
		expect(afterGenerator[1].n).toBe(3)
		expect(afterGenerator[1][1]).toBe(2)
		expect(silent[1].n).toBe(0)
	end)

	it("should hand what the ForEach of a generator returns to the ForEach of the generator before it", function()
		local received: { any } = {}
		local function returning(name: string): any
			return {
				ForEach = function(_self: any, f: (...any) -> ...any): (string, string)
					table.insert(received, { name, f(name) })

					return name .. " done", "extra"
				end,
			}
		end

		local results = table.pack(
			For.new()
				:Bind(returning("first"))
				:Bind(returning("second"))
				:Bind(returning("third"))
				:ForEach(function(...: any)
					return select("#", ...)
				end)
		)

		expect(received).toEqual({
			{ "third", 3 },
			{ "second", "third done", "extra" },
			{ "first", "second done", "extra" },
		} :: { { any } })
		expect(results.n).toBe(2)
		expect(results[1]).toBe("first done")
		expect(results[2]).toBe("extra")
	end)

	it("should not call f when a generator is empty", function()
		local calls = 0
		local function count()
			calls += 1
		end

		For.new():Bind(Option.none()):ForEach(count)
		For.new():Bind(Option.some(1)):Bind(Option.none()):ForEach(count)
		For.new():Bind(Option.none()):Bind(Option.some(1)):ForEach(count)

		expect(calls).toBe(0)
	end)

	it("should not read a later generator when an earlier one is empty", function()
		local evaluations = 0
		For.new()
			:Bind(Option.none())
			:Bind(function()
				evaluations += 1
				return Option.some(1)
			end)
			:ForEach(nothing)

		expect(evaluations).toBe(0)
	end)

	it("should read the generators again every time it is run", function()
		local seen = {}
		local evaluations = 0
		local comprehension = For.new():Bind(function()
			evaluations += 1
			return Option.some(evaluations)
		end)

		local function see(value: number)
			table.insert(seen, value)
		end
		comprehension:ForEach(see)
		comprehension:ForEach(see)

		expect(seen).toEqual({ 1, 2 })
	end)

	it("should error without a generator", function()
		expect(function()
			For.new():ForEach(nothing)
		end).toThrow("[For.ForEach] - a comprehension needs at least one generator")
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			For.new():Bind(Option.some(1)):ForEach(5 :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():Bind(Option.some(1)):ForEach(nil :: any)
		end).toThrow("Bad f")
		expect(function()
			For.new():ForEach(5 :: any)
		end).toThrow("Bad f")
	end)

	it("should error when a monad does not support ForEach", function()
		local mapped = named("Mapped", {
			Map = nothing,
			FlatMap = nothing,
		})

		expect(function()
			For.new():Bind(mapped):ForEach(nothing)
		end).toThrow("[For] - Mapped does not support ForEach")
		expect(function()
			For.new():Bind(Option.some(1)):Bind(mapped):ForEach(nothing)
		end).toThrow("[For] - Mapped does not support ForEach")
	end)
end)

describe("translating a comprehension", function()
	it("should run for (x <- xs) yield e as xs.map", function()
		local log = {}
		local result = For.new():Bind(many(log, "xs", { 1, 2, 3 })):Yield(function(x: number)
			return x * 2
		end)

		expect(result._values).toEqual({ 2, 4, 6 })
		expect(log).toEqual({ "xs.map" })
	end)

	it("should run for (x <- xs; y <- ys) yield e as xs.flatMap around ys.map", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Bind(many(log, "ys", { 10, 20 }))
			:Yield(function(x: number, y: number)
				return x * y
			end)

		expect(result._values).toEqual({ 10, 20, 20, 40 })
		expect(log).toEqual({ "xs.flatMap", "ys.map", "ys.map" })
	end)

	it("should run three generators as two flatMaps around a map", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Bind(many(log, "ys", { 10 }))
			:Bind(many(log, "zs", { 100, 200 }))
			:Yield(function(x: number, y: number, z: number)
				return x + y + z
			end)

		expect(result._values).toEqual({ 111, 211, 112, 212 })
		expect(log).toEqual({ "xs.flatMap", "ys.flatMap", "zs.map", "ys.flatMap", "zs.map" })
	end)

	it("should read a generator inside the flatMap of the one before it", function()
		local log = {}
		For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Bind(function(x: number)
				table.insert(log, "read ys")
				return many(log, "ys", { x })
			end)
			:Yield(add)

		expect(log).toEqual({ "xs.flatMap", "read ys", "ys.map", "read ys", "ys.map" })
	end)

	it("should run a guard as withFilter on its generator", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2, 3 }))
			:If(function(x: number)
				return x % 2 == 1
			end)
			:Yield(identity)

		expect(result._values).toEqual({ 1, 3 })
		expect(log).toEqual({ "xs.withFilter", "xs.withFilter.map" })
	end)

	it("should run guards that follow each other as a chain of withFilter", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2, 3, 4, 5, 6 }))
			:If(isEven)
			:If(function(x: number)
				return x > 2
			end)
			:Yield(identity)

		expect(result._values).toEqual({ 4, 6 })
		expect(log).toEqual({ "xs.withFilter", "xs.withFilter.withFilter", "xs.withFilter.withFilter.map" })
	end)

	it("should run a guard on the first generator before the flatMap", function()
		local log = {}
		local result =
			For.new():Bind(many(log, "xs", { 1, 2, 3, 4 })):If(isEven):Bind(many(log, "ys", { 10 })):Yield(add)

		expect(result._values).toEqual({ 12, 14 })
		expect(log).toEqual({ "xs.withFilter", "xs.withFilter.flatMap", "ys.map", "ys.map" })
	end)

	it("should run a definition as a map before the map of the yield", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2, 3 }))
			:Let(function(x: number)
				return x * 2
			end)
			:Yield(add)

		expect(result._values).toEqual({ 3, 6, 9 })
		expect(log).toEqual({ "xs.map", "xs.map.map" })
	end)

	it("should run definitions that follow each other as one map", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Let(function(_x: number, tens: number)
				return tens * 10
			end)
			:Let(function(x: number, tens: number, hundreds: number)
				return x + tens + hundreds
			end)
			:Yield(function(_x: number, _tens: number, _hundreds: number, sum: number)
				return sum
			end)

		expect(result._values).toEqual({ 111, 222 })
		expect(log).toEqual({ "xs.map", "xs.map.map" })
	end)

	it("should start another map for a definition that follows a guard", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2, 3 }))
			:Let(function(x: number)
				return x * 10
			end)
			:If(function(_x: number, tens: number)
				return tens > 10
			end)
			:Let(function(x: number, tens: number)
				return x + tens
			end)
			:Yield(function(_x: number, _tens: number, sum: number)
				return sum
			end)

		expect(result._values).toEqual({ 22, 33 })
		expect(log).toEqual({ "xs.map", "xs.map.withFilter", "xs.map.withFilter.map", "xs.map.withFilter.map.map" })
	end)

	it("should run a definition before the flatMap of its generator", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Bind(many(log, "ys", { 5 }))
			:Yield(function(_x: number, tens: number, y: number)
				return tens + y
			end)

		expect(result._values).toEqual({ 15, 25 })
		expect(log).toEqual({ "xs.map", "xs.map.flatMap", "ys.map", "ys.map" })
	end)

	it("should run for { x <- xs; y <- ys if x < y; sum = x + y } yield sum as Scala does", function()
		local log = {}
		local result = For.new()
			:Bind(many(log, "xs", { 1, 2, 3 }))
			:Bind(many(log, "ys", { 2, 3 }))
			:If(function(x: number, y: number)
				return x < y
			end)
			:Let(add)
			:Yield(function(_x: number, _y: number, sum: number)
				return sum
			end)

		expect(result._values).toEqual({ 3, 4, 5 })
		expect(log).toEqual({
			"xs.flatMap",
			"ys.withFilter",
			"ys.withFilter.map",
			"ys.withFilter.map.map",
			"ys.withFilter",
			"ys.withFilter.map",
			"ys.withFilter.map.map",
			"ys.withFilter",
			"ys.withFilter.map",
			"ys.withFilter.map.map",
		})
	end)

	it("should run for (x <- xs) e as xs.foreach", function()
		local log = {}
		For.new():Bind(many(log, "xs", { 1, 2, 3 })):ForEach(nothing)

		expect(log).toEqual({ "xs.foreach" })
	end)

	it("should run for (x <- xs; y <- ys) e as xs.foreach around ys.foreach", function()
		local log = {}
		For.new():Bind(many(log, "xs", { 1, 2 })):Bind(many(log, "ys", { 10, 20 })):ForEach(nothing)

		expect(log).toEqual({ "xs.foreach", "ys.foreach", "ys.foreach" })
	end)

	it("should run guards and definitions before a foreach as before a map", function()
		local log = {}
		For.new()
			:Bind(many(log, "xs", { 1, 2, 3 }))
			:If(isEven)
			:Let(function(x: number)
				return x * 10
			end)
			:ForEach(nothing)

		expect(log).toEqual({ "xs.withFilter", "xs.withFilter.map", "xs.withFilter.map.foreach" })
	end)

	it("should run a definition before the foreach of its generator", function()
		local log = {}
		For.new()
			:Bind(many(log, "xs", { 1, 2 }))
			:Let(function(x: number)
				return x * 10
			end)
			:Bind(many(log, "ys", { 5 }))
			:ForEach(nothing)

		expect(log).toEqual({ "xs.map", "xs.map.foreach", "ys.foreach", "ys.foreach" })
	end)
end)

describe("tostring(comprehension)", function()
	it("should list the steps in order", function()
		local comprehension = For.new()
			:Bind(Option.some(1))
			:If(always)
			:Let(nothing)
			:Let(nothing)
			:If(always)
			:Let(nothing)
			:Bind(Option.some(2))

		expect(tostring(For.new())).toBe("For()")
		expect(tostring(For.new():Bind(Option.some(1)))).toBe("For(Bind)")
		expect(tostring(comprehension)).toBe("For(Bind, If, Let, Let, If, Let, Bind)")
	end)
end)
