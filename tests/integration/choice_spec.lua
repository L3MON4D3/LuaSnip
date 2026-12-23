local ls_helpers = require("helpers")
local exec_lua, feed = ls_helpers.exec_lua, ls_helpers.feed
local Screen = require("test.functional.ui.screen")
local assert = ls_helpers.assert

describe("ChoiceNode", function()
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

	it("Can change choice.", function()
		local snip = [[
			s("trig", {
				c(1, {
					t"a",
					t"b"
				})
			})
		]]
		assert.eq(exec_lua("return " .. snip .. ":get_static_text()"), { "a" })
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			^a                                                 |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			^b                                                 |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Changed content of choice is restored.", function()
		local snip = [[
			s("trig", {
				c(1, {
					-- parsed as snippetNode.
					{
						i(1, "a"), t" ", c(2, {
											t"a",
											t"b"
										 })
					},
					t"b"
				})
			})
		]]
		assert.eq(
			exec_lua("return " .. snip .. ":get_static_text()"),
			{ "a a" }
		)
		assert.eq(
			exec_lua("return " .. snip .. ":get_docstring()"),
			{ "${1:${${1:a} ${2:a}}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		-- next jump leads to t"a".
		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 1, 1, 2, 1 }
		)
		assert.eq(exec_lua("return ls.get_current_choices()"), {
			"${${1:a} ${2:a}}",
			"b",
		})

		screen:expect({
			grid = [[
			{3:^a} a                                               |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- change text in insertNode.
		feed("c")
		exec_lua("ls.jump(1)")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			c ^b                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- back-jump leads to 1-node.
		assert.eq(
			exec_lua(
				[[return ls.jump_destination(-1).absolute_insert_position]]
			),
			{ 1, 1, 1 }
		)

		-- change choice on outer choiceNode.
		exec_lua("ls.jump(-1)")
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			^b                                                 |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.change_choice(1)")
		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 1, 1, 2, 2 }
		)
		screen:expect({
			grid = [[
			{3:^c} b                                               |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("Choices are indented properly.", function()
		local snip = [[
			s("trig", {
				c(1, {
					t{"a", "a"},
					t{"b", "b"}
				})
			})
		]]

		feed("i<Tab>")
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			        ^a                                         |
			        a                                         |
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			        ^b                                         |
			        b                                         |
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("dynamicNode works in choiceNode.", function()
		local snip = [[
			s("trig", {
				i(1, "a"),
				c(2, {
					d(nil, function(args, snip)
						return sn(nil, { i(1, args[1]) })
					end, 1),
					t"none"
				})
			})
		]]
		assert.eq(exec_lua("return " .. snip .. ":get_static_text()"), { "aa" })
		assert.eq(
			exec_lua("return " .. snip .. ":get_docstring()"),
			{ "${1:a}${2:${${1:a}}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")

		-- next jump leads inside dynamicNode.
		assert.eq(
			exec_lua([[return ls.jump_destination(1).absolute_insert_position]]),
			{ 2, 1, 0, 1 }
		)

		screen:expect({
			grid = [[
			{3:^a}a                                                |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
		feed("b")
		exec_lua("ls.active_update_dependents()")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			b{3:^b}                                                |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
		assert.eq(exec_lua("return ls.get_current_choices()"), {
			"${${1:b}}",
			"none",
		})

		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			b^none                                             |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- won't update, the dynamicNode isn't visible.
		exec_lua("ls.jump(-1)")
		feed("c")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			c^none                                             |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- now changeChoice should show the updated dynamicNode.
		exec_lua("ls.jump(1)")
		exec_lua("ls.change_choice()")
		screen:expect({
			grid = [[
			c{3:^c}                                                |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("get_current_choices works with non-default f/dNode", function()
		exec_lua([[
			ls.snip_expand(s("test", {
				c(1, {
					t"a",
					sn(nil, {f(function()
						return "c"
					end) }),
					t"b",
					f(function()
						return "d"
					end),
					d(nil, function()
						return sn(nil, t"e")
					end)
				})
			}))
		]])

		assert.eq(exec_lua("return ls.get_current_choices()"), {
			"a",
			"${c}",
			"b",
			"d",
			"${e}",
		})
	end)

	it("can depend on choiceNode.", function()
		exec_lua([[
			ls.snip_expand(
				s("sss",{
					c(1, {
					  t("."),
					  t("by bullet points"),
					  t("by creating stories"),
					}, { key = "sum-typ" }),
					f(function(args)
					  local res ={}
					  if string.match(args[1][1],"bullet") then
						table.insert(res, "by-bullet-points")
					  elseif string.match(args[1][1],"stories") then
						table.insert(res, "by-creating-stories")
					  else
						table.insert(res," -->")
					  end
					  return res
					end, k("sum-typ")),
				})
			)
		]])

		screen:expect({
			grid = [[
			^. -->                                             |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
			^by bullet pointsby-bullet-points                  |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("correctly gives current content of choices.", function()
		assert.eq(
			{ "${1:asdf}", "qwer" },
			exec_lua([[
			ls.snip_expand(s("trig", {
				c(1, {
					i(1, "asdf"),
					t"qwer"
				})
			}))
			ls.change_choice()
			return ls.get_current_choices()
		]])
		)
	end)

	it("correctly restores the generated node of a dynamicNode.", function()
		assert.eq(
			{ "${1:${${1:aaa}${2:${1:aaa}}}}$0" },
			exec_lua([[
			snip = s("trig", {
				c(1, {
					r(nil, "restore_key", {
						i(1, "aaa"), d(2, function(args) return sn(nil, {i(1, args[1])}) end, {1}, {snippetstring_args = true})
					}),
					{
						t"a",
						r(1, "restore_key"),
						t"a"
					}
				})
			})
			return snip:get_docstring()
		]])
		)
		exec_lua("ls.snip_expand(snip)")
		feed("qwer")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
    qwer{3:^qwer}                                          |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    a{3:^qwer}qwera                                        |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
	end)

	it("cursor is correctly restored after change", function()
		screen:detach()

		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()

		screen = ls_helpers.new_screen(50, 7)
		screen:set_default_attr_ids({
			[0] = { bold = true, foreground = Screen.colors.Blue },
			[1] = { bold = true, foreground = Screen.colors.Brown },
			[2] = { bold = true },
			[3] = { background = Screen.colors.LightGray },
		})

		exec_lua([=[
			ls.snip_expand(s("trig", {
				c(1, {
					fmt([[
						local {} = function()
							{}
						end
					]], {r(1, "name", i(1, "fname")), sn(2, {t{"aaaa", "bbbb"},r(1, "body", i(1, "fbody"))}) }),
					fmt([[
						local function {}()
							{}
						end
					]], {r(1, "name", i(1, "fname")), r(2, "body", i(1, "fbody"))})
				}, {restore_cursor = true})
			}))
		]=])
		exec_lua("vim.wait(10, function() end)")

		exec_lua("ls.jump(1)")
		feed("asdf<Cr>asdf<Cr>qwer<Cr><Tab>aaaa<Left><Left>")
		screen:expect({
			grid = [[
    local fname = function()                          |
            aaaa                                      |
    bbbbasdf                                          |
    asdf                                              |
    qwer                                              |
            aa^aa                                      |
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    local function fname()                            |
            asdf                                      |
    asdf                                              |
    qwer                                              |
            aa^aa                                      |
    end                                               |
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.jump(-1)")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
    local function fname()                            |
            {3:^asdf}                                      |
    {3:asdf}                                              |
    {3:qwer}                                              |
    {3:        aaaa}                                      |
    end                                               |
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
            aaaa                                      |
    bbbb{3:^asdf}                                          |
    {3:asdf}                                              |
    {3:qwer}                                              |
    {3:        aaaa}                                      |
    end                                               |
    {2:-- SELECT --}                                      |
  ]],
		})
		feed("i<Esc><C-Y>")
		exec_lua("ls.change_choice(1)")
		exec_lua([=[
			ls.snip_expand(s("for", {
				t"for ", c(1, {
					sn(nil, {i(1, "k"), t", ", i(2, "v"), t" in ", c(3, {{t"pairs(",i(1),t")"}, {t"ipairs(",i(1),t")"}, i(nil)}, {restore_cursor = true}) }),
					sn(nil, {i(1, "val"), t" in ", i(2) }),
					sn(nil, {i(1, "i"), t" = ", i(2), t", ", i(3) }),
					fmt([[{} in vim.gsplit({})]], {i(1, "str"), i(2)})
				}, {restore_cursor = true}), t{" do", "\t"}, isn(2, {dl(1, l.LS_SELECT_DEDENT)}, "$PARENT_INDENT\t"), t{"", "end"}
			}))
		]=])
		screen:expect({
			grid = [[
    local function fname()                            |
            for {3:^k}, v in pairs() do                    |
                                                      |
            endi                                      |
    end                                               |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    local function fname()                            |
            for {3:^val} in  do                            |
                                                      |
            endi                                      |
    end                                               |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		exec_lua("ls.jump(1)")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
    local function fname()                            |
            for val in  do                            |
                    ^                                  |
            endi                                      |
    end                                               |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    local fname = function()                          |
            aaaa                                      |
    bbbbfor val in  do                                |
                    ^                                  |
            endi                                      |
    end                                               |
    {2:-- INSERT --}                                      |
  ]],
		})
	end)

	it("select_choice works.", function()
		exec_lua([=[
			ls.snip_expand(s("for", {
				t"for ", c(1, {
					sn(nil, {i(1, "k"), t", ", i(2, "v"), t" in ", c(3, {{t"pairs(",i(1),t")"}, {t"ipairs(",i(1),t")"}, i(nil)}, {restore_cursor = true}) }),
					sn(nil, {i(1, "val"), t" in ", i(2) }),
					sn(nil, {i(1, "i"), t" = ", i(2), t", ", i(3) }),
					fmt([[{} in vim.gsplit({})]], {i(1, "str"), i(2)})
				}, {restore_cursor = true}), t{" do", "\t"}, isn(2, {dl(1, l.LS_SELECT_DEDENT)}, "$PARENT_INDENT\t"), t{"", "end"}
			}))
		]=])
		feed("<cmd>lua require('luasnip.extras.select_choice')()<Cr>2<Cr>")
		screen:expect({
			grid = [[
    for {3:^val} in  do                                    |
                                                      |
    {2:-- SELECT --}                                      |
  ]],
		})
		feed("aa<Left>")
		-- simulate vim.ui.select that modifies the cursor.
		-- Can happen in the wild with plugins like dressing.nvim (although
		-- those usually just leave INSERT), and we would like to prevent it.
		exec_lua([[
			vim.ui.select = function(_,_,cb)
			vim.api.nvim_feedkeys(
				vim.api.nvim_replace_termcodes(
					"<left><left>",
					true,
					false,
					true
				),
				"nix",
				true)

				cb(nil, 2)
			end
		]])
		-- re-selecting correctly highlights text again (test by editing so the test does not pass immediately, without any changes!)
		exec_lua("require('luasnip.extras.select_choice')()")
		screen:expect({
			grid = [[
    for a^a in  do                                     |
                                                      |
    {2:-- INSERT --}                                      |
  ]],
		})
	end)

	it("updates the active node before changing choice.", function()
		exec_lua([[
			ls.setup({
				link_children = true
			})
			ls.snip_expand(s("trig", {
				t":",
				c(1, {
					{r(1, "key", d(1, function(args)
						if not args[1] then
							return sn(nil, {i(1, "aa", {key = "i"})})
						else
							return sn(nil, {i(1, "cc"), i(2, args[1]:gsub("a", "ee"), {key = "i"})})
						end
					end, { opt(k("i")) }, {snippetstring_args = true}))},
					{t".", r(1, "key"), t"."}
				}, {restore_cursor = true}),
				t":"
			}))
		]])
		exec_lua("ls.jump(1)")
		feed("<esc><right><right>i aa <left><left>")
		screen:expect({
			grid = [[
    :ccee a^a ee:                                      |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		-- if we wouldn't update before the change_choice, the last_args of the
		-- restored dynamicNode would not fit its current content, and we'd
		-- lose the text inserted until now due to the update (as opposed to
		-- a proper restore of dynamicNode.snip, which should occur in a
		-- restoreNode).
		exec_lua("ls.change_choice(1)")
		screen:expect({
			grid = [[
    :.ccee ee^ee ee.:                                  |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
		exec_lua("ls.set_choice(2)")
		screen:expect({ unchanged = true })

		-- test some more wild stuff, just because.
		feed("<space><space><left>")
		exec_lua([[
			ls.snip_expand(s("trig", {
				t":",
				c(1, {
					{r(1, "key", d(1, function(args)
						if not args[1] then
							return sn(nil, {i(1, "aa", {key = "i"})})
						else
							return sn(nil, {i(1, "cc"), i(2, args[1]:gsub("a", "ee"), {key = "i"})})
						end
					end, { opt(k("i")) }, {snippetstring_args = true}))},
					{t".", r(1, "key"), t"."}
				}, {restore_cursor = true}),
				t":"
			}))
		]])

		screen:expect([[
  :.ccee ee :{3:^cc}eeee: ee ee.:                        |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])
		exec_lua("ls.jump(1)")
		feed("<esc><right><right>i aa <left><left>")
		exec_lua("ls.set_choice(2)")

		screen:expect([[
  :.ccee ee :.ccee ee^ee ee.: ee ee.:                |
  {0:~                                                 }|
  {2:-- INSERT --}                                      |
]])

		-- reselect outer choiceNode
		exec_lua("ls.jump(-1)")
		exec_lua("ls.jump(-1)")
		exec_lua("ls.jump(-1)")
		exec_lua("ls.jump(1)")
		screen:expect([[
  :.cc{3:^ee ee :.ccee eeee ee.: ee ee}.:                |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])
		exec_lua("ls.change_choice(1)")
		screen:expect([[
  :cc{3:^ee ee :.ccee eeee ee.: ee ee}:                  |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])
		exec_lua("ls.jump(1)")
		exec_lua("ls.jump(1)")
		screen:expect([[
  :ccee ee :.cc{3:^ee eeee ee}.: ee ee:                  |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])
	end)

	it("correctly handles unicode when storing and restoring.", function()
		exec_lua([=[
			ls.snip_expand(
				s("choice", {
					c(1, {
						{t"a ", r(1, "k", i(1)), t" a"},
						{t"bb ", r(1, "k"), t" bb"}
					}, {restore_cursor = true})
				}))
		]=])
		screen:expect([[
  a ^ a                                              |
  {0:~                                                 }|
  {2:-- INSERT --}                                      |
]])
		feed("a  a<left><left>")
		exec_lua([=[
			ls.snip_expand(s("bad", {i(1, "i…i")}))
		]=])
		screen:expect([[
  a a {3:^i…i} a a                                       |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])

		exec_lua("ls.change_choice(1)")
		screen:expect([[
  bb a {3:^i…i} a bb                                     |
  {0:~                                                 }|
  {2:-- SELECT --}                                      |
]])
		feed("<Esc>la")
		screen:expect([[
  bb a i…^i a bb                                     |
  {0:~                                                 }|
  {2:-- INSERT --}                                      |
]])
		exec_lua("ls.change_choice(1)")
		screen:expect([[
  a a i…^i a a                                       |
  {0:~                                                 }|
  {2:-- INSERT --}                                      |
]])
	end)

	it(
		"set_choice with an invalid index does not remove the snippet.",
		function()
			exec_lua([[ls.snip_expand(s("trig", { c(1, { t"a", t"b" }) }))]])
			assert.eq(
				{ false, true },
				exec_lua(
					[[return { (pcall(ls.set_choice, 3)), ls.choice_active() }]]
				)
			)

			exec_lua("ls.set_choice(2)")
			assert.eq("b", exec_lua("return vim.api.nvim_get_current_line()"))
		end
	)
end)
