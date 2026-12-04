--!strict
--[=[
	Connects the scala package with Roact.

	Scala values need nothing to be props: [PureComponent] compares props with `~=`, which compares
	case classes, options and collections by their contents, so a component given an equal value
	again is not rendered again.

	```lua
	local Item = CaseClass.define("Item", { "name", "count" })

	local Slot = Roact.PureComponent:extend("Slot")
	function Slot:render()
		return Roact.createElement("TextLabel", { Text = self.props.Item.name })
	end
	-- Rendering Slot again with Item.new("Rope", 2) after Item.new("Rope", 2) does not call render.
	```

	What this adds: children made from a collection ([RoactScala.children]), keyed so that Roact keeps
	each child's Instance while the collection changes, and bindings fed by an [ObservableMonad], the
	observable of a [For] comprehension, as well as by an observable ([RoactScala.binding]).

	@class RoactScala
]=]

local require = require(script.Parent.loader).load(script)

local Maid = require("Maid")
local Observable = require("Observable")
local ObservableMonad = require("ObservableMonad")
local RoactRx = require("RoactRx")

local RoactScala = {}

--[=[
	Children for `Roact.createElement`, one for each element of a collection, keyed by `keyOf`. Takes
	any collection of the scala package ([IArray], [List], [HashMap], [HashSet], [Range], a finite
	[LazyList]) or a table. `render` and `keyOf` receive the element and where it is: its index in a
	sequence or a table, its key in a [HashMap], and the element itself in a [HashSet]. The key is the
	child's name, and Roact keeps the Instance of a child whose key stays the same.

	```lua
	local inventory = List.of(Item.new("Rope", 2), Item.new("Torch", 5))

	Roact.createElement("Frame", {}, RoactScala.children(inventory, function(item)
		return item.name
	end, function(item)
		return Roact.createElement(Slot, { Item = item })
	end))
	```

	@param collection Iterable<T> | { T }
	@param keyOf (element: T, position: any) -> string | number
	@param render (element: T, position: any) -> RoactElement?
	@return { [string | number]: RoactElement }
	@error string -- when keyOf gives two elements the same key
]=]
function RoactScala.children(collection: any, keyOf: (any, any) -> any, render: (any, any) -> any): { [any]: any }
	local children = {}
	for position, element in collection do
		-- A HashSet gives each element alone.
		if element == nil then
			element = position
		end
		local key = keyOf(element, position)
		if children[key] ~= nil then
			error(string.format("[RoactScala.children] two elements have the key %s", tostring(key)), 2)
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
function RoactScala.observe(source: any): Observable.Observable<any>
	if ObservableMonad.isObservableMonad(source) then
		return source:Observe()
	end
	return RoactRx.observe(source)
end

--[=[
	[RoactRx.binding] that also takes an [ObservableMonad], such as the result of a [For]
	comprehension over observables.

	```lua
	-- self.props.Player is an observable of a Player.
	local text = RoactScala.binding(self.maid, For.new()
		:Bind(ObservableMonad.new(self.props.Player))
		:Bind(function(player: Player)
			return ObservableMonad.new(RxAttributeUtils.observeAttribute(player, "Health", 100))
		end)
		:Yield(function(player: Player, health: number)
			return player.Name .. ": " .. health
		end), "")
	```

	@param maid Maid -- owns the subscription
	@param source T | Observable<T> | ObservableMonad<T>
	@param initialValue T -- the value until the source emits
	@return RoactBinding<T>
]=]
function RoactScala.binding(maid: Maid.Maid, source: any, initialValue: any): any
	return RoactRx.binding(maid, RoactScala.observe(source), initialValue)
end

return RoactScala
