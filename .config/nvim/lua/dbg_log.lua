-- Kept for the old modules' first line and nvim_lua_usage_report.py until both are gone: the
-- load log is nvconf.core.log now.
local log = require('nvconf.core.log')

local M = {}

---@param path string a file's debug.getinfo(1, 'S').source
function M.log_file(path)
  log.loaded(path)
end

---@return string
function M.get_log_path()
  return log.log_path()
end

return M
