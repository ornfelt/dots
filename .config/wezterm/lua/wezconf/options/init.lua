-- The options, one module per area. Each has apply(config), which sets its options in the table.
local AREAS = { 'general', 'fonts', 'gpu', 'window', 'tabbar', 'links', 'mouse', 'cursor' }

local M = {}

---@param config table
function M.apply(config)
  for _, area in ipairs(AREAS) do
    require('wezconf.options.' .. area).apply(config)
  end
end

return M
