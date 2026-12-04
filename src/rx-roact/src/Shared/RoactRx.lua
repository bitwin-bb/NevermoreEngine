--!strict
--[=[
	Feeds [Rx] observables into Roact. State stays in observables. A component turns the observables it
	draws into bindings, which write their property on every emission without re-rendering the
	component, and a Roact tree stays mounted for as long as an observable of it is subscribed.

	```lua
	local HealthLabel = Roact.Component:extend("HealthLabel")

	function HealthLabel:init()
		self.maid = Maid.new()
		self.text = RoactRx.binding(self.maid, self.props.Health:Pipe({
			Rx.map(function(health: number)
				return "HP " .. health
			end),
		}), "")
	end

	function HealthLabel:render()
		return Roact.createElement("TextLabel", { Text = self.text })
	end

	function HealthLabel:willUnmount()
		self.maid:DoCleaning()
	end
	```

	Props that may change between renders are followed with [RoactRx.observeProp], which needs the
	component's props in a [ValueObject] that the component keeps up to date:

	```lua
	function HealthLabel:init()
		self.maid = Maid.new()
		self.propsValue = self.maid:Add(ValueObject.new(self.props))
		self.colour = RoactRx.binding(self.maid, RoactRx.observeProp(self.propsValue, "Colour", Color3.new(1, 1, 1)), Color3.new(1, 1, 1))
	end

	function HealthLabel:didUpdate()
		self.propsValue.Value = self.props
	end
	```

	@class RoactRx
]=]

local require = require(script.Parent.loader).load(script)

local Maid = require("Maid")
local Observable = require("Observable")
local Roact = require("Roact")
local Rx = require("Rx")
local ValueObject = require("ValueObject")

local RoactRx = {}

--[=[
	An observable of a value that may already be one: an observable is returned as it is, and any
	other value becomes an observable that emits it once.

	@param value T | Observable<T>
	@return Observable<T>
]=]
function RoactRx.observe(value: any): Observable.Observable<any>
	if Observable.isObservable(value) then
		return value
	end
	return Rx.of(value)
end

--[=[
	A binding that holds the newest value of the source for as long as the maid is not cleaned. An
	observable that emits when it is subscribed to sets the binding before the binding is first drawn.

	@param maid Maid -- owns the subscription
	@param source T | Observable<T>
	@param initialValue T -- the value until the source emits
	@return RoactBinding<T>
]=]
function RoactRx.binding(maid: Maid.Maid, source: any, initialValue: any): any
	local binding, setBinding = Roact.createBinding(initialValue)
	maid:GiveTask(RoactRx.observe(source):Subscribe(setBinding))
	return binding
end

--[=[
	Follows one prop of a component across re-renders. The component sets the [ValueObject] to its
	props in `init` and in `didUpdate`. The prop may be a value or an observable; a missing prop gives
	the default. A new observable in the prop replaces the old one, and the same observable passed
	again keeps its subscription.

	@param props ValueObject<table>
	@param key string
	@param defaultValue T?
	@return Observable<T>
]=]
function RoactRx.observeProp(
	props: ValueObject.ValueObject<any>,
	key: string,
	defaultValue: any?
): Observable.Observable<any>
	-- ValueObject's observable type and the one Pipe returns are separate instantiations the old solver cannot match.
	local propsObservable: any = props:Observe()
	return propsObservable:Pipe({
		Rx.map(function(values)
			return values[key]
		end) :: any,
		Rx.distinct() :: any,
		Rx.switchMap(function(value): any
			if value == nil then
				return Rx.of(defaultValue)
			end
			return RoactRx.observe(value)
		end) :: any,
	})
end

--[=[
	Mounts the element under the parent, named by the key, for as long as the observable is
	subscribed, and unmounts it when the subscription is cleaned up. Emits the mounted Instance.

	```lua
	maid:GiveTask(RoactRx.mount(Roact.createElement("ScreenGui", {}), playerGui, "HealthGui"):Subscribe())
	```

	@param element RoactElement
	@param parent Instance
	@param key string -- the name of the mounted Instance
	@return Observable<Instance>
]=]
function RoactRx.mount(element: any, parent: Instance, key: string): Observable.Observable<Instance>
	return Observable.new(function(sub)
		local handle = Roact.mount(element, parent, key)
		sub:Fire(parent:FindFirstChild(key))
		return function()
			Roact.unmount(handle)
		end
	end) :: any
end

return RoactRx
