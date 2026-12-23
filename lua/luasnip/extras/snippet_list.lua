local available = require("luasnip").available

local function snip_info(snippet)
	return {
		name = snippet.name,
		trigger = snippet.trigger,
		description = snippet.description,
		wordTrig = snippet.wordTrig and true or false,
		regTrig = snippet.regTrig and true or false,
		docstring = snippet:get_docstring(),
	}
end

local function get_name(buf)
	return "LuaSnip://Snippets"
end

local win_opts = { foldmethod = "indent" }
local buf_opts = { filetype = "lua" }

local function display_split(opts)
	opts = opts or {}
	opts.win_opts = opts.win_opts or win_opts
	opts.buf_opts = opts.buf_opts or buf_opts
	opts.get_name = opts.get_name or get_name

	return function(printer_result)
		-- create and open buffer on right vertical split
		vim.cmd("botright vnew")

		-- get buf and win handle
		local buf = vim.api.nvim_get_current_buf()
		local win = vim.api.nvim_get_current_win()
		local buf_options = vim.bo[buf]

		-- make scratch buffer
		vim.api.nvim_buf_set_name(buf, opts.get_name(buf))
		buf_options.buftype = "nofile"
		buf_options.bufhidden = "wipe"
		buf_options.buflisted = false
		buf_options.swapfile = false
		buf_options.modeline = false

		-- disable diagnostics
		vim.diagnostic.enable(false, { bufnr = buf })

		-- set any extra win and buf opts
		for opt, val in pairs(opts.win_opts) do
			vim.wo[win][opt] = val
		end
		for opt, val in pairs(opts.buf_opts) do
			buf_options[opt] = val
		end

		-- dump snippets
		local replacement = vim.split(printer_result, "\n")
		vim.api.nvim_buf_set_lines(buf, 0, 0, false, replacement)

		-- make it unmodifiable at this point
		buf_options.modifiable = false
	end
end

local function open(opts)
	opts = opts or {}
	opts.snip_info = opts.snip_info or snip_info
	opts.printer = opts.printer or vim.inspect
	opts.display = opts.display or display_split()

	-- load snippets before changing windows/buffers
	local snippets = available(opts.snip_info)

	-- open snippets
	opts.display(opts.printer(snippets))
end

return {
	open = open,
	options = { display = display_split },
}
