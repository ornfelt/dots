-- The cursor.
local platform = require('wezconf.core.platform')

local M = {}

-- Neovide style trail behind the cursor
local SMEAR = {
  enabled = true,
  duration_ms = 105, -- of a short movement; lower is snappier
  max_duration_ms = 190, -- of one across the window: the time grows with the distance
  trail_size = 0.58, -- how far the trailing corners lag behind, 0 - 1
  min_distance_cells = 0.5, -- shorter movements snap, so typing doesn't smear
}

---@param config table
function M.apply(config)
  config.force_reverse_video_cursor = true
  if platform.has('smear_cursor') then
    config.smear_cursor = SMEAR
  end
end

return M
