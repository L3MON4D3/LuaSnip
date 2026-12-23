local util = require("luasnip.util.util")
local tbl = require("luasnip.util.table")
local session = require("luasnip.session")
local snippet_collection = require("luasnip.session.snippet_collection")
local log = require("luasnip.util.log").new("loaders")

--- Split the content of a file into lines, regardless of its line-endings (dos,
--- unix or mac).
local function split_lines(filestring)
	local lines =
		vim.split(filestring:gsub("\r\n?", "\n"), "\n", { plain = true })
	-- in mac- and unix-files, \r and \n _terminate_ lines, they don't _separate_
	-- them, so there is no additional empty line after the last one.
	if lines[#lines] == "" and not vim.endswith(filestring, "\r\n") then
		lines[#lines] = nil
	end
	return lines
end

local config_dir = vim.env.MYVIMRC
		and vim.fn.fnamemodify(vim.env.MYVIMRC, ":p:h")
	or vim.fn.getcwd()

--- Expand "./" to the directory of the config, and "~" to $HOME.
--- Does not resolve symlinks.
--- @param path string
--- @return string
local function expand_path(path)
	path = path:gsub("^%.([/\\])", function(sep)
		return config_dir .. sep
	end)
	-- unchanged if HOME does not exist (in stripped-down environments).
	path = path:gsub("^~", function()
		return vim.env.HOME
	end)
	return path
end

--- Like `uv.fs_realpath`, but with "/" as separator on all platforms, just like
--- the paths returned by nvim.
--- @param path string
--- @return string? realpath nil if the path does not exist.
local function realpath(path)
	local res = vim.uv.fs_realpath(path)
	return res and vim.fs.normalize(res, { plain = true })
end

--- Get the realpath, or do our best at guessing it if path does not exist yet.
--- @param path string
--- @return string
local function guess_realpath(path)
	return realpath(path)
		or vim.fs.normalize(
			vim.fs.abspath(path, { plain = true }),
			{ plain = true }
		)
end

local function non_nil(v)
	return v ~= nil
end

local function resolve_root_paths(paths, rtp_dirname)
	if not paths then
		paths = vim.api.nvim_get_runtime_file(rtp_dirname, true)
	end

	paths = vim.tbl_map(function(path)
		return realpath(expand_path(path))
	end, paths)
	paths = vim.tbl_filter(non_nil, paths)
	return vim.list.unique(paths)
end

local function resolve_lazy_root_paths(paths)
	paths = vim.tbl_map(function(path)
		return guess_realpath(expand_path(path))
	end, paths)
	return vim.list.unique(paths)
end

local function ft_filter(include, exclude)
	exclude = tbl.list_to_set(exclude)
	-- nil: include everything.
	include = include and tbl.list_to_set(include)

	return function(lang)
		return not exclude[lang] and (not include or include[lang] == true)
	end
end

-- fname must be in the directory-tree below root.
-- collection_root may not end with a path-separator.
-- If both are from "realpath", and fname belongs to the collection, this
-- should be a given.
local function collection_file_ft(collection_root, fname)
	local rel_path = vim.fs.relpath(collection_root, fname) --[[@as string]]

	-- if the file is nested, the name of the directory immediately below the
	-- root is the filetype, otherwise it's the text before the last dot.
	return rel_path:match("^([^/]+)/") or rel_path:match("^(.*)%.")
end

local function make_add_opts(opts)
	return {
		override_priority = opts.override_priority,
		default_priority = opts.default_priority,
	}
end

local function get_load_fts(bufnr)
	local fts = session.config.load_ft_func(bufnr)
	-- also add "all", loaded by all buffers.
	table.insert(fts, "all")

	return vim.list.unique(util.redirect_filetypes(fts))
end

local function add_file_snippets(ft, filename, snippets, autosnippets, add_opts)
	local snip_key = "__snippets__" .. ft .. "__" .. filename
	local autosnip_key = "__autosnippets__" .. ft .. "__" .. filename
	snippet_collection.add_snippets(
		{ [ft] = snippets },
		vim.tbl_extend("keep", {
			type = "snippets",
			key = snip_key,
		}, add_opts)
	)
	snippet_collection.add_snippets(
		{ [ft] = autosnippets },
		vim.tbl_extend("keep", {
			type = "autosnippets",
			key = autosnip_key,
		}, add_opts)
	)
	log.info(
		"Adding %s snippets and %s autosnippets from %s to ft `%s` with keys %s and %s respectively",
		#snippets,
		#autosnippets,
		filename,
		ft,
		snip_key,
		autosnip_key
	)
end

--- @param paths string[]|string? list of paths, may be comma-separated.
--- @return string[]?
local function normalize_paths(paths)
	if type(paths) == "string" then
		paths = vim.split(paths, ",")
	end
	-- don't interpret an empty path (for example due to a trailing comma) as the
	-- current directory.
	return paths
		and vim.tbl_filter(function(path)
			return path ~= ""
		end, paths)
end

local function normalize_opts(opts)
	opts = opts or {}

	return {
		paths = normalize_paths(opts.paths),
		lazy_paths = normalize_paths(opts.lazy_paths) or {},
		include = opts.include,
		exclude = opts.exclude,
		add_opts = make_add_opts(opts),
		-- the default is set in fs_watchers.
		fs_event_providers = opts.fs_event_providers,
	}
end

local function scopestring_to_filetypes(str)
	return vim.split(vim.trim(str), "%s*[.,]%s*")
end

--- Notify the user that loading a snippet file failed
---@param what string
---@param where string
---@param error string
local function msg_user_snippet_load_failed(what, where, error)
	local message = "LuaSnip: "
		.. what
		.. " failed to load snippets from "
		.. where
	local see_more =
		"-> Use `:lua require'luasnip'.log.open()` for more details"
	vim.notify(
		("%s\n: %s\n\n%s"):format(message, error, see_more),
		vim.log.levels.WARN
	)
end

return {
	expand_path = expand_path,
	realpath = realpath,
	guess_realpath = guess_realpath,
	split_lines = split_lines,
	resolve_root_paths = resolve_root_paths,
	resolve_lazy_root_paths = resolve_lazy_root_paths,
	ft_filter = ft_filter,
	make_add_opts = make_add_opts,
	collection_file_ft = collection_file_ft,
	get_load_fts = get_load_fts,
	add_file_snippets = add_file_snippets,
	normalize_opts = normalize_opts,
	scopestring_to_filetypes = scopestring_to_filetypes,
	msg_user_snippet_load_failed = msg_user_snippet_load_failed,
}
