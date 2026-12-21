-- What the SQL feature reads from the user's SqlExec project, {code_root_dir}/dev/sql/my_sql:
--
--   SqlExec/SqlExec/Program.cs        the engines SqlExec knows (`engine: <name>` cases)
--   SqlExec/SqlExec/appsettings.json  the environments: the keys of its "ConnectionStrings"
--   config/dbs/<engine>_<db>.txt      one file per database: its env on the first line, then a
--                                     table per line (sqlserver_ names the sql_server engine)
--   config/<engine>_scripts.txt       an engine's handy scripts, read in as they are
--
-- Each is read when it is asked for (no cache: the files change while nvim runs). Lines are read
-- without their \r (a CRLF checkout on Windows) and without a UTF-8 BOM.
local paths = require('nvconf.core.paths')

local M = {}

M.DIR = 'dev/sql/my_sql' -- under $code_root_dir
local PROGRAM_CS = 'SqlExec/SqlExec/Program.cs'
local APPSETTINGS = 'SqlExec/SqlExec/appsettings.json'
local DBS = 'config/dbs'
local DB_EXT = '.txt'
local SCRIPTS = 'config/%s_scripts.txt'
local BOM = '\239\187\191'

-- the engine SqlExec uses when a file names none, listed first
M.DEFAULT_ENGINE = 'sql_server'
-- the engines a header may name for the select statements and the scripts files
M.ENGINES = { 'sql_server', 'oracle', 'sqlite', 'mysql', 'postgresql' }
-- an appsettings key without these is the database's base name (one key kept per base name)
local KEY_PREFIXES = { 'oracle_', 'mysql_', 'sql_server_', 'sqlite_', 'postgresql_' }
-- environment suffixes: a header's env without them names a database file's env
M.ENV_SUFFIXES = { '_local', '_localhost', '_dev', '_test', '_uat', '_stage', '_prod' }
-- the suffix a database's env gets in a header: _local, but s1 is only on dev
local ENV_SUFFIX_DEFAULT = '_local'
local ENV_SUFFIX = { s1 = '_dev' }
-- a database file name's engine prefix -> the engine's name
local FILE_ENGINES = { sqlserver = 'sql_server' }
local SELECT_LIMIT = 100
local SELECTS = {
  mysql = 'select * from %s limit %d;',
  sqlite = 'select * from %s limit %d;',
  postgresql = 'select * from %s limit %d;',
  sql_server = 'select top %d * from %s;',
  oracle = 'select * from %s where rownum <= %d;',
}
local TABLE_LINE = '^[%w_.]+$'
local ENGINE_IN_CODE = 'engine:%s*(%w+)'
local CONNECTION_STRINGS = '^"ConnectionStrings"%s*:%s*{'
local BLOCK_END = '^}'
local JSON_KEY = '^"%s*([%w_]+)%s*"%s*:'
-- a table after `from`: a name, schema.name or [db].[schema].[name]; the last part is the table
local FROM = 'from%s+([%w_%.%[%]-]+)'
local LAST_PART = '.*%.%[?([%w_%-]+)%]?%s*$'

---@param rel string
---@return string
function M.path(rel)
  return paths.join(paths.code_root(), M.DIR, rel)
end

---A file's lines without a UTF-8 BOM; nil and the path when it can't be read.
---@param path string
---@return string[]?, string
local function read(path)
  local lines = paths.read_lines(path)
  if lines and lines[1] then
    lines[1] = lines[1]:gsub('^' .. BOM, '')
  end
  return lines, path
end

---The engines of Program.cs, the default first, each once; nil and the path when it is missing.
---@return string[]?, string
function M.engines()
  local lines, path = read(M.path(PROGRAM_CS))
  if not lines then
    return nil, path
  end
  local list, seen = { M.DEFAULT_ENGINE }, { [M.DEFAULT_ENGINE] = true }
  for _, line in ipairs(lines) do
    local engine = line:match(ENGINE_IN_CODE)
    engine = engine and engine:lower()
    if engine and not seen[engine] then
      seen[engine] = true
      table.insert(list, engine)
    end
  end
  return list, path
end

