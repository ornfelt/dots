-- The headless nvim servers: names, files, starting and ending them.
--
-- A server is `nvim --headless --listen <address>`. The shells' vim attaches to one in about 60 ms, where
-- a new nvim takes seconds to load its config. Everything about them is in ~/.wezterm/nvim-servers:
--
--   <name>.pid     written by the server when it starts, removed when it ends
--   <name>.sock    its address on Linux; on Windows that is a named pipe
--   <name>.lease   written by vim while a pane uses a pool server: "pid=<shell> pane=<id>"
--
--   nvim-wez-pool-<any>             a server of the pool
--   nvim-wez-<instance>-<pane id>   a pane's own; the instance is its wezterm's pid
--
-- The names, the files and the command are shared with the shells' vim functions (.zshrc, the PowerShell
-- profile), wez_bg_tasks.py and kill_nvim_servers: change them together.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

M.DIR = paths.state('nvim-servers')
M.INSTANCE = tostring(process.own_pid())

local PREFIX = 'nvim-wez-'
local POOL_PREFIX = PREFIX .. 'pool-'
local PIPE_DIR = '\\\\.\\pipe\\'
local PID, SOCKET, LEASE = '.pid', '.sock', '.lease'
local NVIM = 'nvim'
local KILL = { linux = { 'kill', '-9' }, windows = { 'taskkill', '/F' } }

-- The server's first command: the dir, the pid file, and its removal at the end. That file is all there
-- is to find the server by later, also after a reload or by another wezterm.
local BOOTSTRAP = 'lua local d=[[%s]] local p=[[%s]] vim.fn.mkdir(d,[[p]]) '
  .. 'vim.fn.writefile({tostring(vim.fn.getpid())},p) '
  .. "vim.api.nvim_create_autocmd('VimLeavePre',{callback=function() vim.fn.delete(p) end})"

---@class wezconf.NvimServer
---@field name string
---@field pid integer?
---@field alive boolean # true too when it wasn't checked
---@field instance string? # a pane's server: the wezterm it belongs to
---@field pane_id integer? # and the pane; nil for a server of the pool

---@param name string
---@param extension string
---@return string
local function file(name, extension)
  return paths.join(M.DIR, name .. extension)
end

---@param pane_id integer
---@return string
function M.pane_name(pane_id)
  return PREFIX .. M.INSTANCE .. '-' .. pane_id
end

local last_number = 0

--- A name for a new pool server that no other one has.
---@return string
function M.new_pool_name()
  local name
  repeat
    last_number = last_number + 1
    name = POOL_PREFIX .. M.INSTANCE .. '-' .. last_number
  until not files.exists(file(name, PID)) -- left by an older wezterm that had the same pid
  return name
end

--- What to attach to.
---@param name string
---@return string
function M.address(name)
  return platform.is_windows and PIPE_DIR .. name or file(name, SOCKET)
end

--- Removes a server's files.
---@param name string
local function forget(name)
  os.remove(file(name, PID))
  os.remove(file(name, LEASE))
  if platform.is_linux then
    os.remove(file(name, SOCKET))
  end
end

---@param name string
function M.start(name)
  if platform.is_linux then
    if not files.exists(M.DIR) then -- true for a dir too, on Linux
      process.make_dir(M.DIR) -- nvim opens its socket before it runs BOOTSTRAP
    end
    os.remove(file(name, SOCKET)) -- nvim doesn't listen on one that a crashed server left
  end
  local command = BOOTSTRAP:format(M.DIR, file(name, PID))
  local started, err = process.run_background({ NVIM, '--headless', '--listen', M.address(name), '--cmd', command })
  if not started then
    log.error_once('cannot start an nvim server: ' .. tostring(err))
  end
end

--- Ends servers and removes their files.
---@param servers wezconf.NvimServer[]
---@param wait boolean? # until they are gone: before wezterm itself goes
function M.kill(servers, wait)
  local args = { table.unpack(KILL[platform.os]) }
  local fixed = #args
  for _, server in ipairs(servers) do
    if server.pid then
      if platform.is_windows then
        args[#args + 1] = '/PID'
      end
      args[#args + 1] = tostring(server.pid)
    end
    forget(server.name)
  end
  if #args > fixed then
    local run = wait and process.run or process.run_background
    run(args)
  end
end

local can_check = nil ---@type boolean?

--- Whether pids can be looked up here, tried on this wezterm. If they can't, every server would seem dead
--- and lose its files.
---@return boolean
function M.can_check_pids()
  if can_check == nil then
    can_check = process.wezterm_runs(process.own_pid())
    if not can_check then
      log.error('nvim servers: cannot look up pids, so their pid files are believed')
    end
  end
  return can_check
end

---@param pid integer?
---@return boolean
local function is_nvim(pid)
  local info = process.info(pid)
  return info ~= nil and (info.name or ''):lower():find(NVIM, 1, true) ~= nil -- the pid may have a new owner
end

--- Every server there is a pid file of, by name. Changes nothing.
---@param check boolean # look up each pid: on Windows that takes a few ms per server
---@return wezconf.NvimServer[]
function M.list(check)
  check = check and M.can_check_pids()
  local servers = {} ---@type wezconf.NvimServer[]
  local ok, found = pcall(wezterm.glob, file(PREFIX .. '*', PID))
  for _, path in ipairs(ok and found or {}) do
    local name = paths.basename(path):sub(1, -#PID - 1)
    local instance, pane_id = name:match('^nvim%-wez%-(%w+)%-(%d+)$')
    local is_pool = name:sub(1, #POOL_PREFIX) == POOL_PREFIX
    if is_pool or instance then
      local pid = math.tointeger(tonumber((files.read(path) or ''):match('%d+')))
      servers[#servers + 1] = {
        name = name,
        pid = pid,
        alive = not check or is_nvim(pid),
        instance = not is_pool and instance or nil,
        pane_id = not is_pool and math.tointeger(tonumber(pane_id)) or nil,
      }
    end
  end
  table.sort(servers, function(a, b)
    return a.name < b.name
  end)
  return servers
end

--- The servers that run; the files of those that don't are removed.
---@param check boolean
---@return wezconf.NvimServer[] alive, wezconf.NvimServer[] dead
function M.running(check)
  local alive, dead = {}, {}
  for _, server in ipairs(M.list(check)) do
    table.insert(server.alive and alive or dead, server)
    if not server.alive then
      forget(server.name)
    end
  end
  return alive, dead
end

--- Who uses a pool server, "pid=... pane=..."; nil when it is free.
---@param server wezconf.NvimServer
---@return string?
function M.lease(server)
  local lease = files.read(file(server.name, LEASE))
  return lease and lease:match('^[^\r\n]*')
end

return M
