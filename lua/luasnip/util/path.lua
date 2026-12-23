local Path = {}

local uv = vim.uv

-- vim.fs always returns paths with "/", while uv.fs_realpath returns native ones
-- on windows. Since these are compared, consistently use the native separator.
local sep = package.config:sub(1, 1)

function Path.join(...)
	return table.concat({ ... }, sep)
end

function Path.exists(filepath)
	return uv.fs_stat(filepath) and true or false
end

---@param path string
---@return string buffer @content of file
function Path.read_file(path)
	-- permissions: rrr
	local fd = assert(uv.fs_open(path, "r", tonumber("0444", 8)))
	local stat = assert(uv.fs_fstat(fd))
	-- read from offset 0.
	local buf = assert(uv.fs_read(fd, stat.size, 0))
	uv.fs_close(fd)

	return buf
end

local MYCONFIG_ROOT

if vim.env.MYVIMRC then
	MYCONFIG_ROOT = vim.fn.fnamemodify(vim.env.MYVIMRC, ":p:h")
else
	MYCONFIG_ROOT = vim.fn.getcwd()
end

-- sometimes we don't want to resolve symlinks, but handle ~/ and ./
function Path.expand_keep_symlink(filepath)
	-- omit second return-value of :gsub
	local res = filepath:gsub("^[.][/\\]", MYCONFIG_ROOT .. sep)

	-- HOME may not exist in stripped-down environments.
	if vim.env.HOME then
		res = res:gsub("^~", vim.env.HOME)
	end

	return res
end
function Path.expand(filepath)
	return uv.fs_realpath(Path.expand_keep_symlink(filepath))
end

-- do our best at normalizing a non-existing path.
function Path.normalize_nonexisting(filepath, cwd)
	-- plain: ~ and environment-variables are not expanded here.
	local normalized = vim.fs.normalize(
		vim.fs.abspath(filepath, { cwd = cwd, plain = true }),
		{ plain = true }
	)

	-- vim.fs always uses "/", but the paths returned by fs_realpath don't.
	return (normalized:gsub("/", sep))
end

-- do our best at expanding a path that may or may not exist (ie. check if it
-- exists, if so do regular expand, and guess expanded path otherwise)
-- Not the clearest name :/
function Path.expand_maybe_nonexisting(filepath, cwd)
	return Path.expand(filepath)
		or Path.normalize_nonexisting(Path.expand_keep_symlink(filepath), cwd)
end

---Return files and directories in path as a list
---@param root string
---@return string[] files, string[] directories
function Path.scandir(root)
	local files, dirs = {}, {}
	for name, type in vim.fs.dir(root, { plain = true }) do
		local path = Path.join(root, name)
		if type == "link" then
			local stat = uv.fs_stat(path)
			-- nil for broken links.
			type = stat and stat.type
		end
		if type == "file" then
			table.insert(files, path)
		elseif type == "directory" then
			table.insert(dirs, path)
		end
	end
	return files, dirs
end

function Path.components(path)
	return vim.split(path, sep, { plain = true, trimempty = true })
end

---Get parent of a path, without trailing separator
---if path is a directory or does not have a parent, returns nil
---Example:
---  On platforms that use "\\" backslash as path separator, e.g., Windows:
---    Path.parent("C:/project_root/file.txt") -- returns "C:/project_root"
---    Path.parent([[C:\project_root\file.txt]]) -- returns [[C:\project_root]]
---
---    -- the followings return `nil`s
---    Path.parent("C:/")
---    Path.parent([[C:\]])
---    Path.parent([[C:\project_root\]])
---
---  On platforms that use "/" forward slash as path separator, e.g., linux:
---    Path.parent("/project_root/file.txt") returns "/project_root"
---    Path.parent("/file.txt") returns ""
---
---    -- the followings return `nil`s
---    Path.parent("/")
---    Path.parent("/project_root/")
---
---    -- backslash in a valid filename character in linux:
---    Path.parent([[/project_root/\valid\file\name.txt]]) returns "/project_root"
---
---Unlike vim.fs.dirname, this does not change path-separators.
---@param path string
---@param os_sep string? defaults to the separator of this platform.
---@return string?
function Path.parent(path, os_sep)
	if (os_sep or sep) == "/" then
		return path:match("^(.-)/+[^/]+$")
	else
		return path:match("^(.-)[/\\]+[^/\\]+$")
	end
end

-- returns nil if the file does not exist!
Path.normalize = uv.fs_realpath

return Path
