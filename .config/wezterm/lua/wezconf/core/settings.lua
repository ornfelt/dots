-- The config's switches and numbers in one table. get(name) answers with, first match wins: an env
-- switch, the value for this host, the value for this OS, the default.
--
-- Change a value here; an env switch is for one session or one PC, set where the whole session sees
-- it (setx on Windows, ~/.bash_profile or ~/.xinitrc on Linux), then restart wezterm.
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')

local M = {}

M.DEFAULT = 'default' -- what source() says when nothing else gives the value

---@alias wezconf.SettingValue boolean|number|string

---@class wezconf.EnvSwitch
---@field name string
---@field os wezconf.Os? # only read on this OS

---@class wezconf.Setting
---@field type 'boolean'|'number'|'string'|'choice'
---@field default wezconf.SettingValue
---@field desc string
---@field values string[]? # what a choice allows
---@field os table<wezconf.Os, wezconf.SettingValue>?
---@field host table<string, wezconf.SettingValue>? # by the host rules of core/platform.lua
---@field env (string|wezconf.EnvSwitch)[]? # the first one that is set wins

M.gpu_presets = {
  NONE = 'none', -- wezterm's own choice
  WEBGPU_VULKAN = 'webgpu_vulkan', -- WebGpu on the first Vulkan adapter
  WEBGPU_DX12 = 'webgpu_dx12', -- WebGpu on the first Dx12 adapter (Windows)
  WEBGPU_DISCRETE = 'webgpu_discrete', -- WebGpu on the first discrete GPU, any backend
  WEBGPU_INTEGRATED = 'webgpu_integrated', -- WebGpu on the integrated GPU (battery friendly)
  WEBGPU_HIGH_POWER = 'webgpu_high_power', -- WebGpu, the driver picks the fast adapter
  WEBGPU_LOW_POWER = 'webgpu_low_power', -- WebGpu, the driver picks the low power adapter
  OPENGL = 'opengl', -- OpenGL, whatever the platform gives
  OPENGL_EGL = 'opengl_egl', -- OpenGL through EGL (ANGLE on Windows)
  OPENGL_NO_EGL = 'opengl_no_egl', -- OpenGL through WGL / GLX
  SOFTWARE = 'software', -- CPU rendering: the last resort, remote sessions
}

