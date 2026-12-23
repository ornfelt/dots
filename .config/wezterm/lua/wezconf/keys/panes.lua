-- Panes: split, move, resize, rotate, zoom, close.
--
-- ALT+h/j/k/l and ALT+y/u/i/o work through every layer: tmux gets them when it runs in the pane,
-- else wezterm's panes, else nvim's windows. nvim and ~/.tmux.conf bind the other ends.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local map = require('wezconf.core.map')
local message = require('wezconf.status.message')
local nvim = require('wezconf.nvim')
local paths = require('wezconf.core.paths')
local tmux = require('wezconf.adapters.tmux')

local M = {}

local act, mods = wezterm.action, map.mods

local HALF = { Percent = 50 }
local RESIZE_STEP = 1 -- cells

---@class wezconf.Direction
---@field name string # as wezterm has it
---@field side string # for people
---@field place string # where the pane there is, for people
---@field opposite string
---@field move string # the key that goes there
---@field resize string # the key that moves the border there

---@type wezconf.Direction[]
local DIRECTIONS = {
  { name = 'Left', side = 'left', place = 'on the left', opposite = 'Right', move = 'h', resize = 'y' },
  { name = 'Down', side = 'down', place = 'below', opposite = 'Up', move = 'j', resize = 'u' },
  { name = 'Up', side = 'up', place = 'above', opposite = 'Down', move = 'k', resize = 'i' },
  { name = 'Right', side = 'right', place = 'on the right', opposite = 'Left', move = 'l', resize = 'o' },
}

local NEW_DIR_FILE = paths.in_home('new_wez_dir.txt')
local NEW_DIR_WAIT_MS, NEW_DIR_STEP_MS = 1000, 50

--- Where the pane has a neighbour: in this direction, else in the opposite one, so moving past the
--- edge comes back in. nil without one, or while a pane is zoomed: the keys are nvim's then.
---@param pane table
---@param direction wezconf.Direction
---@return string?
local function neighbour(pane, direction)
  local tab = pane:tab()
  for _, info in ipairs(tab:panes_with_info()) do
    if info.is_zoomed then
      return nil
    end
  end
  for _, name in ipairs({ direction.name, direction.opposite }) do
    if tab:get_pane_direction(name) then
      return name
    end
  end
end

---@param direction wezconf.Direction
local function move(direction)
  return function(window, pane)
    local target = neighbour(pane, direction)
    if target then
      window:perform_action(act.ActivatePaneDirection(target), pane)
    else
      map.send(window, pane, 'w', mods.CTRL)
      map.send(window, pane, direction.move, mods.NONE)
    end
  end
end

---@param direction wezconf.Direction
local function resize(direction)
  return function(window, pane)
    if neighbour(pane, direction) then
      window:perform_action(act.AdjustPaneSize({ direction.name, RESIZE_STEP }), pane)
    else
      map.send(window, pane, direction.resize, mods.ALT_CTRL)
    end
  end
end

--- Rotates the panes and stays in the one that moved. With one pane the key goes to the program:
--- tmux swaps its panes with it.
---@param key string
---@param rotation string
---@param follow string
local function rotate(key, rotation, follow)
  return function(window, pane)
    if #pane:tab():panes() > 1 then
      window:perform_action(act.RotatePanes(rotation), pane)
      window:perform_action(act.ActivatePaneDirection(follow), pane)
    else
      map.send(window, pane, key, mods.ALT_SHIFT)
    end
  end
end

--- Has nvim save the dir of the path under the cursor (its CTRL+w d), then splits off a pane there.
---@param window table
---@param pane table
local function split_at_cursor_dir(window, pane)
  os.remove(NEW_DIR_FILE) -- or the dir of last time opens when nvim finds no path
  map.send(window, pane, 'w', mods.CTRL)
  map.send(window, pane, 'd', mods.NONE)

  for _ = NEW_DIR_STEP_MS, NEW_DIR_WAIT_MS, NEW_DIR_STEP_MS do
    wezterm.sleep_ms(NEW_DIR_STEP_MS)
    local dir = (files.read(NEW_DIR_FILE) or ''):match('^([^\r\n]+)[\r\n]')
    if dir then
      window:perform_action(act.SplitPane({ direction = 'Right', size = HALF, command = { cwd = dir } }), pane)
      return
    end
  end
  message.notify(window, 'Split', 'nvim saved no dir to ' .. paths.tilde(NEW_DIR_FILE), message.kinds.FAILURE)
end

function M.setup()
  map.key('Enter', mods.LEADER, nvim.opens_pane(act.SplitPane({ direction = 'Right', size = HALF })), {
    desc = 'New pane to the right',
  })
  map.key('<', mods.LEADER, nvim.opens_pane(act.SplitPane({ direction = 'Down', size = HALF })), {
    desc = 'New pane below',
  })
  map.key('d', mods.LEADER, nvim.opens_pane(split_at_cursor_dir), {
    desc = "New pane to the right, in the dir of the path under nvim's cursor",
  })

  for _, direction in ipairs(DIRECTIONS) do
    local name, side = direction.name, direction.side
    map.key(direction.move, mods.LEADER, act.ActivatePaneDirection(name), {
      desc = 'Go to the pane ' .. direction.place,
    })
    map.key(direction.move, mods.ALT, tmux.key_or(direction.move, mods.ALT, move(direction)), {
      desc = ('Go %s: a tmux pane, else a wezterm pane, else an nvim window'):format(side),
    })
    map.key(direction.resize, mods.LEADER, act.AdjustPaneSize({ name, RESIZE_STEP }), {
      desc = "Move the pane's border " .. side,
    })
    map.key(direction.resize, mods.ALT, tmux.key_or(direction.resize, mods.ALT, resize(direction)), {
      desc = ('Move the border %s: of a tmux pane, else a wezterm pane, else an nvim window'):format(side),
    })
  end

  map.key('H', mods.ALT, rotate('H', 'CounterClockwise', 'Prev'), {
    desc = 'Rotate the panes counterclockwise (one pane: the key goes to the program)',
  })
  map.key('L', mods.ALT, rotate('L', 'Clockwise', 'Next'), {
    desc = 'Rotate the panes clockwise (one pane: the key goes to the program)',
  })
  map.key('T', mods.LEADER, act.PaneSelect({ mode = 'SwapWithActiveKeepFocus' }), {
    desc = 'Swap this pane with the one picked by its letter',
  })

  for _, zoom in ipairs({ { 'z', mods.LEADER }, { 'f', mods.LEADER_SHIFT } }) do
    map.key(zoom[1], zoom[2], act.TogglePaneZoomState, { desc = 'Zoom the pane, or back' })
  end
  for _, modifiers in ipairs({ mods.LEADER, mods.LEADER_CTRL }) do
    map.key('q', modifiers, nvim.closes_pane(act.CloseCurrentPane({ confirm = false })), { desc = 'Close the pane' })
  end
end

return M
