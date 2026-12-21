-- The only place vim.keymap.set / vim.keymap.del are called.
--
--   local F = require('nvconf.core.flags')
--   local keymap = require('nvconf.core.keymap')
--   keymap.map('<leader>ff', pick_files, { desc = 'Find files' })          -- normal mode by default
--   keymap.map('J', ":m '>+1<CR>gv=gv", { mode = F.mode.X, desc = 'Move the lines down' })
--   keymap.map('<C-z>', detach, { os = F.os.WINDOWS, desc = 'Detach the UI' })
--   keymap.map('<M-->', ask, { when = { setting = 'AiMode', value = 'gp' }, desc = '...' })
--   keymap.map('<C-w>h', left, { term = F.term.MUX, desc = '...' })     -- in wezterm and tmux only
--
-- Buffer-local maps are declared once, at load time, as a named set and applied per buffer, so
-- the registry and the conflict check see them on every PC:
--
--   keymap.buffer_set('lsp', { { 'gd', vim.lsp.buf.definition, desc = 'Go to definition' } })
--   keymap.apply('lsp', ev.buf)                                    -- in the LspAttach callback
--   keymap.buffer_set('sql', defs, { filetypes = { 'sql' } })      -- applied on FileType
--
-- Every map is registered (core.registry) even when its gate is off on this PC. Warnings, each a
-- setting: a key the registry already holds in an overlapping mode and scope
-- (KeymapWarnConflicts, on); a key nvim or a plugin already maps, or a builtin command key from
-- $VIMRUNTIME/doc/index.txt (KeymapWarnBuiltin, off). A map marked `overrides` replaces nvim's
-- key on purpose (no builtin warning); one marked `prefix` is the start of longer maps on purpose
-- (they wait 'timeoutlen'; no conflict warning for that).
local bit = require('bit')
local flags = require('nvconf.core.flags')
local registry = require('nvconf.core.registry')

local M = {}

local CONFLICT_SETTING = 'KeymapWarnConflicts'
local BUILTIN_SETTING = 'KeymapWarnBuiltin'
local FT_GROUP = 'nvconf.buffer_sets'
-- frames from registry.caller() up to the defining call: map(), then its caller
local CALLER_LEVEL = 2
-- index.txt sections and the modes their keys belong to
local INDEX_SECTIONS = {
  ['*insert-index*'] = flags.mode.I,
  ['*normal-index*'] = flags.mode.N,
  ['*visual-index*'] = flags.mode.X,
  ['*ex-edit-index*'] = flags.mode.C,
  ['*objects*'] = flags.mode.O,
}

---@class nvconf.MapOpts
---@field desc? string what the map does (:map, the pickers, the export); required unless legacy
---@field mode? integer flags.mode bitmask (default flags.mode.N)
---@field buffer? integer|boolean buffer-local (true / 0: the current buffer)
---@field silent? boolean default true
---@field expr? boolean
---@field nowait? boolean
---@field remap? boolean
---@field replace_keycodes? boolean
---@field os? integer flags.os gate: set only on these systems
---@field term? integer flags.term gate: set only in these terminals
---@field when? nvconf.Gate set only when this holds at load (settings.holds)
---@field overrides? boolean replaces nvim's own key on purpose: no KeymapWarnBuiltin warning
---@field prefix? boolean the start of longer maps on purpose (they wait 'timeoutlen'): no conflict
---warning for that
---@field category? string the export's heading (default: the defining module's area)
---@field legacy? boolean from an old module through the myconfig shim: no desc needed
---@field _level? integer internal: frames up to the defining call

---@class nvconf.MapDef: nvconf.MapOpts
---@field [1] string lhs
---@field [2] string|function rhs

---@type table<string, { defs: nvconf.MapDef[], opts: table }>
local sets = {}
---@type table<string, boolean> file:line:lhs of runtime buffer maps already registered
local registered = {}


---@param opts nvconf.MapOpts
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

---@param opts nvconf.MapOpts
---@return boolean
local function gate_open(opts)
  return flags.os_allows(opts.os) and flags.term_allows(opts.term) and require('nvconf.settings').holds(opts.when)
end

local builtin_keys ---@type table<string, integer>? key -> modes, from index.txt

---The builtin command keys of $VIMRUNTIME/doc/index.txt by mode, parsed once.
---@return table<string, integer>
local function builtins()
  if builtin_keys then
    return builtin_keys
  end
  builtin_keys = {}
  local path = vim.fs.joinpath(vim.env.VIMRUNTIME, 'doc', 'index.txt')
  local mode
  for line in io.lines(path) do
    for tag, m in pairs(INDEX_SECTIONS) do
      if line:find(tag, 1, true) then
        mode = m
      end
    end
    -- |i_CTRL-A|	CTRL-A		insert previously inserted text
    local key = mode and line:match('^|[^|]+|%s+(%S+)')
    if key then
      key = key:gsub('CTRL%-(%S)', '<C-%1>')
      local ok, norm = pcall(registry.normalize_key, key)
      if ok then
        builtin_keys[norm] = bit.bor(builtin_keys[norm] or 0, mode)
      end
    end
  end
  return builtin_keys
