-- Pool mode: servers that belong to no pane. The shells' vim takes a free one and gives it back at the
-- end, and starts another when few are left (nvim_pool_min_free). They stay when a pane or wezterm goes,
-- so all that is left to do here is to have some ready when wezterm starts.
local wezterm = require('wezterm')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

-- In wezterm.GLOBAL: a reload doesn't fill it again
local FILLED_AT = 'nvim_pool_filled_at'
local START_SECONDS = 8 -- until a new server has its pid file; before that it would be started again

---@return wezconf.NvimServer[]
local function running()
  local found = {}
  for _, server in ipairs((servers.running(true))) do
    if not server.pane_id then
      found[#found + 1] = server
    end
  end
  return found
end

--- Starts what the pool lacks, once per wezterm; with nvim_pool_refill whenever it has shrunk.
function M.fill()
  local refill = settings.get('nvim_pool_refill')
  local filled_at = wezterm.GLOBAL[FILLED_AT]
  if filled_at and (not refill or math.abs(os.time() - filled_at) < START_SECONDS) then
    return
  end
  local missing = settings.get('nvim_pool_size') - #running()
  for _ = 1, missing do
    servers.start(servers.new_pool_name())
  end
  if missing > 0 or not refill then
    wezterm.GLOBAL[FILLED_AT] = os.time()
  end
end

return M
