-- What there is of nvim servers, written to ~/wez_nvim_log.txt, with one line of it on the status line:
--
--   report.show(window)   LEADER+r: everything, and changes nothing
--   report.sync(window)   LEADER+n: compares servers and panes now, and says what came of it (pane mode)
--
-- Both work with the servers off too, to find out why nothing happens.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local message = require('wezconf.status.message')
local panes = require('wezconf.nvim.panes')
local paths = require('wezconf.core.paths')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')

local M = {}

local LOG_FILE = paths.in_home('wez_nvim_log.txt')
local TITLE = 'nvim servers'
local TIME_FORMAT = '%Y-%m-%d %H:%M:%S'
local SETTINGS = {
  'nvim_servers',
  'nvim_server_mode',
  'nvim_pool_size',
  'nvim_pool_min_free',
  'nvim_pool_refill',
  'nvim_sync_seconds',
}
local NO_PANES = 'cannot list the panes'

---@return boolean
local function in_pool_mode()
  return settings.get('nvim_server_mode') == settings.nvim_server_modes.POOL
end

---@param lines string[]
local function write(lines)
  local ok, err = files.append(LOG_FILE, table.concat(lines, '\n') .. '\n\n')
  if not ok then
    log.error_once('cannot write the nvim log: ' .. tostring(err))
  end
end

---@param what string
---@return string
local function header(what)
  local mode = settings.get('nvim_server_mode')
  local now = wezterm.strftime(TIME_FORMAT)
  return ('=== %s  %s  instance=%s  mode=%s ==='):format(now, what, servers.INSTANCE, mode)
end

