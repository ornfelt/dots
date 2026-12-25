-- The pool: servers that belong to no pane. The shells' vim takes a free one and gives it back at the end,
-- and starts another when few are left (nvim_pool_min_free). They stay when a pane or wezterm goes, so
-- all that is left to do here is to have some ready when wezterm starts.
local wezterm = require('wezterm')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

-- In wezterm.GLOBAL: a reload doesn't fill it again
local FILLED_AT = 'nvim_pool_filled_at'
local START_SECONDS = 8 -- until a new server has its pid file; before that it would be started again

--- Starts what the pool lacks, once per wezterm; with nvim_pool_refill whenever it has shrunk.
function M.fill()
  local refill = settings.get('nvim_pool_refill')
  local filled_at = wezterm.GLOBAL[FILLED_AT]
  if filled_at and (not refill or math.abs(os.time() - filled_at) < START_SECONDS) then
    return
  end
  -- Before the list of servers: wezterm waits for that, and another window's tick goes on meanwhile
  wezterm.GLOBAL[FILLED_AT] = os.time()
  local missing = settings.get('nvim_pool_size')
  for _, server in ipairs(servers.running()) do
    missing = missing - (server.usable and 1 or 0)
  end
  for _ = 1, missing do
    servers.start(servers.new_name())
  end
  if missing <= 0 and refill then
    wezterm.GLOBAL[FILLED_AT] = filled_at -- none was started, so there is none to wait for
  end
end

return M
