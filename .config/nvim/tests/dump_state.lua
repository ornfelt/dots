-- Dumps the state of the running config as sorted plain text: the baseline and the parity
-- reference of the revamp. Never sourced by nvim itself; tests/dump.sh runs it headless after
-- VimEnter, with 'verbose' set from the start so every map, option and command records the
-- file:line that defined it:
--
--   nvim --headless --cmd "set verbose=1 verbosefile=/tmp/v.log" \
--     -c "lua dofile('tests/dump_state.lua').on_enter({ out = '/tmp/state.txt', fixtures = 'tests/fixtures' })"
--
-- Sections: settings, options that differ from `nvim --clean`, global maps per mode, user
-- commands, autocmds, then per fixture file (one per filetype the config handles) the attached
-- LSP clients, the buffer-local maps, commands and autocmds, and the local options that differ
-- from the global ones. Paths are written relative to placeholders (<config>, <data>,
-- <plugins>, <runtime>, <fixtures>, ~) so two configs and two PCs compare.

local M = {}

local MODES = { 'n', 'x', 's', 'o', 'i', 'c', 't', 'l' }
local SETTINGS_FILE = 'nvim_config.txt'
-- the settings store's path when set (tests point it at scratch), else stdpath('data')/SETTINGS_FILE
local STORE_ENV = 'NVIM_CONFIG_STORE'
local DEFAULT_LSP_WAIT_MS = 10000
local SETTLE_MS = 300
local AFTER_ATTACH_MS = 800
local POLL_MS = 100
local ENTER_DELAY_MS = 500
local CLEAN_TIMEOUT_MS = 20000
local NONE = '-'
-- options the dump harness itself sets (--cmd 'set verbose=1 verbosefile=...', --clean's shada)
local IGNORED_OPTIONS = { verbose = true, verbosefile = true, shadafile = true }
-- run-specific parts of names: uuids, buffer numbers, function addresses
local VOLATILE = {
  { '%x%x%x%x%x%x%x%x_%x%x%x%x_%x%x%x%x_%x%x%x%x_%x%x%x%x%x%x%x%x%x%x%x%x', '<uuid>' },
  { 'b_%d+_', 'b_<buf>_' },
  { '(nvim%.[%w_.]+):%d+', '%1:<buf>' },
  { 'function: 0x%x+', 'function' },
}

---@type { from: string, to: string }[]
local replacements = {}

local function norm_slashes(s)
  return (s:gsub('\\', '/'))
end

local function add_replacement(from, to)
  if from and from ~= '' then
    table.insert(replacements, { from = norm_slashes(vim.fs.normalize(from)), to = to })
  end
end

local function setup_replacements(fixtures)
  replacements = {}
  local data = vim.fn.stdpath('data')
  local plugins = vim.fs.joinpath(data, 'site', 'pack', 'core', 'opt')
  add_replacement(fixtures, '<fixtures>')
  add_replacement(plugins, '<plugins>')
  -- the tests link the plugin dir into a scratch data dir: scripts report the real path
  add_replacement(vim.uv.fs_realpath(plugins), '<plugins>')
  add_replacement(vim.uv.fs_realpath(vim.fs.joinpath(data, 'site')), '<data>/site')
  add_replacement(vim.fn.stdpath('config'), '<config>')
  add_replacement(data, '<data>')
  add_replacement(vim.fn.stdpath('state'), '<state>')
  add_replacement(vim.fn.stdpath('cache'), '<cache>')
  add_replacement(vim.env.VIMRUNTIME, '<runtime>')
  add_replacement(vim.uv.os_homedir(), '~')
  -- the longest first, so <plugins> wins over <data>
  table.sort(replacements, function(a, b)
    return #a.from > #b.from
  end)
end

--- Text with known paths replaced by placeholders, newlines escaped.
local function clean(s)
  if s == nil then
    return NONE
  end
  s = norm_slashes(tostring(s))
  for _, r in ipairs(replacements) do
    s = s:gsub(vim.pesc(r.from), (r.to:gsub('%%', '%%%%')))
  end
  for _, v in ipairs(VOLATILE) do
    s = s:gsub(v[1], v[2])
  end
  -- a config run under another NVIM_APPNAME (the runnable backup) reads like the live one
  local app = vim.env.NVIM_APPNAME
  if app and app ~= '' and app ~= 'nvim' then
    s = s:gsub('/' .. vim.pesc(app), '/nvim')
  end
  return (s:gsub('\n', '\\n'))
end

local function script_name(sid)
  if not sid or sid <= 0 then
    return nil
  end
  local info = vim.fn.getscriptinfo({ sid = sid })[1]
  return info and info.name or nil
end

local function where(sid, lnum)
  local name = script_name(sid)
  if not name then
    return NONE
  end
  return clean(name) .. ':' .. tostring(lnum or 0)
end

local function fn_where(fn)
  if type(fn) ~= 'function' then
    return NONE
  end
  local info = debug.getinfo(fn, 'S')
  local src = info.source:gsub('^@', '')
  return clean(src) .. ':' .. tostring(info.linedefined)
end

local function settings_path()
  local env = vim.env[STORE_ENV]
  if env and env ~= '' then
    return env
  end
  return vim.fs.joinpath(vim.fn.stdpath('data'), SETTINGS_FILE)
end

local function flags(km)
  local f = {}
  for _, k in ipairs({ 'noremap', 'silent', 'expr', 'nowait', 'script' }) do
    if km[k] == 1 or km[k] == true then
      table.insert(f, k)
    end
  end
  return #f > 0 and table.concat(f, ',') or NONE
end

local function map_lines(list, query_mode)
  local lines = {}
  for _, km in ipairs(list) do
    local rhs = km.callback and '<Lua>' or (km.rhs ~= '' and km.rhs or '<Nop>')
    table.insert(
      lines,
      table.concat({
        query_mode,
        vim.fn.keytrans(km.lhsraw or km.lhs),
        'mode=' .. km.mode,
        flags(km),
        clean(km.desc),
        clean(rhs),
        where(km.sid, km.lnum),
      }, ' | ')
    )
  end
  return lines
end

local function global_maps()
  local lines = {}
  for _, mode in ipairs(MODES) do
    vim.list_extend(lines, map_lines(vim.api.nvim_get_keymap(mode), mode))
  end
  return lines
end

local function buffer_maps(buf)
  local lines = {}
  for _, mode in ipairs(MODES) do
    vim.list_extend(lines, map_lines(vim.api.nvim_buf_get_keymap(buf, mode), mode))
  end
  return lines
end

local function command_where(name)
  local ok, out = pcall(vim.api.nvim_exec2, 'verbose command ' .. name, { output = true })
  if not ok then
    return NONE
  end
  local file, line = out.output:match('Last set from (.-) line (%d+)')
  return file and (clean(vim.fn.expand(file)) .. ':' .. line) or NONE
end

local function command_lines(cmds)
  local lines = {}
  for name, c in pairs(cmds) do
    table.insert(
      lines,
      table.concat({
        name,
        'nargs=' .. tostring(c.nargs),
        'bang=' .. tostring(c.bang),
        'range=' .. tostring(c.range or ''),
        'complete=' .. clean(c.complete or ''),
        clean(c.definition),
        command_where(name),
      }, ' | ')
    )
  end
  return lines
end

local function autocmd_lines(list, buffer_label)
  local lines = {}
  for _, au in ipairs(list) do
    local action = au.command ~= '' and au.command or nil
    if not action then
      action = type(au.callback) == 'function' and '<Lua>' or tostring(au.callback)
    end
    table.insert(
      lines,
      table.concat({
        au.event,
        au.buflocal and ('<buffer=' .. buffer_label .. '>') or clean(au.pattern),
        'group=' .. clean(au.group_name),
        clean(au.desc),
        clean(action),
        au.once and 'once' or NONE,
        fn_where(au.callback),
      }, ' | ')
    )
  end
  return lines
end

--- An option value as text; a flag list (shortmess, ...) sorted, as its order means nothing.
local function show(info, value)
  if info.flaglist and type(value) == 'string' and not value:find(',') then
    local chars = vim.split(value, '')
    table.sort(chars)
    value = table.concat(chars)
  end
  return vim.inspect(value)
end

--- Option values of the current buffer / window, by scope.
local function option_values()
  local values = { global = {}, win = {}, buf = {} }
  for name, info in pairs(vim.api.nvim_get_all_options_info()) do
    local okg, g = pcall(vim.api.nvim_get_option_value, name, { scope = 'global' })
    if okg then
      values.global[name] = show(info, g)
    end
    if info.scope == 'win' then
      values.win[name] = show(info, vim.api.nvim_get_option_value(name, { win = 0 }))
    elseif info.scope == 'buf' then
      values.buf[name] = show(info, vim.api.nvim_get_option_value(name, { buf = 0 }))
    end
  end
  return values
end

--- The same values in `nvim --clean`, run as a child process.
local function clean_option_values()
  local tmp = vim.fn.tempname()
  local code = ([[lua local v = dofile(%q).option_values(); local f = io.open(%q, 'w'); f:write(vim.json.encode(v)); f:close()]]):format(
    debug.getinfo(1, 'S').source:gsub('^@', ''),
    tmp
  )
  local res = vim.system({ vim.v.progpath, '--clean', '--headless', '-c', code, '+qa' }):wait(CLEAN_TIMEOUT_MS)
  local f = io.open(tmp, 'r')
  if res.code ~= 0 or not f then
    return nil
  end
  local values = vim.json.decode(f:read('*a'))
  f:close()
  os.remove(tmp)
  return values
end
M.option_values = option_values

local function option_where(name)
  local info = vim.api.nvim_get_option_info2(name, {})
  return where(info.last_set_sid, info.last_set_linenr)
end

local function option_diff_lines(values, base)
  local lines = {}
  for _, scope in ipairs({ 'global', 'win', 'buf' }) do
    for name, value in pairs(values[scope]) do
      local before = base and base[scope] and base[scope][name]
      if value ~= before and not IGNORED_OPTIONS[name] then
        table.insert(
          lines,
          ('%s %s = %s | clean: %s | %s'):format(scope, name, clean(value), clean(before), option_where(name))
        )
      end
    end
  end
  return lines
end

--- Local options of the current buffer / window that differ from their global value.
local function local_option_lines()
  local lines = {}
  for name, info in pairs(vim.api.nvim_get_all_options_info()) do
    if info.scope ~= 'global' and not IGNORED_OPTIONS[name] then
      local target = info.scope == 'win' and { win = 0 } or { buf = 0 }
      local okl, l = pcall(vim.api.nvim_get_option_value, name, target)
      local okg, g = pcall(vim.api.nvim_get_option_value, name, { scope = 'global' })
      if okl and okg and show(info, l) ~= show(info, g) then
        table.insert(lines, ('%s %s = %s | global: %s | %s'):format(info.scope, name, clean(show(info, l)), clean(show(info, g)), option_where(name)))
      end
    end
  end
  return lines
end

local function settings_lines()
  local path = settings_path()
  local f = io.open(path, 'r')
  if not f then
    return { '(no settings file: ' .. clean(path) .. ')' }
  end
  local lines = {}
  for line in f:lines() do
    table.insert(lines, (line:gsub('\r$', '')))
  end
  f:close()
  return lines
end

local function expected_clients(ft)
  local n = 0
  local ok, configs = pcall(vim.lsp.get_configs, { enabled = true, filetype = ft })
  if not ok then
    return 0
  end
  for _, cfg in ipairs(configs) do
    local cmd = cfg.cmd
    if type(cmd) == 'function' or (type(cmd) == 'table' and cmd[1] and vim.fn.executable(cmd[1]) == 1) then
      n = n + 1
    end
  end
  return n
end

local function client_names(buf)
  local names = {}
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    table.insert(names, c.name)
  end
  table.sort(names)
  return #names > 0 and table.concat(names, ',') or NONE
end

---@param out string[]
local function section(out, title, lines)
  table.sort(lines)
  table.insert(out, '')
  table.insert(out, ('## %s (%d)'):format(title, #lines))
  vim.list_extend(out, lines)
end

local function fixture_files(dir)
  local files = {}
  for name, kind in vim.fs.dir(dir) do
    if kind == 'file' then
      table.insert(files, vim.fs.joinpath(dir, name))
    end
  end
  table.sort(files)
  return files
end

local function dump_fixture(out, path, opts)
  vim.cmd.tabedit(vim.fn.fnameescape(path))
  local buf = vim.api.nvim_get_current_buf()
  vim.wait(SETTLE_MS)
  local ft = vim.bo[buf].filetype
  local want = opts.lsp_wait_ms > 0 and expected_clients(ft) or 0
  if want > 0 then
    vim.wait(opts.lsp_wait_ms, function()
      return #vim.lsp.get_clients({ bufnr = buf }) >= want
    end, POLL_MS)
    vim.wait(AFTER_ATTACH_MS)
  end
  local label = vim.fs.basename(path)
  local title = ('fixture %s (filetype %s, clients %s)'):format(label, ft ~= '' and ft or NONE, client_names(buf))
  local lines = {}
  for _, l in ipairs(buffer_maps(buf)) do
    table.insert(lines, 'map ' .. l)
  end
  for _, l in ipairs(command_lines(vim.api.nvim_buf_get_commands(buf, {}))) do
    table.insert(lines, 'command ' .. l)
  end
  for _, l in ipairs(autocmd_lines(vim.api.nvim_get_autocmds({ buffer = buf }), label)) do
    table.insert(lines, 'autocmd ' .. l)
  end
  for _, l in ipairs(local_option_lines()) do
    table.insert(lines, 'option ' .. l)
  end
  section(out, title, lines)
end

---@class DumpOpts
---@field out string the file to write
---@field fixtures? string the dir of sample files, one per filetype (copies: autocmds may touch them)
---@field lsp_wait_ms? integer how long to wait for a fixture's servers (0: don't wait)
---@field quit? boolean quit nvim when done (default true)

--- Writes the dump; returns the number of lines.
---@param opts DumpOpts
function M.run(opts)
  opts.lsp_wait_ms = opts.lsp_wait_ms or DEFAULT_LSP_WAIT_MS
  setup_replacements(opts.fixtures)
  local out = { '# config state dump', ('nvim %s, config <config> = %s'):format(tostring(vim.version()), clean(vim.fn.stdpath('config'))) }
  section(out, 'settings ' .. clean(settings_path()), settings_lines())
  local base = clean_option_values()
  section(out, 'options differing from nvim --clean' .. (base and '' or ' (clean run failed: all)'), option_diff_lines(option_values(), base))
  section(out, 'maps (global)', global_maps())
  section(out, 'commands (global)', command_lines(vim.api.nvim_get_commands({ builtin = false })))
  section(out, 'autocmds (global)', autocmd_lines(vim.tbl_filter(function(au)
    return not au.buflocal
  end, vim.api.nvim_get_autocmds({})), NONE))
  if opts.fixtures then
    for _, path in ipairs(fixture_files(opts.fixtures)) do
      dump_fixture(out, path, opts)
    end
  end
  local f = assert(io.open(opts.out, 'w'))
  f:write(table.concat(out, '\n') .. '\n')
  f:close()
  return #out
end

--- Runs the dump once startup is over (VimEnter plus deferred setups), then quits.
---@param opts DumpOpts
function M.on_enter(opts)
  local function go()
    vim.defer_fn(function()
      local ok, err = pcall(M.run, opts)
      if not ok then
        io.stderr:write('dump_state: ' .. tostring(err) .. '\n')
      end
      if opts.quit ~= false then
        vim.cmd('qa!')
      end
    end, ENTER_DELAY_MS)
  end
  if vim.v.vim_did_enter == 1 then
    go()
  else
    vim.api.nvim_create_autocmd('VimEnter', { once = true, callback = go })
  end
end

return M
