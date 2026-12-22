-- The config's switches (nvim_config.txt), read through one API:
--
--   local settings = require('nvconf.settings')
--   settings.get('SelectedFilePicker')        -- 'telescope' (checked, aliases resolved)
--   settings.set('DebugPrint', true)          -- writes the file, runs the row's on_change
--   settings.toggle('UseTsMdViewer'); settings.cycle('AiMode')
--
-- The rows live in nvconf.settings.defs. setup() creates their commands (:ToggleDebugPrint,
-- :CycleFilePicker, :SetLlamaUrl, ...), :Setting and :PrintConfig. A value that is missing, empty
-- or not one the row allows reads as the row's default.
local defs = require('nvconf.settings.defs')
local store = require('nvconf.settings.store')

local M = {}

local TRUE, FALSE = 'true', 'false'
local SHOW_SEP = '  '
local MSG_SET = '%s: %s'
local MSG_RESTART = ' (takes effect after a restart)'
local PREFIX = { boolean = 'Toggle', choice = 'Cycle', string = 'Set' }

M.PICKERS = defs.PICKERS
M.GREP_BACKENDS = defs.GREP_BACKENDS
M.AI_MODES = defs.AI_MODES
M.PLUGIN_MANAGERS = defs.PLUGIN_MANAGERS
M.COMPLETION_ENGINES = defs.COMPLETION_ENGINES
M.PYTHON_SERVERS = defs.PYTHON_SERVERS
M.available_grep_backends = defs.available_grep_backends

---@type table<string, nvconf.SettingDef> by lower-cased key
local by_key = {}
for _, d in ipairs(defs.list) do
  by_key[d.key:lower()] = d
end

---@type table<string, boolean|string> values of session rows, read once
local session_values = {}

---@param key string
---@return nvconf.SettingDef
local function def_of(key)
  return assert(by_key[key:lower()], 'unknown setting: ' .. tostring(key))
end

---A row's choices.
---@param d nvconf.SettingDef
---@return string[]
local function choices(d)
  local v = d.values
  return type(v) == 'function' and v() or v or {}
end

---The value a raw string stands for, or nil when the row does not allow it.
---@param d nvconf.SettingDef
---@param raw string|boolean|nil
---@return boolean|string|nil
local function convert(d, raw)
  if raw == nil then
    return nil
  end
  if d.type == 'boolean' then
    if type(raw) == 'boolean' then
      return raw
    end
    local l = raw:lower()
    if l == TRUE then
      return true
    elseif l == FALSE then
      return false
    end
    return nil
  end
  raw = tostring(raw)
  if d.type == 'string' then
    return raw
  end
  local l = raw:lower()
  l = d.aliases and d.aliases[l] or l
  for _, c in ipairs(choices(d)) do
    if c:lower() == l then
      return c
    end
  end
  if d.open and vim.trim(raw) ~= '' then
    return vim.trim(raw)
  end
  return nil
end

---The file's raw value of a row ('' of a non-string row counts as missing).
---@param d nvconf.SettingDef
---@return string?
local function raw_of(d)
  local raw = store.read(d.key)
  return not (raw == '' and d.type ~= 'string') and raw or nil
end

---The value in the file, checked; the default when missing or not allowed.
---@param key string
---@return boolean|string
function M.stored(key)
  local d = def_of(key)
  local v = convert(d, raw_of(d))
  if v == nil then
    return d.default
  end
  return v
end

---A setting's value. Session rows keep the value read first until restart.
---@param key string
---@return boolean|string
function M.get(key)
  local d = def_of(key)
  if d.session then
    if session_values[d.key] == nil then
      session_values[d.key] = M.stored(d.key)
    end
    return session_values[d.key]
  end
  return M.stored(d.key)
end

---@param value boolean|string
---@return string
local function to_text(value)
  return type(value) == 'boolean' and (value and TRUE or FALSE) or tostring(value)
end

---Sets a setting (written to the file). Returns false and a message when the value is not one
---the row allows or the file cannot be written.
---@param key string
---@param value boolean|string
---@param opts? { quiet?: boolean }
---@return boolean, string?
function M.set(key, value, opts)
  local d = def_of(key)
  local v = convert(d, value)
  if v == nil then
    local allowed = d.type == 'boolean' and { TRUE, FALSE } or choices(d)
    return false, ('%s: %s is not one of %s'):format(d.key, to_text(value), table.concat(allowed, ', '))
  end
  if d.type == 'string' then
    v = vim.trim(v --[[@as string]])
  end
  local ok, err = store.write(d.key, to_text(v))
  if not ok then
    return false, ('%s: cannot write %s: %s'):format(d.key, store.path(), tostring(err))
  end
  if d.on_change then
    d.on_change(v)
  end
  if not (opts and opts.quiet) then
    local log = require('nvconf.core.log')
    log.info(MSG_SET:format(d.key, to_text(v)) .. ((d.restart or d.session) and MSG_RESTART or ''))
  end
  return true
end

---Flips a boolean setting (its value in the file, also for a session row).
---@param key string
---@return boolean, string?
function M.toggle(key)
  return M.set(key, not M.stored(key))
end

