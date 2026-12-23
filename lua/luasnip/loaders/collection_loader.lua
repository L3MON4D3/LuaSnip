--- Code shared by all loaders that load collections of snippet-files.

local loader_util = require("luasnip.loaders.util")
local session = require("luasnip.session")
local Data = require("luasnip.loaders.data")
local table_of_tables = require("luasnip.util.table").table_of_tables

local M = {}

--- Add file with some filetype to collection.
--- If the collection is loaded lazily, and the filetype is not active yet, the
--- file is only registered, to be loaded by `do_lazy_load`.
--- @param collection table
--- @param path string
--- @param ft string
--- @param log table
--- @return boolean should_load Whether the file should be loaded immediately.
function M.register_file(collection, path, ft, log)
	if not collection.lazy then
		return true
	end

	if session.loaded_fts[ft] then
		log.info("Filetype `%s` is already active, loading immediately.", ft)
		return true
	end

	log.info(
		"Registering lazy-load-snippets for ft `%s` from file `%s`",
		ft,
		path
	)
	collection.lazy_files[ft][path] = true
	return false
end

--- @class LuaSnip.Loaders.CollectionLoaderOpts
--- @field new_collection function Constructor for a collection.
--- @field collections_key string Collections are stored in this list in
--- `loaders/data.lua`.
--- @field ft_paths_key string The files of each filetype are stored in this
--- table in `loaders/data.lua`.
--- @field get_roots fun(paths: string[]?): string[] Find the roots of all
--- existing collections. If `paths` is nil, search the runtimepath.
--- @field get_lazy_roots fun(paths: string[]): string[] Find the roots of
--- collections which may not exist yet.
--- @field log table

--- Create the functions each loader has to provide.
--- @param opts LuaSnip.Loaders.CollectionLoaderOpts
function M.new(opts)
	local log = opts.log
	local loader = {}

	--- @param lazy boolean Whether the collection should be loaded lazily.
	--- @param load_opts LuaSnip.Loaders.LoadOpts?
	local function load(lazy, load_opts)
		local o = loader_util.normalize_opts(load_opts)

		local roots = opts.get_roots(o.paths)
		local lazy_roots = opts.get_lazy_roots(o.lazy_paths)

		log.info(
			"Found roots `%s` for paths `%s`.",
			vim.inspect(roots),
			vim.inspect(o.paths)
		)
		if o.paths and #o.paths ~= #roots then
			log.warn(
				"Could not resolve all collection-roots for paths `%s`: only found `%s`",
				vim.inspect(o.paths),
				vim.inspect(roots)
			)
		end
		log.info(
			"Determined roots `%s` for lazy_paths `%s`.",
			vim.inspect(lazy_roots),
			vim.inspect(o.lazy_paths)
		)

		local function add_collections(collection_roots, roots_lazy)
			for _, root in ipairs(collection_roots) do
				local ok, coll_or_err = pcall(
					opts.new_collection,
					root,
					lazy,
					o.include,
					o.exclude,
					o.add_opts,
					roots_lazy,
					o.fs_event_providers
				)

				if ok then
					table.insert(Data[opts.collections_key], coll_or_err)
				else
					log.error(
						"Could not create collection at %s: %s",
						root,
						coll_or_err
					)
				end
			end
		end
		add_collections(roots, false)
		add_collections(lazy_roots, true)
	end

	function loader._load_lazy_loaded_ft(ft)
		log.info("Loading lazy-load-snippets for filetype `%s`", ft)

		for _, collection in ipairs(Data[opts.collections_key]) do
			collection:do_lazy_load(ft)
		end
	end

	--- Load collections immediately.
	--- @param load_opts LuaSnip.Loaders.LoadOpts?
	function loader.load(load_opts)
		load(false, load_opts)
	end

	--- Load collections on demand.
	--- @param load_opts LuaSnip.Loaders.LoadOpts?
	function loader.lazy_load(load_opts)
		load(true, load_opts)

		-- load for current buffer on startup.
		for _, ft in
			ipairs(loader_util.get_load_fts(vim.api.nvim_get_current_buf()))
		do
			loader._load_lazy_loaded_ft(ft)
		end
	end

	-- stop all collections, and forget about the files they contain.
	-- Doesn't reset caches, there's no reason to discard the already-loaded
	-- snippets as long as they're unchanged.
	function loader.clean()
		for _, collection in ipairs(Data[opts.collections_key]) do
			collection:stop()
		end
		Data[opts.collections_key] = {}
		Data[opts.ft_paths_key] = table_of_tables()
	end

	return loader
end

return M
