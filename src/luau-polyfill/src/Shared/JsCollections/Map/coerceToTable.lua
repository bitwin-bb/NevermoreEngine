local require = require(script.Parent.Parent.Parent.loader).load(script)

local Map = require(script.Parent.Map)
local instanceOf = require("JsInstanceOf")
local arrayReduce = require(script.Parent.Parent.Array.reduce)
local types = require("JsES7Types")

type Map<K, V> = types.Map<K, V>
type Table<K, V> = types.Table<K, V>

local function coerceToTable(mapLike: Map<any, any> | Table<any, any>): Table<any, any>
	if not instanceOf(mapLike, Map) then
		return mapLike :: Table<any, any>
	end

	-- create table from map
	return arrayReduce(mapLike:entries(), function(tbl, entry)
		tbl[entry[1]] = entry[2]
		return tbl
	end, {})
end

return coerceToTable
