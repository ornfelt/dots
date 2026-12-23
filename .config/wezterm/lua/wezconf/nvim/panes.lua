-- Pane mode: every pane has a server of its own, which goes when the pane goes.
--
-- wezterm has no event for a pane that closes, and `exit`, CTRL+d or a crash close one without a key of
-- ours. So the servers are compared with the panes: after the keys that open or close a pane, every
-- nvim_sync_seconds when that is set, and by hand with LEADER+n.
local wezterm = require('wezterm')
local events = require('wezconf.core.events')
local log = require('wezconf.core.log')
local process = require('wezconf.core.process')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

-- A server is ended when this many comparisons in a row found no pane for it: it may have unsaved work,
-- so one wrong answer isn't enough
M.GRACE = 3
local CHECK_PIDS_EVERY = 5 -- comparisons: looking up pids is slow, and a server removes its own file
local KEY_DELAY_SECONDS = 0.15 -- until the pane of a key is there, or gone

---@class wezconf.MuxPanes
---@field windows { id: integer, tabs: { id: integer, pane_ids: integer[] }[] }[]
---@field pane_ids table<integer, true>
---@field tab_count integer
---@field pane_count integer

--- Every tab and pane of this wezterm, in all its windows; nil when that can't be told right now. Never a
--- part of it: servers of panes that are missing in here get ended.
---@return wezconf.MuxPanes?
function M.all()
  local ok, all = pcall(function()
    local all = { windows = {}, pane_ids = {}, tab_count = 0, pane_count = 0 }
    for _, mux_window in ipairs(wezterm.mux.all_windows()) do
      local window = { id = mux_window:window_id(), tabs = {} }
      for _, mux_tab in ipairs(mux_window:tabs()) do
        local tab = { id = mux_tab:tab_id(), pane_ids = {} }
        for _, pane in ipairs(mux_tab:panes()) do
          local pane_id = pane:pane_id()
          table.insert(tab.pane_ids, pane_id)
          all.pane_ids[pane_id] = true
          all.pane_count = all.pane_count + 1
        end
        table.insert(window.tabs, tab)
        all.tab_count = all.tab_count + 1
      end
      table.insert(all.windows, window)
    end
    return all
  end)
  return ok and all or nil
end

--- Whether nothing needs a pane's server any more: its pane is gone, or the wezterm it belongs to.
---@param server wezconf.NvimServer
---@param panes wezconf.MuxPanes
---@return boolean
local function is_orphan(server, panes)
  if server.instance == servers.INSTANCE then
    return not panes.pane_ids[server.pane_id]
  end
  local pid = math.tointeger(tonumber(server.instance))
  return pid ~= nil and servers.can_check_pids() and not process.wezterm_runs(pid)
end

-- By server name. Not in wezterm.GLOBAL: numbers in a table there don't come back as numbers. A reload
-- only makes an orphan live a little longer.
local strikes = {} ---@type table<string, integer>

--- How often in a row each orphan was seen so far.
---@return table<string, integer>
function M.strikes()
  return strikes
end

---@class wezconf.NvimSync
---@field panes wezconf.MuxPanes
---@field own wezconf.NvimServer[] # this wezterm's, as they were before
---@field dead wezconf.NvimServer[] # their files were left behind
---@field started string[]
---@field ended string[]

--- Starts a server for each pane without one, ends the orphans.
---@param check boolean # also look up the pids
---@return wezconf.NvimSync? # nil when the panes can't be told
function M.sync(check)
  local panes = M.all()
  if not panes then
    return nil
  end
  local alive, dead = servers.running(check)
  local result = { panes = panes, own = {}, dead = dead, started = {}, ended = {} }

  local served, orphans, seen = {}, {}, {}
  for _, server in ipairs(alive) do
    if server.instance == servers.INSTANCE then
      result.own[#result.own + 1] = server
      served[server.pane_id] = true
    end
    if server.pane_id and is_orphan(server, panes) then
      local count = (strikes[server.name] or 0) + 1
      if count >= M.GRACE then
        orphans[#orphans + 1] = server
        result.ended[#result.ended + 1] = server.name
      else
        seen[server.name] = count
      end
    end
  end
  strikes = seen
  servers.kill(orphans)

  for pane_id in pairs(panes.pane_ids) do
    if not served[pane_id] then
      local name = servers.pane_name(pane_id)
      servers.start(name)
      result.started[#result.started + 1] = name
    end
  end
  table.sort(result.started)
  if #result.started + #result.ended > 0 then
    local started, ended = table.concat(result.started, ', '), table.concat(result.ended, ', ')
    log.debug('nvim servers: started [%s], ended [%s]', started, ended)
  end
  return result
end

local synced_at, sync_count = 0, 0

--- On every status tick: compares them when it is time again.
function M.poll()
  local seconds = settings.get('nvim_sync_seconds')
  if seconds <= 0 or math.abs(os.time() - synced_at) < seconds then
    return
  end
  synced_at, sync_count = os.time(), sync_count + 1
  M.sync(sync_count % CHECK_PIDS_EVERY == 0)
end

--- Compares them once a key's work is done.
function M.sync_soon()
  wezterm.time.call_after(
    KEY_DELAY_SECONDS,
    events.guard('nvim servers after a key', function()
      M.sync(false)
    end)
  )
end

--- Ends the server of a pane that is about to close, or all of this wezterm's before it quits.
---@param pane table? # nil: all
function M.end_servers(pane)
  local doomed = {}
  for _, server in ipairs(servers.list(false)) do
    if server.instance == servers.INSTANCE and (not pane or server.pane_id == pane:pane_id()) then
      doomed[#doomed + 1] = server
    end
  end
  servers.kill(doomed, pane == nil) -- nothing runs after wezterm has quit
end

return M
