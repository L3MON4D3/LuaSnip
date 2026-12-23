local ls_helpers = require("helpers")
local exec_lua, feed, exec, assert =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.exec, ls_helpers.assert

describe("snippet_collection.add/get", function()
	-- apparently clear() needs to run before anything else...
	ls_helpers.clear()
	exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	it("get_id", function()
		local function foo()
			return exec_lua([[
				local s,t = require("luasnip").snippet, require("luasnip").text_node
				local collection = require("luasnip.session.snippet_collection")
				collection.clear_snippets()
				local s1,s2 = s("trig1", t("snippet1")), s("trig2", t("snippet2"))
				local opts = {type="snippets", default_priority=1000}
				collection.add_snippets({["txt"]={s1,s2}}, opts)
				return collection.get_id_snippet(s1.id) == s1
				]])
		end
		assert.no_error(foo)
		assert.is_true(foo())
	end)

	it("get_snippets", function()
		local function foo()
			return exec_lua([[
				local s,t = require("luasnip").snippet, require("luasnip").text_node
				local collection = require("luasnip.session.snippet_collection")
				collection.clear_snippets()
				local s1,s2 = s("trig1", t("snippet1")), s("trig2", t("snippet2"))
				local opts = {type="snippets", default_priority=1000}
				collection.add_snippets({["txt"]={s1,s2}}, opts)
				local r = collection.get_snippets(nil, "snippets")
				assert(getmetatable(r) == nil)
				for _,t in pairs(r) do
					assert(getmetatable(t) == nil)
				end
				r = collection.get_snippets("txt", "snippets")
				assert(getmetatable(r) == nil)
				return #r == 2 and ((r[1] == s1 and r[2] == s2) or (r[1] == s2 and r[2] == s1))
				]])
		end
		assert.no_error(foo)
		assert.is_true(foo())
	end)
end)

describe("enqueued clean_invalidated", function()
	it("runs once for each batch of requests", function()
		ls_helpers.clear()
		ls_helpers.session_setup_luasnip()

		assert.eq(
			2,
			exec_lua([[
				local collection = require("luasnip.session.snippet_collection")
				local enqueueable = require("luasnip.session.enqueueable_operations")
				local runs = 0
				collection.clean_invalidated = function() runs = runs + 1 end
				for _ = 1, 2 do
					enqueueable.clean_invalidated()
					enqueueable.clean_invalidated()
					-- process scheduled callbacks.
					vim.wait(0)
				end
				return runs
			]])
		)
	end)
end)

describe("add_snippets invalidation", function()
	-- apparently clear() needs to run before anything else...
	ls_helpers.clear()
	exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	it("invalidation works", function()
		local function foo()
			return exec_lua([[
					local s,t = require("luasnip").snippet, require("luasnip").text_node
					local collection = require("luasnip.session.snippet_collection")
					collection.clear_snippets()
					local s1,s2 = s("trig1", t("snippet1")), s("trig2", t("snippet2"))
					local opts = {type="snippets", default_priority=1000, key="abc"}
					collection.add_snippets({["txt"]={s1,s2}}, opts)
					collection.clean_invalidated({ inv_limit = -1 })
					local r = collection.get_snippets("nonExistantFT", "snippets")
					]])
		end
		assert.no_error(foo)
	end)
end)
