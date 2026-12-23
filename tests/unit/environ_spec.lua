local ls_helpers = require("helpers")
local exec_lua, exec, assert =
	ls_helpers.exec_lua, ls_helpers.exec, ls_helpers.assert

describe("luasnip.util.environ", function()
	ls_helpers.clear()
	exec("set rtp+=" .. os.getenv("LUASNIP_SOURCE"))

	local function check_not_empty(test_name, namespace_setup, var_name)
		it(test_name, function()
			assert.is_true(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        %s

                                        local env = Environ:new({pos={0, 0},  captures={}, trigger=""})
                                        local result = env["%s"]
                                        return #(result) > 0
                                        ]=]):format(
						namespace_setup,
						var_name
					)
				)
			)
		end)
	end

	local function check_value(test_name, namespace_setup, var_name, val)
		it(test_name, function()
			assert.eq(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        %s

                                        local env = Environ:new({pos={0, 0},  captures={}, trigger=""})
                                        return env["%s"]
                                        ]=]):format(
						namespace_setup,
						var_name
					)
				),
				val
			)
		end)
	end
	local function check_undefined(test_name, namespace_setup, var_name)
		it(test_name, function()
			assert.is_true(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        %s
                                        local env = Environ:new({pos={0, 0},  captures={}, trigger=""})
                                        return env["%s"] == nil
                                        ]=]):format(
						namespace_setup,
						var_name
					)
				)
			)
		end)
	end

	local function check_var_is_eager(
		test_name,
		namespace_setup,
		var_name,
		eager
	)
		it(test_name, function()
			assert.eq(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        %s
                                        local env = Environ:new({pos={0, 0},  captures={}, trigger=""})
                                        return rawget(env, "%s") ~= nil
                                        ]=]):format(
						namespace_setup,
						var_name
					)
				),
				eager
			)
		end)
	end

	local function check(test_name, namespace_setup, var_name, eager, value)
		check_undefined(test_name .. " without initialization", [[]], var_name)
		check_var_is_eager(
			test_name .. " lazyness",
			namespace_setup,
			var_name,
			eager or false
		)
		if value then
			check_value(
				test_name .. " with initialization",
				namespace_setup,
				var_name,
				value
			)
		else
			check_not_empty(
				test_name .. " with initialization",
				namespace_setup,
				var_name
			)
		end
	end

	local function check_fails(test_name, namespace_setup)
		it(test_name .. " MUST fail", function()
			assert.is_false(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        return pcall(function()
                                            %s
                                            end
                                        )
                                        ]=]):format(
						namespace_setup
					)
				)
			)
		end)
	end

	it("workspace-variables use lsp-workspace, or path of the file", function()
		local ws_vars = [[
			local env = require("luasnip.util.environ"):new({
				pos = { 0, 0 }, captures = {}, trigger = ""
			})
			return { env.WORKSPACE_FOLDER, env.WORKSPACE_NAME, env.RELATIVE_FILEPATH }
		]]
		exec("file /some/project/dir/file.txt")
		assert.eq({ "/some/project/dir", "dir", "file.txt" }, exec_lua(ws_vars))
		exec_lua([[
			vim.lsp.buf.list_workspace_folders = function()
				-- first is only a prefix of the name, not a parent.
				return { "/some/pro", "/some/project" }
			end
		]])
		assert.eq(
			{ "/some/project", "project", "dir/file.txt" },
			exec_lua(ws_vars)
		)
	end)

	it("TM_FILENAME_BASE is the filename without its last extension", function()
		for name, base in pairs({
			["file.txt"] = "file",
			["file.tar.gz"] = "file.tar",
			["noext"] = "noext",
			-- only a name, not an extension.
			[".bashrc"] = ".bashrc",
		}) do
			exec("file /some/dir/" .. name)
			assert.eq(
				base,
				exec_lua([[
					return require("luasnip.util.environ"):new({
						pos = { 0, 0 }, captures = {}, trigger = ""
					}).TM_FILENAME_BASE
				]])
			)
		end
	end)

	it("knows which builtin variables are multiline", function()
		assert.eq(
			{ true, true, true, true, false, false },
			exec_lua([[
				local Environ = require("luasnip.util.environ")
				return vim.tbl_map(Environ.is_table, {
					"TM_SELECTED_TEXT",
					"LS_SELECT_DEDENT",
					"LS_TSMATCH",
					"LS_TSCAPTURE_PREFIX",
					"LS_TSDATA",
					"TM_FILENAME",
				})
			]])
		)
		-- the dummy-env used for docstrings has to match.
		assert.eq(
			{ "$TM_SELECTED_TEXT" },
			exec_lua(
				[[return require("luasnip.util.environ").fake().TM_SELECTED_TEXT]]
			)
		)
	end)

	check_not_empty("Has builtin namespace var", [[]], "CURRENT_YEAR")
	check_not_empty(
		"Has a builtin namespace var without _ in its name",
		[[]],
		"UUID"
	)
	check(
		"Simple lazy table",
		[[Environ.env_namespace("TBL", {vars={AGE="120"}} )]],
		"TBL_AGE"
	)
	check(
		"Lazy funtion",
		[[Environ.env_namespace("FN", {vars=function(n) return n end} )]],
		"FN_VAR",
		false,
		"VAR"
	)
	check(
		"Init funtion old api",
		[[Environ.env_namespace("OLD", {init=function(pos) return {POS = table.concat(pos, ',')} end})]],
		"OLD_POS",
		true,
		"0,0"
	)
	check(
		"Init funtion",
		[[Environ.env_namespace("IN", {init=function(info) return {POS = table.concat(info.pos, ',')} end})]],
		"IN_POS",
		true,
		"0,0"
	)
	check(
		"Lazy funtion with eager",
		[[Environ.env_namespace("EG", {vars=function(n) return n end, eager={"VAR"}} )]],
		"EG_VAR",
		true,
		"VAR"
	)

	check_fails(
		"Environ with invalid name",
		[[Environ.env_namespace("TES_T", {vars={AGE="120"}})]]
	)
	check_fails(
		"Environ with invalid name",
		[[Environ.env_namespace("TES_T", {vars={AGE="120"}})]]
	)
	check_fails("Environ without opts", [[Environ.env_namespace("TES_T")]])
	check_fails(
		"Environ without init or vars",
		[[Environ.env_namespace("TES_T", {})]]
	)
	check_fails(
		"Environ with eager but no vars",
		[[Environ.env_namespace("TES_T", {eager={"A"}})]]
	)
	check_fails(
		"Environ with multiline_vars incorrect type",
		[[Environ.env_namespace("TES_T", {var={A='s', multiline_vars = 9 }})]]
	)

	local function check_builtin(var_name, test)
		it("Test builtin " .. var_name, function()
			assert.is_true(
				exec_lua(
					([=[
					local Environ = require("luasnip.util.environ")
                                        local env = Environ:new({pos={0, 0},  captures={"one"}, trigger="trigg"})
                                        local result = env["%s"]
                                        local test = %s
                                        return test(result)
                                        ]=]):format(
						var_name,
						test
					)
				)
			)
		end)
	end

	check_builtin("LS_TRIGGER", [[function(r) return r == "trigg" end]])
	check_builtin("LS_CAPTURE_1", [[function(r) return r == "one" end]])
end)
