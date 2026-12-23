local lpeg = vim.lpeg
local P, S = lpeg.P, lpeg.S

local json_string = P('"') * (P("\\") * 1 + (1 - S('"\\'))) ^ 0 * P('"')
local line_comment = P("//") * (1 - S("\r\n")) ^ 0
-- an unclosed comment extends until the end of the file.
local block_comment = P("/*") * (1 - P("*/")) ^ 0 * P("*/") ^ -1
local comment = line_comment + block_comment
local trailing_comma = P(",") * #((S(" \t\r\n") + comment) ^ 0 * S("]}"))

-- strings are matched so their content is not mistaken for a comment or comma.
local to_json =
	lpeg.Cs((json_string + comment / " " + trailing_comma / "" + 1) ^ 0)

local M = {}

--- Decode json that may contain comments and trailing commas.
--- (vim.json.decode can skip comments, but does not allow trailing commas).
---@param str string
---@return any
function M.decode(str)
	return vim.json.decode(to_json:match(str))
end

return M
