local ls_helpers = require("helpers")
local exec_lua, feed, assert =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.assert

describe("snippetString", function()
	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
	end)

	-- apply `op` to the text of an insertNode that contains a snippet.
	-- Returns the resulting line, and the number of snippets in the result.
	local function apply(op)
		exec_lua([[
			ls.snip_expand(s("outer", {
				i(1), t" => ", d(2, function(args)
					local arg = args[1]
					return sn(nil, { i(1, ]] .. op .. [[) })
				end, {1}, {snippetstring_args = true})
			}))
		]])
		feed("x ")
		exec_lua([[
			ls.snip_expand(s("inner", { t"<aB", i(1, "cD"), t"e>" }))
			ls.active_update_dependents()
		]])
		return exec_lua([[
			local generated = ls.session.snippet_roots[1][1].nodes[3].snip
			local n_snippets = 0
			if generated then
				n_snippets = #generated.nodes[1]:child_snippets()
			end
			return { vim.api.nvim_get_current_line(), n_snippets }
		]])
	end

	local function check(op, expected_text, expected_snippets)
		it(("`%s` works with nested snippets"):format(op), function()
			assert.eq(
				{ "x <aBcDe> => " .. expected_text, expected_snippets },
				apply(op)
			)
		end)
	end

	check("arg", "x <aBcDe>", 1)
	check("arg:upper()", "X <ABCDE>", 1)
	check("arg:lower()", "x <abcde>", 1)
	check("arg:gsub('c', '_')", "x <aB_De>", 1)
	-- the match spans two nodes, the snippet can't be preserved.
	check("arg:gsub('Bc', '_')", "x <a_De>", 0)
	-- the match spans the text in front of the snippet, and the snippet.
	check("arg:gsub(' <', '_')", "x_aBcDe>", 0)
	-- one match can be replaced inside a node, the other one spans two nodes.
	check("arg:gsub('[Be]c?', '_')", "x <a_D_>", 0)
	check("arg:sub(1, 2)", "x ", 0)
	check("arg:sub(3)", "<aBcDe>", 1)
	check("arg:sub(2, 5)", " <aB", 0)
	check("arg .. '!'", "x <aBcDe>!", 1)
	check("'!' .. arg", "!x <aBcDe>", 1)
	check("arg .. '|' .. arg", "x <aBcDe>|x <aBcDe>", 2)

	it("concatenation moves marks", function()
		assert.eq(
			{ 2, 6 },
			exec_lua([[
				local snippet_string = require("luasnip.nodes.util.snippet_string")
				local a = snippet_string.new({"abc"})
				a:add_mark("a", 2, false)
				local b = snippet_string.new({"def"})
				b:add_mark("b", 3, false)

				local ab = a .. b
				return { ab:get_mark_pos("a"), ab:get_mark_pos("b") }
			]])
		)
	end)

	it("marks inside replaced text move to its borders", function()
		assert.eq(
			{ 2, 2, "aXef" },
			exec_lua([[
				local snippet_string = require("luasnip.nodes.util.snippet_string")
				local str = snippet_string.new({"abcdef"})
				str:add_mark("left", 3, false)
				str:add_mark("right", 3, true)

				local res = str:gsub("bcd", "X")
				return {
					res:get_mark_pos("left"),
					res:get_mark_pos("right"),
					res:str()
				}
			]])
		)
	end)
end)
