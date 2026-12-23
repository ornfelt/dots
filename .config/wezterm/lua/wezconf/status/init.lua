-- The status line, drawn once a second: a message when there is one, then the segments in order.
local constants = require('wezconf.core.constants')
local events = require('wezconf.core.events')
local message = require('wezconf.status.message')

local M = {}

-- Modules of this dir with segments(): format items. When the line is full its start is cut off, so
-- what may be long comes first.
local SEGMENTS = { 'note' }

function M.setup()
  local providers = {}
  for i, name in ipairs(SEGMENTS) do
    -- A segment that fails is left out; the others are still drawn
    providers[i] = events.guard('status ' .. name, require('wezconf.status.' .. name).segments)
  end

  events.on(constants.events.STATUS, function(window)
    local line = {}
    for _, segments in ipairs(providers) do
      for _, item in ipairs(segments() or {}) do
        line[#line + 1] = item
      end
    end
    message.render(window, line)
  end, 'Draw the status line, expire its messages')
end

return M
