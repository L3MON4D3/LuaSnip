local SnippetContainer =
	require("luasnip.nodes.snippetContainer").SnippetContainer
local DynamicNode = SnippetContainer:new()
local node_util = require("luasnip.nodes.util")
local types = require("luasnip.util.types")
local FunctionNode = require("luasnip.nodes.functionNode").FunctionNode
local SnippetNode = require("luasnip.nodes.snippet").SN
local extend_decorator = require("luasnip.util.extend_decorator")
local log = require("luasnip.util.log").new("dynamicNode")
local describe = require("luasnip.util.log").describe
local session = require("luasnip.session")

local function D(pos, fn, args, opts)
	opts = opts or {}

	return DynamicNode:new({
		pos = pos,
		fn = fn,
		args = node_util.wrap_args(args),
		type = types.dynamicNode,
		mark = nil,
		user_args = opts.user_args or {},
		snippetstring_args = opts.snippetstring_args or false,
		active = false,
	}, opts)
end
extend_decorator.register(D, { arg_indx = 4 })

function DynamicNode:get_static_text()
	if self.static_snip then
		return self.static_snip:get_static_text()
	else
		self:update_static()
		if self.static_snip then
			return self.static_snip:get_static_text()
		else
			return { "" }
		end
	end
end

function DynamicNode:get_docstring()
	if not self.docstring then
		if self.static_snip then
			self.docstring = self.static_snip:get_docstring()
		elseif self.snip then
			self.docstring = self.snip:get_docstring()
		else
			self.docstring = { "" }
		end
	end
	return self.docstring
end

-- DynamicNode's don't have static text, only set as visible.
function DynamicNode:put_initial(pos)
	-- if we generated a snippet before, insert it into the buffer now. This
	-- can happen if this dynamicNode was removed (eg. because of a
	-- change_choice or an update to a dynamicNode), and is then reinserted due
	-- to a restoreNode or snippetstring_args.
	--
	-- This procedure is necessary to keep
	if self.snip then
		-- position might (will probably!!) still have changed, so update it
		-- here too (as opposed to only in update).
		self:init_snip_positions(self.snip)
		self.snip:put_initial_with_mark(pos)
	end
	self.visible = true
end

function DynamicNode:jump_into_snippet(no_move)
	self.active = false
	return self:jump_into(1, no_move, false)
end

-- insert `snip` into this node, which has to be empty and focused.
function DynamicNode:put_snip(snip)
	snip.mark = self.mark:copy_pos_gravs(snip:get_passive_ext_opts())

	local from, to = self.mark:pos_begin_end_raw()
	-- inserts nodes with extmarks false,false
	snip:put_initial(from)
	-- adjust gravity in left side of snippet, such that it matches the current
	-- gravity of self.
	snip:subtree_set_pos_rgrav(to, -1, true)

	-- set snip before update_restore, since update_restore involves
	-- calling `focus`, and that needs `snip` to be set.
	-- If it is not set, snip is not reachable via get_nodes_between.
	-- (TODO: This is pretty bad, have to rethink design sometime).
	self.snip = snip

	-- Update, tbh no idea how that could come in handy, but should be done.
	-- Both this and updating the dependents of this node are needed, because
	-- - a node could only depend on nodes outside of snip
	-- - a node outside of snip could depend on one inside of snip
	snip:update_restore()
end

function DynamicNode:update()
	local args = self:get_args()
	local str_args = node_util.str_args(args)
	local effective_args = self.snippetstring_args and args or str_args

	if vim.deep_equal(self.last_args, str_args) then
		-- no update, the args still match.
		log.debug(
			"skipping update of %s due to unchanged args (old: %s, new: %s)",
			describe.node(self),
			describe.inspect(self.last_args),
			describe.inspect(str_args)
		)
		return
	end

	if not self.parent.snippet:extmarks_valid() then
		error("Refusing to update inside a snippet with invalid extmarks")
	end

	local tmp
	local old_state = nil
	if self.snip then
		if not args then
			-- a snippet exists, and we don't have data to update it => abort
			-- update, keep existing snippet.
			log.debug(
				"skipping update of %s due to missing args.",
				describe.node(self)
			)
			return
		end

		-- make sure all nodes store their up-to-date content.
		-- This is relevant if an argnode contains a snippet which contains a
		-- restoreNode: the snippet will be copied and the `self.snip:exit`
		-- will cause a store for the original snippet, but not the copy that
		-- may be inserted into `tmp` by `self.fn`.
		self.snip:store()
		self.snip:subtree_leave_entered()

		old_state = self.snip.old_state
	end

	-- build new snippet before exiting, markers may be needed for
	-- construncting.
	tmp =
		self.fn(effective_args, self.parent, old_state, unpack(self.user_args))

	if self.snip then
		self.snip:exit()
		self.snip = nil

		log.debug(
			"content of %s before update: %s.",
			describe.node(self),
			describe.node_buftext(self)
		)
		-- focuses node.
		self:set_text_raw({ "" })
	else
		-- make sure dynamicNode is focused!
		self:focus()
	end

	log.debug("updating %s", describe.node(self))

	self.last_args = str_args

	tmp.dynamicNode = self
	self:adopt_snip(tmp)

	if vim.bo.expandtab then
		tmp:expand_tabs(vim.fn.shiftwidth(), #self.parent.indentstr)
	end
	tmp:indent(self.parent.indentstr)

	-- sets own extmarks false,true
	-- focus and then set snippetNode-gravity => make sure that
	-- snippetNode-extmark is shifted correctly.
	self:focus()
	self:put_snip(tmp)
	log.debug(
		"content of %s after update: %s.",
		describe.node(self),
		describe.node_buftext(self)
	)

	-- update nodes that depend on this dynamicNode, nodes that are parents
	-- (and thus have changed text after this update), and all of the
	-- children's depedents (since they may have dependents outside this
	-- dynamicNode, who have not yet been updated)
	self:update_dependents({ own = true, children = true, parents = true })