---Moves a choice to its next value. A value the row does not allow reads as the default, so it
---moves on from there.
---@param key string
---@return boolean, string?
function M.cycle(key)
  local d = def_of(key)
  local list = choices(d)
  local current = M.stored(d.key)
  local index = 0
  for i, c in ipairs(list) do
    if c == current then
      index = i
    end
  end
  return M.set(d.key, list[index % #list + 1])
end

---@alias nvconf.Gate (fun():boolean)|{ setting: string, value: any }

---Whether a gate holds: a function's result, or a setting's value equal to `value` (one of them
---when `value` is a list). nil always holds.
---@param when nvconf.Gate?
---@return boolean
function M.holds(when)
  if when == nil then
    return true
  end
  if type(when) == 'function' then
    return when() and true or false
  end
  local value = M.get(when.setting)
  if type(when.value) == 'table' then
    return vim.tbl_contains(when.value, value)
  end
  return value == when.value
end

---The rows (for listings and completion).
---@return nvconf.SettingDef[]
function M.defs()
  return defs.list
end

---The name of a row's generated command: Toggle<Key>, Cycle<Key>, Set<Key>, or its `command`.
---@param d nvconf.SettingDef
---@return string
function M.command_name(d)
  return d.command or (PREFIX[d.type] .. d.key)
end

---The rows whose value in the file is not one they allow (the default is used).
---@return { key: string, raw: string }[]
function M.invalid()
  local list = {}
  for _, d in ipairs(defs.list) do
    local raw = raw_of(d)
    if raw ~= nil and convert(d, raw) == nil then
      table.insert(list, { key = d.key, raw = raw })
    end
  end
  return list
end

---The keys of the file no row reads.
---@return string[]
function M.unknown()
  local list = {}
  for k in vim.spairs(store.values()) do
    if not by_key[k] then
      table.insert(list, k)
    end
  end
  return list
end

---The listing :PrintConfig and :Setting show: every row, its value, its default.
---@return string[]
function M.listing()
  local width = 0
  for _, d in ipairs(defs.list) do
    width = math.max(width, #d.key)
  end
  local lines = { 'Settings file: ' .. store.path() }
  for _, d in ipairs(defs.list) do
    local value, default = to_text(M.stored(d.key)), to_text(d.default)
    local mark = value == default and '' or (' (default ' .. (default == '' and '""' or default) .. ')')
    table.insert(lines, ('  %-' .. width .. 's%s%s%s%s%s'):format(d.key, SHOW_SEP, value == '' and '""' or value, mark, SHOW_SEP, '- ' .. d.desc))
  end
  local unknown = M.unknown()
  if #unknown > 0 then
    table.insert(lines, '  Not used by the config: ' .. table.concat(unknown, ', '))
  end
  return lines
end

---@param ok boolean
---@param err string?
local function report(ok, err)
  if not ok then
    require('nvconf.core.log').error(err --[[@as string]])
  end
end

---Completion for :Setting: keys, then the key's values.
---@param arg_lead string
---@param cmd_line string
---@return string[]
local function complete(arg_lead, cmd_line)
  local words = vim.split(vim.trim(cmd_line), '%s+')
  local candidates = {}
  if #words == 1 or (#words == 2 and arg_lead ~= '') then
    for _, d in ipairs(defs.list) do
      table.insert(candidates, d.key)
    end
  else
    local d = by_key[words[2]:lower()]
    if d then
      candidates = d.type == 'boolean' and { TRUE, FALSE } or vim.list_slice(choices(d))
    end
  end
  return require('nvconf.core.command').matching(candidates, arg_lead)
end

---Seeds the file, applies the rows that set something at startup, creates the commands.
function M.setup()
  store.seed()
  vim.g.tabline_show_index = M.get('ShowTabIndex')
  local command = require('nvconf.core.command').command
  local log = require('nvconf.core.log')
  for _, d in ipairs(defs.list) do
    local name = M.command_name(d)
    if d.type == 'boolean' then
      command(name, function()
        report(M.toggle(d.key))
      end, { desc = 'Toggle the ' .. d.key .. ' setting: ' .. d.desc })
    elseif d.type == 'choice' then
      command(name, function()
        report(M.cycle(d.key))
      end, { desc = 'Cycle the ' .. d.key .. ' setting: ' .. d.desc })
    else
      command(name, function(args)
        report(M.set(d.key, args.args))
      end, { nargs = '?', desc = 'Set the ' .. d.key .. ' setting (no argument: empty): ' .. d.desc })
    end
  end
  command('PrintConfig', function()
    log.echo(M.listing())
  end, { desc = 'List every setting with its value, default and meaning' })
  command('Setting', function(args)
    local key, value = args.fargs[1], args.fargs[2]
    if not key then
      log.echo(M.listing())
    elseif not by_key[key:lower()] then
      report(false, 'unknown setting: ' .. key)
    elseif value == nil then
      log.echo({ MSG_SET:format(def_of(key).key, to_text(M.get(key))) })
    else
      report(M.set(key, table.concat(vim.list_slice(args.fargs, 2), ' ')))
    end
  end, { nargs = '*', complete = complete, desc = 'Show or set a setting: :Setting [key [value]]' })
end

return M
