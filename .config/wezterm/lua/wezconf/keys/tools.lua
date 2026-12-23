-- Keys that belong to no other area.
local wezterm = require('wezterm')
local map = require('wezconf.core.map')
local markers = require('wezconf.agents.markers')
local note = require('wezconf.status.note')
local nvim = require('wezconf.nvim')
local nvim_report = require('wezconf.nvim.report')
local platform = require('wezconf.core.platform')
local sessions = require('wezconf.sessions')
local settings = require('wezconf.core.settings')
local tmux = require('wezconf.adapters.tmux')
local usage = require('wezconf.status.usage')

local M = {}

local act, mods = wezterm.action, map.mods

--- Shows the saved session: tmux's when tmux runs in the pane.
---@param window table
---@param pane table
local function show_session(window, pane)
  if tmux.runs_in(pane) then
    tmux.press(window, pane, 'S') -- ~/.tmux.conf shows tmux-resurrect's with it
  else
    sessions.show(window, pane)
  end
end

function M.setup()
  -- One entry per OS, so the list of keys is the same on both
  for _, os_name in ipairs(platform.OS_NAMES) do
    local leader = settings.on_os('leader_key', os_name)
    map.key(leader, mods.LEADER_CTRL, act.SendKey({ key = leader, mods = 'CTRL' }), {
      desc = 'Press the leader twice: the program gets it',
      when = { os = os_name },
    })
  end

  map.key('M', mods.LEADER, note.toggle, { desc = 'Show or hide the text of status_msg.txt on the status line' })
  map.key('c', mods.LEADER, usage.toggle, { desc = 'Show or hide the Claude usage on the status line' })
  map.key('C', mods.LEADER, markers.demo, { desc = 'Show what the messages about finished agents look like' })

  map.key('m', mods.LEADER, sessions.save, { desc = "Save the window's tabs, panes and programs" })
  map.key('.', mods.LEADER, nvim.opens_pane(sessions.restore), {
    desc = 'Restore the saved tabs, in a window with one tab and pane',
  })
  map.key('S', mods.LEADER, show_session, { desc = "Show the saved session (tmux's when tmux runs in the pane)" })

  map.key('n', mods.LEADER, nvim_report.sync, {
    desc = 'Match the nvim servers with the panes now (pane mode), details in ~/wez_nvim_log.txt',
  })
  map.key('r', mods.LEADER, nvim_report.show, {
    desc = 'Write down which nvim servers there are in ~/wez_nvim_log.txt',
  })

  -- The whip follows the mouse: a left click cracks it and knocks the text about, on the screen only,
  -- a right click moves the lash to the other side. config.whip_cursor changes its looks. The
  -- actions are named as text: the installed wezterm has no act.ToggleWhipCursor.
  map.key('W', mods.LEADER, 'ToggleWhipCursor', {
    desc = 'Take out the whip, or put it away',
    when = { has = 'whip_cursor' },
  })
  map.key('w', mods.LEADER_ALT, 'SwapWhipCursorSide', {
    desc = "Move the whip's lash to the other side of its handle",
    when = { has = 'swap_whip_cursor' },
  })

  map.key('Enter', mods.ALT, act.DisableDefaultAssignment, { desc = "Nothing: turns off wezterm's fullscreen key" })
  map.key('N', mods.CTRL, act.DisableDefaultAssignment, { desc = "Nothing: turns off wezterm's new window key" })
end

return M
