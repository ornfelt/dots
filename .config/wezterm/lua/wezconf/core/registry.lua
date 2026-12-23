-- Every key, mouse binding and event handler the config defines, also the ones gated off on this
-- PC, so lists made from it are the same everywhere.
local constants = require('wezconf.core.constants')

local M = {}

---@class wezconf.NewEntry
---@field kind 'key'|'mouse'|'event'
---@field name string # 'LEADER|SHIFT+q', 'CTRL+Up Left x1', an event's name
---@field desc string
---@field when wezconf.Gate?
---@field category string? # default: from the file, 'Panes'
---@field key string? # a key's, as bound
---@field mods integer? # a key's or mouse binding's modifier flags
---@field click wezconf.Click? # a mouse binding's

---@class wezconf.Click
---@field edge 'Up'|'Down'|'Drag'
---@field button string|table
---@field streak integer # 2: a double click

---@class wezconf.Entry: wezconf.NewEntry
---@field file string # 'lua/wezconf/keys/panes.lua'
---@field line integer
---@field category string

local entries = {} ---@type wezconf.Entry[]
local LUA_DIR = 'lua/' .. constants.NAMESPACE .. '/'

--- The file and line that called the function `level` levels up (1: the caller of this one).
--- wezterm has no debug library; an error message carries the position, its path cut to the last
--- 56 characters, which always holds lua/wezconf/... whole.
---@param level integer
---@return string file, integer line
function M.caller(level)
  -- + 2: this function and pcall
  local _, where = pcall(error, '', level + 2)
  local path, line = tostring(where):gsub('\\', '/'):match('^(.*):(%d+):')
  if not path then
    return '?', 0
  end
  local start = path:find(LUA_DIR, 1, true)
  return start and path:sub(start) or path, tonumber(line) --[[@as integer]]
end

--- A file's category: its own name, or its dir's for an init.lua ('lua/wezconf/keys/panes.lua':
--- 'Panes').
---@param file string
---@return string
function M.category_of(file)
  local name = file:gsub('/init%.lua$', ''):match('([^/]+)$') or file
  name = name:gsub('%.lua$', '')
  return name:sub(1, 1):upper() .. name:sub(2)
end

--- Adds an entry; its desc is required.
---@param entry wezconf.NewEntry
---@param level integer # of the definition, as caller() counts from the function that calls add
---@return wezconf.Entry
function M.add(entry, level)
  ---@cast entry wezconf.Entry
  entry.file, entry.line = M.caller(level + 1)
  assert(
    type(entry.desc) == 'string' and entry.desc ~= '',
    ('%s %s (%s:%d) has no desc'):format(entry.kind, entry.name, entry.file, entry.line)
  )
  entry.category = entry.category or M.category_of(entry.file)
  entries[#entries + 1] = entry
  return entry
end

--- The entries, of one kind when given, in definition order.
---@param kind string?
---@return wezconf.Entry[]
function M.list(kind)
  local found = {}
  for _, entry in ipairs(entries) do
    if not kind or entry.kind == kind then
      found[#found + 1] = entry
    end
  end
  return found
end

return M
