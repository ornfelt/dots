-- Headless nvim servers for the panes, so that the shells' vim opens at once. servers.lua says what they
-- are, variant.lua which nvim they run, pool.lua has some ready, report.lua shows them.
--
-- The shells need no settings of their own: env() tells every pane where the servers are.
local pool = require('wezconf.nvim.pool')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')
local variant = require('wezconf.nvim.variant')

local M = {}

--- Whether the fork's fast start replaces the servers: they would only sit idle.
---@return boolean
function M.fork_is_enough()
  return variant.uses_fork() and settings.get('nvim_fast_start')
end

--- Whether there are servers. Those that are only there by default give way to the fork's fast start.
---@return boolean
function M.enabled()
  local asked_for = settings.source('nvim_servers') ~= settings.DEFAULT
  return settings.get('nvim_servers') and (asked_for or not M.fork_is_enough())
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
