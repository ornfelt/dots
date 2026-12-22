-- The status line, drawn once a second.
local constants = require('wezconf.core.constants')
local events = require('wezconf.core.events')
local message = require('wezconf.status.message')

local M = {}

function M.setup()
  events.on(constants.events.STATUS, function(window)
    message.render(window, {})
  end, 'Draw the status line, expire its messages')
end

return M
