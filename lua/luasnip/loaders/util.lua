local Path = require("luasnip.util.path")
local util = require("luasnip.util.util")
local session = require("luasnip.session")
local snippet_collection = require("luasnip.session.snippet_collection")
local log = require("luasnip.util.log").new("loaders")

local function filetypelist_to_set(list)
	vim.validate("list", list, { "table" }, true)

	if not list then
		return list
	end
	local out = {}
	for _, ft in ipairs(list) do
		out[ft] = true
	end
	return out
end

local function split_lines(filestring)
	local newline_code
	if vim.endswith(filestring, "\r\n") then -- dos
		newline_code = "\r\n"
	elseif vim.endswith(filestring, "\r") then -- mac
		-- both mac and unix-files contain a trailing newline which would lead
		-- to an additional empty line being read (\r, \n _terminate_ lines, they
		-- don't _separate_ them)
		newline_code = "\r"
		filestring = filestring:sub(1, -2)
	elseif vim.endswith(filestring, "\n") then -- unix
		newline_code = "\n"
		filestring = filestring:sub(1, -2)
	else -- dos
		newline_code = "\r\n"
	end
	return vim.split(filestring, newline_code, { plain = true })
end

local function non_nil(v)
	return v ~= nil
end

local function resolve_root_paths(paths, rtp_dirname)
	if not paths then
		paths = vim.api.nvim_get_runtime_file(rtp_dirname, true)
	end

	paths = vim.tbl_map(Path.expand, paths)
	paths = vim.tbl_filter(non_nil, paths)
	paths = util.deduplicate(paths)

	return paths
end

local function resolve_lazy_root_paths(paths)
	paths = vim.tbl_map(Path.expand_maybe_nonexisting, paths)
	paths = vim.tbl_filter(non_nil, paths)
	paths = util.deduplicate(paths)

	return paths
end

local function ft_filter(include, exclude)
	exclude = filetypelist_to_set(exclude)
	include = filetypelist_to_set(include)

	return function(lang)
		if exclude and exclude[lang] then
			return false
		end
		if include == nil or include[lang] then
			return true
		end
	end
end

-- fname must be in the directory-tree below root.
-- collection_root may not end with a path-separator.
-- If both are from "realpath", and fname belongs to the collection, this
-- should be a given.
local function collection_file_ft(collection_root, fname)
	local collection_components = Path.components(collection_root)
	local fname_components = Path.components(fname)

	if #fname_components == #collection_components + 1 then
		-- if the file is a direct child of the collection-root, get the text
		-- before the last dot.
		return fname_components[#collection_components + 1]:match(
			"(.*)%.[^%.]*"
		)
	else
		-- if the file is nested deeper, the name of the directory immediately
		-- below the root is the filetype.
		return fname_components[#collection_components + 1]
	end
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

	return util.deduplicate(util.redirect_filetypes(fts))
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

local function normalize_opts(opts)
	opts = opts or {}

	local paths = opts.paths
	if type(paths) == "string" then
		paths = vim.split(paths, ",")
	end

	local add_opts = make_add_opts(opts)
	local include = opts.include
	local exclude = opts.exclude
	local lazy_paths = opts.lazy_paths or {}
	if type(lazy_paths) == "string" then
		lazy_paths = vim.split(lazy_paths, ",")
	end

	local fs_event_providers =
		vim.nonnil(opts.fs_event_providers, { autocmd = true, libuv = false })

	return {
		paths = paths,
		lazy_paths = lazy_paths,
		include = include,
		exclude = exclude,
		add_opts = add_opts,
		fs_event_providers = fs_event_providers,
	}
end

local function scopestring_to_filetypes(str)
	local str_trimmed = str:gsub("^%s+", ""):gsub("%s+$", "")
	return vim.split(str_trimmed, "%s*[.,]%s*")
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
