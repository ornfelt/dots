-- Tabs, workspaces, quitting.
local wezterm = require('wezterm')
local map = require('wezconf.core.map')
local nvim = require('wezconf.nvim')
local tmux = require('wezconf.adapters.tmux')

local M = {}

local act, mods = wezterm.action, map.mods

local NUMBERED_TABS = 10 -- 1 - 9, then 0

--- Goes to the next (1) or previous (-1) tab, or tmux's window when there is one tab with tmux in it.
---@param step integer
local function cycle(step)
  return function(window, pane)
    if #window:mux_window():tabs() == 1 and tmux.runs_in(pane) then
      tmux.cycle_windows(step)
    else
      window:perform_action(act.ActivateTabRelative(step), pane)
    end
  end
end

--- Asks for a line; rename gets it, unless the user pressed Esc.
---@param description string
---@param rename fun(window: table, name: string)
local function ask_name(description, rename)
  return act.PromptInputLine({
    description = description,
    action = map.callback(description, function(window, _, line)
      if line then
        rename(window, line)
      end
    end),
  })
end

function M.setup()
  map.key('t', mods.LEADER, nvim.opens_pane(act.SpawnTab('DefaultDomain')), { desc = 'New tab' })
  map.key('w', mods.LEADER, act.ShowTabNavigator, { desc = 'List the tabs' })
  for number = 1, NUMBERED_TABS do
    map.key(tostring(number % 10), mods.LEADER, act.ActivateTab(number - 1), { desc = 'Go to tab ' .. number })
  end
  map.key('Tab', mods.CTRL, cycle(1), { desc = "Next tab (one tab with tmux: tmux's next window)" })
  map.key('Tab', mods.CTRL_SHIFT, cycle(-1), { desc = "Previous tab (one tab with tmux: tmux's previous window)" })
  map.key(
    ',',
    mods.LEADER_ALT,
    ask_name('Enter new name for tab', function(window, name)
      window:active_tab():set_title(name)
    end),
    { desc = 'Rename the tab (empty: back to its dir)' }
  )

  map.key('s', mods.LEADER, act.ShowLauncherArgs({ flags = 'WORKSPACES' }), { desc = 'List the workspaces' })
  map.key(
    '-',
    mods.LEADER_ALT,
    ask_name('Enter new name for session', function(window, name)
      if name ~= '' then -- wezterm takes an empty name, and the workspace has none then
        wezterm.mux.rename_workspace(window:mux_window():get_workspace(), name)
      end
    end),
    { desc = 'Rename the workspace' }
  )

  map.key('Q', mods.LEADER, nvim.quits(act.QuitApplication), { desc = 'Quit wezterm' })
end

return M
