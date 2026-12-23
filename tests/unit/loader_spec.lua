local ls_helpers = require("helpers")

describe("luasnip.util.jsonc", function()
	local exec_lua, assert = ls_helpers.exec_lua, ls_helpers.assert

	ls_helpers.clear()
	ls_helpers.exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	local function check(name, input, output)
		it(name, function()
			assert.eq(
				output,
				exec_lua(
					'return require("luasnip.util.jsonc").decode(...)',
					input
				)
			)
		end)
	end

	check(
		"trailing commas",
		'{"a": [1, 2, ], "b": {"c": 1,\n},\n}',
		{ a = { 1, 2 }, b = { c = 1 } }
	)
	check(
		"comments",
		'// one\n{ /* two, } */ "a": 1, // three\n /**/ }\n// four',
		{ a = 1 }
	)
	check(
		"strings are not modified",
		[=[["// a", "/* b */", ",]", "\"// c", "\\", ]]=],
		{ "// a", "/* b */", ",]", '"// c', "\\" }
	)
end)
local exec_lua, _, exec, assert =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.exec, ls_helpers.assert

describe("luasnip.loaders.util:", function()
	ls_helpers.clear()
	exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	it("Correctly splits scopes with spaces.", function()
		local res = exec_lua(
			[[return require("luasnip.loaders.util").scopestring_to_filetypes("javascript, typescript")]]
		)
		assert.eq({ "javascript", "typescript" }, res)
		local res = exec_lua(
			[[return require("luasnip.loaders.util").scopestring_to_filetypes(" javascript, typescript")]]
		)
		assert.eq({ "javascript", "typescript" }, res)
		local res = exec_lua(
			[[return require("luasnip.loaders.util").scopestring_to_filetypes("javascript , typescript ")]]
		)
		assert.eq({ "javascript", "typescript" }, res)
	end)
end)
