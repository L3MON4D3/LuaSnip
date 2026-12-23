local ls_helpers = require("helpers")
local exec_lua, assert = ls_helpers.exec_lua, ls_helpers.assert

describe("docstring-cache", function()
	before_each(function()
		ls_helpers.clear()
		-- has to be set before luasnip is loaded.
		-- The parent-directory of the cache does not exist, either.
		exec_lua([[
			cache_dir = vim.fn.tempname()
			local stdpath = vim.fn.stdpath
			vim.fn.stdpath = function(what)
				return what == "cache" and cache_dir .. "/nvim" or stdpath(what)
			end
		]])
		ls_helpers.session_setup_luasnip()
	end)

	it("retains previously stored docstrings.", function()
		assert.eq(
			{ "A$0", "B$0" },
			exec_lua([[
				ls.store_snippet_docstrings({ ft1 = { s("a", { t"A" }) } })
				ls.store_snippet_docstrings({ ft2 = { s("b", { t"B" }) } })

				-- different snippets, only the trigger has to match.
				local a, b = s("a", { t"X" }), s("b", { t"X" })
				ls.load_snippet_docstrings({ ft1 = { a }, ft2 = { b } })
				return { a:get_docstring()[1], b:get_docstring()[1] }
			]])
		)
	end)
end)
