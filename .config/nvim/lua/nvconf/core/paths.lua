-- The one place paths are built, cleaned and escaped.
--
-- A path here is a string with forward slashes. normalize() makes one out of anything a user, a
-- tool or an env var hands over: backslashes, doubled slashes, the PowerShell provider prefix
-- (Microsoft.PowerShell.Core\FileSystem::) are dealt with, a UNC path (\\server\share\...)
-- keeps its leading // and nothing is escaped. Escaping happens only where a path goes into an
-- Ex command (ex()) or, rarely, a shell string (shell()); external programs get list-form
-- arguments through core.platform and need none.
--
-- The roots are the env vars the user's paths are written with ({my_notes_path}/x,
-- $env:code_root_dir/x, $HOME/x, ~/x, %USERPROFILE%\x): resolve() expands them, collapse() writes a
-- path back in that form, longest root first. An unset variable is nil, never the string "nil".
--
-- On a work PC a network home may be mapped to a drive letter ($HOMEDRIVE, H:): to_drive() and
-- from_drive() switch between the UNC form and the drive form.
local platform = require('nvconf.core.platform')

local M = {}

local PROVIDER_PREFIX = 'microsoft.powershell.core\\filesystem::'
local UNC_LONG_PREFIX = '^//%?/UNC/' -- \\?\UNC\server\share from a realpath
local LONG_PREFIX = '^//%?/' -- \\?\C:\...
-- the user's own path roots, in the order collapse() prefers when two have the same length
local ROOT_VARS = { 'my_notes_path', 'code_root_dir', 'ps_profile_path', 'conf_dir' }
-- {code_root_dir} stands only for the code dirs below it ({code_root_dir}/dev/x, {code_root_dir}/code/x):
-- on Linux it is the home dir, which must not collapse to it as a whole
local CODE_ROOT_VAR = 'code_root_dir'
M.CODE_ROOT_SUBDIRS = { 'code', 'dev' }
-- the system dirs collapse({ system = true }) writes paths with, per OS (longest value first)
local SYSTEM_VARS = {
  windows = { 'LOCALAPPDATA', 'APPDATA', 'TEMP', 'ProgramData', 'ProgramFiles', 'OneDrive', 'SystemRoot' },
  unix = { 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME' },
}
-- the var collapse() writes the home dir with: nvim's own ~ is not understood by shells
local HOME_VAR = { windows = 'USERPROFILE', unix = 'HOME' }
-- a mapped home drive's share, on a Windows domain PC (\\server\homes$\user)
local HOME_SHARE_VAR = 'HOMESHARE'
local HOME_DRIVE_VAR = 'HOMEDRIVE'
-- HOME first, as nvim expands ~ (on Windows it is often unset: USERPROFILE then)
local HOME_VARS = { 'HOME', 'USERPROFILE' }
-- the env-var forms resolve() expands, tried in this order at each $, { or %
local VAR_FORMS = {
  '^%${([%w_]+)}', -- ${name}
  '^%$[eE][nN][vV]:([%w_]+)', -- $env:name
  '^%$([%a_][%w_]*)', -- $name
  '^{([%w_]+)}', -- {name}
  '^%%([%w_]+)%%', -- %name%
}
local VAR_START = '[%${%%]'
local BRACE_START = '{'
local BRACE_FORM = '^{([%w_]+)}'
local GIT_MARKER = '.git'
-- Windows: a file cannot be replaced while another program has it open (another nvim reading or
-- replacing it, a virus scanner), so the rename is tried again for a moment (N79)
local BUSY_ERRORS = { EPERM = true, EACCES = true, EBUSY = true }
local REPLACE_TRIES = 25
local REPLACE_WAIT_MS = 10
-- placeholder names with a per-OS default for when their env var is unset (the files.json rules,
-- shared with up.ps1, up.sh and my_notes' scripts/files/files_json_common.py): home relative
-- dirs, or absolute ones
local DEFAULT_DIRS = {
  home_dir = { linux = '', windows = '' },
  downloads_dir = { linux = 'Downloads', windows = 'Downloads' },
  wezterm_dir = { linux = '.config/wezterm', windows = '.config/wezterm' },
  local_dir = { linux = 'Documents/local', windows = 'C:/local' },
}

---The value of an env var, trimmed; nil when unset or empty.
---@param name string
---@return string?
function M.env(name)
  local value = os.getenv(name)
  if value == nil then
    return nil
  end
  value = vim.trim(value)
  return value ~= '' and value or nil
end

---A path with forward slashes: the provider prefix stripped, doubled slashes collapsed, a trailing
---slash kept as given. A UNC path keeps its leading //: one written with backslashes
---(\\server\share) on every OS, //server/share on Windows. nil stays nil.
---@param path string?
---@return string?
function M.normalize(path)
  if path == nil then
    return nil
  end
  if path:sub(1, #PROVIDER_PREFIX):lower() == PROVIDER_PREFIX then
    path = path:sub(#PROVIDER_PREFIX + 1)
  end
  local unc = path:sub(1, 2) == '\\\\' or (platform.is_windows and path:match('^[\\/][\\/]') ~= nil)
  path = path:gsub('\\', '/')
  path = path:gsub('/+', '/')
  if unc then
    path = '/' .. path
  end
  return path
end

---Whether path is a UNC path (//server/share/...).
---@param path string
---@return boolean
function M.is_unc(path)
  return M.normalize(path):sub(1, 2) == '//'
end

---Whether path is absolute: /x, C:/x, //server/x.
---@param path string
---@return boolean
function M.is_absolute(path)
  local p = M.normalize(path)
  return p:sub(1, 1) == '/' or p:match('^%a:/') ~= nil
end

---Joins parts with one slash between them, normalized.
---@param ... string
---@return string
function M.join(...)
  local parts = {}
  for _, part in ipairs({ ... }) do
    if part ~= '' then
      table.insert(parts, part)
    end
  end
  return M.normalize(table.concat(parts, '/')) --[[@as string]]
end

---Escapes a path for an Ex command (:edit, :tabedit, :cd, ...): spaces, #, %, ...
---@param path string
---@return string
function M.ex(path)
  return vim.fn.fnameescape(M.normalize(path) --[[@as string]])
end

-- the Ex commands open() takes
M.OPEN = { EDIT = 'edit', TAB = 'tabedit', SPLIT = 'split', VSPLIT = 'vsplit', VDIFF = 'vert diffsplit' }

---Opens a file with an Ex command (default :edit), the path escaped.
---@param path string
---@param cmd? string an M.OPEN command
function M.open(path, cmd)
  vim.cmd((cmd or M.OPEN.EDIT) .. ' ' .. M.ex(path))
end

-- an argument the shell and :! take as it is: letters, digits and . _ / + : @ - (a name such as
-- src/main.c or C:/x/y.txt); anything else is quoted
local SHELL_SAFE = '^[%w._/+:@-]+$'

---An argument for a shell command line ('shell', :!), as Python's shlex.quote does it: as it is
---when it holds only safe characters, else quoted by shellescape(). bang: for a :! command, where
---! % # would be replaced by vim first, so they are escaped too. Prefer platform.run's list form,
---which needs no quoting at all.
---@param arg string
---@param bang? boolean
---@return string
function M.shell(arg, bang)
  if arg:match(SHELL_SAFE) then
    return arg
  end
  return vim.fn.shellescape(arg, bang and 1 or 0)
end

---The path without a trailing slash (a root such as / or C:/ is kept).
---@param path string
---@return string
function M.strip_slash(path)
  if path:match('^%a:/$') or path == '/' or path == '//' then
    return path
  end
  return (path:gsub('/+$', ''))
end

---@class nvconf.Roots
---@field home string
---@field user string?
---@field user_domain string? $UserDomain on Windows, else the user name (the session backups' prefix)
---@field my_notes_path string?
---@field code_root_dir string?
---@field ps_profile_path string?
---@field conf_dir string the dir that holds the nvim config dir: $conf_dir, else stdpath('config')'s parent

local roots_cache ---@type nvconf.Roots?

---The user's path roots, normalized, no trailing slash. Computed once.
---@return nvconf.Roots
function M.roots()
  if roots_cache then
    return roots_cache
  end
  local function root(name)
    local v = M.env(name)
    return v and M.strip_slash(M.normalize(v) --[[@as string]]) or nil
  end
  local home
  for _, name in ipairs(HOME_VARS) do
    home = home or root(name)
  end
  local user = M.env('USER') or M.env('USERNAME')
  roots_cache = {
    home = home or M.strip_slash(M.normalize(vim.uv.os_homedir()) --[[@as string]]),
    user = user,
    user_domain = M.env('UserDomain') or M.env('USERDOMAIN') or user,
    my_notes_path = root('my_notes_path'),
    code_root_dir = root('code_root_dir'),
    ps_profile_path = root('ps_profile_path'),
    conf_dir = root('conf_dir') or M.strip_slash(M.normalize(vim.fs.dirname(vim.fn.stdpath('config'))) --[[@as string]]),
  }
  return roots_cache
end

---The dir the user's code lives in: $code_root_dir, else the home dir. Its dev/ and code/ hold
---the projects (dev/sql/my_sql, dev/x/utils, ...).
---@return string
function M.code_root()
  local roots = M.roots()
  return roots.code_root_dir or roots.home
end

local config_dir ---@type string?

---The config dir (stdpath('config')), normalized.
---@return string
function M.config_dir()
  config_dir = config_dir or M.normalize(vim.fn.stdpath('config')) --[[@as string]]
  return config_dir
end

---Forgets the cached roots (tests, or after changing an env var with :let $x = ...).
function M.reset()
  roots_cache = nil
end

---The value a placeholder name stands for: a root (conf_dir has a default), else the env var.
---@param name string
---@return string?
local function placeholder_value(name)
  local roots = M.roots()
  local lname = name:lower()
  if lname == 'home' or lname == 'userprofile' then
    return roots.home
  end
  for _, var in ipairs(ROOT_VARS) do
    if lname == var then
      return roots[var]
    end
  end
  local v = M.env(name)
  if v then
    return M.strip_slash(M.normalize(v) --[[@as string]])
  end
  local default = DEFAULT_DIRS[lname]
  if default then
    local dir = platform.is_windows and default.windows or default.linux
    return M.is_absolute(dir == '' and '.' or dir) and dir or M.join(roots.home, dir)
  end
  return nil
end

---@class nvconf.ResolveOpts
---@field missing? 'keep'|'empty'|'fail' an unset variable stays as written (default), becomes '',
---or makes resolve() return nil and the variable's name
---@field braces? boolean only {name} placeholders (files.json): no $, % or ~ forms

---Expands the env-var forms in text: {name}, $env:name, ${name}, $name, %name%, and a leading ~.
---A placeholder name without its env var may have a default (home_dir, downloads_dir,
---wezterm_dir, local_dir, conf_dir). Unset variables stay as written (opts.missing: 'empty' drops
---them, 'fail' gives nil and the name). The result is normalized.
---@param text string
---@param opts? nvconf.ResolveOpts
---@return string?, string?
function M.resolve(text, opts)
  opts = opts or {}
  local keep = opts.missing == nil or opts.missing == 'keep'
  local forms = opts.braces and { BRACE_FORM } or VAR_FORMS
  local start = opts.braces and BRACE_START or VAR_START
  if not opts.braces and (text:match('^~[/\\]') or text == '~') then
    text = M.roots().home .. text:sub(2)
  end
  -- one left-to-right pass, so a value holding a $ or % is never expanded again
  local out, i = {}, 1
  while i <= #text do
    local j = text:find(start, i, opts.braces)
    if not j then
      table.insert(out, text:sub(i))
      break
    end
    table.insert(out, text:sub(i, j - 1))
    local stop, value
    for _, form in ipairs(forms) do
      local _, e, name = text:find(form, j)
      if e then
        stop, value = e, placeholder_value(name)
        if value == nil and opts.missing == 'fail' then
          return nil, name
        end
        if value == nil and keep then
          value = text:sub(j, e)
        end
        break
      end
    end
    if stop then
      table.insert(out, value or '')
      i = stop + 1
    else
      table.insert(out, text:sub(j, j))
      i = j + 1
    end
  end
  return M.normalize(table.concat(out)) --[[@as string]]
end

---@class nvconf.CollapseOpts
---@field style? 'brace'|'sh'|'ps' how the user's roots are written: {name}/x (default), $name/x, $env:name/x
---@field home? boolean also the home dir, as the OS's shell writes it: $HOME, on Windows
---$env:USERPROFILE (default true)
---@field system? boolean also the system dirs (SYSTEM_VARS: $env:LOCALAPPDATA, $XDG_CONFIG_HOME, ...),
---as the OS's shell writes them (default false)

---A var as the running OS's shell writes it: $NAME, on Windows $env:NAME.
---@param name string
---@return string
function M.shell_var(name)
  return (platform.is_windows and '$env:' or '$') .. name
end

---The roots collapse() tries, longest value first; equal lengths keep this order: the user's
---roots, the system dirs, the home dir.
---@param opts nvconf.CollapseOpts
---@return { value: string, text: string }[]
local function collapse_candidates(opts)
  local roots = M.roots()
  local style = opts.style or 'brace'
  local list = {}
  local function add(value, text)
    table.insert(list, { value = value, text = text, rank = #list })
  end
  for _, var in ipairs(ROOT_VARS) do
    local value = roots[var]
    if value then
      local text = style == 'sh' and ('$' .. var) or style == 'ps' and ('$env:' .. var) or ('{' .. var .. '}')
      if var == CODE_ROOT_VAR then
        for _, sub in ipairs(M.CODE_ROOT_SUBDIRS) do
          add(value .. '/' .. sub, text .. '/' .. sub)
        end
      else
        add(value, text)
      end
    end
  end
  local os_key = platform.is_windows and 'windows' or 'unix'
  if opts.system then
    for _, var in ipairs(SYSTEM_VARS[os_key]) do
      local value = M.env(var)
      if value and M.is_absolute(value) then
        add(M.strip_slash(M.normalize(value) --[[@as string]]), M.shell_var(var))
      end
    end
  end
  if opts.home ~= false then
    add(roots.home, M.shell_var(HOME_VAR[os_key]))
  end
  table.sort(list, function(a, b)
    if #a.value ~= #b.value then
      return #a.value > #b.value
    end
    return a.rank < b.rank
  end)
  return list
end

---Writes path with the longest root it starts with as a placeholder: {my_notes_path}/x, $HOME/x.
---A root matches a whole path segment (my_notes_path is not the start of .../my_notesX); the
---comparison ignores case on Windows. Paths under no root come back normalized.
---@param path string
---@param opts? nvconf.CollapseOpts
---@return string
function M.collapse(path, opts)
  local p = M.normalize(path) --[[@as string]]
  for _, c in ipairs(collapse_candidates(opts or {})) do
    if M.under(p, c.value) then
      return c.text .. p:sub(#c.value + 1)
    end
  end
  return p
end

---A normalized path as the file system compares it: lower case on Windows, as it is elsewhere.
---@param path string
---@return string
function M.fold(path)
  local p = M.normalize(path) --[[@as string]]
  return platform.is_windows and p:lower() or p
end

---Whether two paths name the same file as written (normalized; case ignored on Windows). Links
---are not followed.
---@param a string
---@param b string
---@return boolean
function M.same(a, b)
  return M.fold(a) == M.fold(b)
end

---The rest of path below dir ('' for dir itself), or nil when path is neither dir nor inside it.
---dir matches whole segments (/a/b is not under /a/bc) and case is ignored on Windows; the rest
---keeps path's spelling and its trailing slash (/a/b/ under /a: 'b/').
---@param path string
---@param dir string
---@return string?
function M.under(path, dir)
  local p = M.normalize(path) --[[@as string]]
  local fp, fd = M.fold(p), M.fold(M.strip_slash(M.normalize(dir) --[[@as string]]))
  if fp == fd then
    return ''
  end
  local prefix = fd:sub(-1) == '/' and fd or (fd .. '/')
  if fp:sub(1, #prefix) == prefix then
    return p:sub(#prefix + 1)
  end
  return nil
end

---The root of the git repo dir is in (default: the current buffer's dir, else the cwd), or nil.
---@param dir? string|integer a dir or a buffer number
---@return string?
function M.git_root(dir)
  local root = vim.fs.root(dir or 0, GIT_MARKER)
  if not root and (dir == nil or dir == 0) then
    root = vim.fs.root(vim.fn.getcwd(), GIT_MARKER)
  end
  return root and M.normalize(root) or nil
end

---The cwd, normalized.
---@return string
function M.cwd()
  return M.normalize(vim.fn.getcwd()) --[[@as string]]
end

---@param path string
---@return boolean
function M.exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

---@param path string
---@return boolean
function M.is_dir(path)
  local st = vim.uv.fs_stat(path)
  return st ~= nil and st.type == 'directory'
end

---@param path string
---@return boolean
function M.is_file(path)
  local st = vim.uv.fs_stat(path)
  return st ~= nil and st.type == 'file'
end

---The lines of a file (carriage returns removed), or nil and the error.
---@param path string
---@return string[]?, string?
function M.read_lines(path)
  local f, err = io.open(path, 'r')
  if not f then
    return nil, err
  end
  local text, read_err = f:read('*a')
  f:close()
  if not text then
    return nil, read_err -- a dir opens on Linux, but cannot be read (N53)
  end
  return platform.split_lines(text)
end

---Creates a dir and its parents, unless it is there. mkdir()'s 'p' fails (E739) when another nvim
---creates one of them at the same moment - several starting at once with no cache dir yet (N64) -
---so an error counts only when the dir is still missing after a second try.
---@param dir string
function M.make_dir(dir)
  if M.is_dir(dir) or pcall(vim.fn.mkdir, dir, 'p') or M.is_dir(dir) then
    return
  end
  vim.fn.mkdir(dir, 'p')
end

---Renames a file over another one. Returns true, or false and the error.
---@param from string
---@param to string
---@return boolean, string?
local function replace_file(from, to)
  local ok, err, code
  for try = 1, REPLACE_TRIES do
    ok, err, code = vim.uv.fs_rename(from, to)
    if ok or not platform.is_windows or not BUSY_ERRORS[code] then
      break
    end
    if try < REPLACE_TRIES then
      vim.uv.sleep(REPLACE_WAIT_MS)
    end
  end
  return ok == true, err
end

---Writes lines to a file through a temp file renamed over it: a reader never sees half a file.
---Creates the dir. Returns true, or false and the error.
---@param path string
---@param lines string[]
---@return boolean, string?
function M.write_lines(path, lines)
  M.make_dir(vim.fs.dirname(path))
  local tmp = ('%s.%d.tmp'):format(path, vim.uv.os_getpid())
  local f, err = io.open(tmp, 'w')
  if not f then
    return false, err
  end
  f:write(table.concat(lines, '\n') .. '\n')
  f:close()
  local ok, rerr = replace_file(tmp, path)
  if not ok then
    os.remove(tmp)
    return false, rerr
  end
  return true
end

---Writes lines to a file unless it already holds exactly them. Returns whether it was written, and
---the error of a failed write.
---@param path string
---@param lines string[]
---@return boolean, string?
function M.write_changed(path, lines)
  local old = M.read_lines(path)
  if old and vim.deep_equal(old, lines) then
    return false
  end
  return M.write_lines(path, lines)
end

---@type { drive: string, unc: string }[]?
local drive_map

---The drive letters mapped to network shares: $HOMEDRIVE's target, read once from $HOMESHARE or
---the drive's real path (Windows only; empty elsewhere). set_drive_map() replaces it (tests).
---@return { drive: string, unc: string }[]
function M.drive_map()
  if drive_map then
    return drive_map
  end
  drive_map = {}
  local drive = platform.is_windows and M.env(HOME_DRIVE_VAR)
  if drive then
    drive = drive:sub(1, 1):upper() .. ':'
    -- a domain PC names the share in $HOMESHARE; else the drive's real path may tell
    local real = M.env(HOME_SHARE_VAR) or vim.uv.fs_realpath(drive .. '/')
    real = real and M.normalize(real)
    if real and real:match(UNC_LONG_PREFIX) then
      real = '//' .. real:gsub(UNC_LONG_PREFIX, '')
    elseif real then
      real = real:gsub(LONG_PREFIX, '')
    end
    if real and M.is_unc(real) then
      table.insert(drive_map, { drive = drive, unc = M.strip_slash(real) })
    end
  end
  return drive_map
end

---@param map { drive: string, unc: string }[]?
function M.set_drive_map(map)
  drive_map = map
end

---A UNC path under a mapped share in its drive form (//server/home$/x -> H:/x); others as given.
---@param path string
---@return string
function M.to_drive(path)
  local p = M.normalize(path) --[[@as string]]
  for _, m in ipairs(M.drive_map()) do
    local head = p:sub(1, #m.unc)
    if head:lower() == m.unc:lower() then
      local rest = p:sub(#m.unc + 1)
      if rest == '' or rest:sub(1, 1) == '/' then
        return m.drive .. (rest == '' and '/' or rest)
      end
    end
  end
  return p
end

---A path on a mapped drive in its UNC form (H:/x -> //server/home$/x); others as given.
---@param path string
---@return string
function M.from_drive(path)
  local p = M.normalize(path) --[[@as string]]
  for _, m in ipairs(M.drive_map()) do
    if p:sub(1, 2):upper() == m.drive then
      return m.unc .. p:sub(3)
    end
  end
  return p
end

return M
