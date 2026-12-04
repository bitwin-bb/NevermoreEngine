--!strict
--[=[
	Runs a function that uses a resource and releases the resource afterwards, whether the function
	returned or threw an error. Use it for anything that has to be cleaned up when a piece of work
	ends, such as a temporary instance, a connection or a thread. This is Scala's `Using`, which
	does what `try` and `finally` do in other languages.

	https://www.scala-lang.org/api/current/scala/util/Using$.html

	```lua
	local function measure(template: Model): Vector3
		return Using.resource(template:Clone(), function(clone)
			clone:ScaleTo(2)
			return clone:GetExtentsSize()
		end)
	end

	print(measure(treeTemplate))
	```

	The clone is destroyed when the function returns, and also when it throws.

	A resource is released the way a [Maid] cleans up a task, with [MaidTaskUtils.doTask]: a
	function is called, a connection is disconnected, an instance or a table with a `Destroy`
	method is destroyed, and a thread is cancelled. To release anything else, or to release in
	another way, pass a `release` function. It is called with the resource, in place of the
	default.

	```lua
	local saved = Using.resource(lockProfile(player), function(lock)
		return saveProfile(lock)
	end, unlockProfile)

	print(saved)
	```

	There are three ways to use a resource:

	- [Using.resource] returns what the function returned and throws what it threw.
	- [Using.of] returns a [Try], and also catches an error thrown while opening the resource.
	- [Using.manager] releases any number of resources together and returns a [Try].

	:::info
	Scala decides how to release a resource from its type, through the `Releasable` type class.
	The `release` argument takes its place. As in Scala, `nil` is never a resource.
	:::

	:::info
	Scala's `Using.resources`, which takes two to four resources, is not here. Use
	[Using.manager], which takes any number of them.
	:::

	:::info
	When the function and the release both throw, or several releases do, Scala attaches the later
	errors to the first one as suppressed exceptions. An error here is a plain value with nothing
	to attach to, so only the first error is kept.
	:::

	:::warning
	The function may yield, and the resource is kept until the function has returned or thrown.
	When its thread is cancelled while it yields, or is never resumed, nothing releases the
	resource. Give a resource that has to outlive a single call to a [Maid] instead.
	:::

	@class Using
]=]

local require = require(script.Parent.loader).load(script)

local MaidTaskUtils = require("MaidTaskUtils")
local Try = require("Try")

-- Checks that the resource can be released and returns the function that releases it
local function getRelease<R>(resource: R, release: ((resource: R) -> ())?): (resource: R) -> ()
	if release ~= nil then
		assert(type(release) == "function", "Bad release")
		assert(resource ~= nil, "Bad resource")

		return release
	end

	assert(MaidTaskUtils.isValidTask(resource), "Bad resource")

	return MaidTaskUtils.doTask
end

-- The functions that use a resource are typed as returning ...T, and only their first result is
-- kept. The variadic type is what lets a function that returns nothing pass the type checker.
local Using = {}

--[=[
	Calls `f` with the resource, releases the resource, and returns the first value that `f`
	returned.

	When `f` throws, the resource is still released and the error of `f` is thrown again, as the
	same value with nothing added to it. An error thrown while releasing is then dropped, so that
	it does not hide the error of `f`. When `f` returns and releasing throws, that error is
	thrown.

	The resource is checked before `f` is called. It is an error when it is `nil`, or when no
	`release` is given and it is not one of the kinds that [MaidTaskUtils.doTask] cleans up.

	```lua
	local name = Using.resource(Instance.new("Folder"), function(folder)
		folder.Name = "Scratch"
		return folder.Name
	end)

	print(name) --> Scratch
	```

	The folder has been destroyed by the time `name` is printed.

	@param resource R -- What to release when `f` is done
	@param f (resource: R) -> T
	@param release ((resource: R) -> ())? -- Releases the resource in place of [MaidTaskUtils.doTask]
	@return T
]=]
function Using.resource<R, T>(resource: R, f: (resource: R) -> ...T, release: ((resource: R) -> ())?): T
	assert(type(f) == "function", "Bad f")

	local doRelease = getRelease(resource, release)

	local ok, result = pcall(f, resource)
	if not ok then
		pcall(doRelease, resource)
		error(result, 0)
	end

	doRelease(resource)

	return result