end

---The two warn settings, read once while the config loads (a settings read stats the store, and
---several hundred maps are declared then); after VimEnter they are read for every map again, so a
---toggle applies at once.
---@type { conflicts: boolean, builtin: boolean }?
local startup_warn

---@return { conflicts: boolean, builtin: boolean }
local function warn_settings()
  if startup_warn then
    if vim.v.vim_did_enter == 0 then
      return startup_warn
    end
    startup_warn = nil
  end
  local settings = require('nvconf.settings')
  local w = { conflicts = settings.get(CONFLICT_SETTING) == true, builtin = settings.get(BUILTIN_SETTING) == true }
  if vim.v.vim_did_enter == 0 then
    startup_warn = w
  end
  return w
end

---@param e nvconf.Entry
local function warn_conflicts(e)
  if e.legacy then
    return -- the old modules' own clashes are old findings, fixed with their files
  end
  local warn = warn_settings()
  local log = require('nvconf.core.log')
  if warn.conflicts then
    for _, c in ipairs(registry.conflicts(e, true)) do
      local o = c.entry
      -- the shorter key of a prefix pair, marked as meant to be one
      local shorter = #registry.normalize_key(o.key) < #registry.normalize_key(e.key) and o or e
      if not (c.prefix and shorter.prefix) then
        local what = c.prefix and 'waits for a longer key' or 'is already mapped'
        log.warn(('map %s (%s) at %s:%d %s at %s:%d: %s (%s)'):format(e.key, flags.mode_names(e.modes), e.file, e.line, what, o.file, o.line, o.key, o.desc or ''))
      end
    end
  end
  if warn.builtin and not (e.prompt or e.overrides) then
    local key = registry.normalize_key(e.key)
    local b = builtins()[key]
    if b and flags.overlaps(b, e.modes) then
      log.warn(('map %s at %s:%d replaces a builtin key'):format(e.key, e.file, e.line))
    end
    for _, m in ipairs(flags.to_modes(e.modes)) do
      local existing = vim.fn.maparg(e.key, m == '' and ' ' or m, false, true)
      if existing.lhs and #registry.conflicts(e) == 0 then -- not one of ours
        log.warn(('map %s at %s:%d replaces an existing map (%s)'):format(e.key, e.file, e.line, existing.desc or existing.rhs or 'Lua'))
        break
      end
    end
  end
end

---@param lhs string
---@param rhs string|function
---@param opts nvconf.MapOpts
---@param buffer integer|boolean|nil
local function set(lhs, rhs, opts, buffer)
  vim.keymap.set(flags.to_modes(opts.mode or flags.mode.N), lhs, rhs, {
    desc = opts.desc,
    buffer = buffer,
    silent = opts.silent ~= false,
    expr = opts.expr,
    nowait = opts.nowait,
    remap = opts.remap,
    replace_keycodes = opts.replace_keycodes,
  })
end

---Maps lhs to rhs. Returns whether the map was set (false: its gate is off on this PC).
---@param lhs string
---@param rhs string|function
---@param opts nvconf.MapOpts
---@return boolean
function M.map(lhs, rhs, opts)
  assert(type(opts) == 'table' and (opts.desc or opts.legacy), 'keymap.map: desc is required for ' .. tostring(lhs))
  local file, line = registry.caller(opts._level or CALLER_LEVEL)
  local runtime_buffer = type(opts.buffer) == 'number' or opts.buffer == true
  local id = ('%s:%d:%s'):format(file, line, lhs)
  if not (runtime_buffer and registered[id]) then
    registered[id] = true
    local e = registry.add({
      kind = 'map',
      key = lhs,
      desc = opts.desc,
      modes = opts.mode or flags.mode.N,
      scope = runtime_buffer and 'buffer' or 'global',
      file = file,
      line = line,
      category = opts.category,
      gate = gate_text(opts),
      os = opts.os,
      term = opts.term,
      when = type(opts.when) == 'table' and opts.when or nil,
      legacy = opts.legacy,
      overrides = opts.overrides,
      prefix = opts.prefix,
    })
    warn_conflicts(e)
  end
  if not gate_open(opts) then
    return false
  end
  set(lhs, rhs, opts, opts.buffer)
  return true
end

---Maps every def of a list: { { lhs, rhs, desc = ..., mode = ... }, ... }; defaults apply to each.
---@param defs nvconf.MapDef[]
---@param defaults? nvconf.MapOpts
function M.map_list(defs, defaults)
  for _, d in ipairs(defs) do
    local opts = vim.tbl_extend('force', defaults or {}, d)
    opts[1], opts[2] = nil, nil
    opts._level = CALLER_LEVEL + 1
    M.map(d[1], d[2], opts)
  end
end

---@class nvconf.DeclareOpts
---@field desc string
---@field mode? integer flags.mode bitmask (default flags.mode.N)
---@field filetype? string the plugin sets it buffer-local in buffers of this filetype (it may hide
---a global map of the same key there: no conflict warning for that)
---@field set? string the plugin sets it buffer-local in any buffer, as part of this named set (the
---completion keys): it may hide a global map of the same key, no conflict warning for that
---@field when? nvconf.Gate the plugin sets it only when this holds
---@field prompt? boolean the key works in a plugin's prompt (a picker's list), not on nvim's own
---buffers: the builtin-key check skips it
---@field overrides? boolean replaces nvim's own key on purpose: the builtin-key check skips it
---@field category? string
---@field _level? integer internal: frames up to the defining call (a helper that declares for its caller)

