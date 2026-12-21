-- SQL buffers for the user's SqlExec workflow: a query file starts with `-- engine: <engine>` and
-- `-- env: <env>` comment lines that SqlExec (<M-x>, nvconf.features.sql_exec) reads to pick the
-- database. Insert-mode keys in sql buffers write those headers and the usual statements:
--
--   cnfa<Tab>  the headers listing every engine and env SqlExec knows (delete all but one)
--   cnf<Tab>   the headers for the databases that have the tables the buffer selects from
--   cnfd<Tab>  a select of the first 100 rows of every table of the header's database
--   cnfs<Tab>  the engine's scripts file (config/<engine>_scripts.txt)
--   sout<Tab>, souti, souts, soutb, soutf, soutd, func, proc, view
--              a statement in the header engine's syntax (nvconf.features.sql.templates)
--   switch<Tab> sqls to the header's connection now (it follows the header by itself)
--
-- The headers may be written `--engine:` or `-- engine:` (B121: SqlExec takes both, the old maps
-- only the first) and are read from the whole buffer, the first of each kind.
local F = require('nvconf.core.flags')
local au = require('nvconf.core.autocmd')
local command = require('nvconf.core.command').command
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local servers = require('nvconf.features.sql.servers')
local sources = require('nvconf.features.sql.sources')
local templates = require('nvconf.features.sql.templates')

local M = {}

local GROUP = 'nvconf.sql'
local FILETYPES = { 'sql' }
local PATTERN = '*.sql'
local TAB = '<Tab>'
local HEADER = { engine = '^%-%-%s*engine:%s*([%w_]+)', env = '^%-%-%s*env:%s*([%w_]+)' }
local HEADER_LINE = '--%s: %s'
local LIST_SEP = ', '

---@class nvconf.SqlHeader
---@field engine? string lower case
---@field env? string lower case, as written (acore_world_local)

---The buffer's header: the first engine and env comment lines' first words.
---@param buf? integer default the current buffer
---@return nvconf.SqlHeader
function M.header(buf)
  local h = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf or 0, 0, -1, false)) do
    for kind, pattern in pairs(HEADER) do
      local v = not h[kind] and line:match(pattern)
      if v then
        h[kind] = v:lower()
      end
    end
    if h.engine and h.env then
      break
    end
  end
  return h
end

---The header with the env's suffix taken off (acore_world_local -> acore_world).
---@param buf? integer
---@return nvconf.SqlHeader
local function header_base(buf)
  local h = M.header(buf)
  h.env = h.env and sources.strip_suffix(h.env)
  return h
end

---Puts lines after the cursor, charwise, the cursor after them (the header keys).
---@param lines string[]
local function put_here(lines)
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  vim.api.nvim_win_set_cursor(0, { row, col + 1 })
  vim.api.nvim_put(lines, 'c', true, true)
end

