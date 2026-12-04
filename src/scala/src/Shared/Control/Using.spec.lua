--!strict
--[[
	@class Using.spec.lua
]]

local require = require(script.Parent.loader).load(script)

local Jest = require("Jest")
local Try = require("Try")
local Using = require("Using")

local describe = Jest.Globals.describe
local expect = Jest.Globals.expect
local it = Jest.Globals.it

local function newResource(log: { string }, name: string)
	return {
		Name = name,
		Destroy = function(_self: any)
			table.insert(log, "release " .. name)
		end,
	}
end

local function errorOf(attempt: any): any
	return attempt:Failed():Get()
end

local function contains(text: any, fragment: string): boolean
	return type(text) == "string" and string.find(text, fragment, 1, true) ~= nil
end

describe("Using.resource(resource, f, release)", function()
	it("should pass the resource to f and return its result", function()
		local resource = newResource({}, "a")
		local received
		local result = Using.resource(resource, function(given)
			received = given
			return 5
		end)

		expect(result).toBe(5)
		expect(rawequal(received, resource)).toBe(true)
	end)

	it("should return only the first result of f", function()
		local count = select(
			"#",
			Using.resource(newResource({}, "a"), function()
				return 1, 2, 3
			end)
		)

		expect(count).toBe(1)
	end)

	it("should return nil when f returns nothing", function()
		local result = Using.resource(newResource({}, "a"), function() end)

		expect(result).toBeNil()
	end)

	it("should return exactly one value when f returns nothing", function()
		expect(select("#", Using.resource(newResource({}, "a"), function() end))).toBe(1)
	end)

	it("should return a result that is false", function()
		local result = Using.resource(newResource({}, "a"), function()
			return false
		end)

		expect(result).toBe(false)
	end)

	it("should pass only the resource to f", function()
		local arguments = -1
		Using.resource(newResource({}, "a"), function(...: any)
			arguments = select("#", ...)
		end)

		expect(arguments).toBe(1)
	end)

	it("should release the resource once, after f has returned", function()
		local log = {}
		Using.resource(newResource(log, "a"), function()
			table.insert(log, "use")
		end)

		expect(log).toEqual({ "use", "release a" })
	end)

	it("should call a resource that is a function", function()
		local calls = 0
		local arguments = -1
		Using.resource(function(...: any)
			calls += 1
			arguments = select("#", ...)
		end, function()
			expect(calls).toBe(0)
		end)

		expect(calls).toBe(1)
		expect(arguments).toBe(0)
	end)

	it("should destroy a resource that is a table with a Destroy method", function()
		local destroyed
		local resource = {}
		function resource.Destroy(self: any)
			destroyed = self
		end

		Using.resource(resource, function() end)

		expect(rawequal(destroyed, resource)).toBe(true)
	end)

	it("should destroy a resource whose class has a Destroy method", function()
		local destroyed
		local Class = {}
		Class.__index = Class

		function Class.Destroy(self: any)
			destroyed = self
		end

		local resource = setmetatable({}, Class)
		Using.resource(resource, function() end)

		expect(rawequal(destroyed, resource)).toBe(true)
	end)

	it("should destroy a resource that is an instance", function()
		local parent = Instance.new("Folder")
		local child = Instance.new("Folder")
		child.Parent = parent

		local parentDuringUse = Using.resource(child, function(instance)
			return instance.Parent
		end)

		expect(parentDuringUse == parent).toBe(true)
		expect(child.Parent).toBeNil()

		parent:Destroy()
	end)

	it("should cancel a resource that is a thread", function()
		local thread = coroutine.create(function()
			coroutine.yield()
		end)

		local statusDuringUse = Using.resource(thread, function(given)
			return coroutine.status(given)
		end)

		expect(statusDuringUse).toBe("suspended")
		expect(coroutine.status(thread)).toBe("dead")
	end)

	it("should call release in place of the default when it is given", function()
		local log = {}
		local resource = newResource(log, "a")
		local received
		Using.resource(resource, function()
			table.insert(log, "use")
		end, function(given)
			received = given
			table.insert(log, "custom release")
		end)

		expect(log).toEqual({ "use", "custom release" })
		expect(rawequal(received, resource)).toBe(true)
	end)

	it("should pass only the resource to release", function()
		local arguments = -1
		Using.resource(newResource({}, "a"), function() end, function(...: any)
			arguments = select("#", ...)
		end)

		expect(arguments).toBe(1)
	end)

	it("should accept any resource but nil when release is given", function()
		local released: { any } = {}
		local expected: { any } = { 5, "text", false }
		local function release(resource: any)
			table.insert(released, resource)
		end

		Using.resource(5, function() end, release)
		Using.resource("text", function() end, release)
		Using.resource(false, function() end, release)

		expect(released).toEqual(expected)
	end)

	it("should keep the resource until an f that yields has finished", function()
		local log = {}
		local thread = coroutine.create(function()
			return Using.resource(newResource(log, "a"), function()
				table.insert(log, "before")
				coroutine.yield()
				table.insert(log, "after")
				return "done"
			end)
		end)

		coroutine.resume(thread)
		expect(log).toEqual({ "before" })

		local ok, result = coroutine.resume(thread)
		expect(ok).toBe(true)
		expect(result).toBe("done")
		expect(log).toEqual({ "before", "after", "release a" })
	end)

	it("should release the resource and throw the error again when f throws", function()
		local log = {}
		local ok, err = pcall(function()
			return Using.resource(newResource(log, "a"), function()
				table.insert(log, "use")
				error("boom", 0)
			end)
		end)

		expect(ok).toBe(false)
		expect(err).toBe("boom")
		expect(log).toEqual({ "use", "release a" })
	end)

	it("should throw the error of f again without adding to it", function()
		local thrown = {}
		local function throwText(): string
			error("boom")
		end
		local _, direct = pcall(throwText)

		local textOk, textError = pcall(function()
			return Using.resource(newResource({}, "a"), throwText)
		end)
		local tableOk, tableError = pcall(function()
			return Using.resource(newResource({}, "a"), function()
				error(thrown)
			end)
		end)

		expect(textOk).toBe(false)
		expect(textError).toBe(direct)
		expect(tableOk).toBe(false)
		expect(rawequal(tableError, thrown)).toBe(true)
	end)

	it("should throw an error of f that is nil or false again", function()
		local log = {}
		local nilOk, nilError = pcall(function()
			return Using.resource(newResource(log, "a"), function()
				error(nil)
			end)
		end)
		local falseOk, falseError = pcall(function()
			return Using.resource(newResource(log, "b"), function()
				error(false)
			end)
		end)

		expect(nilOk).toBe(false)
		expect(nilError).toBeNil()
		expect(falseOk).toBe(false)
		expect(falseError).toBe(false)
		expect(log).toEqual({ "release a", "release b" })
	end)

	it("should drop an error thrown while releasing when f threw", function()
		local released = 0
		local ok, err = pcall(function()
			return Using.resource(5, function()
				error("from f", 0)
			end, function()
				released += 1
				error("from release", 0)
			end)
		end)

		expect(ok).toBe(false)
		expect(err).toBe("from f")
		expect(released).toBe(1)
	end)

	it("should drop an error thrown while releasing when f threw nil", function()
		local ok, err = pcall(function()
			return Using.resource(5, function()
				error(nil)
			end, function()
				error("from release", 0)
			end)
		end)

		expect(ok).toBe(false)
		expect(err).toBeNil()
	end)

	it("should throw an error thrown while releasing when f returned", function()
		expect(function()
			Using.resource(5, function()
				return 1
			end, function()
				error("from release")
			end)
		end).toThrow("from release")
	end)

	it("should throw exactly what releasing threw, after releasing once", function()
		local thrown = {}
		local released = 0
		local ok, err = pcall(function()
			return Using.resource(5, function()
				return 1
			end, function()
				released += 1
				error(thrown)
			end)
		end)

		expect(ok).toBe(false)
		expect(rawequal(err, thrown)).toBe(true)
		expect(released).toBe(1)
	end)

	it("should reject a resource that cannot be released without calling f", function()
		local calls = 0
		local function f()
			calls += 1
		end

		expect(function()
			Using.resource(5 :: any, f)
		end).toThrow("Bad resource")
		expect(function()
			Using.resource("text" :: any, f)
		end).toThrow("Bad resource")
		expect(function()
			Using.resource({} :: any, f)
		end).toThrow("Bad resource")
		expect(function()
			Using.resource(nil :: any, f)
		end).toThrow("Bad resource")
		expect(calls).toBe(0)
	end)

	it("should reject nil as a resource even when release is given", function()
		local calls = 0
		local function count()
			calls += 1
		end

		expect(function()
			Using.resource(nil :: any, count, count)
		end).toThrow("Bad resource")
		expect(calls).toBe(0)
	end)

	it("should reject an f that is not a function before touching the resource", function()
		local released = 0

		expect(function()
			Using.resource(function()
				released += 1
			end, 5 :: any)
		end).toThrow("Bad f")
		expect(released).toBe(0)
	end)

	it("should reject a release that is not a function without calling f", function()
		local calls = 0

		expect(function()
			Using.resource(newResource({}, "a"), function()
				calls += 1
			end, 5 :: any)
		end).toThrow("Bad release")
		expect(calls).toBe(0)
	end)
end)

