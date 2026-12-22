-- What the specs use: the config's modules loaded as if on another OS, host or build, comparisons,
-- and the fakes of shims.lua.
local wezterm = require('wezterm')
local shims = require('shims')

local M = { shims = shims }

local CONFIG_DIR = wezterm.config_dir .. '/..'
local NAMESPACE = 'wezconf'
local LUA_DIR = CONFIG_DIR .. '/lua/'
package.path = LUA_DIR .. '?.lua;' .. LUA_DIR .. '?/init.lua;' .. package.path

M.CONFIG_DIR = CONFIG_DIR
M.HOME = '/home/tester'
M.WINDOWS_HOME = 'C:/Users/tester'
local TRIPLES = { linux = 'x86_64-unknown-linux-gnu', windows = 'x86_64-pc-windows-msvc' }
local NEUTRAL_ENV = {
  linux = { HOME = M.HOME },
  windows = { USERPROFILE = 'C:\\Users\\tester', COMPUTERNAME = 'PC' },
}

shims.install()

local env = {} ---@type table<string, string>
os.getenv = function(name)
  return env[name]
end

--- Makes the next load() see this OS and only these environment variables.
---@param os_name 'linux'|'windows'
---@param variables table<string, string>?
function M.on(os_name, variables)
  wezterm.target_triple = TRIPLES[os_name]
  env = {}
  for _, source in ipairs({ NEUTRAL_ENV[os_name], variables or {} }) do
    for name, value in pairs(source) do
      env[name] = value
    end
  end
  for name in pairs(package.loaded) do
    if name == NAMESPACE or name:sub(1, #NAMESPACE + 1) == NAMESPACE .. '.' then
      package.loaded[name] = nil
    end
  end
  shims.handlers = {}
  shims.take()
end

--- A fresh start before each spec: Linux, no scene.
function M.reset()
  M.on('linux')
  shims.scene = nil
end

--- A module of the config: load('core.paths').
---@param name string
---@return any
function M.load(name)
  return require(NAMESPACE .. (name ~= '' and '.' or '') .. name)
end

local CALLER = 2 -- an error level: the line of the spec that compares

---@param actual any
---@param expected any
---@param label string?
function M.eq(actual, expected, label)
  local got, want = shims.dump(actual), shims.dump(expected)
  if got ~= want then
    error(('%sgot %s, expected %s'):format(label and label .. ': ' or '', got, want), CALLER)
  end
end

--- The error fn raises, as text; an error of its own when it raises none.
---@param fn function
---@param ... any
---@return string
function M.error_of(fn, ...)
  local ok, err = pcall(fn, ...)
  if ok then
    error('raised no error', CALLER)
  end
  return tostring(err)
end

---@param text string
---@param part string
function M.contains(text, part)
  if not text:find(part, 1, true) then
    error(('%s does not contain %s'):format(shims.dump(text), shims.dump(part)), CALLER)
  end
end

return M
