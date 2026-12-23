local ls_helpers = require("helpers")
local exec_lua, feed, exec, assert =
	ls_helpers.exec_lua, ls_helpers.feed, ls_helpers.exec, ls_helpers.assert

describe("luasnip.util.directed_graph:", function()
	ls_helpers.clear()
	exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	it("clear_edges removes all edges with the given label", function()
		assert.eq(
			{ "a", "b" },
			exec_lua([[
				local g = require("luasnip.util.directed_graph").new_labeled()
				g:set_edge("a", "b", "label1")
				g:set_edge("a", "c", "label1")
				g:set_edge("a", "b", "label2")
				g:clear_edges("label1")

				local reachable = g:connected_component("a", "Forward")
				table.sort(reachable)
				return reachable
			]])
		)
	end)

	-- count and edges separately because
	-- 1. it's easier and
	-- 2. otherwise (pass only edges) we can't create vertices without edges.
	local function check_topsort(mess, v_count, edges, out_expected)
		it(mess, function()
			local res = exec_lua(
				[[
					local v_count, edges = ...
					verts = {}

					local g = require("luasnip.util.directed_graph").new()
					for i = 1, v_count do
						verts[i] = g:add_vertex()
					end
					for _, edge in ipairs(edges) do
						-- ] ] to not end string.
						g:set_edge(verts[edge[1] ], verts[edge[2] ])
					end

					local sorting = g:topological_sort()

					local graph_verts_reverse =
						require("luasnip.util.util").reverse_lookup(g.vertices)
					-- sorting unsuccessful -> return nil.
					if not sorting then
						return "invalid"
					end
					-- return its index instead of the vertex.
					return vim.tbl_map(function(vert)
						return graph_verts_reverse[vert]
					end, sorting)
				]],
				v_count,
				edges
			)

			-- error(res)
			assert.eq(out_expected, res)
		end)
	end

	check_topsort(
		"simple check with unique sorting.",
		4,
		{ { 1, 2 }, { 2, 3 }, { 3, 4 } },
		{ 1, 2, 3, 4 }
	)
	check_topsort(
		"another simple unique check, with more complicated dependencies.",
		4,
		-- not going to add asciiart here, just draw the graph.
		{ { 3, 1 }, { 3, 2 }, { 4, 2 }, { 2, 1 }, { 3, 4 } },
		{ 3, 4, 2, 1 }
	)
	check_topsort(
		"more 'complicated' check (more edges).",
		5,
		-- draw it.
		{ { 5, 1 }, { 3, 1 }, { 5, 3 }, { 3, 4 }, { 3, 2 }, { 1, 2 }, { 2, 4 } },
		{ 5, 3, 1, 2, 4 }
	)
	check_topsort(
		"finds circles.",
		5,
		{ { 1, 5 }, { 5, 3 }, { 3, 2 }, { 2, 4 }, { 1, 2 }, { 2, 3 } },
		"invalid"
	)
	check_topsort(
		"finds circles again, also with lone points for confusion or something.",
		5,
		{ { 1, 3 }, { 3, 1 }, { 4, 1 }, { 4, 2 }, { 2, 1 } },
		"invalid"
	)
end)
