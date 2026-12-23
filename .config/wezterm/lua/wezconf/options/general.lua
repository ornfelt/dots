-- The terminal itself: the shell and its environment, reload, bell, scrollback, keyboard, panes, the mux domain.
local nvim = require('wezconf.nvim')
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')

local M = {}

local SCROLLBACK_LINES = 10000 -- wezterm's default is 3500
local LEADER_TIMEOUT_MS = 1000
-- -NoLogo: without the banner the cursor is still on the first row when gui-startup maximizes the
-- window. With it, wezterm put the prompt's first letter at the end of the row above (wezterm #7994,
-- fixed by PR #8021).
local WINDOWS_SHELL = { 'powershell.exe', '-NoLogo' }

---@param config table
function M.apply(config)
  if platform.is_windows then
    config.default_prog = WINDOWS_SHELL
  end
  config.set_environment_variables = nvim.env()
  config.automatically_reload_config = true
  config.audible_bell = 'Disabled'
  config.scrollback_lines = SCROLLBACK_LINES
  config.unix_domains = { { name = 'unix' } }

  config.leader = { key = settings.get('leader_key'), mods = 'CTRL', timeout_milliseconds = LEADER_TIMEOUT_MS }
  config.use_dead_keys = false

  config.unzoom_on_switch_pane = true
  config.pane_focus_follows_mouse = false
end

return M
