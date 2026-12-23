---Convert value or list of values to a table of booleans for fast lookup.
---@generic T
---@param values T|T[]|{[T]: boolean}
---@return {[T]: boolean}
local function list_to_set(values)
	if values == nil then
		return {}
	end

	if type(values) ~= "table" then
		return { [values] = true }
	end

	local list = {}
	for _, v in ipairs(values) do
		list[v] = true
	end

	return list
end

-- http://lua-users.org/wiki/VarargTheSecondClassCitizen
local function pack2(...)
	return { n = select("#", ...), ... }
end
local function unpack2(t)
	return unpack(t, 1, t.n)
end

--- Create a table where missing values are created as empty tables on access.
local function table_of_tables()
	return vim.defaulttable(function()
		return {}
	end)
end

return {
	table_of_tables = table_of_tables,
	list_to_set = list_to_set,
	pack = pack2,
	unpack = unpack2,
}
