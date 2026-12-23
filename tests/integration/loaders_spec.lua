local ls_helpers = require("helpers")
local exec_lua, feed, exec =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.exec
local Screen = require("test.functional.ui.screen")
local assert = ls_helpers.assert

local function for_all_loaders(message, fn)
	for name, load in pairs(ls_helpers.loaders) do
		it(name .. " " .. message, function()
			-- needed for snipmate-loader.
			load("snippets")
			-- triggers actual load for `lazy_load()`s'
			exec("doautocmd Filetype")
			fn()
		end)
	end
end

describe("loaders:", function()
	local screen

	before_each(function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip({ no_snip_globals = true })

		ls_helpers.scratch_prepare()

		screen = ls_helpers.new_screen(50, 5)
		screen:set_default_attr_ids({
			[0] = { bold = true, foreground = Screen.colors.Blue },
			[1] = { bold = true, foreground = Screen.colors.Brown },
			[2] = { bold = true },
			[3] = { background = Screen.colors.LightGray },
		})
	end)

	after_each(function()
		ls_helpers.scratch_clear()

		screen:detach()
	end)

	local function reload_test(message, load_fn, snippet_file, edit_keys)
		it(message, function()
			load_fn()

			-- check unmodified.
			feed("iall1")
			exec_lua("ls.expand()")

			screen:expect({
				grid = [[
				expands? jumps? ^  !                               |
				{0:~                                                 }|
				{0:~                                                 }|
				{0:~                                                 }|
				{2:-- INSERT --}                                      |]],
			})

			-- edit snippet-file to ensure hot-reload works.
			exec(([[
				edit %s
			]]):format(os.getenv("LUASNIP_SOURCE") .. snippet_file))

			-- edit snippet-file, and check for reload.
			feed(edit_keys)

			feed("<Esc>:w<Cr>")
			exec_lua("vim.wait(10, function() end)")
			feed("<C-O>ccall1")

			exec_lua("ls.expand()")

			-- undo changes to snippet-file before checking results.
			feed("<Esc><C-I>u:w<Cr><C-O>")

			-- re-enter current placeholder
			exec_lua("ls.jump(-1)")
			exec_lua("ls.jump( 1)")

			screen:expect({
				grid = [[
				replaces? jumps? ^  !                              |
				{0:~                                                 }|
				{0:~                                                 }|
				{0:~                                                 }|
				{2:-- INSERT --}                                      |]],
			})
		end)
	end

	for_all_loaders("loads `all`-(autotriggered) snippet", function()
		-- expand loaded snippet manually.
		feed("iall1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			expands? jumps? ^  !                               |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		-- every loader has exactly one lua-autosnippet. Make sure it's loaded.
		assert.eq(
			1,
			exec_lua(
				[[return #ls.get_snippets("all", {type = "autosnippets"})]]
			)
		)
	end)

	for_all_loaders("removes all snippets when cleanup is called.", function()
		-- make sure the loader worked.
		feed("iall1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			expands? jumps? ^  !                               |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.cleanup()")
		feed("<Esc>ccall1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			all1^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("cleanup also forgets lazy-loaded collections.", function()
		ls_helpers.loaders["snipmate(lazy)"]("snippets")
		ls_helpers.loaders["vscode(lazy)"]()
		ls_helpers.loaders["lua(lazy)"]()
		exec_lua("ls.cleanup()")
		-- would load the snippets.
		exec("set ft=lua")
		exec('call wait(200, "0")')
		assert.eq(0, exec_lua('return #ls.get_snippets("lua")'))
	end)

	it("Can cache data for files that are created later.", function()
		assert.eq(
			{ 1, 2, 2 },
			exec_lua([[
				local n_fetched = 0
				local cache = require("luasnip.loaders.snippet_cache").new(function()
					n_fetched = n_fetched + 1
					return { snippets = {}, autosnippets = {}, misc = n_fetched }
				end)
				local file = vim.fn.tempname()

				local before = cache:fetch(file).misc
				vim.fn.writefile({}, file)
				local created = cache:fetch(file).misc
				local unchanged = cache:fetch(file).misc
				return { before, created, unchanged }
			]])
		)
	end)

	it("Can lazy-load from multiple sources", function()
		ls_helpers.loaders["snipmate(lazy)"]("snippets")
		ls_helpers.loaders["vscode(lazy)"]()
		ls_helpers.loaders["lua(lazy)"]()
		-- triggers actual load for `lazy_load()`s'
		exec("set ft=lua")
		-- wait a bit for async-operations to finish
		exec('call wait(200, "0")')
		-- one snippet from snipmate, one from vscode.
		assert.eq(3, exec_lua('return #ls.get_snippets("lua")'))
	end)

	it("Can lazy-load from multiple snipmate-collections.", function()
		ls_helpers.loaders["snipmate(lazy)"]("snippets")
		ls_helpers.loaders["snipmate(lazy)"]("snippets1")
		exec("set ft=lua")
		-- triggers actual load for `lazy_load()`s'
		-- wait a bit for async-operations to finish
		exec('call wait(200, "0")')
		-- one snippet from snippets, another from snippets1.
		assert.eq(2, exec_lua('return #ls.get_snippets("lua")'))
	end)

	it("Can load with extends (snipmate)", function()
		ls_helpers.loaders["snipmate(lazy)"]("snippets")
		-- triggers actual load for `lazy_load()`s'
		exec("set ft=vim")
		-- wait a bit for async-operations to finish
		exec('call wait(200, "0")')
		-- one snippet from vim.snippets, one from lua.snippets
		assert.eq(2, exec_lua('return #ls.get_snippets("vim")'))
	end)

	it("separates snippets from different collection for `extends`", function()
		-- load from both snippets (where vim extends lua) and snippets1 (where
		-- it doesn't).
		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_snipmate").load({paths={"%s", "%s"}})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets",
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets1"
			)
		)

		assert.eq(3, exec_lua('return #ls.get_snippets("vim")'))
	end)

	it("lua-loader respects include.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_lua").load({ paths={"%s"}, include = {"all"} }) ]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/lua-snippets/luasnippets"
			)
		)

		exec("set ft=lua")
		feed("itrig2")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			trig2^                                             |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
	it("lua-loader respects exclude.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_lua").load({ paths={"%s"}, exclude = {"lua"} }) ]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/lua-snippets/luasnippets"
			)
		)

		exec("set ft=lua")
		feed("itrig2")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			trig2^                                             |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
	it("snipmate-loader respects include.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_snipmate").load({ paths={"%s"}, include = {"all"} }) ]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		exec("set ft=lua")
		feed("isnipmate_lua1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate_lua1^                                     |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
	it("snipmate-loader respects exclude.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_snipmate").load({ paths={"%s"}, exclude = {"lua"} }) ]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		exec("set ft=lua")
		feed("isnipmate_lua1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate_lua1^                                     |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
	it("vscode-loader respects include.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_vscode").load({ paths={"%s"}, include = {"all"} }) ]],
				os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
			)
		)

		exec("set ft=lua")
		feed("ivscode_lua1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			vscode_lua1^                                       |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)
	it("vscode-loader respects exclude.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_vscode").load({ paths={"%s"}, exclude = {"lua"} }) ]],
				os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
			)
		)

		exec("set ft=lua")
		feed("ivscode_lua1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			vscode_lua1^                                       |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("loads paths with invalid paths ditched (vscode)", function()
		exec_lua(string.format(
			[[require("luasnip.loaders.from_vscode").load({paths={"%s", "%s"}})]],
			os.getenv("LUASNIP_SOURCE") .. "/tests/data/invalid-not-exists",
			os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets" -- has 5 prio snippets
		))

		assert.eq(5, exec_lua('return #ls.get_snippets("prio")'))
	end)

	it("loads paths with invalid paths ditched (lua)", function()
		exec_lua(string.format(
			[[require("luasnip.loaders.from_lua").load({paths={"%s", "%s"}})]],
			os.getenv("LUASNIP_SOURCE") .. "/tests/data/invalid-not-exists",
			os.getenv("LUASNIP_SOURCE")
				.. "/tests/data/lua-snippets/luasnippets" -- has 1 prio snippet
		))

		assert.eq(1, exec_lua('return #ls.get_snippets("prio")'))
	end)

	it("respects {override,default}_priority", function()
		-- just the filetype the test-snippets are added for.
		exec("set ft=prio")

		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_snipmate").load({
					paths={"%s"},
					override_priority = 2000
				})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		feed("iaaaa")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate^                                          |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua(string.format(
			[[require("luasnip.loaders.from_vscode").load({
					paths={"%s"},
					override_priority = 3000
				})]],
			os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
		))

		feed("<Cr>aaaa")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate                                          |
			vscode^                                            |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_snipmate").load({
					paths={"%s"},
					override_priority = 4000
				})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		feed("<Cr>aaaa")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate                                          |
			vscode                                            |
			snipmate^                                          |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_lua").load({
					paths={"%s"},
					default_priority = 5000
				})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/lua-snippets/luasnippets"
			)
		)

		feed("<Cr>aaaa")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			snipmate                                          |
			vscode                                            |
			snipmate                                          |
			lua^                                               |
			{2:-- INSERT --}                                      |]],
		})

		-- make sure that not just the last loaded snippet is triggered.
		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_snipmate").load({
					paths={"%s"},
					default_priority = 4999
				})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		feed("<Cr>aaaa")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			vscode                                            |
			snipmate                                          |
			lua                                               |
			lua^                                               |
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("vscode-options work.", function()
		ls_helpers.loaders["vscode(rtp)"]()
		exec("set ft=prio")

		feed("ibbbb")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			2^                                                 |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua(string.format(
			[[require("luasnip.loaders.from_vscode").load({
					paths={"%s"},
					default_priority = 2002
				})]],
			os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
		))

		feed("<Cr>bbbb")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			2                                                 |
			3^                                                 |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("snipmate-options work.", function()
		ls_helpers.loaders["snipmate(rtp)"]()
		exec("set ft=prio")

		feed("ibbbb")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			2^                                                 |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_snipmate").load({
					paths={"%s"},
					default_priority = 2002
				})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/snipmate-snippets/snippets"
			)
		)

		feed("<Cr>bbbb")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			2                                                 |
			3^                                                 |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Can load jsonc.", function()
		ls_helpers.loaders["vscode(rtp)"]()

		feed("ijsonc")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			jsonc!!!^                                          |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	reload_test(
		"snipmate-reload works",
		ls_helpers.loaders["snipmate(rtp)"],
		"/tests/data/snipmate-snippets/snippets/all.snippets",
		"<Esc>2jwcereplaces"
	)

	reload_test(
		"vscode-reload works",
		ls_helpers.loaders["vscode(rtp)"],
		"/tests/data/vscode-snippets/snippets/all.json",
		"<Esc>4jwlcereplaces"
	)
	reload_test(
		"vscode-standalone-reload works",
		ls_helpers.loaders["vscode(standalone)"],
		"/tests/data/vscode-standalone.code-snippets",
		"<Esc>11jwlcereplaces"
	)

	reload_test(
		"lua-reload works",
		ls_helpers.loaders["lua(rtp)"],
		"/tests/data/lua-snippets/luasnippets/all.lua",
		"<Esc>jfecereplaces"
	)

	reload_test(
		"snipmate-reload: load symlinked and edit real",
		function()
			exec_lua(
				string.format(
					[[require("luasnip.loaders.from_snipmate").lazy_load({paths="%s"})]],
					os.getenv("LUASNIP_SOURCE")
						.. "/tests/symlinked_data/snipmate-snippets/snippets"
				)
			)
		end,
		"/tests/data/snipmate-snippets/snippets/all.snippets",
		"<Esc>2jwcereplaces"
	)

	reload_test("vscode-reload: load symlinked and edit real", function()
		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_vscode").lazy_load({paths="%s"})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/symlinked_data/vscode-snippets"
			)
		)
	end, "/tests/data/vscode-snippets/snippets/all.json", "<Esc>4jwlcereplaces")

	reload_test("lua-reload: load symlinked and edit real", function()
		exec_lua(
			string.format(
				[[require("luasnip.loaders.from_lua").lazy_load({paths="%s"})]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/symlinked_data/lua-snippets/luasnippets"
			)
		)
	end, "/tests/data/lua-snippets/luasnippets/all.lua", "<Esc>jfecereplaces")

	reload_test(
		"snipmate-reload: load real and edit symlinked",
		function()
			exec_lua(
				string.format(
					[[require("luasnip.loaders.from_snipmate").lazy_load({paths="%s"})]],
					os.getenv("LUASNIP_SOURCE")
						.. "/tests/data/snipmate-snippets/snippets"
				)
			)
		end,
		"/tests/symlinked_data/snipmate-snippets/snippets/all.snippets",
		"<Esc>2jwcereplaces"
	)

	reload_test(
		"vscode-reload: load real and edit symlinked",
		function()
			exec_lua(
				string.format(
					[[require("luasnip.loaders.from_vscode").lazy_load({paths="%s"})]],
					os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
				)
			)
		end,
		"/tests/symlinked_data/vscode-snippets/snippets/all.json",
		"<Esc>4jwlcereplaces"
	)

	reload_test(
		"lua-reload: load real and edit symlinked",
		function()
			exec_lua(
				string.format(
					[[require("luasnip.loaders.from_lua").lazy_load({paths="%s"})]],
					os.getenv("LUASNIP_SOURCE")
						.. "/tests/data/lua-snippets/luasnippets"
				)
			)
		end,
		"/tests/symlinked_data/lua-snippets/luasnippets/all.lua",
		"<Esc>jfecereplaces"
	)

	---
	--- Many of the following test will do weird things, like write more than
	--- once, and wait quite often. The delays are added to allow the eventloop
	--- (I guess) to catch up, and process all the autocommands or callbacks
	--- dispatched by the writes.
	--- Multiple writes are sometimes necessary because after the first write,
	--- for some reason, a function called in BufWritePost does not read the
	--- new file contents.
	---
	--- I've never encountered either of these issues in normal usage, so I'm
	--- guessing that they are somehow caused by the testing-framework.
	---

	it("Can load files with `code-snippets`-extension.", function()
		ls_helpers.loaders["vscode(rtp)"]()

		feed("icodesnippets")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			code-snippets!!!^                                  |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("Respects `scope` (vscode-standalone)", function()
		ls_helpers.loaders["vscode(standalone)"]()

		exec("set ft=c")
		feed("ivscode_lua3")
		exec_lua("ls.expand()")
		screen:expect([[
			snip333^                                           |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]])

		exec("set ft=cpp")
		feed("<Cr>vscode_lua4")
		exec_lua("ls.expand()")
		screen:expect([[
			snip333                                           |
			snip444^                                           |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]])

		-- check if invalidation affects the duplicated snippet.
		exec_lua([[ls.get_snippets("c")[1]:invalidate()]])
		exec_lua([[ls.get_snippets("c")[2]:invalidate()]])
		feed("<Cr>vscode_lua3")
		exec_lua("ls.expand()")
		screen:expect([[
			snip333                                           |
			snip444                                           |
			snip333^                                           |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]])

		exec("set ft=c")
		feed("<Cr>vscode_lua3")
		exec_lua("ls.expand()")
		screen:expect([[
			snip333                                           |
			snip444                                           |
			snip333                                           |
			vscode_lua3^                                       |
			{2:-- INSERT --}                                      |]])
	end)

	it("lazy registration works for lua.", function()
		exec_lua(([[
			require("luasnip.loaders.from_lua").load({lazy_paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

		ls_helpers.scratch_edit("snippets/all.lua")

		feed([[ireturn { ls.parser.parse_snippet("asdf", "qwer") }]])
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			{0:^~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		feed("<Esc>:w<Cr>")

		feed("oasdf")
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			asdf^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.expand()")

		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			qwer^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("reload_file for manual updates works.", function()
		-- register loader s.t. no automatic updates are received.
		exec_lua(([[
			require("luasnip.loaders.from_lua").load({ lazy_paths="%s", fs_event_providers = {libuv = false, autocmd = false} })
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

		ls_helpers.scratch_edit("snippets/all.lua")

		feed([[ireturn { ls.parser.parse_snippet("asdf", "qwer") }]])
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			{0:^~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		feed("<Esc>:w<Cr>")
		feed("<Esc>:w<Cr>")
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")

		feed("oasdf")
		exec_lua("ls.expand()")
		-- not loaded automatically.
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			asdf^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		feed("<Esc>dd:w<Cr>")
		feed(":w<Cr>")

		exec_lua(
			([[require("luasnip.loaders").reload_file("%s")]]):format(
				ls_helpers.scratchdir_path .. "/snippets/all.lua"
			)
		)

		feed("oasdf")
		exec_lua("ls.expand()")

		-- expands after reload_file.
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", "qwer") }|
			qwer^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("lazy registration works for snipmate.", function()
		exec_lua(([[
			require("luasnip.loaders.from_snipmate").load({lazy_paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

		ls_helpers.scratch_edit("snippets/all.snippets")

		feed([[isnippet asdf<Cr>    qwer]])
		screen:expect({
			grid = [[
			snippet asdf                                      |
			    qwer^                                          |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		feed("<Esc>:w<Cr>")

		feed("oasdf")
		screen:expect({
			grid = [[
			snippet asdf                                      |
			    qwer                                          |
			asdf^                                              |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		exec_lua("ls.expand()")

		screen:expect({
			grid = [[
			snippet asdf                                      |
			    qwer                                          |
			qwer^                                              |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("lazy registration works for vscode (packages).", function()
		exec_lua(([[
			require("luasnip.loaders.from_vscode").load({lazy_paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

		-- double as quick test for package.jsonc
		ls_helpers.scratch_edit("snippets/package.jsonc")
		exec_lua("vim.wait(100, function() end)")

		feed(
			[[i{ "name": "snippets", "contributes": { "snippets": [{"language": ["all"], "path": "./all.json"}] } }]]
		)
		exec_lua("vim.wait(100, function() end)")
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")

		screen:expect({
			grid = [[
			{ "name": "snippets", "contributes": { "snippets":|
			 [{"language": ["all"], "path": "./all.json"}] } ^}|
			{0:~                                                 }|
			{0:~                                                 }|
			<scratch/snippets/package.jsonc" 1L, 101B written |]],
		})

		ls_helpers.scratch_edit("snippets/all.json")

		feed([[i{"snip": {"prefix": "asdf", "body": ["qwer"]}}]])
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")

		screen:expect({
			grid = [[
			{"snip": {"prefix": "asdf", "body": ["qwer"]}^}    |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			<tests/scratch/snippets/all.json" 1L, 47B written |]],
		})

		feed("oasdf")
		exec_lua("ls.expand()")

		screen:expect({
			grid = [[
			{"snip": {"prefix": "asdf", "body": ["qwer"]}}    |
			qwer^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it(
		"lazy registration works for vscode (standalone .code-snippets).",
		function()
			exec_lua(
				([[
			require("luasnip.loaders.from_vscode").load_standalone({path = "%s", lazy = true})
		]]):format(
					ls_helpers.scratchdir_path .. "/vs/snips.code-snippets"
				)
			)

			ls_helpers.scratch_edit("vs/snips.code-snippets")

			feed([[i{"snip": {"prefix": "asdf", "body": ["qwer"]}}]])
			exec_lua("vim.wait(100, function() end)")
			feed("<Esc>:w<Cr>")
			exec_lua("vim.wait(100, function() end)")

			screen:expect({
				grid = [[
			{"snip": {"prefix": "asdf", "body": ["qwer"]}^}    |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			</scratch/vs/snips.code-snippets" 1L, 47B written |]],
			})

			feed("oasdf")
			exec_lua("ls.expand()")

			screen:expect({
				grid = [[
			{"snip": {"prefix": "asdf", "body": ["qwer"]}}    |
			qwer^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
			})
		end
	)

	it("lua-loader refreshes snippets when dependency is written.", function()
		ls_helpers.scratch_mkdir("snippets")

		exec_lua(([[
			require("luasnip.loaders.from_lua").lazy_load({paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

		-- this file will provide the body of the snippet.
		ls_helpers.scratch_edit("util/a_string.lua")
		feed([[ireturn "qwer"]])
		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")

		ls_helpers.scratch_edit("snippets/all.lua")
		-- extract into variable, so the path does no show up in screen-tests.
		exec_lua(
			([[dependency_file = "%s"]]):format(
				ls_helpers.scratchdir_path .. "/util/a_string.lua"
			)
		)
		feed(
			[[ireturn { ls.parser.parse_snippet("asdf", ls_tracked_dofile(dependency_file)) }]]
		)

		feed("<Esc>:w<Cr>")
		exec_lua("vim.wait(100, function() end)")

		feed("oasdf")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			return { ls.parser.parse_snippet("asdf", ls_tracke|
			d_dofile(dependency_file)) }                      |
			qwer^                                              |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})

		ls_helpers.scratch_edit("util/a_string.lua")
		feed([[<Esc>$bcezxcv]])
		feed("<Esc>:w<Cr>")
		feed("oasdf")

		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			return "zxcv"                                     |
			zxcv^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it(
		"snipmate-loader handles transitive extends, and updates it when changed.",
		function()
			-- setup filetypes A B C D, where A extends B, and C extends D, but B (initially) does not extend C.
			-- If we add this extends, snippets from D should be available in A.
			-- I think if this works, all the "simpler" cases should also work fine. Add more tests if they don't.

			ls_helpers.scratch_mkdir("snippets")
			exec_lua(([[
			require("luasnip.loaders.from_snipmate").lazy_load({paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))

			ls_helpers.scratch_edit("snippets/A.snippets")
			feed([[iextends B<Esc>:w<Cr>]])
			ls_helpers.scratch_edit("snippets/C.snippets")
			feed([[iextends D<Esc>:w<Cr>]])
			ls_helpers.scratch_edit("snippets/D.snippets")
			feed([[isnippet DDDD<Cr>    dddd<Esc>:w<Cr>]])

			ls_helpers.scratch_edit("snippets/B.snippets")
			feed([[iextends C<Esc>:w<Cr>]])

			exec_lua("vim.wait(100, function() end)")

			exec("set ft=A")
			feed("oDDDD")
			exec_lua("ls.expand()")
			screen:expect({
				grid = [[
			extends C                                         |
			dddd^                                              |
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
			})

			-- make sure we know that A receives snippets from 4 files,
			-- A/B/C/D.snippets.
			-- This data is used in the edit_snippet_files-dialog, and this check is
			-- to somewhat ensure it behaves consistently (can't test it directly,
			-- unfortunately, I guess since the test-instance waits for input before
			-- proceeding, but as soon as we give it, we can't check the options :( )
			-- Anyway, this works too, for now.
			assert.eq(
				4,
				exec_lua(
					[[return #vim.tbl_keys(require("luasnip.loaders.data").snipmate_ft_paths["A"]) ]]
				)
			)
		end
	)

	it(
		"Clearing before a lazy collection is loaded will prevent it from loading.",
		function()
			exec_lua(([[
			require("luasnip.loaders.from_snipmate").load({lazy_paths="%s"})
		]]):format(ls_helpers.scratchdir_path .. "/snippets"))
			exec_lua("ls.cleanup()")

			ls_helpers.scratch_edit("snippets/all.snippets")
			feed([[isnippet DDDD<Cr>    dddd<Esc>:w<Cr>]])
			-- make sure snippets are not loaded because of cleanup, and not
			-- because we don't give the test-instance time to load them :D
			exec_lua("vim.wait(100, function() end)")

			feed("oDDDD")
			exec_lua("ls.expand()")
			screen:expect({
				grid = [[
			snippet DDDD                                      |
			    dddd                                          |
			DDDD^                                              |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
			})
		end
	)

	it("vscode retains empty trailing/leading lines.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_vscode").load({ paths={"%s"} }) ]],
				os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
			)
		)

		feed("iemptylinetest")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			                                                  |
			        indented                                  |
			^                                                  |
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("vscode correctly loads files if package.json is symlinked.", function()
		exec_lua(
			string.format(
				[[ require("luasnip.loaders.from_vscode").load({ paths={"%s"} }) ]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/symlink-vscode/snippets"
			)
		)
		feed("iall1")
		exec_lua("ls.expand()")
		screen:expect({
			grid = [[
			expands? jumps?   !^                               |
			{0:~                                                 }|
			{0:~                                                 }|
			{0:~                                                 }|
			{2:-- INSERT --}                                      |]],
		})
	end)

	it("vscode loads each package only once.", function()
		local dir = os.getenv("LUASNIP_SOURCE") .. "/tests/data/vscode-snippets"
		assert.eq(
			1,
			exec_lua(
				[[
					local dir = ...
					require("luasnip.loaders.from_vscode").load({
						paths = { dir, dir .. "/", dir .. "/../vscode-snippets" }
					})
					return #require("luasnip.loaders.data").vscode_package_collections
				]],
				dir
			)
		)
	end)

	it("empty paths are not interpreted as the current directory.", function()
		for _, lazy_paths in ipairs({ "", { "" }, "," }) do
			assert.eq(
				0,
				exec_lua(
					[[
						local lazy_paths, dir = ...
						vim.fn.chdir(dir)
						require("luasnip.loaders.from_lua").load({
							paths = {}, lazy_paths = lazy_paths
						})
						return #require("luasnip.loaders.data").lua_collections
					]],
					lazy_paths,
					os.getenv("LUASNIP_SOURCE")
						.. "/tests/data/lua-snippets/luasnippets"
				)
			)
		end
	end)

	it("only loads loaders that are in use.", function()
		assert.eq(
			{ true, false, false },
			exec_lua(
				[[
					local names = { "from_lua", "from_snipmate", "from_vscode" }
					for _, name in ipairs(names) do
						package.loaded["luasnip.loaders." .. name] = nil
					end
					require("luasnip.loaders.from_lua").lazy_load({ paths = ... })
					vim.cmd("set ft=lua")
					return vim.tbl_map(function(name)
						return package.loaded["luasnip.loaders." .. name] ~= nil
					end, names)
				]],
				os.getenv("LUASNIP_SOURCE")
					.. "/tests/data/lua-snippets/luasnippets"
			)
		)
	end)
end)
