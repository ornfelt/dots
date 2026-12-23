-- Desktop notifications from a program: longer than wezterm's own, in colors, and a new one takes the
-- place of the last. For short messages there is status/message.lua.
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

local TIMEOUT = { 'timeout', '3' } -- a D-Bus that hangs would hang the window

---@class wezconf.Notification
---@field app string
---@field id integer # a new one with the same id replaces the old one
---@field title string
---@field markup string # Pango markup
---@field timeout_ms integer

-- The first that works
---@type fun(notification: wezconf.Notification): string[][]
local function linux_commands(notification)
  local app, id = notification.app, tostring(notification.id)
  local timeout, title, markup = tostring(notification.timeout_ms), notification.title, notification.markup
  return {
    { 'dunstify', '-a', app, '-r', id, '-t', timeout, title, markup },
    { 'notify-send', '-a', app, '-t', timeout, title, markup }, -- another daemon than dunst
  }
end

--- Shows it; false when no program could (always on Windows).
---@param notification wezconf.Notification
---@return boolean
function M.send(notification)
  for _, command in ipairs(platform.is_linux and linux_commands(notification) or {}) do
    if process.run({ TIMEOUT[1], TIMEOUT[2], table.unpack(command) }) then
      return true
    end
  end
  return false
end

--- Text that stands for itself in Pango markup.
---@param text string
---@return string
function M.escape(text)
  return (text:gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;'))
end

return M