describe("Using.of(open, f, release)", function()
	it("should return a Success of the first result of f", function()
		local result = Using.of(function()
			return newResource({}, "a")
		end, function()
			return 5, 6
		end)

		expect(Try.isTry(result)).toBe(true)
		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBe(5)
	end)

	it("should return a Success of nil when f returns nothing", function()
		local result = Using.of(function()
			return newResource({}, "a")
		end, function() end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should return exactly one value, whatever f returns", function()
		local function open()
			return newResource({}, "a")
		end

		expect(select(
			"#",
			Using.of(open, function()
				return 5, 6
			end)
		)).toBe(1)
		expect(select("#", Using.of(open, function() end))).toBe(1)
		expect(select(
			"#",
			Using.of(open, function()
				return 5, 6
			end):Get()
		)).toBe(1)
	end)

	it("should open, use and release in that order, once each", function()
		local log = {}
		Using.of(function()
			table.insert(log, "open")
			return newResource(log, "a")
		end, function()
			table.insert(log, "use")
		end)

		expect(log).toEqual({ "open", "use", "release a" })
	end)

	it("should pass the first value that open returns to f", function()
		local resource = newResource({}, "a")
		local received
		local arguments = 0
		Using.of(function()
			return resource, "extra"
		end, function(...: any)
			arguments = select("#", ...)
			received = ...
		end)

		expect(rawequal(received, resource)).toBe(true)
		expect(arguments).toBe(1)
	end)

	it("should return a Failure of what open threw without calling f", function()
		local calls = 0
		local result = Using.of(function()
			error("no resource", 0)
		end, function()
			calls += 1
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("no resource")
		expect(calls).toBe(0)
	end)

	it("should not call release when open throws", function()
		local released = 0
		local result = Using.of(function()
			error("no resource", 0)
		end, function() end, function()
			released += 1
		end)

		expect(result:IsFailure()).toBe(true)
		expect(released).toBe(0)
	end)

	it("should release the resource and return a Failure of what f threw", function()
		local log = {}
		local result = Using.of(function()
			return newResource(log, "a")
		end, function()
			error("boom", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("boom")
		expect(log).toEqual({ "release a" })
	end)

	it("should return a Failure of what releasing threw", function()
		local result = Using.of(function()
			return 5
		end, function()
			return "used"
		end, function()
			error("from release", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("from release")
	end)

	it("should keep the error of f when releasing throws as well", function()
		local result = Using.of(function()
			return 5
		end, function()
			error("from f", 0)
		end, function()
			error("from release", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("from f")
	end)

	it("should hold exactly what open, f or releasing threw", function()
		local thrown = {}
		local fromOpen = Using.of(function()
			error(thrown)
		end, function() end)
		local fromF = Using.of(function()
			return newResource({}, "a")
		end, function()
			error(thrown)
		end)
		local fromRelease = Using.of(function()
			return 5
		end, function() end, function()
			error(thrown)
		end)

		expect(rawequal(errorOf(fromOpen), thrown)).toBe(true)
		expect(rawequal(errorOf(fromF), thrown)).toBe(true)
		expect(rawequal(errorOf(fromRelease), thrown)).toBe(true)
	end)

	it("should return a Failure of an error that is nil", function()
		local log = {}
		local result = Using.of(function()
			return newResource(log, "a")
		end, function()
			error(nil)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBeNil()
		expect(log).toEqual({ "release a" })
	end)

	it("should return a Failure when open returns something that cannot be released", function()
		local calls = 0
		local result = Using.of(function()
			return 5
		end, function()
			calls += 1
		end)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "Bad resource")).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should return a Failure when open returns nil, even when release is given", function()
		local calls = 0
		local function count()
			calls += 1
		end
		local result = Using.of(function()
			return nil
		end, count, count)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "Bad resource")).toBe(true)
		expect(calls).toBe(0)
	end)

	it("should call release in place of the default when it is given", function()
		local log = {}
		local resource = newResource(log, "a")
		local received
		local result = Using.of(function()
			return resource
		end, function()
			return "used"
		end, function(given)
			received = given
			table.insert(log, "custom release")
		end)

		expect(result:Get()).toBe("used")
		expect(log).toEqual({ "custom release" })
		expect(rawequal(received, resource)).toBe(true)
	end)

	it("should accept a resource that is false when release is given", function()
		local released: { any } = {}
		local expected: { any } = { false }
		local result = Using.of(function()
			return false
		end, function(resource)
			return resource
		end, function(resource)
			table.insert(released, resource)
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBe(false)
		expect(released).toEqual(expected)
	end)

	it("should reject an open, an f or a release that is not a function without opening", function()
		local opened = 0
		local function open()
			opened += 1
			return newResource({}, "a")
		end

		expect(function()
			Using.of(5 :: any, function() end)
		end).toThrow("Bad open")
		expect(function()
			Using.of(open, 5 :: any)
		end).toThrow("Bad f")
		expect(function()
			Using.of(open, function() end, 5 :: any)
		end).toThrow("Bad release")
		expect(opened).toBe(0)
	end)
end)

describe("Using.manager(f)", function()
	it("should return a Success of the first result of f", function()
		local result = Using.manager(function()
			return 5, 6
		end)

		expect(Try.isTry(result)).toBe(true)
		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBe(5)
	end)

	it("should return a Success of nil when f returns nothing", function()
		local result = Using.manager(function() end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBeNil()
	end)

	it("should return exactly one value, whatever f returns", function()
		expect(select(
			"#",
			Using.manager(function()
				return 5, 6
			end)
		)).toBe(1)
		expect(select("#", Using.manager(function() end))).toBe(1)
		expect(select(
			"#",
			Using.manager(function()
				return 5, 6
			end):Get()
		)).toBe(1)
	end)

	it("should return a Success of a result that is false", function()
		local result = Using.manager(function()
			return false
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBe(false)
	end)

	it("should pass only use to f", function()
		local arguments = -1
		Using.manager(function(...: any)
			arguments = select("#", ...)
		end)

		expect(arguments).toBe(1)
	end)

	it("should hand the resource back from use", function()
		local resource = newResource({}, "a")
		local returned
		Using.manager(function(use)
			returned = use(resource)
		end)

		expect(rawequal(returned, resource)).toBe(true)
	end)

	it("should hand back exactly one value from use", function()
		local count = -1
		Using.manager(function(use)
			count = select("#", use(newResource({}, "a")))
			return nil
		end)

		expect(count).toBe(1)
	end)

	it("should release every resource in reverse order once f has returned", function()
		local log = {}
		Using.manager(function(use)
			use(newResource(log, "a"))
			use(newResource(log, "b"))
			use(newResource(log, "c"))
			table.insert(log, "done")
		end)

		expect(log).toEqual({ "done", "release c", "release b", "release a" })
	end)

	it("should release a resource the way Using.resource does when use is given no release", function()
		local log = {}
		local parent = Instance.new("Folder")
		local child = Instance.new("Folder")
		child.Parent = parent
		local thread = coroutine.create(function()
			coroutine.yield()
		end)

		Using.manager(function(use)
			use(function()
				table.insert(log, "function")
			end)
			use(child)
			use(thread)
		end)

		expect(log).toEqual({ "function" })
		expect(child.Parent).toBeNil()
		expect(coroutine.status(thread)).toBe("dead")

		parent:Destroy()
	end)

	it("should give each release function its own resource", function()
		local released: { any } = {}
		local expected: { any } = { "", 0, false }
		local function release(resource: any)
			table.insert(released, resource)
		end

		local result = Using.manager(function(use)
			local first = use(false, release)
			local second = use(0, release)
			local third = use("", release)

			return first == false and second == 0 and third == ""
		end)

		expect(result:Get()).toBe(true)
		expect(released).toEqual(expected)
	end)

	it("should release every resource and return a Failure of what f threw", function()
		local log = {}
		local result = Using.manager(function(use)
			use(newResource(log, "a"))
			use(newResource(log, "b"))
			error("boom", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("boom")
		expect(log).toEqual({ "release b", "release a" })
	end)

	it("should release every resource even when releasing one of them throws", function()
		local log = {}
		local result = Using.manager(function(use)
			use(newResource(log, "a"))
			use("b", function()
				table.insert(log, "release b")
				error("b failed", 0)
			end)
			use(newResource(log, "c"))
			return 5
		end)

		expect(log).toEqual({ "release c", "release b", "release a" })
		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("b failed")
	end)

	it("should return a Failure of the first error thrown while releasing", function()
		local result = Using.manager(function(use)
			use("a", function()
				error("a failed", 0)
			end)
			use("b", function()
				error("b failed", 0)
			end)
			return 5
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("b failed")
	end)

	it("should keep the error of f when releasing throws as well", function()
		local released = 0
		local result = Using.manager(function(use)
			use("a", function()
				released += 1
				error("a failed", 0)
			end)
			error("boom", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBe("boom")
		expect(released).toBe(1)
	end)

	it("should keep an error of f that is nil when releasing throws as well", function()
		local released = 0
		local result = Using.manager(function(use)
			use("a", function()
				released += 1
				error("a failed", 0)
			end)
			error(nil)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBeNil()
		expect(released).toBe(1)
	end)

	it("should keep the first error thrown while releasing when it is nil", function()
		local result = Using.manager(function(use)
			use("a", function()
				error("a failed", 0)
			end)
			use("b", function()
				error(nil)
			end)
			return 5
		end)

		expect(result:IsFailure()).toBe(true)
		expect(errorOf(result)).toBeNil()
	end)

	it("should hold exactly what f or releasing threw", function()
		local thrown = {}
		local fromF = Using.manager(function()
			error(thrown)
		end)
		local fromRelease = Using.manager(function(use)
			use("a", function()
				error(thrown)
			end)
		end)

		expect(rawequal(errorOf(fromF), thrown)).toBe(true)
		expect(rawequal(errorOf(fromRelease), thrown)).toBe(true)
	end)

	it("should release with the function given to use in place of the default", function()
		local log = {}
		local resource = newResource(log, "a")
		local received
		Using.manager(function(use)
			use(resource, function(given)
				received = given
				table.insert(log, "custom release")
			end)
		end)

		expect(log).toEqual({ "custom release" })
		expect(rawequal(received, resource)).toBe(true)
	end)

	it("should pass only the resource to the function given to use", function()
		local arguments = -1
		Using.manager(function(use)
			use("a", function(...: any)
				arguments = select("#", ...)
			end)
		end)

		expect(arguments).toBe(1)
	end)

	it("should return a Failure when use is given something that cannot be released", function()
		local log = {}
		local reached = false
		local result = Using.manager(function(use)
			use(newResource(log, "a"))
			use(5 :: any)
			reached = true
		end)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "Bad resource")).toBe(true)
		expect(reached).toBe(false)
		expect(log).toEqual({ "release a" })
	end)

	it("should return a Failure when use is given nil, even with a release function", function()
		local released = 0
		local result = Using.manager(function(use)
			use(nil :: any, function()
				released += 1
			end)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "Bad resource")).toBe(true)
		expect(released).toBe(0)
	end)

	it("should return a Failure when use is given a release that is not a function", function()
		local log = {}
		local result = Using.manager(function(use)
			use(newResource(log, "a"), 5 :: any)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "Bad release")).toBe(true)
		expect(log).toEqual({})
	end)

	it("should return a Success when no resource is used", function()
		local result = Using.manager(function(_use)
			return "done"
		end)

		expect(result:IsSuccess()).toBe(true)
		expect(result:Get()).toBe("done")
	end)

	it("should release the resources of a manager inside it first", function()
		local log = {}
		local result = Using.manager(function(use)
			use(newResource(log, "outer"))
			local inner = Using.manager(function(innerUse)
				innerUse(newResource(log, "inner"))
				return 1
			end)
			table.insert(log, "between")

			return inner:Get() + 1
		end)

		expect(result:Get()).toBe(2)
		expect(log).toEqual({ "release inner", "between", "release outer" })
	end)

	it("should keep the resources until an f that yields has finished", function()
		local log = {}
		local thread = coroutine.create(function()
			return Using.manager(function(use)
				use(newResource(log, "a"))
				coroutine.yield()
				use(newResource(log, "b"))
				return "done"
			end)
		end)

		coroutine.resume(thread)
		expect(log).toEqual({})

		local ok, result = coroutine.resume(thread)
		expect(ok).toBe(true)
		expect(Try.isTry(result)).toBe(true)
		expect(result:Get()).toBe("done")
		expect(log).toEqual({ "release b", "release a" })
	end)

	it("should release 100,000 resources", function()
		local released = 0
		local function release(_resource: number)
			released += 1
		end

		local result = Using.manager(function(use)
			for index = 1, 100000 do
				use(index, release)
			end
			return "done"
		end)

		expect(result:Get()).toBe("done")
		expect(released).toBe(100000)
	end)

	it("should throw from use once the manager has finished", function()
		local log = {}
		local captured: any
		Using.manager(function(use)
			captured = use
		end)

		expect(function()
			captured(newResource(log, "late"))
		end).toThrow("[Using.manager] - manager has already been closed")
		expect(log).toEqual({})
	end)

	it("should throw from use once f has thrown", function()
		local log = {}
		local captured: any
		local result = Using.manager(function(use)
			captured = use
			error("boom", 0)
		end)

		expect(result:IsFailure()).toBe(true)
		expect(function()
			captured(newResource(log, "late"))
		end).toThrow("[Using.manager] - manager has already been closed")
		expect(log).toEqual({})
	end)

	it("should reject a resource that cannot be released even once the manager has finished", function()
		local captured: any
		Using.manager(function(use)
			captured = use
		end)

		expect(function()
			captured(nil)
		end).toThrow("Bad resource")
		expect(function()
			captured(5)
		end).toThrow("Bad resource")
	end)

	it("should not let a release register another resource", function()
		local log = {}
		local result = Using.manager(function(use)
			use("a", function()
				use(newResource(log, "late"))
			end)
			return 5
		end)

		expect(result:IsFailure()).toBe(true)
		expect(contains(errorOf(result), "[Using.manager] - manager has already been closed")).toBe(true)
		expect(log).toEqual({})
	end)

	it("should reject an f that is not a function", function()
		expect(function()
			Using.manager(5 :: any)
		end).toThrow("Bad f")
	end)
end)
