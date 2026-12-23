-- Builds a saved session up again in a window with one tab and one pane.
local layout = require('wezconf.sessions.layout')
local log = require('wezconf.core.log')
local platform = require('wezconf.core.platform')
local programs = require('wezconf.sessions.programs')
local store = require('wezconf.sessions.store')
local text = require('wezconf.core.text')

local M = {}

local NOT_EMPTY = 'only possible in a window with a single tab and pane' -- or it would mix with what is there
local NO_TABS = 'no tab could be made'

--- Splits a pane until it holds these saved ones; made gets the new pane of each.
---@param pane table
---@param saved wezconf.SavedPane[]
---@param made table<wezconf.SavedPane, table>
local function split(pane, saved, made)
  if #saved == 1 then
    made[saved[1]] = pane
    return
  end
  local cut = layout.cut(saved)
  local new_pane = pane:split({
    direction = cut.direction,
    size = cut.share,
    cwd = store.dir_of(layout.corner(cut.after)),
  })
  split(pane, cut.before, made)
  split(new_pane, cut.after, made)
end

--- Fills a new tab: its panes, their programs, the active one.
---@param tab table
---@param saved wezconf.SavedTab
local function fill(tab, saved)
  local made = {}
  local ok, err = pcall(split, tab:active_pane(), saved.panes, made)
  for _, saved_pane in ipairs(saved.panes) do
    local pane = made[saved_pane]
    -- The line is for a POSIX shell, so Windows only gets the panes
    local command = pane and platform.is_linux and programs.command(saved_pane)
    if command then
      pane:send_text(command .. '\n')
    end
    if pane and saved_pane.is_active then
      pane:activate()
    end
  end
  assert(ok, err) -- a split failed (no room for it); what there is of the tab is in use
end

--- Builds the tabs. One that fails is logged and the others are still made; then the result is false with
--- the last reason.
---@param window table
---@param session wezconf.Session
---@return boolean ok, string? reason
function M.build(window, session)
  local mux_window = window:mux_window()
  local tabs = mux_window:tabs()
  if #tabs ~= 1 or #tabs[1]:panes() ~= 1 then
    return false, NOT_EMPTY
  end
  local first_pane = tabs[1]:active_pane()

  local first, active, problem = nil, nil, nil
  for _, saved in ipairs(session.tabs) do
    local ok, err = pcall(function()
      local tab = mux_window:spawn_tab({ cwd = store.dir_of(layout.corner(saved.panes)) })
      first = first or tab
      active = saved.is_active and tab or active
      fill(tab, saved)
    end)
    if not ok then
      log.warn(('session %s: %s'):format(session.name, err))
      problem = text.first_line(tostring(err))
    end
  end
  if not first then
    return false, problem or NO_TABS
  end
  (active or first):activate() -- old files don't say which one was active

  -- The pane it started from goes, but not when something runs in it. Last: with no other tab, the window
  -- would go too.
  if programs.is_shell(first_pane:get_foreground_process_name()) then
    first_pane:send_text('exit\r')
  end
  return problem == nil, problem
end

return M