---@param name string
---@param affixes string[]
---@param at_start boolean
---@return string
local function strip(name, affixes, at_start)
  for _, a in ipairs(affixes) do
    if at_start and vim.startswith(name, a) then
      return name:sub(#a + 1)
    elseif not at_start and vim.endswith(name, a) then
      return name:sub(1, -#a - 1)
    end
  end
  return name
end

---A header env without its suffix (acore_world_local -> acore_world).
---@param env string
---@return string
function M.strip_suffix(env)
  return strip(env, M.ENV_SUFFIXES, false)
end

---The "ConnectionStrings" keys of appsettings.json, lower case, in the file's order, one per
---database (the first key of each base name); nil and the path when it is missing.
---@return string[]?, string
function M.envs()
  local lines, path = read(M.path(APPSETTINGS))
  if not lines then
    return nil, path
  end
  local list, seen, inside = {}, {}, false
  for _, raw in ipairs(lines) do
    local line = vim.trim(raw)
    if line:match(CONNECTION_STRINGS) then
      inside = true
    elseif inside and line:match(BLOCK_END) then
      break
    elseif inside then
      local key = line:match(JSON_KEY)
      if key then
        key = key:lower()
        local base = M.strip_suffix(strip(key, KEY_PREFIXES, true))
        if not seen[base] then
          seen[base] = true
          table.insert(list, key)
        end
      end
    end
  end
  return list, path
end

---@class nvconf.SqlDatabase
---@field name string the file name without .txt, lower case (mysql_acore_world)
---@field engine string
---@field env string its first line, lower case
---@field tables string[] lower case
---@field file string

---The databases of config/dbs, by name (a file without a first line is left out).
---@return nvconf.SqlDatabase[], string the dir
function M.databases()
  local dir = M.path(DBS)
  local list = {}
  for name, kind in vim.fs.dir(dir) do
    if kind == 'file' and vim.endswith(name, DB_EXT) then
      local file = paths.join(dir, name)
      local lines = read(file)
      if lines and lines[1] then
        local db = name:sub(1, -#DB_EXT - 1):lower()
        local engine = db:match('^(%w+)_')
        local tables = {}
        for i = 2, #lines do
          table.insert(tables, lines[i]:lower())
        end
        table.insert(list, { name = db, engine = FILE_ENGINES[engine] or engine, env = lines[1]:lower(), tables = tables, file = file })
      end
    end
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list, dir
end

---The tables the lines select from (`from <table>`), lower case, each once, sorted.
---@param lines string[]
---@return string[]
function M.tables_in(lines)
  local set = {}
  for _, line in ipairs(lines) do
    for name in line:lower():gmatch(FROM) do
      set[name:match(LAST_PART) or name] = true
    end
  end
  local list = vim.tbl_keys(set)
  table.sort(list)
  return list
end

---@class nvconf.SqlMatch
---@field table string
---@field db nvconf.SqlDatabase

---Every database that has one of the tables.
---@param tables string[]
---@param dbs nvconf.SqlDatabase[]
---@return nvconf.SqlMatch[]
function M.matches(tables, dbs)
  local list = {}
  for _, db in ipairs(dbs) do
    for _, t in ipairs(tables) do
      if vim.tbl_contains(db.tables, t) then
        table.insert(list, { table = t, db = db })
      end
    end
  end
  return list
end

---The header values for matched databases: their engines and their envs as a header names them
---(acore_world -> acore_world_local), each once, in the databases' order.
---@param matches nvconf.SqlMatch[]
---@return string[] engines, string[] envs
function M.header_values(matches)
  local engines, envs, seen_engine, seen_env = {}, {}, {}, {}
  for _, m in ipairs(matches) do
    if not seen_engine[m.db.engine] then
      seen_engine[m.db.engine] = true
      table.insert(engines, m.db.engine)
    end
    if not seen_env[m.db.env] then
      seen_env[m.db.env] = true
      table.insert(envs, m.db.env .. (ENV_SUFFIX[m.db.env] or ENV_SUFFIX_DEFAULT))
    end
  end
  return engines, envs
end

---The database whose env is env (a header's env without its suffix): one of the engine's when
---two engines have a database of that env.
---@param env string
---@param dbs nvconf.SqlDatabase[]
---@param engine? string
---@return nvconf.SqlDatabase?
function M.database_for_env(env, dbs, engine)
  env = env:lower()
  local first
  for _, db in ipairs(dbs) do
    if db.env == env then
      if db.engine == engine then
        return db
      end
      first = first or db
    end
  end
  return first
end

---A select of the first rows of each table of a database, in the engine's syntax; nil for an
---engine with no syntax here.
---@param db nvconf.SqlDatabase
---@param engine string
---@return string[]?
function M.selects(db, engine)
  local format = SELECTS[engine]
  if not format then
    return nil
  end
  local list = {}
  for _, t in ipairs(db.tables) do
    if t:match(TABLE_LINE) then
      local stmt = engine == 'sql_server' and format:format(SELECT_LIMIT, t) or format:format(t, SELECT_LIMIT)
      table.insert(list, stmt)
    end
  end
  return list
end

---The lines of an engine's scripts file; nil and the path when it can't be read.
---@param engine string
---@return string[]?, string
function M.scripts(engine)
  return read(M.path(SCRIPTS:format(engine)))
end

return M
