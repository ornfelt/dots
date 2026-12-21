-- The SQL language servers' side of the feature.
--
-- sqls (UseCustomLspForSql off): its connections are the sqls config file's (nvconf.lsp.sqls), and
-- the server follows the buffer's header: when it attaches to a buffer, and when a buffer it serves
-- is entered, it is switched to the first connection whose driver is the header's engine and whose
-- data source name holds the header's env (sql_server is sqls's mssql). It is asked through
-- workspace/executeCommand switchConnections, so it never depends on sqls.nvim's buffer command
-- existing yet, and only when the wanted connection differs from the one it has (B122: every
-- BufEnter switched again, 100 ms later, with a message, or raised E492 before sqls attached).
--
-- SqlMiniLsp (the user's own server, UseCustomLspForSql on): :SqlMiniSwitch picks one of its
-- presets, :SqlMiniDump shows its schema in a split.
local buffers = require('nvconf.core.buffers')
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

M.SQLS = 'sqls'
M.SQLMINI = 'sqlmini'
local CUSTOM_SQL = 'UseCustomLspForSql'
local EXECUTE = 'workspace/executeCommand'
local SQLS_SWITCH = 'switchConnections'
local SQLMINI_SWITCH = 'sqlmini.switch'
local SQLMINI_DUMP = 'sqlmini.dump'
-- SqlMiniLsp's presets: 1 mssql, 2 mysql, 3 sqlite
M.SQLMINI_PRESETS = { '1', '2', '3' }
local SCHEMA_NAME = 'SqlMiniSchema.md'
local SCHEMA_OPEN = 'belowright new'
local SCHEMA_FILETYPE = 'markdown'
-- a header's engine as sqls names the driver
local DRIVERS = { sql_server = 'mssql' }
-- a header's env as the data source names write it, per engine
local ENV_SPELLINGS = { sql_server = { ['1bo'] = 'onebackoffice' } }

---@type table<integer, integer> sqls client id -> the connection index it was switched to
local current = {}
---@type table<integer, boolean> buffers already told that no connection matches
local warned = {}

---The index (1-based, the sqls config file's order) of the connection for a header.
---@param engine string
---@param env string the header's env without its suffix
---@param connections nvconf.SqlsConnection[]
---@return integer?, string driver, string env as matched
function M.connection_index(engine, env, connections)
  engine, env = engine:lower(), env:lower()
  local driver = DRIVERS[engine] or engine
  for from, to in pairs(ENV_SPELLINGS[engine] or {}) do
    env = env:gsub(vim.pesc(from), to)
  end
  for i, c in ipairs(connections) do
    if c.driver:lower():find(driver, 1, true) and c.dataSourceName:lower():find(env, 1, true) then
      return i, driver, env
    end
  end
  return nil, driver, env
end

---@param buf integer
---@return vim.lsp.Client?
local function sqls_client(buf)
  return vim.lsp.get_clients({ bufnr = buf, name = M.SQLS })[1]
end

---Switches sqls to the buffer's connection.
---@param buf integer
---@param header { engine?: string, env?: string } the buffer's header (env without its suffix)
---@param opts? { force?: boolean, client?: vim.lsp.Client } force: switch (and say so) even when it
---has that connection already; client: the sqls client (LspAttach runs before it counts as attached)
function M.switch_sqls(buf, header, opts)
  opts = opts or {}
  if settings.get(CUSTOM_SQL) then
    log.debug('[sqls] Skipping connection switch - ' .. CUSTOM_SQL .. ' is enabled')
    return
  end
  if not (header.engine and header.env) then
    return
  end
  log.debug('engine: ' .. header.engine)
  log.debug('env: ' .. header.env)
  local client = opts.client or sqls_client(buf)
  if not client then
    if opts.force then
      log.warn('[sqls] not attached to this buffer')
    end
    return
  end
  local connections = require('nvconf.lsp.sqls').connections()
  if #connections == 0 then
    return
  end
  local index, driver, env = M.connection_index(header.engine, header.env, connections)
  if not index then
    if opts.force or not warned[buf] then
      warned[buf] = true
      log.warn(("[sqls] No connection matches engine='%s', env='%s'"):format(driver, env))
    end
    return
  end
  if current[client.id] == index and not opts.force then
    return
  end
  current[client.id] = index
  client:request(EXECUTE, { command = SQLS_SWITCH, arguments = { tostring(index) } }, function(err)
    if err then
      current[client.id] = nil
      log.error('sqls: ' .. (err.message or tostring(err)))
    end
  end, buf)
  log.info(('[sqls] Switched to index %d: %s'):format(index, connections[index].dataSourceName))
end

---Forgets a stopped client's connection.
---@param client_id integer
function M.forget(client_id)
  current[client_id] = nil
end

---@return vim.lsp.Client?
local function sqlmini()
  local client = vim.lsp.get_clients({ name = M.SQLMINI })[1]
  if not client then
    log.warn('SqlMiniLsp not attached')
  end
  return client
end

---Tells SqlMiniLsp to use a preset (M.SQLMINI_PRESETS).
---@param preset string|integer
function M.sqlmini_switch(preset)
  local client = sqlmini()
  if not client then
    return
  end
  client:request(EXECUTE, { command = SQLMINI_SWITCH, arguments = { { index = tonumber(preset) } } }, function(err)
    if err then
      log.error('sqlmini.switch failed: ' .. (err.message or tostring(err)))
    else
      log.info('SqlMiniLsp: switched to preset ' .. preset)
    end
  end)
end

---Shows SqlMiniLsp's schema dump in a markdown split below (the same split again for a second
---dump, B76).
function M.sqlmini_dump()
  local client = sqlmini()
  if not client then
    return
  end
  client:request(EXECUTE, { command = SQLMINI_DUMP, arguments = {} }, function(err, result)
    if err then
      log.error('sqlmini.dump failed: ' .. (err.message or tostring(err)))
    elseif type(result) ~= 'string' or result == '' then
      log.warn('sqlmini.dump: empty result')
    else
      buffers.scratch(SCHEMA_NAME, platform.split_lines(result), { open = SCHEMA_OPEN, filetype = SCHEMA_FILETYPE })
    end
  end)
end

return M
