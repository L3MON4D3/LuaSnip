local sn = require("luasnip.nodes.snippet").SN
local t = require("luasnip.nodes.textNode").T

return {
	eval_vim_dynamic = function(vimstring)
		return function()
			-- 'echo'd string is returned to lua.
			return sn(nil, {
				t(
					vim.split(
						vim.api.nvim_exec2(
							"echo " .. vimstring,
							{ output = true }
						).output,
						"\n"
					)
				),
			})
		end
	end,
	copy = function(args)
		return args[1]
	end,
}
