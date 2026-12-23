local ls_helpers = require("helpers")
local exec_lua, feed = ls_helpers.exec_lua, ls_helpers.feed
local Screen = require("test.functional.ui.screen")
local assert = ls_helpers.assert

describe("RestoreNode", function()
	it("expands tabs in its nodes.", function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()
		exec_lua([[
			vim.bo.expandtab = true
			vim.bo.shiftwidth = 4
		]])
		feed("i    ")
		assert.eq(
			{ "    a   b" },
			exec_lua([[
				ls.snip_expand(s("trig", { r(1, "key", { t"a\tb" }) }))
				return vim.api.nvim_buf_get_lines(0, 0, -1, false)
			]])
		)
	end)
end)

describe("RestoreNode", function()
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

	it("Node is stored+restored with choiceNode.", function()
		local snip = [[
			s("trig", {
				c(1, {
					r(nil, "restore_key", i(1, "aaaa")),
					-- converted to snippetNode.
					{
						t"\"", r(1, "restore_key"), t"\""
					},
					{
						t"'", r(1, "restore_key"), t"'"
					}
				})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "aaaa" }
		)
		assert.eq(
			exec_lua("return " .. snip .. ":get_docstring()"),
			{ "${1:${${1:aaaa}}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			{3:^aaaa}                                              |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- can use get_docstring on inactive restoreNode.
		assert.eq(exec_lua("return ls.get_current_choices()"), {
			[[${${1:aaaa}}]],
			[[${"${${1:aaaa}}"}]],
			[[${'${${1:aaaa}}'}]],
		})

		feed("bbbb")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			"{3:^bbbb}"                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		feed("cccc")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			'{3:^cccc}'                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- make sure the change persisted.
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			{3:^cccc}                                              |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("Node is stored+restored with dynamicNode.", function()
		local snip = [[
			s("trig", {
				i(1, "a"), t" -> ", d(2, function(args, snip)
					return sn(nil, {
						t(args[1]), t" ", r(1, "restore_key", i(1, "aaaa"))
					})
				end, {1})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "a -> a aaaa" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		-- next jump to "aaaa"-insertNode.
		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 2, 0, 1, 0, 1 }
		)

		screen:expect({
			grid = [[
			{3:^a} -> a aaaa                                       |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- change text in restoreNode
		exec_lua("ls.jump(1)")
		feed("bbbb")
		screen:expect({
			grid = [[
			a -> a bbbb^                                       |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- jump into 1 of outer snippet, change it and jump so an update is triggered.
		exec_lua("ls.jump(-1)")
		feed("c")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			c -> c {3:^bbbb}                                       |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("Can restore choice.", function()
		local snip = [[s("trig", {
			c(1, {
				{
					-- insertNode to be able to switch outer choice.
					t"a", i(1), r(2, "restore_key", c(1, {
						t"c",
						t"d"
					})), t"a"
				}, {
					t"b", r(1, "restore_key"), t"b"
				}
			})
		}) ]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "aca" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 1, 1, 2, 0, 1, 1 }
		)

		screen:expect({
			grid = [[
			a^ca                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- change inner choice.
		exec_lua("ls.jump(1)")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			a^da                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- change outer choice, inner choice ("b") should be restored.
		exec_lua("ls.jump(-1)")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			b^db                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Nested restoreNode works.", function()
		local snip = [[
			s("trig", {
				c(1, {
					r(nil, "restore_key", {
						t"aaa: ", r(1, "restore_key_2", i(1, "bbb"))
					}),
					r(1, "restore_key_2")
				})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "aaa: bbb" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			aaa: {3:^bbb}                                          |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- change text for restore_key_2, but inside restore_key.
		feed("ccc")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			{3:^ccc}                                               |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- make sure the text changed in restore_key as well.
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			aaa: {3:^ccc}                                          |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("functionNode in restoreNode works.", function()
		local snip = [[
			s("trig", {
				c(1, {
					r(nil, "restore_key", {
						i(1, "aaa"), f(function(args) return args[1] end, 1)
					}),
					{
						t"a",
						r(1, "restore_key"),
						t"a"
					}
				})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "aaaaaa" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			{3:^aaa}aaa                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- insertNode isn't updated yet...
		feed("bbb")
		screen:expect({
			grid = [[
			bbb^aaa                                            |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- but should be updated after the choice is changed.
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			a{3:^bbb}bbba                                          |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("restoreNode is properly indented.", function()
		local snip = [[
			s("trig", {
				r(1, "restore_key", t{"line 1", "line 2"}),
			})
		]]
		feed("i<Tab>")
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			        line 1                                    |
			        line 2^                                    |
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("dynamicNode works in restoreNode.", function()
		local snip = [[
			s("trig", {
				c(1, {
					r(nil, "restore_key", {
						i(1, "aaa"), d(2, function(args) return sn(nil, { i(1, args[1]) }) end, 1)
					}),
					{
						t"a",
						r(1, "restore_key"),
						t"a"
					}
				})
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "aaaaaa" },
			{ "${1:${${1:aaa}${2:${1:aaa}}}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 1, 1, 0, 2, 0, 1 }
		)

		screen:expect({
			grid = [[
			{3:^aaa}aaa                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		feed("bbb")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			bbb^bbb                                            |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- replace text and change choice, the dNode should be updated.
		feed("<BS><BS><BS>ccc")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			a{3:^ccc}ccca                                          |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("correctly restores snippets (1).", function()
		exec_lua([[
			ls.snip_expand(s("trig", {
				c(1, {
					sn(nil, {t"a: ", r(1, "key", i(1, "asdf"))}),
					sn(nil, {t"b: ", r(1, "key")}),
				}, {restore_cursor = true})
			}))
		]])

		feed(".  .<left><left>")
		exec_lua("ls.lsp_expand('($1)')")
		screen:expect({
			grid = [[
    a: . (^) .                                         |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    b: . (^) .                                         |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
	end)

	it("correctly restores snippets (2).", function()
		exec_lua([[
			ls.setup({link_children = true})
			ls.snip_expand(s("trig", {
				i(1, "asdf"), t" ", d(2, function(args)
					return sn(nil, {
						r(1, "key", i(1, "qq")),
						i(2, args[1])
					})
				end, {1})
			}))
		]])
		exec_lua([[ls.jump(1)]])
		feed(".  .<left><left>")
		exec_lua("ls.lsp_expand('($1)')")
		feed("i")
		screen:expect({
			grid = [[
    asdf . (i^) .asdf                                  |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.jump(-1) ls.jump(-1)")
		feed("qwer")
		exec_lua("ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer . ({3:^i}) .qwer                                  |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
	end)

	-- make sure store and update_restore propagate.
	it("correctly restores snippets (3).", function()
		exec_lua([[
			ls.setup({link_children = true})
			ls.snip_expand(s("trig", {
				i(1, "asdf"), t" ", d(2, function(args)
					return sn(nil, {
						r(1, "key", i(1, "qq")),
						i(2, args[1])
					})
				end, {1})
			}))
		]])
		exec_lua([[ls.jump(1)]])
		feed(".  .<left><left>")
		exec_lua([[
			ls.snip_expand(s("trig", {
				t("("), r(1, "inside_pairs", dl(1, l.LS_SELECT_DEDENT)), t(")")
			}))
		]])
		feed("i")
		screen:expect({
			grid = [[
    asdf . (i^) .asdf                                  |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.jump(-1) ls.jump(-1)")
		feed("qwer")
		exec_lua("ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer . ({3:^i}) .qwer                                  |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
	end)

	-- make sure store and update_restore propagate.
	it("correctly restores snippets (4).", function()
		exec_lua([[
			ls.setup({link_children = true})
			ls.snip_expand(s("trig", {
				i(1, "asdf"), t" ", d(2, function(args)
					return sn(nil, {
						r(1, "key", i(1)),
						i(2, args[1])
					})
				end, {1})
			}))
		]])
		exec_lua([[ls.jump(1)]])

		local function exp()
			exec_lua([[
				ls.snip_expand(s("trig", {
					t("("), r(1, "inside_pairs", dl(1, l.LS_SELECT_DEDENT)), t(")")
				}))
			]])
			feed("i")
		end

		exp()
		exec_lua("ls.jump(1)")
		exp()
		exec_lua("ls.jump(1)")
		exp()
		feed("<space><space>i<left><left>")
		exp()
		exp()
		exp()
		screen:expect({
			grid = [[
    asdf (i)(i)(i (i(i(i^))) i)asdf                    |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		-- 11x to get back to the i1.
		exec_lua("ls.jump(-1) ls.jump(-1) ls.jump(-1)")
		exec_lua("ls.jump(-1) ls.jump(-1) ls.jump(-1)")
		exec_lua("ls.jump(-1) ls.jump(-1) ls.jump(-1)")
		exec_lua("ls.jump(-1) ls.jump(-1)")
		feed("qwer")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
    qwer {3:^(i)(i)(i (i(i(i))) i)}qwer                    |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.jump(1) ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer (i)({3:^i})(i (i(i(i))) i)qwer                    |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.jump(1) ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer (i)(i)(i ({3:^i(i(i))}) i)qwer                    |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.jump(1) ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer (i)(i)(i (i(i(i)^)) i)qwer                    |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.jump(1) ls.jump(1) ls.jump(1) ls.jump(1)")
		screen:expect({
			grid = [[
    qwer (i)(i)(i (i(i(i))) i){3:^qwer}                    |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
	end)

	it(
		"get_current_choices works before the restoreNode is visited.",
		function()
			exec_lua([[
			ls.snip_expand(s("trig", {
				c(1, {
					t"a",
					r(nil, "direct", i(1, "b")),
					{ t"c", r(1, "in_table", {
						i(1, "d"),
						f(function(args) return args[1] end, {1})
					}) },
				}),
			}))
		]])
			local choices = { "a", "${${1:b}}", "${c${${1:d}}}" }
			assert.eq(choices, exec_lua("return ls.get_current_choices()"))

			-- the restoreNodes still work.
			exec_lua("ls.change_choice(2)")
			feed("e")
			exec_lua("ls.change_choice(1) ls.change_choice(-1)")
			assert.eq("cee", exec_lua("return vim.api.nvim_get_current_line()"))
		end
	)
end)
