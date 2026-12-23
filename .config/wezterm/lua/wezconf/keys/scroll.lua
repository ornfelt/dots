-- Scrolling with ALT+SHIFT+j / k, whatever runs in the pane.
local wezterm = require('wezterm')
local agents = require('wezconf.agents')
local map = require('wezconf.core.map')
local tmux = require('wezconf.adapters.tmux')

local M = {}

local mods = map.mods

---@param direction integer # 1: down, -1: up
local function scroll(direction)
  return function(window, pane)
    local agent = agents.in_pane(pane)
    if agent then
      agent.scroll(window, pane, direction)
    else
      window:perform_action(wezterm.action.ScrollByLine(direction), pane)
    end
  end
end

function M.setup()
  map.key('J', mods.ALT, tmux.key_or('J', mods.ALT_SHIFT, scroll(1)), {
    desc = 'Scroll down (tmux, Claude Code and Copilot scroll their own text)',
  })
  map.key('K', mods.ALT, tmux.key_or('K', mods.ALT_SHIFT, scroll(-1)), {
    desc = 'Scroll up (tmux, Claude Code and Copilot scroll their own text)',
  })
end

return M
