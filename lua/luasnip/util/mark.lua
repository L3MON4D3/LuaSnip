local session = require("luasnip.session")
local util = require("luasnip.util.util")

---@class LuaSnip.Mark
local Mark = {}

function Mark:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self
	return o
end

local function set_extmark(pos_begin, pos_end, opts)
	return vim.api.nvim_buf_set_extmark(
		0,
		session.ns_id,
		pos_begin[1],
		pos_begin[2],
		-- override end_* in opts.
		vim.tbl_extend(
			"force",
			opts,
			{ end_row = pos_end[1], end_col = pos_end[2] }
		)
	)
end

-- opts just like in nvim_buf_set_extmark.
local function mark(pos_begin, pos_end, opts)
	return Mark:new({
		id = set_extmark(pos_begin, pos_end, opts),
		-- store opts here, can't be queried using nvim_buf_get_extmark_by_id.
		opts = opts,
	})
end

local function bytecol_to_utfcol(pos)
	local line = vim.api.nvim_buf_get_lines(0, pos[1], pos[1] + 1, false)
	-- line[1]: get_lines returns table.
	return { pos[1], vim.str_utfindex(line[1] or "", "utf-32", pos[2]) }
end

function Mark:pos_begin_end()
	local pos_begin, pos_end = self:pos_begin_end_raw()
	return bytecol_to_utfcol(pos_begin), bytecol_to_utfcol(pos_end)
end

function Mark:pos_begin_end_raw()
	local mark_info = vim.api.nvim_buf_get_extmark_by_id(
		0,
		session.ns_id,
		self.id,
		{ details = true }
	)
	return { mark_info[1], mark_info[2] }, {
		mark_info[3].end_row,
		mark_info[3].end_col,
	}
end

function Mark:pos_begin_raw()
	return vim.api.nvim_buf_get_extmark_by_id(0, session.ns_id, self.id, {})
end

-- returns a copy of `opts`, with the rgravs of this mark.
function Mark:with_own_rgravs(opts)
	return vim.tbl_extend("force", opts, {
		right_gravity = self.opts.right_gravity,
		end_right_gravity = self.opts.end_right_gravity,
	})
end

function Mark:copy_pos_gravs(opts)
	local pos_beg, pos_end = self:pos_begin_end_raw()
	return mark(pos_beg, pos_end, self:with_own_rgravs(opts))
end

function Mark:set_opts(opts)
	local pos_begin, pos_end = self:pos_begin_end_raw()
	vim.api.nvim_buf_del_extmark(0, session.ns_id, self.id)

	self.opts = opts
	-- set new extmark, current behaviour for updating seems inconsistent,
	-- eg. gravs are reset, deco is kept.
	self.id = set_extmark(pos_begin, pos_end, opts)
end

function Mark:set_rgravs(rgrav_left, rgrav_right)
	-- don't update if nothing would change.
	if
		self.opts.right_gravity ~= rgrav_left
		or self.opts.end_right_gravity ~= rgrav_right
	then
		self.opts.right_gravity = rgrav_left
		self.opts.end_right_gravity = rgrav_right
		self:set_opts(self.opts)
	end
end

function Mark:get_rgrav(which)
	if which == -1 then
		return self.opts.right_gravity
	else
		return self.opts.end_right_gravity
	end
end

function Mark:set_rgrav(which, rgrav)
	if which == -1 then
		self:set_rgravs(rgrav, self.opts.end_right_gravity)
	else
		self:set_rgravs(self.opts.right_gravity, rgrav)
	end
end

function Mark:get_endpoint(which)
	-- simpler for now, look into perf here later.
	local l, r = self:pos_begin_end_raw()
	if which == -1 then
		return l
	else
		return r
	end
end

-- change all opts except rgravs.
function Mark:update_opts(opts)
	self:set_opts(self:with_own_rgravs(opts))
end

-- invalidate this mark object only, leave the underlying extmark alone.
function Mark:invalidate()
	self.id = nil
end

function Mark:clear()
	if self.id then
		vim.api.nvim_buf_del_extmark(0, session.ns_id, self.id)
	end
end

return {
	mark = mark,
}
