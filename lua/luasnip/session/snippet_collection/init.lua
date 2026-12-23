local source = require("luasnip.session.snippet_collection.source")
local table_of_tables = require("luasnip.util.table").table_of_tables
local session = require("luasnip.session")

-- store snippets by some key.
-- also ordered by filetype, eg.
-- {
--	key = {
--		ft1 = {...},
--		ft2 = {...}
--	}
-- }
local M = {
	invalidated_count = 0,
}

local by_key = {}

-- stores snippets/autosnippets by priority.
local by_prio = {
	snippets = {
		-- stores sorted keys, eg 1=1000, 2=1010, 3=1020,..., used for
		-- quick iterating.
		order = {},
	},
	autosnippets = {
		order = {},
	},
}

local by_prio_snippets_mt = {
	__index = function(s, k)
		-- make new tables (ft -> list of snippets) as they are indexed.
		s[k] = table_of_tables()
		return rawget(s, k)
	end,
	__newindex = function(t, k, v)
		-- update priority-order as well.
		table.insert(
			t.order,
			vim.list.bisect(t.order, k, { bound = "upper" }),
			k
		)
		rawset(t, k, v)
	end,
}
setmetatable(by_prio.snippets, by_prio_snippets_mt)
setmetatable(by_prio.autosnippets, by_prio_snippets_mt)

-- iterate priorities, high to low.
local function prio_iter(type)
	local order = by_prio[type].order
	local i = #order + 1

	return function()
		i = i - 1
		if i > 0 then
			return by_prio[type][order[i]]
		end
		return nil
	end
end

local by_ft = {
	snippets = table_of_tables(),
	autosnippets = table_of_tables(),
}

local by_id = setmetatable({}, {
	-- make by_id-table weak (v).
	-- this means it won't be necessary to explicitly nil values (snippets) in
	-- this table.
	__mode = "v",
})

-- ft: any filetype, optional.
function M.clear_snippets(ft)
	if ft then
		-- remove all ft-(auto)snippets for all priorities.
		-- set to empty table so we won't need to rebuild/clear the order-table.
		for _, prio in ipairs(by_prio.snippets.order) do
			by_prio.snippets[prio][ft] = {}
		end
		for _, prio in ipairs(by_prio.autosnippets.order) do
			by_prio.autosnippets[prio][ft] = {}
		end

		by_ft.snippets[ft] = nil
		by_ft.autosnippets[ft] = nil

		for key, _ in pairs(by_key) do
			by_key[key][ft] = nil
		end
	else
		-- remove all (auto)snippets for all priorities.
		for _, prio in ipairs(by_prio.snippets.order) do
			by_prio.snippets[prio] = table_of_tables()
		end
		for _, prio in ipairs(by_prio.autosnippets.order) do
			by_prio.autosnippets[prio] = table_of_tables()
		end

		by_key = {}
		by_ft.snippets = table_of_tables()
		by_ft.autosnippets = table_of_tables()
	end
end

function M.match_snippet(line, fts, type)
	local expand_params

	for prio_by_ft in prio_iter(type) do
		for _, ft in ipairs(fts) do
			for _, snip in ipairs(prio_by_ft[ft] or {}) do
				expand_params = snip:matches(line)
				if expand_params then
					-- return matching snippet and table with expand-parameters.
					return snip, expand_params
				end
			end
		end
	end

	return nil
end

local function without_invalidated(snippets_by_ft)
	local new_snippets = table_of_tables()

	for ft, ft_snippets in pairs(snippets_by_ft) do
		new_snippets[ft] = vim.tbl_filter(function(snippet)
			return not snippet.invalidated
		end, ft_snippets)
	end

	return new_snippets
end

