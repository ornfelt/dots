-- Where the config runs: the OS, the host rules and which of the three builds. Nothing else asks
-- wezterm.target_triple, USERDOMAIN or WEZTERM_EXECUTABLE.
local wezterm = require('wezterm')

local M = {}

---@alias wezconf.Os 'linux'|'windows'
---@alias wezconf.Build 'installed'|'fork'|'wecterm'

M.is_windows = wezterm.target_triple:find('windows', 1, true) ~= nil
M.is_linux = not M.is_windows
---@type wezconf.Os[]
M.OS_NAMES = { 'linux', 'windows' }
---@type wezconf.Os
M.os = M.is_windows and 'windows' or 'linux'

M.build = {
  INSTALLED = 'installed',
  FORK = 'fork', -- the custom Rust fork, run from its target dir
  WECTERM = 'wecterm', -- the C port
}
-- What each build's executable path contains (lower case, forward slashes)
local FORK_PATH = 'dev/rs/wezterm/target/'
local WECTERM_NAME = 'wecterm-gui'

--- The build that runs this config, from WEZTERM_EXECUTABLE, which every build sets.
---@return wezconf.Build
local function running_build()
  local exe = (os.getenv('WEZTERM_EXECUTABLE') or ''):lower():gsub('\\', '/')
  if exe:find(WECTERM_NAME, 1, true) then
    return M.build.WECTERM
  elseif exe:find(FORK_PATH, 1, true) then
    return M.build.FORK
  end
  return M.build.INSTALLED
end
---@type wezconf.Build
M.running = running_build()

-- Host rules: the first whose text is part of USERDOMAIN (any case) names the host
local HOSTS = { 'lenovo2', 'jonasus' }

---@return string? # the matching host rule, nil on every other PC
local function host_rule()
  local domain = (os.getenv('USERDOMAIN') or ''):lower()
  for _, host in ipairs(HOSTS) do
    if domain:find(host, 1, true) then
      return host
    end
  end
end
M.host = host_rule()

-- Windows' name for this PC, '' on Linux
M.computer_name = os.getenv('COMPUTERNAME') or ''

-- The names this PC goes by in a file:// URI, lower case
local own_names = { [''] = true, localhost = true }
for _, name in ipairs({ wezterm.hostname(), M.computer_name }) do
  own_names[name:lower()] = true
end

--- Whether a URI's host means this PC.
---@param host string
---@return boolean
function M.is_this_host(host)
  return own_names[host:lower()] == true
end

--- Whether the build knows a config option. In the config itself an unknown one is ignored, but wezterm
--- opens a window about it at every start; a config_builder refuses it.
---@param name string
---@param value any # one the option takes
---@return boolean
local function knows_option(name, value)
  return (pcall(function()
    wezterm.config_builder()[name] = value
  end))
end

-- What only some builds can do, each asked for once
---@type table<string, fun(): boolean>
local CAPABILITIES = {
  smear_cursor = function()
    return wezterm.has_smear_cursor == true
  end,
  whip_cursor = function()
    return wezterm.has_whip_cursor == true
  end,
  -- Newer than the whip: a fork from in between has the one without the other
  swap_whip_cursor = function()
    return wezterm.has_action('SwapWhipCursorSide')
  end,
  close_tab_button = function()
    return knows_option('show_close_tab_button_in_tabs', false)
  end,
}

local answers = {} ---@type table<string, boolean>

--- Whether the running build has a capability; an unknown name is an error.
---@param name string
---@return boolean
function M.has(name)
  if answers[name] == nil then
    answers[name] = assert(CAPABILITIES[name], 'unknown capability: ' .. tostring(name))()
  end
  return answers[name]
end

return M