end

local update_errorstring = [[
Error while evaluating dynamicNode@%d for snippet '%s':
%s
 
:h luasnip-docstring for more info]]
function DynamicNode:update_static()
	local args = self:get_static_args()
	local str_args = node_util.str_args(args)
	local effective_args = self.snippetstring_args and args or str_args

	if vim.deep_equal(self.last_static_args, str_args) then
		-- no update, the args still match.
		return
	end

	local tmp, ok
	if self.static_snip then
		if not args then
			-- a snippet exists, don't delete it.
			return
		end

		-- build new snippet before exiting, markers may be needed for construncting.
		ok, tmp = pcall(
			self.fn,
			effective_args,
			self.parent,
			self.static_snip.old_state,
			unpack(self.user_args)
		)
	else
		if not args then
			-- no snippet exists, set an empty one.
			tmp = SnippetNode(nil, {})
		else
			-- also enter node here.
			ok, tmp = pcall(
				self.fn,
				effective_args,
				self.parent,
				nil,
				unpack(self.user_args)
			)
		end
	end
	if not ok then
		print(
			update_errorstring:format(self.indx, self.parent.snippet.name, tmp)
		)
		-- set empty snippet on failure
		tmp = SnippetNode(nil, {})
	end
	self.last_static_args = str_args

	tmp.pos = self.pos
	tmp.dynamicNode = self
	self:adopt_snip(tmp)

	-- do not expand tabs!! This is only necessary if the snippet is inserted
	-- in a buffer, some information is lost if tabs (indent) is replaced with
	-- whitespace.
	-- This might make a difference when another f/dynamicNode depends on this
	-- one, and the function expects expanded tabs... imo the function should
	-- be adjusted to accept any whitespace.
	tmp:indent(self.parent.indentstr)

	tmp:static_init()

	self.static_snip = tmp

	tmp:update_static()
	-- updates own dependents.
	self:update_dependents_static({
		own = true,
		parents = true,
		children = true,
	})
end

function DynamicNode:exit()
	self.visible = false
	self.mark:clear()
	-- check if snip actually exists, may not be the case if
	-- the surrounding snippet was deleted just before.
	if self.snip then
		self.snip:exit()
	end
	self.active = false
end

function DynamicNode:update_restore()
	-- only restore snippet if arg-values still match.
	local args = self:get_args()
	local str_args = node_util.str_args(args)

	-- only insert snip if it is not currently visible!
	if
		self.snip
		and not self.snip.visible
		and vim.deep_equal(str_args, self.last_args)
	then
		-- position might (will probably!!) still have changed, so update it
		-- here too (as opposed to only in update).
		self:init_snip_positions(self.snip)

		-- also focuses node, and sets own extmarks false,true
		self:set_text_raw({ "" })
		self:put_snip(self.snip)
	else
		log.debug(
			"update_restore: rejecting stored data of %s (has snip: %s, snip is visible: %s, old args: %s, new args: %s)",
			describe.node(self),
			self.snip ~= nil,
			self.snip and self.snip.visible,
			describe.inspect(self.last_args),
			describe.inspect(str_args)
		)
		self:update()
	end
end

DynamicNode.make_args_absolute = FunctionNode.make_args_absolute
DynamicNode.set_dependents = FunctionNode.set_dependents

function DynamicNode:resolve_position(position, static)
	-- position must be 0, there are no other options.
	if static then
		return self.static_snip
	else
		return self.snip
	end
end

function DynamicNode:extmarks_valid()
	if self.snip and self.snip.visible then
		return node_util.generic_extmarks_valid(self, self.snip)
	end
	return true
end

function DynamicNode:subtree_do(opts)
	opts.pre(self)
	if opts.static then
		if self.static_snip then
			self.static_snip:subtree_do(opts)
		end
	else
		if self.snip then
			self.snip:subtree_do(opts)
		end
	end
	opts.post(self)
end

return {
	D = D,
}