function M.clean_invalidated(opts)
	if opts.inv_limit then
		if M.invalidated_count <= opts.inv_limit then
			return
		end
	end

	-- remove invalidated snippets from all tables.
	for _, type_snippets in pairs(by_prio) do
		for key, prio_snippets in pairs(type_snippets) do
			if key ~= "order" then
				type_snippets[key] = without_invalidated(prio_snippets)
			end
		end
	end

	for type, type_snippets in pairs(by_ft) do
		by_ft[type] = without_invalidated(type_snippets)
	end

	for key, key_snippets in pairs(by_key) do
		by_key[key] = without_invalidated(key_snippets)
	end

	M.invalidated_count = 0
end

local function invalidate_addables(addables_by_ft)
	for _, addables in pairs(addables_by_ft) do
		for _, addable in ipairs(addables) do
			for _, expandable in ipairs(addable:retrieve_all()) do
				expandable:invalidate()
			end
		end
	end
	M.clean_invalidated({ inv_limit = 100 })
end

---@class LuaSnip.Opts.SessionAddSnippets
---
---@field type "snippets"|"autosnippets" What to set `snippetType` to if it is
---  not defined for an individual snippet.
---
---@field key? string This key uniquely identifies this call to `add_snippets`.
---  If another call has the same `key`, the snippets added in this call will be
---  removed.
---  This is useful for reloading snippets once they are updated.
---
---@field override_priority? integer Override the priority of individual
---  snippets.
---
---@field default_priority? integer Default snippets priority.
---  (Defaults to 1000)

local current_id = 0
--- Add snippets to the collection of snippets.
---
---@param snippets {[string]: LuaSnip.Addable[]}
---@param opts LuaSnip.Opts.SessionAddSnippets
function M.add_snippets(snippets, opts)
	for ft, ft_snippets in pairs(snippets) do
		for _, addable in ipairs(ft_snippets) do
			for _, snip in ipairs(addable:retrieve_all()) do
				local snip_prio = opts.override_priority
					or (snip.priority and snip.priority)
					or opts.default_priority
					or 1000

				snip.effective_priority = snip_prio

				-- if snippetType undefined by snippet, take default value from opts
				local snip_type = snip.snippetType ~= nil and snip.snippetType
					or opts.type
				assert(
					snip_type == "autosnippets" or snip_type == "snippets",
					"snippetType must be either 'autosnippets' or 'snippets', was "
						.. vim.inspect(snip_type)
				)

				local snip_ft = snip.filetype or ft

				snip.id = current_id
				current_id = current_id + 1

				-- do the insertion
				table.insert(by_prio[snip_type][snip_prio][snip_ft], snip)
				table.insert(by_ft[snip_type][snip_ft], snip)
				by_id[snip.id] = snip

				-- set source if it is available.
				if snip._source then
					source.set(snip, snip._source)
				end
			end
		end
	end

	if opts.key then
		if by_key[opts.key] then
			invalidate_addables(by_key[opts.key])
		end
		by_key[opts.key] = snippets
	end
end

-- ft may be nil, type not.
function M.get_snippets(ft, type)
	if ft then
		return vim.list_slice(by_ft[type][ft])
	else
		return vim.tbl_map(vim.list_slice, by_ft[type])
	end
end

function M.get_id_snippet(id)
	return by_id[id]
end

local function get_all_snippet_fts()
	local ft_set = {}
	for ft, _ in pairs(by_ft.snippets) do
		ft_set[ft] = true
	end
	for ft, _ in pairs(by_ft.autosnippets) do
		ft_set[ft] = true
	end

	return vim.tbl_keys(ft_set)
end

-- modules that want to call refresh_notify probably also want to notify others
-- of adding those snippets => put those functions into the same module.
function M.refresh_notify(ft_or_nil)
	local fts = ft_or_nil and { ft_or_nil } or get_all_snippet_fts()

	for _, ft in ipairs(fts) do
		session.latest_load_ft = ft
		vim.api.nvim_exec_autocmds(
			"User",
			{ pattern = "LuasnipSnippetsAdded", modeline = false }
		)
	end
end

return M
