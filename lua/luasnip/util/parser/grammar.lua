--- Grammar for snippets as defined by
--- https://code.visualstudio.com/docs/editor/userdefinedsnippets#_grammar
--- Whatever is not a valid tabstop, variable, etc. is treated as text.

local ast = require("luasnip.util.parser.neovim_ast")

local lpeg = vim.lpeg
local C, Cc, Cg, Cs, Ct, P, R, S, V =
	lpeg.C, lpeg.Cc, lpeg.Cg, lpeg.Cs, lpeg.Ct, lpeg.P, lpeg.R, lpeg.S, lpeg.V

--- Match non-empty text up to any of the characters in `targets`.
--- Characters in `targets` and `specials` can be escaped with a backslash. A
--- backslash in front of any other character is regular text.
--- Captures the text as it was written, and without the escaping backslashes.
---@param targets string
---@param specials string
local function text_until(targets, specials)
	local backslash = P("\\")
	local escaped = (backslash / "") * S(targets .. specials)
	local not_escaped = backslash * P(1) ^ -1
	local regular = P(1) - S(targets)
	return C(Cs((escaped + not_escaped + regular) ^ 1))
end

--- Like `text_until`, but may be empty, and only captures the text without
--- backslashes.
local function string_until(targets, specials)
	return text_until(targets, specials) / 2 + Cc("")
end

--- Captures an ast-node for text.
--- If there is a target-character that isn't part of any valid syntax, treat it
--- as text as well, unless it is `last`.
---@param targets string
---@param specials string
---@param last string? Character that ends the text.
local function text(targets, specials, last)
	return text_until(targets, specials)
			/ function(raw, esc)
				return ast.text(esc, raw)
			end
		+ C(P(1) - (last and P(last) or P(false))) / ast.text
end

local int = R("09") ^ 1 / tonumber
local var = C(R("az", "AZ", "__") * R("az", "AZ", "09", "__") ^ 1)

local modifier = P("upcase")
	+ P("downcase")
	+ P("capitalize")
	+ P("camelcase")
	+ P("pascalcase")
local if_text = Cg(string_until("}", "\\"), "if_text")
local else_text = Cg(string_until("}", "\\"), "else_text")
-- include the closing brace in each alternative: if it is missing, the next
-- one has to be tried.
local conditional = P("?")
		* Cg(string_until(":", "\\"), "if_text")
		* P(":")
		* else_text
		* P("}")
	+ P("+") * if_text * P("}")
	+ P("-") * else_text * P("}")
	+ else_text * P("}")

local format = P("$") * int / ast.format
	+ P("${") * int * P("}") / ast.format
	+ P("${") * int * P(":/") * C(modifier) * P("}") / ast.format
	+ P("${") * int * P(":") * Ct(conditional) / ast.format

local transform = P("/")
	* (text_until("/", "\\") / 1)
	* P("/")
	* Ct((format + text("$/", "\\", "/")) ^ 1)
	* P("/")
	* (C(S("ig") ^ 1) + Cc(""))
	/ ast.transform

local children = Ct((V("toplevel") + text("$}", "\\", "}")) ^ 1)

local snippet = P({
	Ct((V("toplevel") + text("$", "}\\")) ^ 1) / ast.snippet,

	toplevel = V("placeholder") + V("tabstop") + V("variable") + V("choice"),

	tabstop = P("$") * int / ast.tabstop
		+ P("${") * int * transform ^ -1 * P("}") / ast.tabstop,

	placeholder = P("${")
		* int
		* P(":")
		* (children + Ct(Cc("") / ast.text))
		* P("}")
		/ ast.placeholder,

	variable = P("$") * var / ast.variable + P("${") * var * (transform + P(
		":"
	) * children) ^ -1 * P("}") / ast.variable,

	choice = P("${") * int * P("|") * Ct(
		(string_until(",|", "") * P(",")) ^ 0 * string_until(",|", "")
	) * P("|}") / ast.choice,
})

local M = {}

---Build the AST for {input}.
---@param input string A snippet as defined in
---                    https://code.visualstudio.com/docs/editor/userdefinedsnippets#_grammar
---@return (Snippet)
function M.parse(input)
	local result = snippet:match(input)
	if not result then
		error("snippet parsing failed.")
	end

	ast.merge_adjacent_text(result)
	return result
end

return M
