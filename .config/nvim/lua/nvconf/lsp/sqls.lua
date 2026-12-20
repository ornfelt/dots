-- The sqls connections file, read by after/lsp/sqls.lua (the server's connection list) and by the
-- SQL feature that switches between them (the same list, so the indexes match):
-- C:/local/sqls_config.txt on Windows, ~/Documents/local/sqls_config.txt elsewhere. One
-- connection per line, "<driver>: <data source name>"; blank lines and # comments are skipped.
--
--   mysql: user:pwd@tcp(localhost:3306)/acore_world?parseTime=true
--   sqlite3: /home/me/data/test.db
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local WINDOWS_FILE = 'C:/local/sqls_config.txt'
local FILE = '~/Documents/local/sqls_config.txt'
local LINE = '^(%w+)%s*:%s*(.+)$'
local COMMENT = '^#'

---@return string
function M.config_path()
  return platform.is_windows and WINDOWS_FILE or paths.resolve(FILE) --[[@as string]]
end

---@class nvconf.SqlsConnection
---@field driver string lower case, as sqls wants it (mysql, postgresql, sqlite3, ...)
---@field dataSourceName string

---The connections in the file's order; {} when it is missing.
---@param path? string default config_path()
---@return nvconf.SqlsConnection[]
function M.connections(path)
  local list = {}
  for _, line in ipairs(paths.read_lines(path or M.config_path()) or {}) do
    local trimmed = vim.trim(line)
    if trimmed ~= '' and not trimmed:match(COMMENT) then
      local driver, dsn = trimmed:match(LINE)
      if driver then
        table.insert(list, { driver = driver:lower(), dataSourceName = dsn })
      end
    end
  end
  return list
end

return M