---Registers a map a plugin sets itself from the config's options (oil's keymaps, a picker's
---keys), so the export and the conflict check see it; nothing is mapped here. Returns lhs, so it
---can stand where the plugin's option takes the key:
---
---  keymaps = { [keymap.declare('<C-t>', { filetype = 'oil', desc = 'Open in a new tab' })] = ... }
---@param lhs string
---@param opts nvconf.DeclareOpts
---@return string
function M.declare(lhs, opts)
  assert(type(opts) == 'table' and opts.desc, 'keymap.declare: desc is required for ' .. tostring(lhs))
  local file, line = registry.caller(opts._level or CALLER_LEVEL)
  local id = ('%s:%d:%s'):format(file, line, lhs)
  if not registered[id] then
    registered[id] = true
    local scope = 'global'
    if opts.filetype then
      scope = 'ft:' .. opts.filetype
    elseif opts.set then
      scope = 'buffer'
    end
    warn_conflicts(registry.add({
      kind = 'map',
      key = lhs,
      desc = opts.desc,
      modes = opts.mode or flags.mode.N,
      scope = scope,
      set = opts.set,
      shadows = opts.filetype ~= nil or opts.set ~= nil,
      prompt = opts.prompt,
      overrides = opts.overrides,
      file = file,
      line = line,
      category = opts.category,
      gate = gate_text(opts),
      os = opts.os,
      when = type(opts.when) == 'table' and opts.when or nil,
    }))
  end
  return lhs
end

---Removes a map this config set.
---@param lhs string
---@param opts? { mode?: integer, buffer?: integer|boolean }
function M.unmap(lhs, opts)
  opts = opts or {}
  pcall(vim.keymap.del, flags.to_modes(opts.mode or flags.mode.N), lhs, { buffer = opts.buffer })
end

---@class nvconf.BufferSetOpts
---@field filetypes? string[] apply the set on FileType for these (else the owner calls apply())
---@field category? string

---Declares a buffer-local set at load time; the maps are set by apply() (or on FileType).
---@param name string
---@param defs nvconf.MapDef[]
---@param opts? nvconf.BufferSetOpts
function M.buffer_set(name, defs, opts)
  opts = opts or {}
  local file, line = registry.caller(2)
  sets[name] = { defs = defs, opts = opts }
  for _, d in ipairs(defs) do
    local e = registry.add({
      kind = 'map',
      key = d[1],
      desc = d.desc,
      modes = d.mode or flags.mode.N,
      scope = opts.filetypes and ('ft:' .. table.concat(opts.filetypes, ',')) or 'buffer',
      set = name,
      file = file,
      line = line,
      category = d.category or opts.category,
      gate = gate_text(d),
      os = d.os,
      term = d.term,
      when = type(d.when) == 'table' and d.when or nil,
      overrides = d.overrides,
      prefix = d.prefix,
    })
    assert(e.desc, ('keymap.buffer_set %s: desc is required for %s'):format(name, d[1]))
    warn_conflicts(e)
  end
  if opts.filetypes then
    local au = require('nvconf.core.autocmd')
    au.autocmd('FileType', {
      group = au.augroup(FT_GROUP, { clear = false }),
      pattern = opts.filetypes,
      callback = function(ev)
        M.apply(name, ev.buf)
      end,
      desc = 'Buffer-local maps: ' .. name,
    })
  end
end

---Sets a declared set's maps in a buffer (their gates checked now).
---@param name string
---@param buf integer
function M.apply(name, buf)
  local s = assert(sets[name], 'keymap.apply: no buffer set ' .. name)
  for _, d in ipairs(s.defs) do
    if gate_open(d) then
      set(d[1], d[2], d, buf)
    end
  end
end

---The modes vim.fn.mode() gives in visual mode: charwise, linewise, blockwise.
M.VISUAL_MODES = { v = true, V = true, ['\22'] = true }

---Leaves visual mode (a map's function that works on the selection marks: '< and '> are set then).
function M.exit_visual()
  if vim.fn.mode():match('^[vV\22]') then
    vim.cmd('normal! \27')
  end
end

---The selected text in visual mode, read off the buffer (no register is overwritten, a multibyte
---last character stays whole, a selection made upwards reads the same), and the selection's mode;
---nil outside visual mode. as_type reads it as another kind ('V': the whole lines).
---@param as_type? string 'v', 'V' or '\22'
---@return string[]?, string?
function M.selection(as_type)
  local mode = vim.fn.mode()
  if not M.VISUAL_MODES[mode] then
    return nil
  end
  return vim.fn.getregion(vim.fn.getpos('v'), vim.fn.getpos('.'), { type = as_type or mode }), mode
end

---The names of the declared buffer sets.
---@return string[]
function M.set_names()
  return vim.tbl_keys(sets)
end

return M
