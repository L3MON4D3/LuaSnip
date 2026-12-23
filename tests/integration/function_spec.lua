local ls_helpers = require("helpers")
local exec_lua, feed = ls_helpers.exec_lua, ls_helpers.feed
local Screen = require("test.functional.ui.screen")
local assert = ls_helpers.assert

describe("Node", function()
	it("get_buf_position can return byte- and character-columns.", function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
		assert.eq(
			{ { 0, 2 }, { 0, 2 }, { 0, 1 } },
			exec_lua([[
				ls.snip_expand(s("trig", { t"ÿ", i(1) }))
				local node = ls.session.current_nodes[vim.api.nvim_get_current_buf()]
				return {
					(node:get_buf_position()),
					(node:get_buf_position({ raw = true })),
					(node:get_buf_position({ raw = false })),
				}
			]])
		)
	end)
end)

describe("FunctionNode", function()
	local screen

	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()

		screen = ls_helpers.new_screen(50, 3)
		screen:set_default_attr_ids({
			[0] = { bold = true, foreground = Screen.colors.Blue },
			[1] = { bold = true, foreground = Screen.colors.Brown },
			[2] = { bold = true },
			[3] = { background = Screen.colors.LightGray },
		})
	end)

	after_each(function()
		screen:detach()
	end)

	it("Text generated on expand/general test of functionality.", function()
		local snip = [[
			s("trig", {
				f(function(args, snip)
					return "it expands"
				end, {})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "it expands" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			it expands^                                        |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Updates when argnodes' text changes + args as table.", function()
		local snip = [[
			s("trig", {
				i(1, "a"), t" -> ", f(function(args) return args[1] end, 1), t" == ", f(function(args) return args[1] end, {1})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "a -> a == a" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			{3:^a} -> a == a                                       |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- does updating manually work?
		feed("b")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			b^ -> b == b                                       |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- does updating by jumping work?
		feed("<BS>c")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			c -> c == c^                                       |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Text from functionNode is properly indented.", function()
		local snip = [[
			s("trig", {
				f(function() return {"multiline", "text"} end, {})
			})
		]]
		feed("i<Tab>")
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			        multiline                                 |
			        text^                                      |
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Updates in choiceNode.", function()
		exec_lua([[
			local function func(args, snip)
				return args[1]
			end

			ls.snip_expand(s("trig", {
				i(1, "bbbb"),
				t" ",
				c(2, {
					t"aaaa",
					f(func, {1})
				})
			}))
		]])
		screen:expect({
			grid = [[
			{3:^bbbb} aaaa                                         |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- change text of argnode, shouldn't update fNode just yet.
		feed("cccc")
		screen:expect({
			grid = [[
			cccc^ aaaa                                         |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- the update isn't visible...
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			cccc ^aaaa                                         |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- now it is.
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			cccc ^cccc                                         |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- make sure that updating while the fNode is the active choice
		-- actually updates it directly.
		exec_lua("ls.jump(-1)")
		feed("dddd")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			dddd^ dddd                                         |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	ls_helpers.check_global_node_refs(
		"Updates after all argnodes become available.",
		{
			first = { { 2, 2 }, "second_choice" },
		},
		function()
			local snip = [[
			s("trig", {
				i(1, "cccc"),
				t" ",
				c(2, {
					t"aaaa",
					i(nil, "bbbb", {key = "second_choice"})
				}),
				f(function(args) return args[1][1]..args[2][1] end, {_luasnip_test_resolve("first"), 1} )
			})
		]]
			assert.eq(
				{ "cccc aaaa" },
				exec_lua("return " .. snip .. ":get_static_text()")
			)
			-- the functionNode shouldn't be evaluated after expansion, the ai[2][2] isn't available.
			exec_lua("ls.snip_expand(" .. snip .. ")")
			screen:expect({
				grid = [[
			{3:^cccc} aaaa                                         |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
			})

			-- change choice, the functionNode should now update.
			exec_lua("ls.jump(1)")
			exec_lua("ls.change_choice(1)")

			screen:expect({
				grid = [[
			cccc {3:^bbbb}bbbbcccc                                 |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
			})

			-- change choice once more, so the necessary choice isn't visible, jump back,
			-- change text and update -> should lead to no new evaluation.
			exec_lua("ls.change_choice(1)")
			exec_lua("ls.jump(-1)")
			feed("aaaa")
			exec_lua("ls.active_update_dependents()")
			screen:expect({
				grid = [[
			aaaa^ aaaabbbbcccc                                 |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
			})

			-- change choice once more, this time the fNode should be evaluated again.
			exec_lua("ls.jump(1)")
			exec_lua("ls.change_choice(1)")
			screen:expect({
				grid = [[
			aaaa {3:^bbbb}bbbbaaaa                                 |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
			})
		end
	)

	it("Is correctly indented inside ISN.", function()
		local snip = [[
			s("", {
				isn(1, {
					f(function()
						return {"asdf", "asdf"}
					end, {})
				}, "\t")
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "asdf", "\tasdf" }
		)
	end)

	it("updates dependent nodes.", function()
		exec_lua([[
			ls.snip_expand(s("", {
				i(1, "asdf"),
				c(2, {
					t"eeee",
					f(function(args)
						return args[1]
					end, {1}, {key = "fnode1"}),
				}),
				c(3, {
					t"bbbb",
					f(function(args)
						return args[1]
					end, k("fnode1"))
				})
			}))
		]])
		exec_lua("ls.jump(1) ls.change_choice(1)")
		screen:expect({
			grid = [[
			asdf^asdfbbbb                                      |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
		exec_lua("ls.jump(1) ls.change_choice(1)")
		screen:expect({
			grid = [[
			asdfasdf^asdf                                      |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
		exec_lua("ls.jump(-1) ls.change_choice(1) ls.jump(-1)")
		feed("1234")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			1234^eeeeasdf                                      |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			1234^12341234                                      |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
end)
