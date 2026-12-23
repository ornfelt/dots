-- Headless nvim servers for the panes, so that the shells' vim opens at once. servers.lua says what they
-- are, pool.lua and panes.lua which ones there are, report.lua shows them.
--
-- The shells need no settings of their own: env() tells every pane where the servers are.
local panes = require('wezconf.nvim.panes')
local pool = require('wezconf.nvim.pool')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

---@param mode string
---@return boolean
local function runs_in(mode)
  return settings.get('nvim_servers') and settings.get('nvim_server_mode') == mode
end

--- The variables every pane gets; none while the servers are off.
---@return table<string, string>
function M.env()
  if not settings.get('nvim_servers') then
    return {}
  end
  return {
    WEZ_NVIM_MODE = settings.get('nvim_server_mode'),
    WEZ_NVIM_INSTANCE = servers.INSTANCE,
    WEZ_NVIM_DIR = servers.DIR,
    WEZ_NVIM_POOL_SIZE = tostring(settings.get('nvim_pool_size')),
    WEZ_NVIM_POOL_MIN_FREE = tostring(settings.get('nvim_pool_min_free')),
  }
end

--- On every status tick. Not in gui-startup: the first window doesn't wait for it, and Linux has none.
function M.poll()
  if runs_in(settings.nvim_server_modes.POOL) then
    pool.fill()
  elseif runs_in(settings.nvim_server_modes.PANE) then
    panes.poll()
  end
end

---@param action any # wezterm's, or a function(window, pane)
---@param window table
---@param pane table
local function perform(action, window, pane)
  if type(action) == 'function' then
    action(window, pane)
  else
    window:perform_action(action, pane)
  end
end

--- For a key that opens a pane. In pool mode, or with the servers off, the action as it is.
---@param action any
---@return any
function M.opens_pane(action)
  if not runs_in(settings.nvim_server_modes.PANE) then
    return action
  end
  return function(window, pane)
    perform(action, window, pane)
    panes.sync_soon()
  end
end

--- For a key that closes the pane: its server goes at once.
---@param action any
---@return any
function M.closes_pane(action)
  if not runs_in(settings.nvim_server_modes.PANE) then
    return action
  end
  return function(window, pane)
    panes.end_servers(pane)
    perform(action, window, pane)
    panes.sync_soon()
  end
end

--- For a key that quits wezterm: all of its servers go first.
---@param action any
---@return any
function M.quits(action)
  if not runs_in(settings.nvim_server_modes.PANE) then
    return action
  end
  return function(window, pane)
    panes.end_servers()
    perform(action, window, pane)
  end
end

return M