--- Runs a key's work: fn adds lines for the log and returns the one for the status line. An error goes to
--- both as well; without that, a key that fails looks like one that isn't bound.
---@param window table
---@param what string
---@param fn fun(add: fun(format: string, ...: any)): string, boolean
local function run(window, what, fn)
  local lines = { header(what) }
  local ok, text, good = pcall(fn, function(format, ...)
    lines[#lines + 1] = format:format(...)
  end)
  if not ok then
    lines[#lines + 1] = 'ERROR: ' .. tostring(text)
    text, good = ('%s failed, see %s'):format(what, paths.tilde(LOG_FILE)), false
  else
    lines[#lines + 1] = 'result: ' .. text
  end
  write(lines)
  message.notify(window, TITLE, text, good and message.kinds.SUCCESS or message.kinds.FAILURE)
end

---@param server wezconf.NvimServer
---@return string
local function describe(server)
  local state = server.alive and 'alive' or 'PID NOT RUNNING'
  return ('%-32s pid=%-7s %-15s'):format(server.name, tostring(server.pid), state)
end

---@param add fun(format: string, ...: any)
---@param all wezconf.MuxPanes
local function add_panes(add, all)
  add('windows, tabs and panes of this wezterm:')
  for _, window in ipairs(all.windows) do
    add('  window %d: %d tab(s)', window.id, #window.tabs)
    for number, tab in ipairs(window.tabs) do
      add('    tab %d (id %d): %d pane(s) [%s]', number, tab.id, #tab.pane_ids, table.concat(tab.pane_ids, ', '))
    end
  end
  add('  total: %d tab(s), %d pane(s)', all.tab_count, all.pane_count)
end

---@param add fun(format: string, ...: any)
local function add_settings(add)
  add('settings:')
  for _, name in ipairs(SETTINGS) do
    add('  %-18s = %-5s (%s)', name, tostring(settings.get(name)), settings.source(name))
  end
  add('files:   %s', servers.DIR)
  add('address: %s', servers.address('<name>'))
  add('pids:    %s', servers.can_check_pids() and 'checked' or 'CANNOT BE CHECKED: "alive" below is a guess')
end

--- This wezterm's panes and their servers.
---@param add fun(format: string, ...: any)
---@param own table<integer, wezconf.NvimServer> # by pane id
---@param all wezconf.MuxPanes?
---@return integer missing, integer redundant
local function add_pane_servers(add, own, all)
  local missing, redundant = 0, 0
  add('servers of these panes:')
  local pane_ids = {}
  for pane_id in pairs(all and all.pane_ids or {}) do
    pane_ids[#pane_ids + 1] = pane_id
  end
  table.sort(pane_ids)
  for _, pane_id in ipairs(pane_ids) do
    if own[pane_id] then
      add('  pane %-4d %s', pane_id, describe(own[pane_id]))
    else
      missing = missing + 1
      add('  pane %-4d MISSING', pane_id)
    end
  end
  for pane_id, server in pairs(own) do
    if not (all and all.pane_ids[pane_id]) then
      redundant = redundant + 1
      local count = panes.strikes()[server.name] or 0
      add('  no pane   %s REDUNDANT, seen so %d of %d times', describe(server), count, panes.GRACE)
    end
  end
  return missing, redundant
end

---@param add fun(format: string, ...: any)
---@param pool wezconf.NvimServer[]
---@return integer free
local function add_pool(add, pool)
  local lines, free = {}, 0
  for i, server in ipairs(pool) do
    local lease = servers.lease(server)
    free = free + (lease and 0 or 1)
    lines[i] = ('  %s %s'):format(describe(server), lease and 'in use by ' .. lease or 'free')
  end
  add('pool servers, shared by every wezterm: %d = %d free + %d in use', #pool, free, #pool - free)
  for _, line in ipairs(lines) do
    add('%s', line)
  end
  if in_pool_mode() and free <= settings.get('nvim_pool_min_free') then
    add('  few are free: the next `vim` starts another one')
  end
  return free
end

--- Writes down what is there: panes, servers, which belong together, leftovers. Removes and starts nothing.
---@param window table
function M.show(window)
  run(window, 'report (read-only)', function(add)
    add_settings(add)
    add('')
    local all = panes.all()
    if all then
      add_panes(add, all)
    else
      add(NO_PANES)
    end

    local own, own_count, pool, others, dead = {}, 0, {}, {}, {}
    for _, server in ipairs(servers.list(true)) do
      if not server.alive then
        dead[#dead + 1] = server
      end
      if not server.pane_id then
        pool[#pool + 1] = server
      elseif server.instance == servers.INSTANCE then
        own[server.pane_id] = server
        own_count = own_count + 1
      else
        others[#others + 1] = server
      end
    end

    local missing, redundant = 0, 0
    if not in_pool_mode() or own_count > 0 then
      add('')
      missing, redundant = add_pane_servers(add, own, all)
    end
    add('')
    local free = add_pool(add, pool)
    if #others > 0 then
      add('')
      add('servers of the panes of other wezterms, ended once that wezterm is gone:')
      for _, server in ipairs(others) do
        add('  %s', describe(server))
      end
    end
    if #dead > 0 then
      add('')
      add('%d server(s) have ended without removing their files, which the next start or sync does', #dead)
    end
    add('')

    local pane_count = all and all.pane_count or 0
    if not settings.get('nvim_servers') then
      return ('switched off; %d pane(s)'):format(pane_count), true
    elseif in_pool_mode() then
      local min_free = settings.get('nvim_pool_min_free')
      return ('pool: %d free (min %d), %d total, %d pane(s)'):format(free, min_free, #pool, pane_count), true
    elseif missing + redundant == 0 then
      return ('in sync: %d pane(s), %d server(s)'):format(pane_count, own_count), true
    end
    local text = '%d pane(s), %d server(s): %d missing, %d redundant'
    return text:format(pane_count, own_count, missing, redundant), false
  end)
end

--- Compares servers and panes now.
---@param window table
function M.sync(window)
  run(window, 'manual sync', function(add)
    if not settings.get('nvim_servers') then
      return 'nvim servers are disabled', false
    elseif in_pool_mode() then
      return 'pool mode: nothing to reconcile', true
    end
    local result = panes.sync(true)
    if not result then
      return NO_PANES, false
    end
    add_panes(add, result.panes)
    add('servers of these panes: %d', #result.own)
    for _, server in ipairs(result.own) do
      add('  pane %-4d %s', server.pane_id, describe(server))
    end
    for _, server in ipairs(result.dead) do
      add('files removed of one that has ended: %s', server.name)
    end
    for _, change in ipairs({ { 'started', result.started }, { 'ended', result.ended } }) do
      if #change[2] > 0 then
        add('%s: %s', change[1], table.concat(change[2], ', '))
      end
    end
    local pane_count, server_count = result.panes.pane_count, #result.own
    if #result.started + #result.ended == 0 then
      return ('in sync: %d pane(s), %d server(s)'):format(pane_count, server_count), true
    end
    local text = '%d pane(s), %d server(s): spawned %d, killed %d'
    return text:format(pane_count, server_count, #result.started, #result.ended), false
  end)
end

return M
