--!strict
--[=[
	Connects the scala package with React.

	Scala values need nothing to be props or hook dependencies: `React.memo` and the dependency lists
	of `useMemo`, `useEffect` and the other hooks compare with `==`, which compares case classes,
	options and collections by their contents. A memoized component given an equal value again is not
	rendered again, and an effect that depends on one does not run again.

	```lua
	local Item = CaseClass.define("Item", { "name", "count" })

	local Slot = React.memo(function(props)
		return React.createElement("TextLabel", { Text = props.Item.name })
	end)
	-- Rendering Slot again with Item.new("Rope", 2) after Item.new("Rope", 2) does not call it.
	```

	What this adds: children made from a collection ([ReactScala.children]), keyed so that React keeps
	each child's Instance while the collection changes, and the hooks of [ReactRx] fed by an
	[ObservableMonad], the observable of a [For] comprehension, as well as by an observable.

	@class ReactScala
]=]

local require = require(script.Parent.loader).load(script)

local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local React = require("React")
local ReactRx = require("ReactRx")

local ReactScala = {}

--[=[
	Children for `React.createElement`, one for each element of a collection, keyed by `keyOf`. Takes
	any collection of the scala package ([IArray], [List], [HashMap], [HashSet], [Range], a finite
	[LazyList]) or a table. `render` and `keyOf` receive the element and where it is: its index in a
	sequence or a table, its key in a [HashMap], and the element itself in a [HashSet]. The key is the
	child's key and name, and React keeps the Instance of a child whose key stays the same.

	```lua
	local inventory = List.of(Item.new("Rope", 2), Item.new("Torch", 5))

	React.createElement("Frame", {}, ReactScala.children(inventory, function(item)
		return item.name
	end, function(item)
		return React.createElement(Slot, { Item = item })
	end))
	```

	@param collection Iterable<T> | { T }
	@param keyOf (element: T, position: any) -> string | number
	@param render (element: T, position: any) -> ReactElement?
	@return { [string | number]: ReactElement }
	@error string -- when keyOf gives two elements the same key
]=]
function ReactScala.children(collection: any, keyOf: (any, any) -> any, render: (any, any) -> any): { [any]: any }
	local children = {}
	for position, element in collection do
		-- A HashSet gives each element alone.
		if element == nil then
			element = position
		end
		local key = keyOf(element, position)
		if children[key] ~= nil then
			error(string.format("[ReactScala.children] two elements have the key %s", tostring(key)), 2)
		end
		children[key] = render(element, position)
	end
	return children
end

--[=[
	An observable of a source that may be an [ObservableMonad], an observable or a plain value.

	@param source T | Observable<T> | ObservableMonad<T>
	@return Observable<T>
]=]
function ReactScala.observe(source: any): Observable.Observable<any>
	if ObservableMonad.isObservableMonad(source) then
		return source:Observe()
	end
	return ReactRx.observe(source)
end

-- The observable of a source, made once per source: an ObservableMonad makes a new observable each time it is
-- asked, and the hooks of ReactRx subscribe again to every new one.
local function useObserved(source: any): any
	return React.useMemo(function()
		if ObservableMonad.isObservableMonad(source) then
			return source:Observe()
		end
		return source
	end, { source })
end

--[=[
	A hook: [ReactRx.useBinding] that also takes an [ObservableMonad], such as the result of a [For]
	comprehension over observables.

	@param source T | Observable<T> | ObservableMonad<T>
	@param initialValue T -- the value until the source emits
	@return ReactBinding<T>
]=]
function ReactScala.useBinding(source: any, initialValue: any): any
	return ReactRx.useBinding(useObserved(source), initialValue)
end

--[=[
	A hook: [ReactRx.useObservable] that also takes an [ObservableMonad], such as the result of a
	[For] comprehension over observables.

	```lua
	local function PlayerHealth(props: { Player: Observable.Observable<Player> })
		local text = ReactScala.useObservable(React.useMemo(function()
			return For.new()
				:Bind(ObservableMonad.new(props.Player))
				:Bind(function(player: Player)
					return ObservableMonad.new(RxAttributeUtils.observeAttribute(player, "Health", 100))
				end)
				:Yield(function(player: Player, health: number)
					return player.Name .. ": " .. health
				end)
		end, { props.Player }), "")
		return React.createElement("TextLabel", { Text = text })
	end
	```

	@param source T | Observable<T> | ObservableMonad<T>
	@param initialValue T -- the value until the source emits
	@return T
]=]
function ReactScala.useObservable(source: any, initialValue: any): any
	return ReactRx.useObservable(useObserved(source), initialValue)
end

return ReactScala
