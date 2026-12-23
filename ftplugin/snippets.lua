-- Filetype plugin for SnipMate snippets (.snippets files)

if vim.b.did_ftplugin then
	return
end
vim.b.did_ftplugin = 1

vim.bo.commentstring = "# %s"

vim.wo[0][0].spell = false
vim.wo[0][0].foldmethod = "expr"
-- comments, `extends` and `priority` are not folded, all other lines that are
-- not indented or empty start a new fold.
vim.wo[0][0].foldexpr =
	[[getline(v:lnum)=~'^#\|^e\|^p'?0:getline(v:lnum)!~'^\t\|^ \|^$'?'>1':1]]

vim.b.undo_ftplugin = "setl commentstring< spell< foldmethod< foldexpr<"
