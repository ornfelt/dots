-- tmux in a pane: keys that both have go to tmux, which has its own panes, windows and copies. Its
-- side of them is in ~/.tmux.conf. Another multiplexer would be a module with the same functions.
local wezterm = require('wezterm')
local log = require('wezconf.core.log')
local map = require('wezconf.core.map')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

local act = wezterm.action

local NAME = 'tmux'
local PREFIX = { key = 'a', mods = map.mods.CTRL } -- tmux's prefix in ~/.tmux.conf
local PANE_DIR = '#{pane_current_path}'

--- Whether tmux is what runs in the pane.
---@param pane table
---@return boolean
function M.runs_in(pane)
  if not platform.is_linux then
    return false
  end
  local info = pane:get_foreground_process_info()
  log.debug('foreground process: %s', info and info.name)
  return info ~= nil and info.name:find(NAME, 1, true) ~= nil
end

--- A handler that sends the key on to tmux when that runs in the pane, else calls fn.
---@param key string # as tmux binds it
---@param mods integer
---@param fn fun(window: table, pane: table)
---@return fun(window: table, pane: table)
function M.key_or(key, mods, fn)
  return function(window, pane)
    if M.runs_in(pane) then
      map.send(window, pane, key, mods)
    else
      fn(window, pane)
    end
  end
end

--- Presses tmux's prefix and a key.
---@param window table
---@param pane table
---@param key string
function M.press(window, pane, key)
  map.send(window, pane, PREFIX.key, PREFIX.mods)
  window:perform_action(act.SendString(key), pane)
end

--- Goes to tmux's next (1) or previous (-1) window.
---@param step integer
function M.cycle_windows(step)
  local command = step > 0 and 'next-window' or 'previous-window'
  local ok, _, stderr = process.run({ NAME, command })
  if not ok then
    log.error(('tmux %s: %s'):format(command, stderr))
  end
end

--- The dir of tmux's active pane; wezterm only knows the dir tmux was started in.
---@return string?
function M.cwd()
  local ok, stdout = process.run({ NAME, 'display', '-p', '-F', PANE_DIR })
  local dir = stdout:gsub('[\r\n]+$', '')
  return ok and dir ~= '' and dir or nil
end

return M
