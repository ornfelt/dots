-- Builds the config: the options, the event handlers and the bindings, in one plain table.
--
-- No config_builder on purpose: it converts the whole config again for every option set (75 of the
-- 83 ms a load took on the installed wezterm), and one option a build doesn't know stops the whole
-- config. A misspelled option is found by tests/specs/config_spec.lua instead.
local map = require('wezconf.core.map')

local M = {}

---@return table # what wezterm.lua returns
function M.build()
  local config = {}
  require('wezconf.options').apply(config)
  require('wezconf.startup').setup()
  require('wezconf.status').setup()
  require('wezconf.keys').setup()
  require('wezconf.core.export').setup()
  map.apply(config)
  return config
end

return M