---Puts lines below the cursor line and an empty line after them, the cursor on that line.
---@param lines string[]
local function put_below(lines)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  vim.api.nvim_buf_set_lines(0, row, row, false, vim.list_extend(vim.list_slice(lines), { '' }))
  vim.api.nvim_win_set_cursor(0, { row + #lines + 1, 0 })
end

---@param engines string[]
---@param envs string[]
local function put_header(engines, envs)
  put_here({ HEADER_LINE:format('engine', table.concat(engines, LIST_SEP)), HEADER_LINE:format('env', table.concat(envs, LIST_SEP)), '' })
end

---cnfa: the headers with every engine of Program.cs and env of appsettings.json (I48: the engines
---also when appsettings.json is missing).
function M.insert_all_headers()
  local engines, program = sources.engines()
  if not engines then
    log.warn('SqlExec: no ' .. program)
    return
  end
  local envs, settings_file = sources.envs()
  if not envs then
    log.warn('SqlExec: no ' .. settings_file)
  end
  put_header(engines, envs or {})
end

---cnf: the headers for the databases that have the tables the buffer selects from.
function M.insert_matching_headers()
  local tables = sources.tables_in(vim.api.nvim_buf_get_lines(0, 0, -1, false))
  log.debug(function()
    return '[debug] Tables found in buffer:\n' .. table.concat(vim.tbl_map(function(t)
      return ' - ' .. t
    end, tables), '\n')
  end)
  local matches = sources.matches(tables, (sources.databases()))
  log.debug(function()
    return table.concat(vim.tbl_map(function(m)
      return ('Table: %s, DB: %s, Engine: %s, Env: %s'):format(m.table, m.db.name, m.db.engine, m.db.env)
    end, matches), '\n')
  end)
  if #matches == 0 then
    log.warn('No matching databases found.')
    return
  end
  put_header(sources.header_values(matches))
end

---cnfd: a select of the first rows of each table of the header's database.
function M.insert_selects()
  local h = header_base()
  if not (h.engine and h.env) then
    log.warn('Engine or environment not found in the current buffer.')
    return
  end
  local db = sources.database_for_env(h.env, (sources.databases()), h.engine)
  if not db then
    log.warn('No matching database file found for the environment: ' .. h.env)
    return
  end
  log.debug('db_name: ' .. db.name)
  log.debug('file_path: ' .. db.file)
  local statements = sources.selects(db, h.engine)
  if not statements then
    log.warn('Unsupported engine: ' .. h.engine)
  elseif #statements == 0 then
    log.warn('No table data found in the database file.')
  else
    put_here(statements)
  end
end

---cnfs: the header engine's scripts file below the cursor line.
function M.insert_scripts()
  local engine = M.header().engine
  if not engine then
    log.warn("No SQL engine detected. Add a '--engine: <engine>' header to the buffer.")
    return
  end
  if not vim.tbl_contains(sources.ENGINES, engine) then
    log.warn(("Unsupported SQL engine: '%s'"):format(engine))
    return
  end
  local lines, path = sources.scripts(engine)
  if not lines then
    log.warn(("Scripts file not found for engine '%s': %s"):format(engine, path))
  elseif #lines == 0 then
    log.warn(("Scripts file for engine '%s' is empty."):format(engine))
  else
    log.debug(('[cnfs] read %d lines from %s'):format(#lines, path))
    put_below(lines)
  end
end

---A template (sout, func, ...) in the header engine's syntax below the cursor line.
---@param name string
function M.insert_template(name)
  put_below(templates.get(name, M.header().engine))
end

---Switches sqls to the buffer's connection (switch<Tab>: also when it has it already).
---@param buf integer
---@param force? boolean
---@param client? vim.lsp.Client the sqls client, when the buffer may not count as attached yet
function M.switch(buf, force, client)
  servers.switch_sqls(buf, header_base(buf), { force = force, client = client })
end

local function maps()
  local defs = {
    { 'cnfa' .. TAB, M.insert_all_headers, desc = 'SQL: headers with every engine and env SqlExec knows' },
    { 'cnf' .. TAB, M.insert_matching_headers, desc = 'SQL: headers for the databases with the tables used' },
    { 'cnfd' .. TAB, M.insert_selects, desc = "SQL: a select of each table of the header's database" },
    { 'cnfs' .. TAB, M.insert_scripts, desc = "SQL: the header engine's scripts file" },
    {
      'switch' .. TAB,
      function()
        M.switch(vim.api.nvim_get_current_buf(), true)
      end,
      desc = "SQL: switch sqls to the header's connection",
    },
  }
  for _, name in ipairs(templates.names()) do
    table.insert(defs, {
      name .. TAB,
      function()
        M.insert_template(name)
      end,
      desc = 'SQL: ' .. templates.DESCS[name],
    })
  end
  for _, d in ipairs(defs) do
    d.mode = F.mode.I
  end
  keymap.buffer_set('sql', defs, { filetypes = FILETYPES })
end

function M.setup()
  maps()
  command('SqlMiniSwitch', function(args)
    servers.sqlmini_switch(args.args)
  end, {
    nargs = 1,
    complete = function()
      return servers.SQLMINI_PRESETS
    end,
    desc = 'Switch SqlMiniLsp to a preset: 1 mssql, 2 mysql, 3 sqlite',
  })
  command('SqlMiniDump', servers.sqlmini_dump, { desc = "Show SqlMiniLsp's schema dump in a split" })

  local group = au.augroup(GROUP)
  au.autocmd('LspAttach', {
    group = group,
    callback = function(ev)
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if client and client.name == servers.SQLS then
        M.switch(ev.buf, false, client)
      end
    end,
    desc = "Switch sqls to the buffer's connection when it attaches",
  })
  au.autocmd('LspDetach', {
    group = group,
    callback = function(ev)
      servers.forget(ev.data.client_id)
    end,
    desc = 'Forget the connection of a sqls client that left',
  })
  au.autocmd('BufEnter', {
    group = group,
    pattern = PATTERN,
    callback = function(ev)
      M.switch(ev.buf)
    end,
    desc = "Switch sqls to the buffer's connection when it differs",
  })
end

return M
