-- The statusline: the config's own (custom.lua) or lualine (lualine.lua), by the
-- UseCustomStatusline setting (read at startup). lualine falls back to the custom one when it is
-- not installed. Both show the same pieces (parts.lua).
local M = {}

local SETTING = 'UseCustomStatusline'

function M.setup()
  if not require('nvconf.settings').get(SETTING) then
    if require('nvconf.ui.statusline.lualine').setup() then
      return
    end
    require('nvconf.core.log').warn('lualine is not installed: the custom statusline is used')
  end
  require('nvconf.ui.statusline.custom').setup()
end

return M
