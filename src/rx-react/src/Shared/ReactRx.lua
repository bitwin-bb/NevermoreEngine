--!strict
--[=[
	Feeds [Rx] observables into React. [ReactRx.useBinding] writes a binding on every emission without
	rendering the component again, for values that change often (positions, colours, text that only
	shows). [ReactRx.useObservable] keeps the newest value as state and renders again on each
	emission, for values that change what is rendered. [ReactRx.mount] keeps a tree mounted for as
	long as its observable is subscribed.

	```lua
	local function HealthLabel(props: { Health: Observable.Observable<number> })
		local text = ReactRx.useBinding(React.useMemo(function()
			return props.Health:Pipe({
				Rx.map(function(health: number)
					return "HP " .. health
				end),
			})
		end, { props.Health }), "")
		return React.createElement("TextLabel", { Text = text })
	end
	```

	Both hooks subscribe in a layout effect, so an observable that emits when it is subscribed to
	sets its value before the frame is drawn. Both subscribe again when they are given a different
	source, so make the source once (with `React.useMemo`, or outside the component) rather than in
	every render, as above.

	@class ReactRx
]=]

local require = require(script.Parent.loader).load(script)

local Observable = require("Observable")
local React = require("React")
local ReactRoblox = require("ReactRoblox")
local Rx = require("Rx")

local ReactRx = {}

--[=[
	An observable of a value that may already be one: an observable is returned as it is, and any
	other value becomes an observable that emits it once.

	@param value T | Observable<T>
	@return Observable<T>
]=]
function ReactRx.observe(value: any): Observable.Observable<any>
	if Observable.isObservable(value) then
		return value
	end
	return Rx.of(value)
end

--[=[
	A hook: a binding that holds the newest value of the source while the component is mounted.
	Setting the binding draws the new value without rendering the component again.

	@param source T | Observable<T>
	@param initialValue T -- the value until the source emits
	@return ReactBinding<T>
]=]
function ReactRx.useBinding(source: any, initialValue: any): any
	local binding, setBinding = React.useBinding(initialValue)
	React.useLayoutEffect(function()
		local subscription = ReactRx.observe(source):Subscribe(setBinding)
		return function()
			subscription:Destroy()
		end
	end, { source })
	return binding
end

--[=[
	A hook: the newest value of the source, rendering the component again on each emission. A source
	that is not an observable is returned as it is.

	@param source T | Observable<T>
	@param initialValue T -- the value until the source emits
	@return T
]=]
function ReactRx.useObservable(source: any, initialValue: any): any
	local value, setValue = React.useState(initialValue)
	React.useLayoutEffect(function(): any
		if not Observable.isObservable(source) then
			return nil
		end
		local subscription = source:Subscribe(function(newValue)
			-- Passed through a function, because a function given to setValue is called as an updater.
			setValue(function()
				return newValue
			end)
		end)
		return function()
			subscription:Destroy()
		end
	end, { source })
	if Observable.isObservable(source) then
		return value
	end
	return source
end

--[=[
	Mounts the element under the parent, named by the key, for as long as the observable is
	subscribed, and unmounts it when the subscription is cleaned up. Emits the mounted Instance. The
	parent's other children are left alone.

	```lua
	maid:GiveTask(ReactRx.mount(React.createElement("ScreenGui", {}), playerGui, "HealthGui"):Subscribe())
	```

	@param element ReactElement
	@param parent Instance
	@param key string -- the name of the mounted Instance
	@return Observable<Instance>
]=]
function ReactRx.mount(element: any, parent: Instance, key: string): Observable.Observable<Instance>
	return Observable.new(function(sub)
		-- A root removes every child of its container when it first commits, so the root gets a container of
		-- its own and the tree reaches the parent through a portal, which adds to the parent without clearing it.
		-- A legacy root renders at once, so the Instance exists when it is emitted.
		local container = Instance.new("Folder")
		container.Name = "ReactRxRoot"
		local root = ReactRoblox.createLegacyRoot(container)
		root:render(ReactRoblox.createPortal({ [key] = element }, parent))
		sub:Fire(parent:FindFirstChild(key))
		return function()
			root:unmount()
			container:Destroy()
		end
	end) :: any
end

return ReactRx
