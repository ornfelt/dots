-- Every key and mouse binding goes through here:
--
--   local map, mods = require('wezconf.core.map'), require('wezconf.core.map').mods
--   map.key('q', mods.LEADER, act.CloseCurrentPane({ confirm = false }), { desc = 'Close the pane' })
--   map.key('v', mods.LEADER_SHIFT, function(window, pane) ... end, { desc = 'Show the version' })
--   map.key(' ', mods.ALT_SHIFT, act.QuickSelect, { desc = 'Quick select', when = { os = 'windows' } })
--   map.mouse({ Up = { streak = 1, button = 'Left' } }, mods.CTRL, act.OpenLinkAtMouseCursor, { desc = '...' })
--
-- An action is wezterm's, or a function, which becomes a callback. A key bound twice is logged: of
-- two entries wezterm silently uses the last one.
local wezterm = require('wezterm')
local events = require('wezconf.core.events')
local gate = require('wezconf.core.gate')
local log = require('wezconf.core.log')
local registry = require('wezconf.core.registry')

local M = {}

local SHIFT, CTRL, ALT, SUPER, LEADER = 1, 2, 4, 8, 16

-- Modifier flags: combine with |, or use a named combination
M.mods = {
  NONE = 0,
  SHIFT = SHIFT,
  CTRL = CTRL,
  ALT = ALT,
  SUPER = SUPER,
  LEADER = LEADER,
  ALT_SHIFT = ALT | SHIFT,
  ALT_CTRL = ALT | CTRL,
  ALT_CTRL_SHIFT = ALT | CTRL | SHIFT,
  CTRL_SHIFT = CTRL | SHIFT,
  LEADER_ALT = LEADER | ALT,
  LEADER_CTRL = LEADER | CTRL,
  LEADER_SHIFT = LEADER | SHIFT,
}
-- In the order they are written out
local NAMES = {
  { flag = LEADER, name = 'LEADER' },
  { flag = ALT, name = 'ALT' },
  { flag = CTRL, name = 'CTRL' },
  { flag = SHIFT, name = 'SHIFT' },
  { flag = SUPER, name = 'SUPER' },
}

--- wezterm's text for modifier flags: 'LEADER|SHIFT', 'NONE'.
---@param mods integer
---@return string
function M.mods_text(mods)
  local names = {}
  for _, item in ipairs(NAMES) do
    if mods & item.flag ~= 0 then
      names[#names + 1] = item.name
    end
  end
  return #names > 0 and table.concat(names, '|') or 'NONE'
end

--- Capital letters are the small one with SHIFT: wezterm takes both for the same key.
---@param key string
---@param mods integer
---@return string key, integer mods
local function normalize(key, mods)
  if key:match('^%u$') then
    return key:lower(), mods | SHIFT
  end
  return key, mods
end

--- Sends a key to the program in the pane, as if it was pressed there.
---@param window table
---@param pane table
---@param key string
---@param mods integer
function M.send(window, pane, key, mods)
  window:perform_action(wezterm.action.SendKey({ key = key, mods = mods ~= 0 and M.mods_text(mods) or nil }), pane)
end

--- An action from a function, for wezterm's actions that take one: PromptInputLine, QuickSelectArgs.
---@param name string # for the log, when it fails
---@param fn function
---@return any
function M.callback(name, fn)
  return wezterm.action_callback(events.guard(name, fn))
end

---@class wezconf.MapOptions
---@field desc string # what it does, for the lists of keys
---@field when wezconf.Gate? # not bound where this doesn't hold
---@field category string? # default: from the file

---@param action any
---@param name string
---@return any
local function to_action(action, name)
  if type(action) == 'function' then
    return M.callback(name, action)
  end
  return action
end

local bound = {} ---@type table<string, wezconf.Entry[]>
local keys, mouse_bindings = {}, {}
local conflicts = {} ---@type string[]

---@param entry wezconf.Entry
local function check_conflict(entry)
  local id = entry.kind .. ' ' .. entry.name
  bound[id] = bound[id] or {}
  for _, other in ipairs(bound[id]) do
    if not gate.exclusive(entry.when, other.when) then
      local text = ('%s is bound twice: %s:%d and %s:%d'):format(id, other.file, other.line, entry.file, entry.line)
      conflicts[#conflicts + 1] = text
      log.warn(text)
    end
  end
  table.insert(bound[id], entry)
end

--- Binds a key.
---@param key string
---@param mods integer
---@param action any # a wezterm action, or function(window, pane)
---@param opts wezconf.MapOptions
function M.key(key, mods, action, opts)
  key, mods = normalize(key, mods)
  local name = M.mods_text(mods) .. '+' .. key
  local entry = { kind = 'key', name = name, key = key, mods = mods }
  entry.desc, entry.when, entry.category = opts.desc, opts.when, opts.category
  check_conflict(registry.add(entry, 2))
  if gate.allows(opts.when) then
    keys[#keys + 1] = { key = key, mods = M.mods_text(mods), action = to_action(action, name) }
  end
end

--- Binds a mouse button. event is wezterm's: { Up = { streak = 1, button = 'Left' } }
---@param event table
---@param mods integer
---@param action any
---@param opts wezconf.MapOptions
function M.mouse(event, mods, action, opts)
  local edge, details = next(event)
  ---@cast details -nil
  local name = ('%s+%s %s x%d'):format(M.mods_text(mods), edge, details.button, details.streak)
  local entry = { kind = 'mouse', name = name, mods = mods }
  entry.click = { edge = edge, button = details.button, streak = details.streak }
  entry.desc, entry.when, entry.category = opts.desc, opts.when, opts.category
  check_conflict(registry.add(entry, 2))
  if gate.allows(opts.when) then
    mouse_bindings[#mouse_bindings + 1] = { event = event, mods = M.mods_text(mods), action = to_action(action, name) }
  end
end

--- Puts the bindings made so far into the config.
---@param config table
function M.apply(config)
  config.keys = keys
  config.mouse_bindings = mouse_bindings
end

--- The keys bound twice, as text.
---@return string[]
function M.conflicts()
  return conflicts
end

return M
