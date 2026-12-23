-- used to store values like current nodes or the active node for autocommands.
local M = {}

-- filetypes which are not extended are only associated with themselves.
M.ft_redirect = vim.defaulttable(function(ft)
	return { ft }
end)

M.current_nodes = {}
-- roots of snippet-trees, per-buffer.
-- snippet_roots[n] => list of snippet-roots in buffer n.
M.snippet_roots = require("luasnip.util.table").table_of_tables()
M.ns_id = vim.api.nvim_create_namespace("Luasnip")
M.active_choice_nodes = {}

-- only here for overview.
M.latest_load_ft = nil

M.last_expand_snip = nil
M.last_expand_opts = nil

-- jump_active is set while luasnip moves the cursor (or is just generally
-- currently modifying the buffer), and prevents (for example) updating
-- dependents or deleting a snippet via exit_out_of_region while jumping (or
-- while any other state-modifying operation is being executed, and other
-- should therefore be prevented). init with false, it will be set by (eg.)
-- ls.jump().
M.jump_active = false

-- this is non-nil while a luasnip-api-call is active, and allows us to reuse
-- certain data that we just set without resorting to querying the buffer.
M.luasnip_changedtick = nil

-- initial value, might be overwritten immediately.
-- No danger of overwriting user-config, since this has to be loaded to allow
-- overwriting.
M.config = require("luasnip.default_config")

M.loaded_fts = {}

-- accessors for the state of the current buffer.
function M.get_current_node()
	return M.current_nodes[vim.api.nvim_get_current_buf()]
end
function M.set_current_node(node)
	M.current_nodes[vim.api.nvim_get_current_buf()] = node
end
function M.get_active_choice_node()
	return M.active_choice_nodes[vim.api.nvim_get_current_buf()]
end
function M.set_active_choice_node(node)
	M.active_choice_nodes[vim.api.nvim_get_current_buf()] = node
end

function M.get_snip_env()
	return M.config.snip_env
end

return M