end

--[=[
	Opens a resource, calls `f` with it, releases it, and returns a `Success` holding the first
	value that `f` returned. This is Scala's `Using(resource)(f)`.

	An error is returned instead of thrown: the result is a `Failure` holding the error when `open`
	throws, when `open` returns something that cannot be released, when `f` throws, or when
	releasing throws. In the first two cases there is no resource to use, so `f` is not called and
	nothing is released. When both `f` and releasing throw, the error of `f` is the one that is
	kept. The one error that is thrown is an argument of the wrong kind, such as an `open` that is
	not a function.

	```lua
	local InsertService = game:GetService("InsertService")
	local assetId = 123456789

	local count = Using.of(function()
		return InsertService:LoadAsset(assetId)
	end, function(asset)
		return #asset:GetDescendants()
	end)

	print(count)
	```

	Here `count` is a `Success` holding the number of instances inside the asset, or a `Failure`
	holding the error when the asset could not be loaded. An asset that was loaded is destroyed
	either way.

	@param open () -> R -- Makes the resource
	@param f (resource: R) -> T
	@param release ((resource: R) -> ())? -- Releases the resource in place of [MaidTaskUtils.doTask]
	@return Try<T>
]=]
function Using.of<R, T>(open: () -> R, f: (resource: R) -> ...T, release: ((resource: R) -> ())?): Try.Try<T>
	assert(type(open) == "function", "Bad open")
	assert(type(f) == "function", "Bad f")
	assert(release == nil or type(release) == "function", "Bad release")

	return Try.of(function(): T
		return Using.resource(open(), f, release)
	end)
end

--[=[
	Calls `f` with a `use` function that registers resources, and releases every registered
	resource once `f` has returned or thrown. This is Scala's `Using.Manager`. Use it when a piece
	of work needs several resources.

	`use(resource, release)` registers the resource and returns it, so it can be wrapped around
	the expression that makes the resource. Its `release` argument is optional and works as it does
	for [Using.resource], and a resource that cannot be released is an error in the same way.

	```lua
	local result = Using.manager(function(use)
		local parent = use(Instance.new("Folder"))
		local child = use(Instance.new("Folder"))
		child.Parent = parent

		return #parent:GetChildren()
	end)

	print(result) --> Success(1)
	```

	Resources are released in the reverse of the order they were registered in, so the child above
	is destroyed before its parent. Every one of them is released, even when releasing another one
	throws.

	An error is returned instead of thrown. The result is a `Failure` holding the error of `f` when
	`f` threw. Otherwise it is a `Failure` holding the first error thrown while releasing, if there
	was one, and otherwise a `Success` holding the first value that `f` returned. The one error
	that is thrown is an `f` that is not a function.

	:::warning
	`use` only works while the manager is running. Calling it after `f` has returned or thrown is
	an error.
	:::

	@param f (use: (resource: R, release: ((resource: R) -> ())?) -> R) -> T
	@return Try<T>
]=]
function Using.manager<T>(f: (use: <R>(resource: R, release: ((resource: R) -> ())?) -> R) -> ...T): Try.Try<T>
	assert(type(f) == "function", "Bad f")

	local closed = false
	local resources: { any } = {}
	local releases: { (resource: any) -> ...any } = {}

	local function use<R>(resource: R, release: ((resource: R) -> ())?): R
		local doRelease = getRelease(resource, release)
		if closed then
			error("[Using.manager] - manager has already been closed")
		end

		table.insert(resources, resource)
		table.insert(releases, doRelease)

		return resource
	end

	local ok, result = pcall(f, use)
	closed = true

	-- The error of f is kept over any error thrown while releasing, and the first of those over the rest
	local failed = not ok
	local failure: any = if ok then nil else result

	for index = #resources, 1, -1 do
		local released, releaseError = pcall(releases[index], resources[index])
		if not released and not failed then
			failed = true
			failure = releaseError
		end
	end

	-- A use that outlives the manager must not keep what has been released from being collected
	table.clear(resources)
	table.clear(releases)

	if failed then
		return Try.failure(failure)
	end

	return Try.success(result)
end

return Using
