-- The text of {my_notes_path}/status_msg.txt on the status line, hidden until toggled. The file is
-- read on every tick while it shows, so an edit is there a second later.
local wezterm = require('wezterm')
local constants = require('wezconf.core.constants')
local events = require('wezconf.core.events')
local files = require('wezconf.core.files')
local paths = require('wezconf.core.paths')
local text = require('wezconf.core.text')

local M = {}

local FILE_NAME = 'status_msg.txt'
local SEPARATOR = '  '

---@return table[] # format items, none while it is hidden or the file is missing or blank
function M.segments()
  local path = wezterm.GLOBAL.note_visible and paths.in_notes(FILE_NAME)
  local note = text.without_mark(path and files.read(path) or '')
  -- One line, whatever the file has
  note = text.trim((note:gsub('%s+', ' ')))
  if note == '' then
    return {}
  end
  return {
    { Foreground = { Color = constants.colors.purple_bright } },
    { Text = note },
    'ResetAttributes',
    { Text = SEPARATOR },
  }
end

--- Shows or hides it, at once. GLOBAL keeps the choice when the config is loaded again.
---@param window table
---@param pane table
function M.toggle(window, pane)
  wezterm.GLOBAL.note_visible = not wezterm.GLOBAL.note_visible
  events.emit(constants.events.STATUS, window, pane)
end

return M
