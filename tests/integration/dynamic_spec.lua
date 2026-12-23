local ls_helpers = require("helpers")
local exec_lua, feed, assert =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.assert
local Screen = require("test.functional.ui.screen")

describe("DynamicNode", function()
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

	it("The snippet is generated.", function()
		local snip = [[
			s("trig", {
				d(1, function(args, snip)
					return sn(nil, {t"yep"})
				end, {})
			})
		]]
		ls_helpers.static_docstring_test(snip, { "yep" }, { "${1:yep}$0" })
		exec_lua("ls.snip_expand(" .. snip .. ")")

		screen:expect({
			grid = [[
			yep^                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("The snippet is jumped into and indented.", function()
		local snip = [[
			s("trig", {
				d(1, function(args, snip)
					return sn(nil, { t"yep ", i(1, { "line1", "line2" }) })
				end, {})
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "yep line1", "line2" },
			{ "${1:yep ${1:line1", "line2}}$0" }
		)
		feed("i<Tab>")
		exec_lua("ls.snip_expand(" .. snip .. ")")

		-- selected and indented.
		screen:expect({
			grid = [[
			        yep {3:^line1}                                 |
			{3:        line2}                                     |
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("The dynamicNode is updated if argnode changes.", function()
		local snip = [[
			s("trig", {
				i(1, "preset"),
				d(2, function(args, snip)
					return sn(nil, { i(1, args[1]) })
				end, 1)
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "presetpreset" },
			{ "${1:preset}${2:${1:preset}}$0" }
		)

		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			{3:^preset}preset                                      |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- shouldn't be updated yet.
		feed("nomorepreset")
		screen:expect({
			grid = [[
			nomorepreset^preset                                |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			nomorepreset^nomorepreset                          |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- check if it updates after jumping.
		feed("reset")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			nomorepresetreset{3:^nomorepresetreset}                |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
	end)

	it("Multiple argnodes update the dynamicNode correctly as well.", function()
		local snip = [[
			s("trig", {
				i(1, "a"),
				i(2, "b"),
				d(3, function(args, snip)
					return sn(nil, { i(1, args[1][1]..args[2][1]) })
				end, {1, 2})
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "abab" },
			{ "${1:a}${2:b}${3:${1:ab}}$0" }
		)

		exec_lua("ls.snip_expand(" .. snip .. ")")
		-- one char of selection is just the cursor, so no ${3:...}.
		screen:expect({
			grid = [[
			{3:^a}bab                                              |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		feed("c")
		exec_lua("ls.jump(1)")
		screen:expect({
			grid = [[
			c{3:^b}cb                                              |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		feed("d")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			cd^cd                                              |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	-- test this case here because dynamicNode is responsible for setting up everything
	-- for the restoreNode.
	it("restoreNode works in dynamicNode.", function()
		local snip = [[
			s("trig", {
				i(1, "a"),
				d(2, function(args, snip)
					return sn(nil, { t(args[1]), r(1, "restore_key", i(1, "sample_text")) })
				end, 1)
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "aasample_text" },
			{ "${1:a}${2:a${1:${1:sample_text}}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			{3:^a}asample_text                                     |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- change text of insertNode inside restoreNode.
		exec_lua("ls.jump(1)")
		feed("bbb")
		screen:expect({
			grid = [[
			aabbb^                                             |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- update the dynamicNode (by changing text of the first insertNode), the
		-- textNode should change while the insertNode-changes are preserved.
		exec_lua("ls.jump(-1)")
		feed("c")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			c^cbbb                                             |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	-- from #491
	it("dynamicNode propagates indent.", function()
		local snip = [[
			s("fails", d(1, function ()
				return sn(nil, fmt("{}", {f(function () return {"a", "b"} end)}))
			end))
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "a", "b" },
			{ "${1:a", "b}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			a                                                 |
			b^                                                 |
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("dynamicNode works in dynamicNode.", function()
		local snip = [[
			s("trig", {
				i(1, "a"),
				d(2, function(args, snip)
					return sn(nil, { i(1, args[1]), d(2, function(args, snip) return sn(nil, { t(args[1]) }) end, 1) })
				end, {1})
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "aaa" },
			{ "${1:a}${2:${1:a}${2:a}}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			{3:^a}aa                                               |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		-- update inner dynamicNode.
		exec_lua("ls.jump(1)")
		feed("b")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			ab^b                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- update outer dynamicNode.
		exec_lua("ls.jump(-1)")
		feed("c")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			c^cc                                               |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	ls_helpers.check_global_node_refs("nested fNode can depend on outside iNode", {
		first = { 1, "i1" },
	}, function()
		local snip = [[
			s("arg", {
				i(1, "aaa", {key = "i1"}),
				d(2, function()
					return sn(nil, {
						f(function(args)
							return args[1]
						end, {_luasnip_test_resolve("first")})
					})
				end)
			})
		]]
		ls_helpers.static_docstring_test(
			snip,
			{ "aaaaaa" },
			{ "${1:aaa}${2:aaa}$0" }
		)
		exec_lua("ls.snip_expand(" .. snip .. ")")
		screen:expect({
			grid = [[
			{3:^aaa}aaa                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})
		feed("some text")
		exec_lua("ls.active_update_dependents()")
		screen:expect({
			grid = [[
			some text^some text                                |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
		feed("<Esc>cc")
	end)

	ls_helpers.check_global_node_refs(
		"generates correct static text when depending on node generated by dynamicNode",
		{
			first = { { 1, 0, 1 }, "in_dynode" },
		},
		function()
			local snip = [[
		s("trig", {
			-- arg will not be available when the static text is first queried.
			f(function(args) return args[1] end, _luasnip_test_resolve("first")),
			d(1, function(args)
				return sn(nil, {i(1, "argnode-text", {key = "in_dynode"})})
			end, {})
		}) ]]
			ls_helpers.static_docstring_test(
				snip,
				{ "argnode-textargnode-text" },
				{ "argnode-text${1:${1:argnode-text}}$0" }
			)
		end
	)

	it(
		"generates correct static text when using environment variables.",
		function()
			exec_lua([[
                             ls.env_namespace("DYN", {
                                 vars = {ONE = "1", TWO = {"1", "2"}},
                                 multiline_vars = {"TWO"}
                              })
                        ]])
			local snip = [[

			s("trig", {
				d(1, function(args, parent)
					return sn(nil, {
                                            t(parent.snippet.env.DYN_ONE),
                                            t"..", 
                                            t(parent.snippet.env.DYN_TWO),
                                            t"..",
                                            t(tostring(#parent.snippet.env.DYN_TWO)), -- This one behaves as a table
                                            t"..",
                                            t(parent.snippet.env.WTF_YEA),  -- Unknow vars also work
                                        })
				end, {})
			})
                        ]]
			ls_helpers.static_docstring_test(
				snip,
				{ "$DYN_ONE..$DYN_TWO..1..$WTF_YEA" },
				{ "${1:$DYN_ONE..$DYN_TWO..1..$WTF_YEA}$0" }
			)
		end
	)

	it("dynamicNode can depend on itself.", function()
		exec_lua([[
			ls.setup({
				update_events = "TextChangedI"
			})
			ls.snip_expand(s("trig", {
				d(1, function(args)
					if not args[1] then
						return sn(nil, {i(1, "asdf", {key = "ins"})})
					else
						return sn(nil, {i(1, args[1][1]:gsub("a", "e"), {key = "ins"})})
					end
				end, {opt(k("ins"))})
			}))
		]])
		screen:expect({
			grid = [[
    {3:^esdf}                                              |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		feed("aaaaa")
		screen:expect({
			grid = [[
    eeeee^                                             |
    {0:~                                                 }|
    {2:-- INSERT --}                                      |
  ]],
		})
	end)

	it(
		"selected text is selected again after updating (when possible).",
		function()
			assert.eq(
				{ "${1:${1:esdf}}$0" },
				exec_lua([[
			snip = s("trig", {
				d(1, function(args)
					if not args[1] then
						return sn(nil, {i(1, "asdf", {key = "ins"})})
					else
						return sn(nil, {i(1, args[1]:gsub("a", "e"), {key = "ins"})})
					end
				end, {opt(k("ins"))}, {snippetstring_args = true})
			})
			return snip:get_docstring()
		]])
			)
			exec_lua([[
			ls.snip_expand(snip)
		]])
			feed("<Esc>a")
			exec_lua("ls.lsp_expand('${1:asdf}')")
			screen:expect({
				grid = [[
    e{3:^esdf}sdf                                          |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
			})
		end
	)

	it("cursor-position is moved with text-manipulations.", function()
		exec_lua([[
			ls.snip_expand(s("trig", {
				d(1, function(args)
					if not args[1] then
						return sn(nil, {i(1, "asdf", {key = "ins"})})
					else
						return sn(nil, {i(1, args[1]:gsub("a", "ee"), {key = "ins"})})
					end
				end, {opt(k("ins"))}, {snippetstring_args = true})
			}))
		]])

		screen:expect({
			grid = [[
    {3:^eesdf}                                             |
    {0:~                                                 }|
    {2:-- SELECT --}                                      |
  ]],
		})
		feed("aaaaaa<Left><Left><Esc>")
		screen:expect({
			grid = [[
    eeeeee^eeeeee                                      |
    {0:~                                                 }|
                                                      |
  ]],
		})
	end)

	it("can be updated externally, as recommended in the wiki.", function()
		exec_lua([[
			local util = require("luasnip.util.util")
			local node_util = require("luasnip.nodes.util")

			function external_update()
				local current = ls.session.current_nodes[1]
				local dynamic = current
				while not dynamic.dynamicNode do
					dynamic = dynamic.parent
				end
				dynamic = dynamic.dynamicNode

				local insert_pre_call = vim.fn.mode() == "i"
				local cursor_relative = util.pos_sub(
					util.get_cursor_0ind(),
					current.mark:get_endpoint(1)
				)

				node_util.leave_nodes_between(dynamic.snip, current)
				dynamic.user_args[1](dynamic.parent.snippet)
				dynamic.last_args = nil
				dynamic:update()

				local target = dynamic:find_node(function(node)
					return node.key == current.key
				end)
				node_util.enter_nodes_between(dynamic, target)
				if insert_pre_call then
					util.set_cursor_0ind(util.pos_add(
						target.mark:get_endpoint(1),
						cursor_relative
					))
				else
					node_util.select_node(target)
				end
				ls.session.current_nodes[1] = target
			end

			ls.snip_expand(s("trig", {
				t"<", d(1, function(_, snip)
					snip.count = snip.count or 1
					return sn(nil, {
						t(("-"):rep(snip.count)),
						r(1, "content", i(1, "abc", {key = "content"}))
					})
				end, {}, {
					user_args = {function(snip) snip.count = snip.count + 1 end}
				}), t">"
			}))
		]])
		screen:expect({
			grid = [[
			<-{3:^abc}>                                            |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		exec_lua("external_update()")
		screen:expect({
			grid = [[
			<--{3:^abc}>                                           |
			{0:~                                                 }|
			{2:-- SELECT --}                                      |]],
		})

		feed("xyz<Left>")
		exec_lua("external_update()")
		screen:expect({
			grid = [[
			<---xy^z>                                          |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
end)
