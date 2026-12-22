-- Every map, command and autocmd the config defines, as core.keymap, core.command and
-- core.autocmd hand them over: also the ones gated off on this PC (another OS, a setting), so the
-- lists and the export are the same everywhere.
--
-- The export writes the registry in the format of the keybind tool's editors/nvim.txt
-- (`keybind | description (modes) | file:line` under `## <Category>` headings), which
-- ParseSourceKeybinds reads. It runs once after startup when
-- the KeymapExport setting is on and the content changed, and with :KeymapExport at any time.
local constants = require('nvconf.core.constants')
local flags = require('nvconf.core.flags')
local paths = require('nvconf.core.paths')

local M = {}

local EXPORT_HEADER = {
  '# Neovim Keybindings',
  '# Format: keybind | description | additional info',
}
local EXPORT_SETTING = 'KeymapExport'
local CATEGORY_GENERAL = 'General'
-- dirs (under lua/nvconf/) whose files are each their own category; elsewhere the first dir is
local FILE_AREAS = { 'features/', 'keymaps/', 'plugins/setup/' }
-- key names in the export's notation (lower case, as the tool's notation mostly is)
local KEY_NAMES = {
  leader = 'leader',
  localleader = 'localleader',
  cr = 'enter',
  enter = 'enter',
  ['return'] = 'enter',
  esc = 'esc',
  tab = 'tab',
  space = 'space',
  bs = 'bs',
  del = 'del',
  insert = 'insert',
  lt = '<',
  bar = '|',
  bslash = '\\',
}

---@alias nvconf.EntryKind 'map'|'command'|'autocmd'

