local ls_helpers = require("helpers")
local exec_lua, assert = ls_helpers.exec_lua, ls_helpers.assert

describe("luasnip.util.str:dedent", function()
	ls_helpers.clear()
	ls_helpers.exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	local function check(test_name, input, output)
		it(test_name, function()
			assert.eq(
				output,
				exec_lua(
					'return require("luasnip.util.str").dedent([['
						.. input
						.. "]])"
				)
			)
		end)
	end

	check("2 and 0", "   one", "one")
	check("0 and 2", "one\n  two", "one\n  two")
	check("2 and 1", "  one\n two", " one\ntwo")
	check("2 and 2", "  one\n  two", "one\ntwo")
end)

describe("luasnip.loaders.util.expand_path", function()
	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
	end)

	for path, expected in pairs({
		["./foo"] = "/con%fig/foo",
		["./../foo"] = "/con%fig/../foo",
		["~/foo"] = "/ho%me/foo",
		["foo/~/./bar"] = "foo/~/./bar",
		[".foo"] = ".foo",
		[""] = "",
	}) do
		it(("`%s`"):format(path), function()
			assert.eq(
				expected,
				exec_lua(
					[[
						vim.env.MYVIMRC = "/con%fig/init.lua"
						vim.env.HOME = "/ho%me"
						package.loaded["luasnip.loaders.util"] = nil
						return require("luasnip.loaders.util").expand_path(...)
					]],
					path
				)
			)
		end)
	end
end)

describe("luasnip.loaders.util.guess_realpath", function()
	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
	end)

	for path, expected in pairs({
		["foo/bar"] = "/some/dir/foo/bar",
		["./foo"] = "/some/dir/foo",
		["../foo"] = "/some/foo",
		["foo./bar"] = "/some/dir/foo./bar",
		["/foo//bar/"] = "/foo/bar",
		["/foo/./bar/../baz"] = "/foo/baz",
		["$HOME/foo"] = "/some/dir/$HOME/foo",
	}) do
		it(path, function()
			assert.eq(
				expected,
				exec_lua(
					[[
						vim.uv.cwd = function() return "/some/dir" end
						return require("luasnip.loaders.util").guess_realpath(...)
					]],
					path
				)
			)
		end)
	end

	it("expand_tabs aligns text by display-width", function()
		assert.eq(
			{ "    a   b", "  éé    b", "  字    b" },
			exec_lua([[
				return require("luasnip.util.util").expand_tabs(
					{ "\ta\tb", "  éé\tb", "  字\tb" }, 4, 0
				)
			]])
		)
	end)
end)
