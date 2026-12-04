local require = require(script.Parent.Parent.Parent.loader).load(script)

local Map = require(script.Parent.Map)
local Object = require(script.Parent.Parent.Object)
local instanceOf = require("JsInstanceOf")
local types = require("JsES7Types")

type Map<K, V> = types.Map<K, V>
type Table<K, V> = types.Table<K, V>

local function coerceToMap(mapLike: Map<any, any> | Table<any, any>): Map<any, any>
	return instanceOf(mapLike, Map) and mapLike :: Map<any, any> -- ROBLOX: order is preserved
		or Map.new(Object.entries(mapLike)) -- ROBLOX: order is not preserved
end

return coerceToMap
