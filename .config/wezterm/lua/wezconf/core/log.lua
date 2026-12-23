-- wezterm's log (the debug overlay, CTRL+SHIFT+L, shows it) and ~/wez_log.txt for debug messages.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local paths = require('wezconf.core.paths')
local settings = require('wezconf.core.settings')

local M = {}

local LOG_FILE = paths.in_home('wez_log.txt')
local PREFIX = require('wezconf.core.constants').NAMESPACE .. ': '

---@param text string
function M.info(text)
  wezterm.log_info(PREFIX .. text)
end

---@param text string
function M.warn(text)
  wezterm.log_warn(PREFIX .. text)
end

---@param text string
function M.error(text)
  wezterm.log_error(PREFIX .. text)
end

local reported = {} ---@type table<string, boolean>

--- Logs an error the first time only: a status handler that fails does so every second.
---@param text string
function M.error_once(text)
  if not reported[text] then
    reported[text] = true
    M.error(text)
  end
end

--- Appends a line to ~/wez_log.txt.
---@param text string
function M.to_file(text)
  local ok, err = files.append(LOG_FILE, text .. '\n')
  if not ok then
    M.error_once('cannot write the log file: ' .. tostring(err))
  end
end

--- Only while the debug_messages setting is on: to wezterm's log and to the file.
---@param format string
---@param ... any # its values
function M.debug(format, ...)
  if settings.get('debug_messages') then
    local text = format:format(...)
    M.info(text)
    M.to_file(text)
  end
end

return M
