-- The status line, drawn once a second: a message when there is one, then the segments in order. The
-- same tick is the clock for what has to look at something now and then.
local constants = require('wezconf.core.constants')
local events = require('wezconf.core.events')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')

local M = {}

---@class wezconf.StatusContext
---@field window table
---@field pane table # the active one
---@field dir string? # its cwd, nil when wezterm doesn't know it

-- Modules with poll(window, pane), which run before the line is drawn
local POLLED = { 'agents.markers', 'nvim', 'worker', 'status.usage' }
-- Modules of this dir with segments(context): format items, from left to right. When the line is full
-- its start is cut off, so the last ones stay the longest.
local SEGMENTS = { 'worker', 'usage', 'note', 'git' }

--- A function of each module, guarded: one that fails is logged and left out, the others still run.
---@param names string[]
---@param prefix string
---@param field string
---@return function[]
local function collect(names, prefix, field)
  local functions = {}
  for i, name in ipairs(names) do
    functions[i] = events.guard('status ' .. name, require('wezconf.' .. prefix .. name)[field])
  end
  return functions
end

function M.setup()
  local polls = collect(POLLED, '', 'poll')
  local providers = collect(SEGMENTS, 'status.', 'segments')

  events.on(constants.events.STATUS, function(window, pane)
    for _, poll in ipairs(polls) do
      poll(window, pane)
    end
    local context = { window = window, pane = pane, dir = paths.from_uri(pane:get_current_working_dir()) }
    local line = {}
    for _, segments in ipairs(providers) do
      for _, item in ipairs(segments(context) or {}) do
        line[#line + 1] = item
      end
    end
    message.render(window, line)
  end, 'Draw the status line, expire its messages')

  require('wezconf.status.title').setup()
end

return M
