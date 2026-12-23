-- Headless nvim servers for the panes, so that the shells' vim opens at once. servers.lua says what they
-- are, pool.lua has some ready, report.lua shows them.
--
-- The shells need no settings of their own: env() tells every pane where the servers are.
local files = require('wezconf.core.files')
local paths = require('wezconf.core.paths')
local pool = require('wezconf.nvim.pool')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

-- In %LOCALAPPDATA%, also in the PowerShell profile
local FORK = 'nvim-fork/bin/nvim.exe'

local uses_fork = nil ---@type boolean?

--- Whether the shells' vim starts my nvim fork (Windows). It is fast by itself, servers would only sit idle.
---@return boolean
function M.uses_fork()
  if uses_fork == nil then
    local dir = paths.env('LOCALAPPDATA')
    uses_fork = settings.get('nvim_fast_start') and dir ~= nil and files.exists(paths.join(dir, FORK))
  end
  return uses_fork
end

--- Whether there are servers. The fork wins over the switch that turns them on.
---@return boolean
function M.enabled()
  return settings.get('nvim_servers') and not M.uses_fork()
end

--- The variables every pane gets; none while the servers are off. The shells look at the dir: without it
--- they start a plain nvim.
---@return table<string, string>
function M.env()
  if not M.enabled() then
    return {}
  end
  return {
    WEZ_NVIM_DIR = servers.DIR,
    WEZ_NVIM_POOL_SIZE = tostring(settings.get('nvim_pool_size')),
    WEZ_NVIM_POOL_MIN_FREE = tostring(settings.get('nvim_pool_min_free')),
  }
end

--- On every status tick. Not in gui-startup: the first window doesn't wait for it, and Linux has none.
function M.poll()
  if M.enabled() then
    pool.fill()
  end
end

return M
