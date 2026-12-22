-- The tab bar, which also holds the status line. The titles come from the format-tab-title event.
local constants = require('wezconf.core.constants')
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')

local M = {}

local colors = constants.colors

-- The selected tab's color tells the builds apart: they all load this config
local ACTIVE_TAB_COLORS = {
  [platform.build.INSTALLED] = colors.purple_deep,
  [platform.build.FORK] = colors.blue,
  [platform.build.WECTERM] = colors.aqua,
}

---@param config table
function M.apply(config)
  config.use_fancy_tab_bar = false
  config.tab_bar_at_bottom = true
  config.hide_tab_bar_if_only_one_tab = settings.get('hide_tab_bar_with_one_tab')
  config.show_new_tab_button_in_tab_bar = false
  if platform.is_windows then
    config.show_close_tab_button_in_tabs = false -- unknown to 20240203, which ignores it
  end
  config.switch_to_last_active_tab_when_closing_tab = true
  config.tab_max_width = settings.get('tab_max_width')

  config.colors = {
    tab_bar = {
      active_tab = { fg_color = colors.bg_soft, bg_color = ACTIVE_TAB_COLORS[platform.running] },
    },
  }
end

return M
