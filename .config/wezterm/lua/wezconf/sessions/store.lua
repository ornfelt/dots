-- The files with the saved sessions: ~/.wezterm/sessions/wezterm_state_<name>.json. The format is the
-- old session manager's, so its files still work, and my_notes' up scripts read them too.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local paths = require('wezconf.core.paths')
local process = require('wezconf.core.process')

local M = {}

local DIR = paths.state('sessions')

---@class wezconf.Session
---@field name string
---@field saved_at string? # not in old files
---@field tabs wezconf.SavedTab[]

---@class wezconf.SavedTab
---@field tab_id string
---@field is_active boolean? # not in old files
---@field panes wezconf.SavedPane[]

---@class wezconf.SavedPane
---@field pane_id string
---@field index integer
---@field is_active boolean
---@field is_zoomed boolean
---@field left integer # this and the next three in cells
---@field top integer
---@field width integer
---@field height integer
---@field pixel_width integer
---@field pixel_height integer
---@field cwd string? # a file:// URI without %XX; old files have "nil" for an unknown one
---@field tty string? # the path of the program in front; "nil" as above
---@field argv string[]? # the program's arguments, itself first; not in old files

---@param name string
---@return string
function M.path(name)
  return paths.join(DIR, 'wezterm_state_' .. name .. '.json')
end

--- A saved session with at least one tab, each tab with at least one pane; else nil, and whether there is
--- a file at all.
---@param name string
---@return wezconf.Session? session, boolean exists
function M.read(name)
  local path = M.path(name)
  local session = files.read_json(path)
  local tabs = {}
  for _, tab in ipairs(session and type(session.tabs) == 'table' and session.tabs or {}) do
    if type(tab) == 'table' and type(tab.panes) == 'table' and #tab.panes > 0 then
      tabs[#tabs + 1] = tab
    end
  end
  if not session or #tabs == 0 then
    return nil, files.exists(path)
  end
  session.tabs = tabs
  return session, true
end

---@param session wezconf.Session
---@return boolean ok, string? err
function M.write(session)
  local path, text = M.path(session.name), wezterm.json_encode(session)
  if files.replace(path, text) then
    return true
  end
  process.make_dir(DIR) -- the first save on this PC
  return files.replace(path, text)
end

--- The dir a saved pane was in; nil when it wasn't known.
---@param pane wezconf.SavedPane
---@return string?
function M.dir_of(pane)
  return type(pane.cwd) == 'string' and paths.from_decoded_uri(pane.cwd) or nil
end

return M
