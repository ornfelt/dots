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
  linux = { HOME = M.HOME, WEZ_BG_TASKS = '0' }, -- no spec starts the worker by accident
  windows = { USERPROFILE = 'C:\\Users\\tester', COMPUTERNAME = 'PC', WEZ_BG_TASKS = '0' },
}

shims.install()

local env = {} ---@type table<string, string>
os.getenv = function(name)
  return env[name]
end

local built = nil ---@type table? the config press() uses
local real_remove, real_rename, real_glob = os.remove, os.rename, wezterm.glob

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
  shims.on_sleep = nil
  os.remove, os.rename, wezterm.glob = real_remove, real_rename, real_glob
  built = nil
  shims.take()
end

--- A fresh start before each spec: Linux, no scene, nothing remembered over reloads.
function M.reset()
  M.on('linux')
  wezterm.GLOBAL = {}
  shims.scene = nil
end

--- A module of the config: load('core.paths').
---@param name string
---@return any
function M.load(name)
  return require(NAMESPACE .. (name ~= '' and '.' or '') .. name)
end

--- Files in memory in place of the disk's, path -> text, for the modules loaded from now on: Lua can't
--- make the dirs real ones need. The same table after another on() is what a reload finds.
---@param disk table<string, string>
---@return table<string, string> disk
function M.disk(disk)
  local files = M.load('core.files')
  files.read = function(path)
    return disk[path], not disk[path] and path .. ': No such file' or nil
  end
  files.write = function(path, text)
    disk[path] = text
    return true
  end
  files.append = function(path, text)
    disk[path] = (disk[path] or '') .. text
    return true
  end
  files.exists = function(path)
    return disk[path] ~= nil
  end
  os.rename = function(from, to)
    if disk[from] == nil then
      return nil, from .. ': No such file'
    end
    disk[from], disk[to] = nil, disk[from]
    return true
  end
  os.remove = function(path)
    disk[path] = nil
  end
  wezterm.glob = function(pattern)
    pattern = '^' .. pattern:gsub('%p', '%%%0'):gsub('%%%*', '[^/]*') .. '$'
    local found = {}
    for path in pairs(disk) do
      if path:find(pattern) then
        found[#found + 1] = path
      end
    end
    table.sort(found)
    return found
  end
  return disk
end

--- What format items look like, as shims.lua writes them: '<#98971a>main'.
---@param items table[]
---@return string
function M.look(items)
  return wezterm.format(items)
end

--- Presses a key in the current scene, 'LEADER|SHIFT+v', and returns the calls it makes. For a key
--- that asks for something first (a name, a selection), typed is the answer.
---@param name string
---@param typed string?
---@return string[]
function M.press(name, typed)
  built = built or M.load('').build()
  local action
  for _, entry in ipairs(built.keys) do
    if entry.mods .. '+' .. entry.key == name then
      action = entry.action
    end
  end
  assert(action, name .. ' is not bound')
  if type(action) == 'table' and not action.EmitEvent then
    action = select(2, next(action)).action
  end
  shims.take()
  shims.callbacks[action.EmitEvent](shims.scene.window, shims.scene.pane, typed)
  return shims.take()
end

--- A file of the spec's own in the temp dir: its dir and its name, with forward slashes on every OS.
---@return string dir, string name
function M.temp_file()
  local path = os.tmpname():gsub('\\', '/')
  return path:match('^(.*)/([^/]+)$')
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