---@class nvconf.Entry
---@field kind nvconf.EntryKind
---@field key string lhs, command name, or "Event pattern"
---@field desc string?
---@field modes integer? map mode mask
---@field scope string 'global', 'buffer' (a buffer-local set, e.g. 'lsp'), 'ft:<filetype>'
---@field set string? the buffer-local set's name
---@field file string defining file, relative to the config dir
---@field line integer
---@field category string
---@field gate string? why it may be off on this PC: 'os:windows', 'setting:AiMode=gp'
---@field os integer? the flags.os gate, if any
---@field term integer? the flags.term gate, if any
---@field when { setting: string, value: any }? the setting gate, if any (a function gate is not kept)
---@field shadows boolean? a buffer-local map meant to hide a global one there (no conflict)
---@field overrides boolean? replaces nvim's own key on purpose (no builtin-key warning)
---@field prefix boolean? the start of longer maps on purpose (no prefix conflict warning)
---@field prompt boolean? a key of a plugin's prompt (a picker's list): no builtin-key warning
---@field hidden boolean? left out of the export (a plugin's lazy-load stub command)
---@field seq integer? definition order
---@field nkey string? a map's key as nvim reads it (normalize_key), set by add()

---@type nvconf.Entry[]
local entries = {}
local last_seq = 0
-- the map entries by their key as nvim reads it, and by every proper start of it: the conflict
-- check looks a new key up instead of comparing it with every entry (that grew with each group
-- moved into the registry and cost ~9 ms at startup by run 8)
local by_key = {} ---@type table<string, nvconf.Entry[]>
local by_start = {} ---@type table<string, nvconf.Entry[]>
local relative = {} ---@type table<string, string> a chunk's source -> its path as entries keep it

---The defining file (relative to the config dir) and line of the call `level` frames up.
---@param level integer
---@return string file, integer line
function M.caller(level)
  local info = debug.getinfo(level + 1, 'Sl')
  local source = info and info.source or '?'
  if not relative[source] then
    local file = source:gsub('^@', '')
    relative[source] = paths.under(file, paths.config_dir()) or paths.normalize(file)
  end
  return relative[source], info and info.currentline or 0
end

---The category of a defining file: lua/nvconf/features/diff.lua -> Diff, lua/nvconf/lsp/init.lua
----> Lsp, lua/nvconf/plugins/setup/treesj.lua -> Treesj; a file outside lua/nvconf/ by its own name
---(after/ftplugin/c.lua -> C).
---@param file string relative to the config dir
---@return string
function M.category_of(file)
  local rel = file:match('^lua/' .. constants.NAMESPACE .. '/(.+)%.lua$')
  local name
  if rel then
    local parts = vim.split(rel, '/', { plain = true })
    local in_file_area = false
    for _, area in ipairs(FILE_AREAS) do
      in_file_area = in_file_area or vim.startswith(rel, area)
    end
    if #parts == 1 then
      name = parts[1]
    elseif in_file_area then
      name = parts[#parts] == 'init' and parts[#parts - 1] or parts[#parts]
    else
      name = parts[1]
    end
  else
    name = file:match('([^/]+)%.lua$')
    if name == 'init' then
      name = file:match('([^/]+)/init%.lua$') or CATEGORY_GENERAL
    end
  end
  if not name then
    return CATEGORY_GENERAL
  end
  return name:sub(1, 1):upper() .. name:sub(2)
end

---Adds an entry; returns it.
---@param e nvconf.Entry
---@return nvconf.Entry
function M.add(e)
  e.scope = e.scope or 'global'
  e.category = e.category or M.category_of(e.file)
  table.insert(entries, e)
  last_seq = last_seq + 1
  e.seq = last_seq
  if e.kind == 'map' then
    local key = M.normalize_key(e.key)
    e.nkey = key
    by_key[key] = by_key[key] or {}
    table.insert(by_key[key], e)
    for i = 1, #key - 1 do
      local start = key:sub(1, i)
      by_start[start] = by_start[start] or {}
      table.insert(by_start[start], e)
    end
  end
  return e
end

---Why a definition may be off on this PC, from its gates: 'os:windows', 'term:tmux',
---'setting:AiMode=gp', 'when' for a function; nil without one.
---@param opts { os?: integer, term?: integer, when?: nvconf.Gate }
---@return string?
local function gate_text(opts)
  local parts = {}
  if opts.os then
    table.insert(parts, 'os:' .. flags.os_names(opts.os))
  end
  if opts.term then
    table.insert(parts, 'term:' .. flags.term_names(opts.term))
  end
  if type(opts.when) == 'table' then
    table.insert(parts, ('setting:%s=%s'):format(opts.when.setting, vim.inspect(opts.when.value)))
  elseif opts.when then
    table.insert(parts, 'when')
  end
  return #parts > 0 and table.concat(parts, ',') or nil
end

---Adds the entry of a map, command or autocmd as its definition's options describe it: e holds
---what only its kind knows (key, scope, modes, where), the rest comes from opts.
---@param e table the entry's own fields: kind, key, file, line, scope, ...
---@param opts table the definition's options (nvconf.MapOpts, CommandOpts, AutocmdOpts, DeclareOpts)
---@return nvconf.Entry
function M.define(e, opts)
  e.desc = opts.desc
  e.category = opts.category
  e.gate = gate_text(opts)
  e.os, e.term = opts.os, opts.term
  e.when = type(opts.when) == 'table' and opts.when or nil
  e.overrides, e.prefix, e.prompt, e.hidden = opts.overrides, opts.prefix, opts.prompt, opts.hidden
  return M.add(e)
end

---Entries matching every field of filter (all when nil).
---@param filter? table
---@return nvconf.Entry[]
function M.list(filter)
  if not filter then
    return vim.list_slice(entries)
  end
  return vim.tbl_filter(function(e)
    for k, v in pairs(filter) do
      if e[k] ~= v then
        return false
      end
    end
    return true
  end, entries)
end

---Takes an entry out again.
---@param e nvconf.Entry
function M.remove(e)
  local function drop(list)
    for i, other in ipairs(list or {}) do
      if other == e then
        table.remove(list, i)
        return
      end
    end
  end
  drop(entries)
  if e.nkey then
    drop(by_key[e.nkey])
    for i = 1, #e.nkey - 1 do
      drop(by_start[e.nkey:sub(1, i)])
    end
  end
end

---A key as vim compares it (<leader> expanded, <C-a> and <c-A> the same).
---@param lhs string
---@return string
function M.normalize_key(lhs)
  return vim.keycode(lhs)
end

---@param value any a gate's value: one, or a list of them
---@return any[]
local function value_list(value)
  return type(value) == 'table' and value or { value }
end

---Whether two entries can never be set together: OS or terminal gates with nothing in common, or
---gates on the same setting with no value in common (the cmp and blink keys of CompletionEngine).
---@param a nvconf.Entry
---@param b nvconf.Entry
---@return boolean
local function exclusive(a, b)
  if a.os and b.os and not flags.overlaps(a.os, b.os) then
    return true
  end
  if a.term and b.term and not flags.overlaps(a.term, b.term) then
    return true
  end
  if not (a.when and b.when) or a.when.setting ~= b.when.setting then
    return false
  end
  for _, v in ipairs(value_list(a.when.value)) do
    if vim.tbl_contains(value_list(b.when.value), v) then
      return false
    end
  end
  return true
end

---Map entries the new one clashes with: the same key in overlapping modes and scope (a
---buffer-local set clashes with the global maps it shadows, unless one of the two is marked
---`shadows`, and with itself); with prefixes, also
---a key that is the start of the other (the shorter one waits 'timeoutlen' for more keys). Two
---entries whose gates exclude each other never clash.
---@param e nvconf.Entry
---@param prefixes? boolean
---@return { entry: nvconf.Entry, prefix: boolean }[]
function M.conflicts(e, prefixes)
  local key = e.nkey or M.normalize_key(e.key)
  -- the same key, then (prefixes) the shorter keys it starts with and the longer ones starting
  -- with it
  local candidates = vim.list_slice(by_key[key] or {})
  if prefixes then
    for i = 1, #key - 1 do
      vim.list_extend(candidates, by_key[key:sub(1, i)] or {})
    end
    vim.list_extend(candidates, by_start[key] or {})
  end
  table.sort(candidates, function(a, b)
    return a.seq < b.seq
  end)
  local found = {}
  for _, other in ipairs(candidates) do
    if other ~= e and other.modes and flags.overlaps(other.modes, e.modes or 0) and not exclusive(e, other) then
      local same_scope = other.scope == e.scope and other.set == e.set
      local shadows = (other.scope == 'global' or e.scope == 'global') and not (e.shadows or other.shadows)
      if same_scope or shadows then
        table.insert(found, { entry = other, prefix = other.nkey ~= key })
      end
    end
  end
  return found
end

---A key in the export's notation: <leader>ff -> leader-ff, <C-w>h -> c-w-h, <M-A> -> m-s-a,
---<leader>A -> leader-s-a, gf -> gf.
---@param lhs string
---@return string
function M.export_key(lhs)
  local tokens = {} ---@type { text: string, special: boolean }[]
  local i = 1
  while i <= #lhs do
    local special = lhs:match('^<[^<>]+>', i)
    if special then
      local inner = special:sub(2, -2)
      local mods, key = {}, inner
      while key:match('^[CMASDcmasd]%-.') do
        local m = key:sub(1, 1):lower()
        table.insert(mods, m == 'a' and 'm' or m == 'd' and 'd' or m)
        key = key:sub(3)
      end
      local lkey = key:lower()
      local name = KEY_NAMES[lkey] or (lkey:match('^f%d+$') and lkey)
      if not name then
        -- an upper-case letter means Shift with Alt (<M-A>), not with Ctrl alone: vim reads
        -- <C-E> as <C-e>
        local ctrl_only = #mods == 1 and mods[1] == 'c'
        if #key == 1 and key:match('%u') and #mods > 0 then
          -- <M-S-X> already says Shift: once, m-s-x
          if not ctrl_only and not vim.tbl_contains(mods, 's') then
            table.insert(mods, 's')
          end
          name = key:lower()
        else
          name = #key == 1 and key or lkey
        end
      end
      table.insert(mods, name)
      table.insert(tokens, { text = table.concat(mods, '-'), special = true })
      i = i + #special
    else
      local ch = lhs:sub(i, i)
      if ch:match('%u') then
        table.insert(tokens, { text = 's-' .. ch:lower(), special = true })
      else
        table.insert(tokens, { text = ch, special = false })
      end
      i = i + 1
    end
  end
  local out = ''
  for idx, t in ipairs(tokens) do
    local prev = tokens[idx - 1]
    if prev and (t.special or prev.special) then
      out = out .. '-'
    end
    out = out .. t.text
  end
  return out
end

---One export line of an entry.
---@param e nvconf.Entry
---@return string
local function export_line(e)
  local where = ('%s:%d'):format(e.file, e.line)
  local desc = e.desc or ''
  local key = e.kind == 'map' and M.export_key(e.key) or e.key
  if e.kind == 'map' then
    if e.scope == 'ft' or (e.scope and e.scope:match('^ft:')) then
      desc = desc .. ' [' .. e.scope:gsub('^ft:', '') .. ']'
    elseif e.scope == 'buffer' and e.set then
      desc = desc .. ' [' .. e.set .. ']'
    end
  end
  -- set only on some systems or terminals: say where
  if e.os then
    desc = desc .. ' [' .. flags.os_names(e.os) .. ']'
  end
  if e.term then
    desc = desc .. ' [' .. flags.term_names(e.term) .. ']'
  end
  if e.kind == 'map' then
    return ('%s | %s (%s) | %s'):format(key, desc, flags.mode_names(e.modes), where)
  elseif e.kind == 'command' then
    return ('cmd %s | %s | %s'):format(e.key, desc, where)
  end
  return ('autocmd %s | %s | %s'):format(e.key, desc, where)
end

---The export's lines: categories sorted, entries in definition order (file, line). Hidden entries
---are left out.
---@return string[]
function M.export_lines()
  local by_cat = {}
  for _, e in ipairs(entries) do
    if not e.hidden then
      by_cat[e.category] = by_cat[e.category] or {}
      table.insert(by_cat[e.category], e)
    end
  end
  local lines = vim.list_slice(EXPORT_HEADER)
  for cat, list in vim.spairs(by_cat) do
    table.sort(list, function(a, b)
      if a.file ~= b.file then
        return a.file < b.file
      end
      if a.line ~= b.line then
        return a.line < b.line
      end
      return a.seq < b.seq
    end)
    table.insert(lines, '')
    table.insert(lines, '## ' .. cat)
    for _, e in ipairs(list) do
      table.insert(lines, export_line(e))
    end
  end
  return lines
end

---The export file: $NVIM_KEYMAP_EXPORT, else stdpath('state')/nvim_keybinds.txt.
---@return string
function M.export_path()
  local env = vim.env[constants.ENV.KEYMAP_EXPORT]
  if env and env ~= '' then
    return env
  end
  return vim.fs.joinpath(vim.fn.stdpath('state'), constants.KEYMAP_EXPORT_FILE)
end

---Writes the export when its content changed (force: always). Returns the path and whether it
---was written.
---@param force? boolean
---@return string path, boolean written
function M.export(force)
  local path = M.export_path()
  local written, err = (force and paths.write_lines or paths.write_changed)(path, M.export_lines())
  if err then
    require('nvconf.core.log').error('keymap export: cannot write ' .. path .. ': ' .. err)
  end
  return path, written
end

---The deferred export after startup and :KeymapExport.
function M.setup()
  local au = require('nvconf.core.autocmd')
  require('nvconf.core.command').command('KeymapExport', function()
    local path = M.export(true)
    require('nvconf.core.log').info('keymaps exported to ' .. path)
  end, { desc = 'Write every map, command and autocmd to the keybind export file' })
  au.after_startup(function()
    if require('nvconf.settings').get(EXPORT_SETTING) then
      M.export()
    end
  end, { group = au.augroup('nvconf.registry'), desc = 'Keymap export: write it after startup when it changed' })
end

return M