---@param set table<string, string>
---@return string[] # its values, sorted
local function values_of(set)
  local values = {}
  for _, value in pairs(set) do
    values[#values + 1] = value
  end
  table.sort(values)
  return values
end

---@type table<string, wezconf.Setting>
M.definitions = {
  debug_messages = {
    type = 'boolean',
    default = false,
    desc = "Write debug messages to wezterm's log and ~/wez_log.txt",
  },
  gpu_preset = {
    type = 'choice',
    default = M.gpu_presets.NONE,
    values = values_of(M.gpu_presets),
    desc = 'Renderer and GPU (options/gpu.lua)',
  },
  font_size = {
    type = 'number',
    default = 11,
    host = { lenovo2 = 10, jonasus = 10 },
    desc = 'Font size in points',
  },
  max_fps = {
    type = 'number',
    default = 60, -- also wezterm's own default
    host = { lenovo2 = 240 },
    desc = 'Frames per second at most',
  },
  leader_key = {
    type = 'string',
    default = 'b',
    os = { windows = 'a' }, -- as tmux's; on Linux ctrl-a would clash with the real one
    desc = 'The leader is CTRL and this key',
  },
  hide_tab_bar_with_one_tab = {
    type = 'boolean',
    default = true,
    desc = 'Hide the tab bar, the status line with it, while a window has one tab',
  },
  tab_max_width = {
    type = 'number',
    default = 20,
    desc = 'Columns a tab takes at most',
  },
  tab_title_full_path = {
    type = 'boolean',
    default = true,
    desc = "Tab titles have the dir's whole path, cut at its start; off: only its name",
  },
  status_messages = {
    type = 'boolean',
    default = true,
    desc = 'Show messages on the status line; off: always as desktop notifications',
  },
  keymap_export = {
    type = 'boolean',
    default = true,
    desc = 'Keep ~/.wezterm/wezterm_keybinds.txt, the list of keys, up to date',
  },
  nvim_servers = {
    type = 'boolean',
    default = true,
    os = { linux = false },
    -- The shells' vim functions and wez_bg_tasks.py read the same variables
    env = { 'WEZ_NVIM_SERVERS', { name = 'WEZ_ENABLE_ON_LINUX', os = 'linux' } },
    desc = 'Keep headless nvim servers ready for the panes',
  },
  nvim_use_fork = {
    type = 'boolean',
    default = true,
    os = { linux = false },
    -- The shells' vim functions read the same variables
    env = { 'NVIM_USE_FORK', 'NVIM_FAST_START' },
    desc = 'The nvim servers run the nvim fork when it is there; off: the installed nvim',
  },
  nvim_fast_start = {
    type = 'boolean',
    default = true,
    os = { linux = false },
    -- The shells, the nvim config and the fork itself read it too
    env = { 'NVIM_FAST_START' },
    desc = 'The nvim fork starts fast by itself: no servers for it unless nvim_servers is set for this PC',
  },
  nvim_pool_size = {
    type = 'number',
    default = 5,
    desc = 'Servers in the pool once wezterm has started, those already there included; about 40 MB each',
  },
  nvim_pool_min_free = {
    type = 'number',
    default = 2,
    desc = "The shells' vim starts another server when only this many are free",
  },
  nvim_pool_refill = {
    type = 'boolean',
    default = false, -- or killing the servers by hand brings them back within a second
    desc = 'Fill the pool again whenever it has shrunk; off: once per wezterm',
  },
  background_worker = {
    type = 'boolean',
    default = true,
    env = { 'WEZ_BG_TASKS' },
    desc = 'Start scripts/bg/wez_bg_tasks.py and show what it finds',
  },
  worker_icons = {
    type = 'boolean',
    default = false,
    desc = 'Show icons for the nvim servers and the keyboard; off: only a text when nvim servers are out of date',
  },
  worker_ok_icons = {
    type = 'boolean',
    default = false,
    desc = 'With the icons: show the green ones too; off: an icon only when there is something to see',
  },
  worker_counts = {
    type = 'boolean',
    default = false,
    desc = 'Show how many nvim servers are out of date too',
  },
  worker_unknown_icon = {
    type = 'boolean',
    default = false,
    desc = 'Show a question mark while the worker does not answer',
  },
  pc_remote_warnings = {
    type = 'boolean',
    default = true,
    desc = 'Say so once when pc_remote.py has stopped or has no tailscale',
  },
  claude_usage = {
    type = 'boolean',
    default = true,
    os = { linux = false }, -- wez_bg_tasks.py has the same rule: CLAUDE_USAGE_ON_LINUX
    desc = 'Show the Claude usage; only until LEADER+c is pressed the first time, its choice is remembered',
  },
  claude_usage_spend = {
    type = 'boolean',
    default = false,
    desc = 'Show what was spent beyond the subscription too',
  },
  claude_usage_attention = {
    type = 'boolean',
    default = true,
    desc = 'Show a flag while a Claude Code session waits for an answer',
  },
  agent_markers = {
    type = 'boolean',
    default = true,
    desc = "Mark the tabs whose agent has finished until they're visited, and say so",
  },
  agent_short_messages = {
    type = 'boolean',
    default = false,
    desc = "Say it in fewer words: 'gfx (t3 p18)', not 'Finished in gfx (tab 3, pane 18)'",
  },
}

-- An env switch with one of these (any case) is off, with anything else on
local OFF_WORDS = { ['0'] = true, off = true, ['false'] = true, no = true }

---@param name string
---@param message string
local function warn(name, message)
  -- Required here: the log reads a setting itself
  require('wezconf.core.log').warn(('setting %s: %s'):format(name, message))
end

--- The value an env variable's text stands for, nil when it doesn't fit the setting.
---@param definition wezconf.Setting
---@param text string
---@return wezconf.SettingValue?
local function convert(definition, text)
  if definition.type == 'boolean' then
    return not OFF_WORDS[text:lower()]
  elseif definition.type == 'number' then
    return tonumber(text)
  elseif definition.type == 'string' then
    return text
  end
  for _, value in ipairs(definition.values) do
    if value == text:lower() then
      return value
    end
  end
end

---@param name string
---@param definition wezconf.Setting
---@return wezconf.SettingValue? value, string? variable
local function from_env(name, definition)
  for _, switch in ipairs(definition.env or {}) do
    local variable = type(switch) == 'table' and switch.name or switch --[[@as string]]
    local text = (paths.env(variable) or ''):gsub('%s', '')
    local applies = type(switch) == 'string' or switch.os == nil or switch.os == platform.os
    if applies and text ~= '' then
      local value = convert(definition, text)
      if value ~= nil then
        return value, variable
      end
      warn(name, ('%s=%s is not a %s it knows'):format(variable, text, definition.type))
    end
  end
end

---@param name string
---@return wezconf.SettingValue value, string source
local function resolve(name)
  local definition = assert(M.definitions[name], 'unknown setting: ' .. tostring(name))
  local value, variable = from_env(name, definition)
  if value ~= nil then
    return value, 'env ' .. variable
  end
  value = definition.host and definition.host[platform.host]
  if value ~= nil then
    return value, 'host ' .. platform.host
  end
  value = definition.os and definition.os[platform.os]
  if value ~= nil then
    return value, 'os ' .. platform.os
  end
  return definition.default, M.DEFAULT
end

local resolved = {} ---@type table<string, { value: wezconf.SettingValue, source: string }>

---@param name string
---@return { value: wezconf.SettingValue, source: string }
local function entry(name)
  if not resolved[name] then
    local value, source = resolve(name)
    resolved[name] = { value = value, source = source }
  end
  return resolved[name]
end

--- A setting's value on this PC. An unknown name is an error.
---@param name string
---@return any
function M.get(name)
  return entry(name).value
end

--- A setting's value on an OS, before any host rule or env switch.
---@param name string
---@param os_name wezconf.Os
---@return any
function M.on_os(name, os_name)
  local definition = assert(M.definitions[name], 'unknown setting: ' .. tostring(name))
  local value = (definition.os or {})[os_name]
  if value == nil then
    return definition.default
  end
  return value
end

--- Where the value comes from: 'default', 'os windows', 'host lenovo2', 'env WEZ_BG_TASKS'.
---@param name string
---@return string
function M.source(name)
  return entry(name).source
end

return M
