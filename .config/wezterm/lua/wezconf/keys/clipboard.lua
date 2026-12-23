-- Copy and paste.
local wezterm = require('wezterm')
local clipboard = require('wezconf.adapters.clipboard')
local map = require('wezconf.core.map')

local M = {}

local act, mods = wezterm.action, map.mods

--- Pastes without the newlines at the end, which would run a command at once. When no program can
--- read the clipboard, wezterm pastes it as it is.
---@param window table
---@param pane table
local function paste_trimmed(window, pane)
  local text = clipboard.read()
  if not text then
    clipboard.paste_as_is(window, pane)
    return
  end
  text = text:gsub('[\r\n]+$', '')
  if text ~= '' then
    pane:paste(text)
    window:perform_action(act.ScrollToBottom, pane) -- as wezterm's own paste does
  end
end

function M.setup()
  map.key('C', mods.ALT, act.CopyTo('ClipboardAndPrimarySelection'), { desc = 'Copy the selection' })
  map.key('V', mods.ALT, paste_trimmed, { desc = 'Paste, without the newlines at the end' })
end

return M
