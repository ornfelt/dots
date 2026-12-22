-- The mouse bindings.
local wezterm = require('wezterm')
local map = require('wezconf.core.map')

local M = {}

local act, mods = wezterm.action, map.mods

function M.apply()
  map.mouse({ Up = { streak = 1, button = 'Left' } }, mods.CTRL, act.OpenLinkAtMouseCursor, {
    desc = 'Open the link under the mouse',
  })
  -- A semantic zone is a command's whole output (or input), marked by the shell's OSC 133
  map.mouse({ Down = { streak = 3, button = 'Left' } }, mods.NONE, act.SelectTextAtMouseCursor('SemanticZone'), {
    desc = "Select the zone under the mouse: a command's whole output",
  })
end

return M
