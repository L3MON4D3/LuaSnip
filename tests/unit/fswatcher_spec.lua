local ls_helpers = require("helpers")
local exec_lua = ls_helpers.exec_lua
local mkdir = ls_helpers.scratch_mkdir
local touch = ls_helpers.scratch_touch
local edit = ls_helpers.scratch_edit
local mv = ls_helpers.scratch_mv
local mv_T = ls_helpers.scratch_mv_T
local assert = ls_helpers.assert

describe("fs_events", function()
	before_each(function()
		ls_helpers.clear()

		ls_helpers.session_setup_luasnip()
		ls_helpers.scratch_prepare()

		exec_lua([[ls.log.set_loglevel("debug")]])
	end)
	after_each(function()
		ls_helpers.scratch_clear()
	end)

	it("works with libuv-event-provider.", function()
		mkdir("a")
		mkdir("a/1")
		mkdir("a/2")
		mkdir("a/3")
		touch("a/1/b")
		mkdir("a/3/b/c")
		touch("a/3/b/d")

		exec_lua([[
			seen_files = {
				["a/1/a"] = 0,
				["a/1/b"] = 0,
				["a/3/b/d"] = 0,
				["a/4/a/a"] = 0,
				["a/4/a/b/a"] = 0,
			}
			seen_dirs = {
				["a/1"] = 0,
				["a/2"] = 0,
				["a/3"] = 0,
				["a/3/b"] = 0,
				["a/3/b/c"] = 0,
				["a/4"] = 0,
				["a/4/a"] = 0,
				["a/4/a/b"] = 0,
			}
			changed = {
				["a/1/b"] = 0,
				["a/1/a"] = 0,
			}

			watcher = scratch_tree_watcher("a", 3, {
				new_file = function(path)
					seen_files[path] = seen_files[path] + 1
				end,
				new_dir = function(path)
					seen_dirs[path] = seen_dirs[path] + 1
				end,
				change_file = function(path)
					changed[path] = changed[path] + 1
				end
			}, {lazy=false, fs_event_providers = {libuv = true, autocmd = false} } )
		]])

		-- new file.
		touch("a/1/a")

		-- wait for a/1/a to be recognized...
		exec_lua("vim.wait(10, function() end)")

		-- ... then change and wait again.
		touch("a/1/a")
		touch("a/1/b")

		exec_lua("vim.wait(10, function() end)")

		mkdir("a/4/a")
		touch("a/4/a/a")
		mkdir("a/4/a/b")

		-- this should not be reported, due to depth.
		touch("a/4/a/b/a")

		exec_lua("vim.wait(10, function() end)")

		assert.eq({
			{
				-- files
				["a/1/a"] = 1,
				["a/1/b"] = 1,
				["a/3/b/d"] = 1,
				["a/4/a/a"] = 1,
				["a/4/a/b/a"] = 0,
			},
			{
				-- directories
				["a/1"] = 1,
				["a/2"] = 1,
				["a/3"] = 1,
				["a/3/b"] = 1,
				["a/3/b/c"] = 1,
				["a/4"] = 1,
				["a/4/a"] = 1,
				["a/4/a/b"] = 1,
			},
			{
				-- changed files

				-- this is reported twice, once on create, once on the actual change.
				-- Maybe a small peculiarity to watch out for, but does not seem bad.
				["a/1/a"] = 2,
				["a/1/b"] = 1,
			},
		}, exec_lua([[return {seen_files, seen_dirs, changed}]]))
	end)

	it("works with autocmd-event-provider.", function()
		mkdir("a")
		edit("a/1/b")
		edit("a/3/b/d")

		exec_lua([[
			seen_files = {
				["a/1/a"] = 0,
				["a/1/b"] = 0,
				["a/3/b/d"] = 0,
				["a/4/a/a"] = 0,
				["a/4/a/b/a"] = 0,
			}
			seen_dirs = {
				["a/1"] = 0,
				["a/3"] = 0,
				["a/3/b"] = 0,
				["a/4"] = 0,
				["a/4/a"] = 0,
				["a/4/a/b"] = 0,
			}
			changed = {
				["a/1/b"] = 0,
				["a/1/a"] = 0,
				["a/4/a/a"] = 0,
				["a/4/a/b/a"] = 0
			}

			watcher = scratch_tree_watcher("a", 3, {
				new_file = function(path)
					-- os.execute("echo qwerqwerqwer   " .. path .. " >> asdf")
					seen_files[path] = seen_files[path] + 1
					-- os.execute("echo qwerqwerqwes   " .. path .. " >> asdf")
				end,
				new_dir = function(path)
					-- os.execute("echo qwerqwerqwer" .. path .. " >> asdf")
					seen_dirs[path] = seen_dirs[path] + 1
				end,
				change_file = function(path)
					-- os.execute("echo change " .. path .. " >> asdf")
					changed[path] = changed[path] + 1
				end
			}, {lazy=false, fs_event_providers = {libuv = false, autocmd = true} } )
		]])

		-- new file.
		edit("a/1/a")

		-- wait for a/1/a to be recognized...
		exec_lua("vim.wait(10, function() end)")

		-- ... then change.
		edit("a/1/a")

		edit("a/1/b")

		exec_lua("vim.wait(10, function() end)")

		edit("a/4/a/a")

		-- this should not be reported, due to depth.
		edit("a/4/a/b/a")

		exec_lua("vim.wait(10, function() end)")

		assert.eq({
			{
				["a/1/a"] = 1,
				["a/1/b"] = 1,
				["a/3/b/d"] = 1,
				["a/4/a/a"] = 1,
				["a/4/a/b/a"] = 0,
			},
			{
				["a/1"] = 1,
				["a/3"] = 1,
				["a/3/b"] = 1,
				["a/4"] = 1,
				["a/4/a"] = 1,
				["a/4/a/b"] = 1,
			},
			{
				["a/1/b"] = 1,
				["a/1/a"] = 1,
				["a/4/a/a"] = 1,
				-- to deep.
				["a/4/a/b/a"] = 0,
			},
		}, exec_lua([[return {seen_files, seen_dirs, changed}]]))
	end)

	it("releases all libuv-handles when stopped.", function()
		mkdir("a/1/2")
		touch("a/1/b")

		assert.eq(
			{ 3, 0 },
			exec_lua([[
				local function n_handles()
					local n = 0
					vim.uv.walk(function(handle)
						if handle:get_type() == "fs_event" and not handle:is_closing() then
							n = n + 1
						end
					end)
					return n
				end
				local before = n_handles()

				local watcher = scratch_tree_watcher("a", 3, {}, {
					lazy = false,
					fs_event_providers = { libuv = true, autocmd = false }
				})
				local started = n_handles() - before
				watcher:stop()
				return { started, n_handles() - before }
			]])
		)
	end)

	it("stopping also stops watching subdirectories.", function()
		mkdir("a/1")
		touch("a/1/b")

		exec_lua([[
			changed = 0
			watcher = scratch_tree_watcher("a", 3, {
				change_file = function() changed = changed + 1 end
			}, {lazy=false, fs_event_providers = {libuv = false, autocmd = true} } )
		]])
		edit("a/1/b")
		assert.eq(1, exec_lua("return changed"))
		exec_lua("watcher:stop()")
		edit("a/1/b")
		assert.eq(1, exec_lua("return changed"))
	end)

	it("ignores siblings whose name starts with the root.", function()
		mkdir("a")
		mkdir("a-old")

		exec_lua([[
			seen = {}
			watcher = scratch_tree_watcher("a", 3, {
				new_file = function(path) table.insert(seen, path) end,
				new_dir = function(path) table.insert(seen, path) end,
			}, {lazy=false, fs_event_providers = {libuv = false, autocmd = true} } )
		]])
		edit("a-b")
		edit("a-old/c")
		edit("a/c")
		assert.eq({ "a/c" }, exec_lua("return seen"))
	end)

	it("libuv triggers change on overwriting existing entry.", function()
		mkdir("a")
		touch("a/a")
		touch("a/b")
		mkdir("a/c")
		touch("a/c/e")
		mkdir("a/d")

		exec_lua([[
			changed = {
				["a/a"] = 0,
				["a/b"] = 0,
				["a/c/e"] = 0,
				["a/d/e"] = 0,
			}
			seen = {
				["a/a"] = 0,
				["a/b"] = 0,
				["a/c/e"] = 0,
				["a/d/e"] = 0,
			}

			ls.log.set_loglevel("debug")
			watcher = scratch_tree_watcher("a", 3, {
				change_file = function(path)
					changed[path] = changed[path] + 1
				end,
				new_file = function(path)
					seen[path] = seen[path] + 1
				end
			}, {lazy=false, fs_event_providers = {libuv = true} } )
			ls.log.set_loglevel("warn")
		]])

		-- make sure a/b is marked as changed.
		mv("a/a", "a/b")
		-- make sure a/d/e is seen.
		mv_T("a/c", "a/d")

		assert.eq({
			{
				["a/b"] = 1,
				-- we don't handle file-removal, it's currently out of scope
				-- for the loaders to remove snippets when the file is removed,
				-- so we don't have to handle it here.
				["a/a"] = 0,
				-- both are only created, not changed.
				["a/c/e"] = 0,
				["a/d/e"] = 0,
			},
			{
				["a/a"] = 1,
				["a/b"] = 1,
				["a/c/e"] = 1,
				["a/d/e"] = 1,
			},
		}, exec_lua([[return {changed, seen}]]))
	end)

	it("lazy registration works with libuv.", function()
		mkdir("a")

		exec_lua([[
			seen_files = {
				["a/a/a"] = 0,
			}
			-- won't see any directories, a/a is root.
			changed = {
				["a/a/a"] = 0,
			}

			watcher = scratch_tree_watcher("a/a", 3, {
				new_file = function(path)
					seen_files[path] = seen_files[path] + 1
				end,
				new_dir = function(path)
					seen_dirs[path] = seen_dirs[path] + 1
				end,
				change_file = function(path)
					changed[path] = changed[path] + 1
				end
			}, {lazy=true, fs_event_providers = {libuv = true, autocmd = false} } )
		]])

		mkdir("a/a")
		touch("a/a/a")

		assert.eq({
			{
				["a/a/a"] = 1,
			},
			{
				["a/a/a"] = 1,
			},
		}, exec_lua([[return {seen_files, changed}]]))
	end)

	it("lazy registration works with autocmd.", function()
		mkdir("a")

		exec_lua([[
			seen_files = {
				["a/a/a"] = 0,
			}
			-- won't see any directories, a/a is root.
			changed = {
				["a/a/a"] = 0,
			}

			watcher = scratch_tree_watcher("a/a", 3, {
				new_file = function(path)
					seen_files[path] = seen_files[path] + 1
				end,
				new_dir = function(path)
					seen_dirs[path] = seen_dirs[path] + 1
				end,
				change_file = function(path)
					changed[path] = changed[path] + 1
				end
			}, {lazy=true, fs_event_providers = {libuv = false, autocmd = true} } )
		]])

		edit("a/a/a")

		assert.eq({
			{
				["a/a/a"] = 1,
			},
			{
				["a/a/a"] = 1,
			},
		}, exec_lua([[return {seen_files, changed}]]))
	end)

	it("write_notify reaches path-watchers that only use libuv.", function()
		touch("a")
		assert.eq(
			1,
			exec_lua([[
				local n_changed = 0
				local watcher = scratch_path_watcher("a", {
					change = function() n_changed = n_changed + 1 end
				}, { fs_event_providers = { libuv = true, autocmd = false } })
				require("luasnip.loaders.fs_watchers").write_notify(
					vim.uv.fs_realpath(watcher.path)
				)
				watcher:stop()
				return n_changed
			]])
		)
	end)

	it("can wait for paths immediately below the root-directory.", function()
		assert.is_true(exec_lua([[
			local watcher = require("luasnip.loaders.fs_watchers").path(
				"/luasnip-does-not-exist", {}, { lazy = true }
			)
			watcher:stop()
			return true
		]]))
	end)
end)
