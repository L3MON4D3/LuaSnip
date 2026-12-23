--- Provide the interface of `vim.snippet` via luasnip, so that everything built
--- on it (the default-mappings for <Tab> and <S-Tab>, completion via
--- `vim.lsp.completion`, other plugins) uses luasnip.

local session = require("luasnip.session")

local M = {}

local overrides = {
	expand = function(input)
		require("luasnip").lsp_expand(input)
	end,
	active = function(filter)
		local ls = require("luasnip")
		if filter and filter.direction then
			return ls.locally_jumpable(filter.direction)
		end
		return ls.in_snippet()
	end,
	jump = function(direction)
		require("luasnip").jump(direction)
	end,
	stop = function()
		-- unlink_current notifies if there is no snippet.
		if session.current_nodes[vim.api.nvim_get_current_buf()] then
			require("luasnip").unlink_current()
		end
	end,
}

-- functions that were replaced, nil if not enabled.
local original

function M.enable()
	if original then
		return
	end
	original = {}
	for name, fn in pairs(overrides) do
		original[name] = vim.snippet[name]
		vim.snippet[name] = fn
	end
end

function M.disable()
	for name, fn in pairs(original or {}) do
		vim.snippet[name] = fn
	end
	original = nil
end

return M
