-- The first window on Windows: maximized, in the workspace of old. On Linux the window manager sizes it,
-- and wezterm opens its own.
local wezterm = require('wezterm')
local events = require('wezconf.core.events')
local platform = require('wezconf.core.platform')
local worker = require('wezconf.worker')

local M = {}

local WORKSPACE = 'coding'

function M.setup()
  if not platform.is_windows then
    return
  end
  -- command: what `wezterm start --cwd <dir> -- <program>` asks for, nil without either
  events.on('gui-startup', function(command)
    worker.start()
    local spawn = command or {}
    spawn.workspace = WORKSPACE
    local _, _, window = wezterm.mux.spawn_window(spawn)
    window:gui_window():maximize()
  end, 'Open the first window maximized, start the background worker')
end

return M
