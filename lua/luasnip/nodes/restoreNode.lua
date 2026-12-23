-- restoreNode is implemented similarly to dynamicNode, only that it gets the snippetNode not from some function, but from self.snip.stored[key].

local Node = require("luasnip.nodes.node").Node
local wrap_nodes_in_snippetNode =
	require("luasnip.nodes.snippet").wrap_nodes_in_snippetNode
local SnippetContainer =
	require("luasnip.nodes.snippetContainer").SnippetContainer
local RestoreNode = SnippetContainer:new()
local types = require("luasnip.util.types")
local node_util = require("luasnip.nodes.util")
local extend_decorator = require("luasnip.util.extend_decorator")

local function R(pos, key, nodes, opts)
	-- don't create nested snippetNodes, unnecessary.
	nodes = nodes and wrap_nodes_in_snippetNode(nodes)

	return RestoreNode:new({
		pos = pos,
		key = key,
		mark = nil,
		snip = nodes,
		type = types.restoreNode,
		-- TODO: find out why it's necessary only for this node.
		active = false,
	}, opts)
end
extend_decorator.register(R, { arg_indx = 4 })

function RestoreNode:exit()
	if not self.visible then
		-- already exited.
		return
	end

	self.visible = false
	self.mark:clear()

	-- will be copied on restore, no need to copy here too.
	self.parent.snippet.stored[self.key] = self.snip
	self.snip:exit()
	self.active = false
end

-- set snippetNode for this key here.
function RestoreNode:subsnip_init()
	-- don't overwrite potentially stored snippetNode.
	-- due to metatable, there will always be a node set, but only those set
	-- by it (should) have the is_default set to true.
	if self.parent.snippet.stored[self.key].is_default and self.snip then
		self.parent.snippet.stored[self.key] = self.snip
	end
end

-- will be called when before expansion but after snip.parent was initialized.
-- Get the actual snippetNode here.
function RestoreNode:put_initial(pos)
	local tmp = self.parent.snippet.stored[self.key]

	self:adopt_snip(tmp)

	if vim.bo.expandtab then
		tmp:expand_tabs(vim.fn.shiftwidth(), #self.parent.indentstr)
	end

	tmp:put_initial_with_mark(pos)

	-- no need to call update here, will be done by function calling this
	-- function.

	self.snip = tmp
	self.visible = true
end

function RestoreNode:update()
	self.snip:update()
end

-- *_static-methods can use the stored snippet, since they don't require
-- the snip to actually be inside the restoreNode.
function RestoreNode:get_stored_snip()
	local snip = self.parent.snippet.stored[self.key]
	if not snip.ext_opts then
		-- not yet initialized, this restoreNode is in a choice that was not
		-- visited so far.
		self:init_snip(snip)
	end
	return snip
end

function RestoreNode:update_static()
	self:get_stored_snip():update_static()
end

function RestoreNode:static_init()
	Node.static_init(self)
	self.snip = self.parent.snippet.stored[self.key]
	-- pos should be nil if the restoreNode is inside a choiceNode.
	self.snip.pos = self.pos
	self:init_snip(self.snip)
	self.snip:static_init()
end

function RestoreNode:get_static_text()
	-- cache static_text, no need to recalculate function.
	if not self.static_text then
		self.static_text = self:get_stored_snip():get_static_text()
	end
	return self.static_text
end

function RestoreNode:get_docstring()
	if not self.docstring then
		self.docstring = self:get_stored_snip():get_docstring()
	end
	return self.docstring
end

-- will be restored through other means.
function RestoreNode:update_restore()
	self.snip:update_restore()
end

function RestoreNode:resolve_position(position)
	-- position must be 0, there are no other options.
	return self.snip
end

function RestoreNode:is_interactive()
	-- shouldn't be called, but revisit this once is_interactive is used in
	-- places other than lsp-snippets.
	return true
end

function RestoreNode:extmarks_valid()
	return node_util.generic_extmarks_valid(self, self.snip)
end

function RestoreNode:subtree_do(opts)
	opts.pre(self)
	if self.snip then
		self.snip:subtree_do(opts)
	else
		if opts.static then
			-- try using stored snippet for recursion when static and regular
			-- snip does not exist.
			self.parent.snippet.stored[self.key]:subtree_do(opts)
		end
	end
end

return {
	R = R,
}
