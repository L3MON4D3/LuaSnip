vim.filetype.add({
	extension = { snippets = "snippets" },
})

local function map(modes, name, method, arg, desc)
	vim.keymap.set(modes, "<Plug>luasnip-" .. name, function()
		require("luasnip")[method](arg)
	end, { silent = true, desc = "LuaSnip: " .. desc })
end

local is = { "i", "s" }
-- stylua: ignore start
map(is, "expand-or-jump", "expand_or_jump", nil, "Expand or jump in the current snippet")
map(is, "expand-snippet", "expand", nil, "Expand the current snippet")
map(is, "next-choice", "change_choice", 1, "Change to the next choice from the choiceNode")
map(is, "prev-choice", "change_choice", -1, "Change to the previous choice from the choiceNode")
map(is, "jump-next", "jump", 1, "Jump to the next node")
map(is, "jump-prev", "jump", -1, "Jump to the previous node")

map({ "n", "!" }, "delete-check", "unlink_current_if_deleted", nil, "Removes current snippet from jumplist")
map({ "", "!" }, "expand-repeat", "expand_repeat", nil, "Repeat last node expansion")
-- stylua: ignore end

vim.api.nvim_create_user_command("LuaSnipUnlinkCurrent", function()
	require("luasnip").unlink_current()
end, { force = true })

vim.api.nvim_create_user_command("LuaSnipListAvailable", function()
	vim.print(require("luasnip").available())
end, { force = true })

require("luasnip.config")._setup()

-- register these during startup so lazy_load will also load filetypes whose
-- events fired only before lazy_load is actually called.
-- (BufWinEnter -> lazy_load() wouldn't load any files without these).
vim.api.nvim_create_augroup("_luasnip_lazy_load", {})
vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
	callback = function(event)
		require("luasnip.loaders").load_lazy_loaded(tonumber(event.buf))
	end,
	group = "_luasnip_lazy_load",
})
