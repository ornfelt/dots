-- What there is of nvim servers (LEADER+r), written to ~/wez_nvim_log.txt, with one line of it on the
-- status line. It changes nothing, and works with the servers off too, to find out why nothing happens.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local message = require('wezconf.status.message')
local nvim = require('wezconf.nvim')
local paths = require('wezconf.core.paths')
local servers = require('wezconf.nvim.servers')
local settings = require('wezconf.core.settings')
local variant = require('wezconf.nvim.variant')

local M = {}

local LOG_FILE = paths.in_home('wez_nvim_log.txt')
local TITLE = 'nvim servers'
local TIME_FORMAT = '%Y-%m-%d %H:%M:%S'
local SETTINGS = {
  'nvim_servers',
  'nvim_use_fork',
  'nvim_fast_start',
  'nvim_pool_size',
  'nvim_pool_min_free',
  'nvim_pool_refill',
}

---@alias wezconf.AddLine fun(format: string, ...: any)

---@param add wezconf.AddLine
local function add_settings(add)
  add('settings:')
  for _, name in ipairs(SETTINGS) do
    add('  %-18s = %-5s (%s)', name, tostring(settings.get(name)), settings.source(name))
  end
  add('nvim:    %s', variant.uses_fork() and 'the fork' or 'the installed one')
  if settings.get('nvim_servers') and not nvim.enabled() then
    add("the shells' vim starts the nvim fork itself, which is fast: no servers unless nvim_servers is set for this PC")
  end
  add('files:   %s', servers.DIR)
  add('address: %s', servers.address('<name>'))
  add('pids:    %s', servers.can_check_pids() and 'checked' or 'CANNOT BE CHECKED: "alive" below is a guess')
end

--- The windows, tabs and panes of this wezterm: a server in use says which pane has it.
---@param add wezconf.AddLine
---@return integer # how many panes
local function add_panes(add)
  local pane_count = 0
  add('windows, tabs and panes of this wezterm:')
  for _, window in ipairs(wezterm.mux.all_windows()) do
    local tabs = window:tabs()
    add('  window %d: %d tab(s)', window:window_id(), #tabs)
    for number, tab in ipairs(tabs) do
      local pane_ids = {}
      for i, pane in ipairs(tab:panes()) do
        pane_ids[i] = pane:pane_id()
      end
      pane_count = pane_count + #pane_ids
      add('    tab %d (id %d): pane(s) %s', number, tab:tab_id(), table.concat(pane_ids, ', '))
    end
  end
  return pane_count
end

---@param add wezconf.AddLine
---@return integer free, integer total
local function add_servers(add)
  local lines, free, unusable, dead = {}, 0, 0, 0
  for i, server in ipairs(servers.list()) do
    local lease = servers.lease(server)
    local user = 'free'
    if lease then
      user = 'in use by ' .. lease
    elseif server.usable then
      free = free + 1
    else
      user = 'of the other nvim'
      unusable = unusable + 1
    end
    dead = dead + (server.alive and 0 or 1)
    local state = server.alive and 'alive' or 'PID NOT RUNNING'
    lines[i] = ('  %-32s pid=%-7s %-15s %s'):format(server.name, tostring(server.pid), state, user)
  end
  local in_use = #lines - free - unusable
  add('servers, shared by every wezterm: %d = %d free + %d in use', #lines - unusable, free, in_use)
  if unusable > 0 then
    add('  and %d of the other nvim (NVIM_USE_FORK): left alone by the shells, kill_nvim_servers ends them', unusable)
  end
  for _, line in ipairs(lines) do
    add('%s', line)
  end
  if nvim.enabled() and free <= settings.get('nvim_pool_min_free') then
    add('  few are free: the next `vim` starts another one')
  end
  if dead > 0 then
    add('%d server(s) have ended without removing their files, which the next wezterm does', dead)
  end
  return free, #lines
end

---@param add wezconf.AddLine
---@return string # the line for the status line
local function describe(add)
  add_settings(add)
  add('')
  local listed, pane_count = pcall(add_panes, add)
  if not listed then
    add('cannot list the panes: %s', tostring(pane_count))
    pane_count = 0
  end
  add('')
  local free, total = add_servers(add)
  add('')
  if nvim.enabled() then
    local min_free = settings.get('nvim_pool_min_free')
    return ('pool: %d free (min %d), %d total, %d pane(s)'):format(free, min_free, total, pane_count)
  end
  return ('switched off%s; %d pane(s)'):format(variant.uses_fork() and ', vim is the nvim fork' or '', pane_count)
end

--- Writes it all down. An error is shown and written down too; without that, a key that fails looks like
--- one that isn't bound.
---@param window table
function M.show(window)
  local lines = { ('=== %s  report  instance=%s ==='):format(wezterm.strftime(TIME_FORMAT), servers.INSTANCE) }
  local ok, text = pcall(describe, function(format, ...)
    lines[#lines + 1] = format:format(...)
  end)
  lines[#lines + 1] = (ok and 'result: ' or 'ERROR: ') .. tostring(text)
  local written, err = files.append(LOG_FILE, table.concat(lines, '\n') .. '\n\n')
  if not written then
    log.error_once('cannot write the nvim log: ' .. tostring(err))
  end
  if not ok then
    text = 'the report failed, see ' .. paths.tilde(LOG_FILE)
  end
  message.notify(window, TITLE, text, ok and message.kinds.SUCCESS or message.kinds.FAILURE)
end

return M
