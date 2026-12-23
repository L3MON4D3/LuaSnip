local tbl = require("luasnip.util.table")

local M = {}

--- Time formatting for logs. Defaults to '%X'.
M.time_fmt = "%X"

local level_names = {}
for name, level in pairs(vim.log.levels) do
	level_names[level] = name
end

--- Format `msg` with the remaining arguments.
--- Tables are converted via `tostring`, which evaluates describe-objects.
local function format_msg(msg, ...)
	local args = tbl.pack(...)
	for i = 1, args.n do
		if type(args[i]) == "table" then
			args[i] = tostring(args[i])
		end
	end
	return msg:format(tbl.unpack(args))
end

-- all modules log into the same file, `stdpath("log")/luasnip.log`.
local logger = vim.log.new({
	name = "luasnip",
	level = vim.log.levels.WARN,
	format_func = function(min_level, level, module_name, msg, ...)
		if level < min_level then
			return nil
		end

		-- make sure that whatever code called for logging does not cause an
		-- error.
		local ok, formatted = pcall(format_msg, msg, ...)
		if not ok then
			formatted = ('error while formatting message "%s": %s'):format(
				msg,
				formatted
			)
		end

		return ("[%s][%s] %s: %s\n"):format(
			level_names[level],
			os.date(M.time_fmt),
			module_name,
			(formatted:gsub("\n", "\n      | "))
		)
	end,
})

--- The file path we're currently logging into.
function M.log_location()
	return vim.fs.joinpath(vim.fn.stdpath("log"), "luasnip.log")
end

--- Set the minimum level of messages that are logged.
---@param target_level "error"|"warn"|"info"|"debug"|"none" `"none"` disables
--- all logging.
function M.set_loglevel(target_level)
	local level = target_level == "none" and vim.log.levels.OFF
		or vim.log.levels[target_level:upper()]
	assert(level, "invalid level!")

	logger:set_level(level)
end

local function mk_describe(f)
	local mt = {
		__tostring = function(self)
			return f(tbl.unpack(self))
		end,
	}
	return function(...)
		return setmetatable(tbl.pack(...), mt)
	end
end

-- describe-objects can be passed to the log-functions, and are only evaluated
-- if the message is actually logged.
M.describe = {
	node_buftext = mk_describe(function(node)
		local from, to = node:get_buf_position()
		return vim.inspect(
			vim.api.nvim_buf_get_text(0, from[1], from[2], to[1], to[2], {})
		)
	end),
	node = mk_describe(function(node)
		if not node.parent then
			return ("snippet[trig: %s]"):format(node.trigger)
		else
			local snip_id = node.parent.snippet.trigger
			-- render node readably.
			local node_id = ""
			if node.key then
				node_id = "key: " .. node.key
			elseif node.absolute_insert_position then
				node_id = "insert_pos: "
					.. vim.inspect(node.absolute_insert_position)
			else
				node_id = "pos: " .. vim.inspect(node.absolute_position)
			end
			return ("node[%s, snippet: `%s`]"):format(node_id, snip_id)
		end
	end),
	inspect = mk_describe(function(t, inspect_opts)
		return vim.inspect(t, inspect_opts or {})
	end),
}

--- Create log-functions for a module, these accept the same arguments as
--- `string.format`.
---@param module_name string prepended to all messages.
function M.new(module_name)
	local module_log = {}
	for _, name in ipairs({ "error", "warn", "info", "debug" }) do
		module_log[name] = function(msg, ...)
			logger[name](module_name, msg, ...)
		end
	end
	return module_log
end

function M.open()
	vim.cmd.tabnew(vim.fn.fnameescape(M.log_location()))
end

-- to verify log is working, regardless of the current loglevel.
function M.ping()
	local level = logger:get_level()
	logger:set_level(vim.log.levels.INFO)
	logger.info("log", "pong! (%s)", os.date())
	logger:set_level(level)
end

return M
