-- The keys, one module per area; each has setup(), which binds its own.
local AREAS = { 'panes', 'tabs', 'search', 'scroll', 'clipboard', 'scrollback', 'repo', 'version', 'tools' }

local M = {}

function M.setup()
  for _, area in ipairs(AREAS) do
    require('wezconf.keys.' .. area).setup()
  end
end

return M
