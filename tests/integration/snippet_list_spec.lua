local ls_helpers = require("helpers")
local exec_lua, assert = ls_helpers.exec_lua, ls_helpers.assert

describe("snippet_list", function()
	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
	end)

	it("opens a split listing the available snippets.", function()
		exec_lua([[
			ls.add_snippets("all", { s("some_trigger", { t"text" }) })
			require("luasnip.extras.snippet_list").open()
		]])

		assert.is_true(exec_lua([[
			local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
			return #vim.api.nvim_list_wins() == 2
				and text:find("some_trigger", 1, true) ~= nil
				and not vim.bo.modifiable
				and not vim.diagnostic.is_enabled({ bufnr = 0 })
		]]))
	end)
end)
