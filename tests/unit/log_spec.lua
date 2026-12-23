local ls_helpers = require("helpers")
local exec_lua, assert = ls_helpers.exec_lua, ls_helpers.assert

describe("luasnip.util.log", function()
	before_each(function()
		ls_helpers.clear()
		ls_helpers.exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))
		exec_lua([[
			log = require("luasnip.util.log")
			log.time_fmt = "TIME"
			vim.fn.delete(log.log_location())

			function logged(fn)
				fn(log.new("module"))
				local lines = {}
				for _, line in ipairs(vim.fn.readfile(log.log_location())) do
					if not vim.startswith(line, "[START]") then
						table.insert(lines, line)
					end
				end
				return lines
			end
		]])
	end)

	it("only evaluates descriptions if they are logged", function()
		assert.eq(
			{ 1, { "[ERROR][TIME] module: { 1 } nil" } },
			exec_lua([[
				local n_evaluated = 0
				local tracked = setmetatable({}, { __index = function(_, k)
					if k == "parent" then n_evaluated = n_evaluated + 1 end
				end })
				local lines = logged(function(l)
					l.debug("%s", log.describe.node(tracked))
					l.error("%s %s", log.describe.inspect({ 1 }), nil)
				end)
				local _ = tostring(log.describe.node(tracked))
				return { n_evaluated, lines }
			]])
		)
	end)

	it("never causes errors", function()
		local lines = exec_lua([[
			return logged(function(l)
				l.error("%d", "not a number")
				l.error("multiple\nlines")
			end)
		]])
		assert.non_nil(lines[1]:match("error while formatting message"))
		assert.eq(
			{ "[ERROR][TIME] module: multiple", "      | lines" },
			{ lines[#lines - 1], lines[#lines] }
		)
	end)
end)
