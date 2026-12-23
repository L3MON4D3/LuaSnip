local ls_helpers = require("helpers")
local exec_lua, feed = ls_helpers.exec_lua, ls_helpers.feed
local assert = ls_helpers.assert

describe("override_vim_snippet", function()
	local function setup(enabled)
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip({
			setup_extend = { override_vim_snippet = enabled },
		})
	end

	local function lines()
		return exec_lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)")
	end
	local function in_luasnip()
		return exec_lua("return ls.get_active_snip() ~= nil")
	end
	local function active(direction)
		return exec_lua(
			"return vim.snippet.active(... and { direction = ... })",
			direction
		)
	end

	it("is disabled by default", function()
		setup(nil)
		feed("i")
		exec_lua("vim.snippet.expand('${1:a} $0')")
		assert.is_true(active())
		assert.is_false(in_luasnip())
	end)

	it("expands and jumps using luasnip", function()
		setup(true)
		assert.is_false(active())
		feed("i")
		-- nested placeholders are not supported by vim.snippet.
		exec_lua("vim.snippet.expand('${1:a ${2:b}} c$0')")
		assert.eq({ "a b c" }, lines())
		assert.is_true(in_luasnip())
		assert.is_true(active())
		assert.is_true(active(1))

		exec_lua("vim.snippet.jump(1)")
		feed("x")
		assert.eq({ "a x c" }, lines())
		assert.is_true(active(-1))

		exec_lua("vim.snippet.jump(1)")
		assert.is_false(active(1))
	end)

	it("stop leaves the snippet", function()
		setup(true)
		feed("i")
		exec_lua("vim.snippet.expand('${1:a} $0')")
		exec_lua("vim.snippet.stop()")
		assert.is_false(active())
		assert.is_false(in_luasnip())
		-- does nothing without a snippet.
		assert.eq(
			"",
			exec_lua([[
			vim.snippet.stop()
			return vim.api.nvim_exec2("messages", { output = true }).output
		]])
		)
	end)

	it("can be disabled again", function()
		setup(true)
		exec_lua("ls.setup({})")
		feed("i")
		exec_lua("vim.snippet.expand('${1:a} $0')")
		assert.is_true(active())
		assert.is_false(in_luasnip())
	end)
end)
