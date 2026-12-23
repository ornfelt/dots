-- The git branch of the pane's dir on the status line, colored by its state. Outside a repo: this PC's
-- name.
local wezterm = require('wezterm')
local constants = require('wezconf.core.constants')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

local colors = constants.colors

local MAX_AGE_SECONDS = 5 -- how long an answer is used
-- On Windows the line ends in a space, so the text keeps off the window's edge
local MARGIN = platform.is_windows and ' ' or ''

---@class wezconf.GitState
---@field branch string?
---@field color string?
---@field asked_at integer

local states = {} ---@type table<string, wezconf.GitState> # by dir
local last_pane = {} ---@type table<integer, integer> # by window

--- The branch and its color, from what "git status --porcelain -b" prints:
---
---   ## main...origin/main [ahead 1, behind 2]
---    M file
---
--- or "## main", "## HEAD (no branch)", "## No commits yet on main".
---@param output string
---@return string? branch, string? color
local function parse(output)
  local head, changes = output:match('^## ([^\n]*)\n?(.*)$')
  if not head then
    return nil
  end
  head = head:gsub('^No commits yet on ', '')
  local branch = head:match('^(.-)%.%.%.') or head:match('^%S+')
  -- Only the part in brackets: a branch may be called fix-behind
  local tracking = head:match(' %[(.*)%]$') or ''
  local ahead, behind = tracking:find('ahead', 1, true), tracking:find('behind', 1, true)
  if changes ~= '' then
    return branch, colors.yellow_bright
  elseif ahead and behind then
    return branch, colors.purple
  elseif behind then
    return branch, colors.red
  elseif ahead then
    return branch, colors.blue
  end
  return branch, colors.green
end

--- The state of a dir, at most MAX_AGE_SECONDS old, or asked for now.
---@param dir string
---@param ask boolean # now, whatever is known
---@return wezconf.GitState
local function state_of(dir, ask)
  local now = os.time()
  local state = states[dir]
  -- abs: a clock that was set back doesn't keep an answer
  if state and not ask and math.abs(now - state.asked_at) < MAX_AGE_SECONDS then
    return state
  end
  for other, old in pairs(states) do
    if other ~= dir and now - old.asked_at >= MAX_AGE_SECONDS then
      states[other] = nil
    end
  end
  -- Entered before git answers: the ticks go on while it works, and a slow repo gets one git at a time
  state = state or {}
  state.asked_at = now
  states[dir] = state
  local output = process.git(dir, 'status', '--porcelain', '-b')
  state.branch, state.color = parse(output or '')
  return state
end

---@param context wezconf.StatusContext
---@return table[] # format items
function M.segments(context)
  local dir = context.dir
  if not dir then
    return {}
  end
  -- Another pane than on the last tick: a command in the one that was left may have changed the repo
  local window_id, pane_id = context.window:window_id(), context.pane:pane_id()
  local moved = last_pane[window_id] ~= pane_id
  last_pane[window_id] = pane_id

  local state = dir ~= '' and state_of(dir, moved) or {}
  if not state.branch then
    return { { Text = wezterm.hostname() .. MARGIN } }
  end
  return { { Foreground = { Color = state.color } }, { Text = state.branch .. MARGIN } }
end

return M
