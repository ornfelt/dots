-- The list of every key and mouse binding, made from the registry, as text. Two readers:
--
--   the keybind tool   ~/.wezterm/wezterm_keybinds.txt, written on the first status tick after a
--                      load when something changed (the keymap_export setting)
--   the notes          KEYMAPS.md, a table, by a run without a window:
--                      WEZCONF_EXPORT=<file>.md wezterm --config-file <dir>/wezterm.lua show-keys
--
-- WEZCONF_EXPORT names a file to write while the config loads, whatever the setting; a name that
-- ends in .md gets the table, any other the tool's format.
local constants = require('wezconf.core.constants')
local events = require('wezconf.core.events')
local files = require('wezconf.core.files')
local gate = require('wezconf.core.gate')
local log = require('wezconf.core.log')
local map = require('wezconf.core.map')
local paths = require('wezconf.core.paths')
local registry = require('wezconf.core.registry')
local settings = require('wezconf.core.settings')

local M = {}

local FILE_NAME = 'wezterm_keybinds.txt'
local HEADER = '# WezTerm Keybindings\n# Format: keybind | description | additional info\n'
local TABLE_HEADER = '| Keys | Does | When | Area | Defined at |\n| --- | --- | --- | --- | --- |\n'
local KEY_NAMES = { [' '] = 'space' } -- keys the tool has another name for

---@param entry wezconf.Entry
---@return boolean
local function is_binding(entry)
  return entry.kind == 'key' or entry.kind == 'mouse'
end

--- A binding in the tool's notation: 'leader-shift-q', 'alt-h', 'mouse-ctrl-left-up',
--- 'mouse-left-down(3)' for a triple click.
---@param entry wezconf.Entry
---@return string
function M.notation(entry)
  local parts = {}
  if entry.mods ~= 0 then
    parts[1] = map.mods_text(entry.mods):lower():gsub('|', '-')
  end
  if entry.kind == 'key' then
    parts[#parts + 1] = KEY_NAMES[entry.key] or entry.key:lower()
    return table.concat(parts, '-')
  end
  local click = entry.click --[[@as wezconf.Click]]
  table.insert(parts, 1, 'mouse')
  parts[#parts + 1] = click.button:lower()
  parts[#parts + 1] = click.edge:lower()
  return table.concat(parts, '-') .. (click.streak > 1 and ('(%d)'):format(click.streak) or '')
end

--- The bindings by category, each category in the order of its files' lines.
---@return string
function M.as_text()
  local by_category, categories = {}, {}
  for order, entry in ipairs(registry.list()) do
    if is_binding(entry) then
      if not by_category[entry.category] then
        by_category[entry.category] = {}
        categories[#categories + 1] = entry.category
      end
      table.insert(by_category[entry.category], { entry = entry, order = order })
    end
  end
  table.sort(categories)

  local out = { HEADER }
  for _, category in ipairs(categories) do
    table.sort(by_category[category], function(a, b)
      if a.entry.file ~= b.entry.file then
        return a.entry.file < b.entry.file
      elseif a.entry.line ~= b.entry.line then
        return a.entry.line < b.entry.line
      end
      return a.order < b.order
    end)
    out[#out + 1] = '\n## ' .. category .. '\n'
    for _, item in ipairs(by_category[category]) do
      local entry = item.entry
      local where = gate.text(entry.when)
      local desc = entry.desc .. (where and ' [' .. where .. ']' or '')
      out[#out + 1] = ('%s | %s | %s:%d\n'):format(M.notation(entry), desc, entry.file, entry.line)
    end
  end
  return table.concat(out)
end

--- The bindings as one markdown table, sorted by keys, each linked to its file's note.
---@return string
function M.as_markdown()
  local rows = {}
  for _, entry in ipairs(registry.list()) do
    if is_binding(entry) then
      local note = entry.file:gsub('%.lua$', '.md')
      rows[#rows + 1] = ('| `%s` | %s | %s | %s | [%s:%d](%s) |\n'):format(
        M.notation(entry),
        entry.desc:gsub('|', '\\|'),
        gate.text(entry.when) or '',
        entry.category,
        entry.file,
        entry.line,
        note
      )
    end
  end
  table.sort(rows)
  return TABLE_HEADER .. table.concat(rows)
end

--- Writes a list, unless the file already says the same.
---@param path string
---@param text string
local function write(path, text)
  -- Windows writes \r\n for each \n, and read gives the bytes
  local written = (files.read(path) or ''):gsub('\r\n', '\n')
  if written == text then
    return
  end
  local ok, err = files.write(path, text)
  if not ok then
    log.warn(('cannot write the list of keys: %s'):format(err))
  end
end

--- After every binding is made.
function M.setup()
  local asked = paths.env(constants.env.EXPORT)
  if asked then
    write(asked, asked:match('%.md$') and M.as_markdown() or M.as_text())
  end
  if not settings.get('keymap_export') then
    return
  end
  local written = false
  events.on(constants.events.STATUS, function()
    if not written then
      written = true
      write(paths.state(FILE_NAME), M.as_text())
    end
  end, 'Write the list of keys once after a load, when it changed')
end

return M
