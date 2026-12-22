-- The window: colors, frame, padding, the scroll bar.
local platform = require('wezconf.core.platform')

local M = {}

local COLOR_SCHEME = 'Gruvbox Dark (Gogh)'

local PADDING = {
  windows = { left = 15, right = 5, top = 20, bottom = 10 },
  -- The scroll bar is drawn in the right padding, and with 0 wezterm makes room for it anyway, one
  -- cell. Any negative number ends up as no room at all: text up to the edge, no visible bar.
  linux = { left = 10, right = -3, top = 10, bottom = 0 },
}

---@param config table
function M.apply(config)
  config.color_scheme = COLOR_SCHEME
  config.window_decorations = 'RESIZE'
  config.window_padding = PADDING[platform.os]
  config.enable_scroll_bar = true
  config.enable_wayland = false
  if platform.is_linux then
    config.window_close_confirmation = 'NeverPrompt'
  end
end

return M
