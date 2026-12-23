-- Common base of dynamicNode and restoreNode: both have one child, the
-- snippetNode `self.snip`, which behaves as if it were directly inside the
-- parent of the container.

local Node = require("luasnip.nodes.node").Node
local events = require("luasnip.util.events")

local SnippetContainer = Node:new()

function SnippetContainer:input_enter(_, dry_run)
	if dry_run then
		dry_run.active[self] = true
		return
	end

	self.visited = true
	self.active = true
	self.mark:update_opts(self.ext_opts.active)

	self:event(events.enter)
end

function SnippetContainer:input_leave(_, dry_run)
	if dry_run then
		dry_run.active[self] = false
		return
	end

	self:event(events.leave)

	self.active = false
	self.mark:update_opts(self:get_passive_ext_opts())
end

function SnippetContainer:jump_into(dir, no_move, dry_run)
	-- init dry_run-state for this node.
	self:init_dry_run_active(dry_run)

	if not self:is_active(dry_run) then
		self:input_enter(no_move, dry_run)

		if self.snip then
			return self.snip:jump_into(dir, no_move, dry_run)
		end
		-- without a snippet, this will immediately enter and leave, but IMO
		-- that's expected behaviour.
	end

	self:input_leave(no_move, dry_run)
	return self:neighbour(dir):jump_into(dir, no_move, dry_run)
end

-- The text is inserted by the snippetNode, which is adjusted in put_initial or
-- update.
function SnippetContainer:indent(_) end
function SnippetContainer:expand_tabs(_) end

function SnippetContainer:init_positions(position_so_far)
	Node.init_positions(self, position_so_far)
	-- Reach current snippet as snip_absolute_position..0.
	self.snip_absolute_position = vim.list_extend({}, self.absolute_position)
	table.insert(self.snip_absolute_position, 0)
end

function SnippetContainer:init_insert_positions(position_so_far)
	Node.init_insert_positions(self, position_so_far)
	-- nodes of current snippet should have a 0 before.
	self.snip_absolute_insert_position =
		vim.list_extend({}, self.absolute_insert_position)
	table.insert(self.snip_absolute_insert_position, 0)
end

-- has to be called whenever the position of this node may have changed.
function SnippetContainer:init_snip_positions(snip)
	snip:init_all_positions(
		self.snip_absolute_position,
		self.snip_absolute_insert_position
	)
end

-- initialize `snip` as if it were directly inside the parent of this node.
function SnippetContainer:init_snip(snip)
	snip.parent = self.parent
	snip.snippet = self.parent.snippet

	snip:resolve_child_ext_opts(self.parent.effective_child_ext_opts)
	snip:resolve_node_ext_opts()
	snip:subsnip_init()

	self:init_snip_positions(snip)
end

-- like init_snip, but also makes sure that `snip` can be jumped into and out
-- of.
function SnippetContainer:adopt_snip(snip)
	snip.indx = self.indx
	snip.next = self
	snip.prev = self

	self:init_snip(snip)
end

function SnippetContainer:set_ext_opts(name)
	Node.set_ext_opts(self, name)

	-- might not have been generated (missing nodes).
	if self.snip and self.snip.visible then
		self.snip:set_ext_opts(name)
	end
end

function SnippetContainer:store()
	if self.snip then
		self.snip:store()
	end
end

function SnippetContainer:find_node(predicate, opts)
	if not self.snip then
		return nil
	end
	if predicate(self.snip) then
		return self.snip
	end
	return self.snip:find_node(predicate, opts)
end

function SnippetContainer:subtree_set_pos_rgrav(pos, direction, rgrav)
	Node.subtree_set_pos_rgrav(self, pos, direction, rgrav)
	if self.snip and self.snip.visible then
		self.snip:subtree_set_pos_rgrav(pos, direction, rgrav)
	end
end

function SnippetContainer:subtree_set_rgrav(rgrav)
	Node.subtree_set_rgrav(self, rgrav)
	if self.snip and self.snip.visible then
		self.snip:subtree_set_rgrav(rgrav)
	end
end

function SnippetContainer:subtree_leave_entered()
	if self.active then
		if self.snip then
			self.snip:subtree_leave_entered()
		end
		self:input_leave()
	end
end

return {
	SnippetContainer = SnippetContainer,
}
