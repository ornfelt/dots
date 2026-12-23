-- The only place paths are built, cleaned and shortened. A path is a string with forward slashes;
-- a UNC path starts with two (//server/share/dir).
local constants = require('wezconf.core.constants')
local platform = require('wezconf.core.platform')

local M = {}

-- What PowerShell puts in front of a UNC path, lower case
local PROVIDER_PREFIX = 'microsoft.powershell.core/filesystem::'
local STATE_DIR_NAME = '.wezterm'
local TILDE = '~'

--- An environment variable, nil when it is unset or empty.
---@param name string
---@return string?
function M.env(name)
  local value = os.getenv(name)
  return value ~= '' and value or nil
end

--- A path with forward slashes, without the PowerShell provider prefix and without doubled
--- slashes, except the two a UNC path starts with. A trailing slash stays.
---@param path string
---@return string
function M.normalize(path)
  path = path:gsub('\\', '/')
  -- "/Microsoft...::" when it comes out of a file:// URI
  local bare = path:gsub('^/', '')
  if bare:sub(1, #PROVIDER_PREFIX):lower() == PROVIDER_PREFIX then
    path = bare:sub(#PROVIDER_PREFIX + 1)
  end
  -- On Linux // means nothing special
  local unc = platform.is_windows and path:match('^//') ~= nil
  path = path:gsub('//+', '/')
  return unc and '/' .. path or path
end

--- Joins parts with one slash between them.
---@param ... string
---@return string
function M.join(...)
  return M.normalize(table.concat({ ... }, '/'))
end

--- A path without its trailing slash, kept for a root (/, C:/).
---@param path string
---@return string
function M.strip_slash(path)
  return (path:gsub('([^:/])/+$', '%1'))
end

---@param path string
---@return string
local function as_dir(path)
  return M.strip_slash(M.normalize(path))
end

-- The home dir. HOME first, also on Windows: the programs that share the state files do the same.
local home = as_dir(M.env('HOME') or M.env('USERPROFILE') or '.')
-- What ~ means: the shells' home, on Windows the profile dir even when HOME is some other dir
local tilde_dir = platform.is_windows and as_dir(M.env('USERPROFILE') or home) or home
local state_dir = M.env(constants.env.STATE_DIR) or M.join(home, STATE_DIR_NAME)

---@return string
function M.home()
  return home
end

--- A file in the home dir.
---@param ... string
---@return string
function M.in_home(...)
  return M.join(home, ...)
end

--- A file in the state dir (~/.wezterm), which other programs read and write too.
---@param ... string
---@return string
function M.state(...)
  return M.join(state_dir, ...)
end

--- A file in the my_notes repo; nil on a PC without it.
---@param ... string
---@return string?
function M.in_notes(...)
  local notes_dir = M.env(constants.env.NOTES_DIR)
  return notes_dir and M.join(notes_dir, ...)
end

--- A pane's cwd, wezterm's Url object or its text, as text without the %XX; nil for nil.
---
--- From the text, as a Url's file_path comes back cut short for a dir like c#: wezterm decodes before it
--- parses, so the # starts a fragment.
---@param uri any
---@return string?
function M.decode_uri(uri)
  if uri == nil then
    return nil
  end
  local text = tostring(uri):gsub('%%(%x%x)', function(hex)
    return string.char(tonumber(hex, 16))
  end)
  return text
end

--- The path in a file:// URI that is decoded already; nil for anything else. The host is dropped when it
--- is this PC. On Windows any other host is the server of a UNC path, unless a drive follows
--- (file://PC/C:/dir); on Linux it is dropped too (an ssh session's own cwd).
---@param text string?
---@return string?
function M.from_decoded_uri(text)
  local host, path = (text or ''):match('^file://([^/]*)(.*)$')
  if not host then
    return nil
  end
  if not platform.is_windows then
    return M.normalize(path)
  end
  if path:match('^/%a:') then
    path = path:sub(2) -- /C:/dir
  elseif path:match('^//') then
    path = path:gsub('^/+', '//') -- file://PC///server/share, as the PowerShell prompt sends it
  elseif not platform.is_this_host(host) then
    path = '//' .. host .. path
  end
  return M.normalize(path)
end

--- The path of a pane's cwd; nil when wezterm does not know it.
---@param uri any
---@return string?
function M.from_uri(uri)
  return M.from_decoded_uri(M.decode_uri(uri))
end

--- Whether path is dir or below it; the case doesn't matter on Windows.
---@param path string
---@param dir string without a trailing slash
---@return boolean
function M.is_under(path, dir)
  local head, rest = path:sub(1, #dir), path:sub(#dir + 1)
  if platform.is_windows then
    head, dir = head:lower(), dir:lower()
  end
  return head == dir and (rest == '' or rest:sub(1, 1) == '/')
end

--- A path for people to read: ~ for the home dir, no trailing slash.
---@param path string
---@return string
function M.tilde(path)
  path = M.strip_slash(M.normalize(path))
  if M.is_under(path, tilde_dir) then
    return TILDE .. path:sub(#tilde_dir + 1)
  end
  return path
end

--- The last part of a path, a trailing slash ignored; a root is returned whole.
---@param path string
---@return string
function M.basename(path)
  return M.strip_slash(path):match('([^/\\]+)$') or path
end

return M
