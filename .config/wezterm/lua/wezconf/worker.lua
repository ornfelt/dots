-- The background worker, {my_notes_path}/scripts/bg/wez_bg_tasks.py: starting it, reading what it found.
--
-- It looks at slow things (nvim servers, the keyboard, the Claude usage) every other second and writes
-- the result to ~/.wezterm/bg-status.json. wezterm only reads that file, so a worker that is slow, dead
-- or missing never holds up a window. status/worker.lua and status/usage.lua draw it.
--
-- Only one worker runs per PC: it takes a lock itself, so every wezterm may start one and the second
-- ends at once.
--
-- pc_remote.py isn't started from here, but it leaves a status file of its own, and a problem in it
-- (stopped, no tailscale) is said once per wezterm.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')
local settings = require('wezconf.core.settings')

local M = {}

local SETTING = 'background_worker'

local STATE_FILE = paths.state('bg-status.json') -- STATE_FILE in wez_bg_tasks.py
-- The worker writes at least every 5 s (STATE_HEARTBEAT_SECONDS); older than this and it is dead
local STATE_MAX_AGE_SECONDS = 20
local START_EVERY_SECONDS = 60 -- how often to look whether it has to be started

local SCRIPT = { 'scripts', 'bg', 'wez_bg_tasks.py' }
local DEFAULT_NOTES_DIR = 'my_notes' -- in the home dir, on a PC without my_notes_path

local PC_REMOTE_FILE = paths.state('pc-remote-status.json') -- STATUS_FILE in pc_remote.py
local PC_REMOTE_EVERY_SECONDS = 10
-- pc_remote writes it every 60 s; an older one was left by one that is gone
local PC_REMOTE_MAX_AGE_SECONDS = 300
local PC_REMOTE_TITLE = 'pc_remote'
local PC_REMOTE_MESSAGE_MS = 8000

--- Whether a state file is recent. One from the future isn't: the clock was set back since.
---@param state table?
---@param max_age integer
---@return boolean
local function is_recent(state, max_age)
  return state ~= nil and type(state.updated) == 'number' and math.abs(os.time() - state.updated) <= max_age
end

---@return boolean
function M.enabled()
  return settings.get(SETTING)
end

--- The name of the env switch that turned it off, or of the setting.
---@return string
function M.switch()
  return settings.source(SETTING):match('^env (.+)$') or SETTING
end

local cached = nil ---@type table?
local read_at = 0 -- read once a second: each window ticks that often

--- What the worker found last; nil when it doesn't run or hasn't answered for a while.
---@return table?
function M.state()
  local now = os.time()
  if now ~= read_at then
    cached, read_at = files.read_json(STATE_FILE), now
  end
  return is_recent(cached, STATE_MAX_AGE_SECONDS) and cached or nil
end

--- The program that runs it. On Windows pythonw, which opens no console window: the newest installed
--- one, else what PATH has, which may be the Store's stub.
---@return string
local function python()
  if platform.is_linux then
    return 'python3'
  end
  local newest, newest_version = 'pythonw.exe', 0
  local pattern = paths.join(paths.env('LOCALAPPDATA') or '', 'Programs/Python/Python*/pythonw.exe')
  local ok, found = pcall(wezterm.glob, pattern)
  for _, path in ipairs(ok and found or {}) do
    -- Python39, Python313: as text 39 would be the newer one
    local version = tonumber(path:match('Python(%d+)[^/\\]*[/\\][^/\\]+$')) or 0
    if version > newest_version then
      newest, newest_version = path, version
    end
  end
  return newest
end

local start_checked_at = 0

--- Starts the worker unless one has answered lately. Cheap enough for every status tick: it looks once
--- a minute.
function M.start()
  local now = os.time()
  if not M.enabled() or now - start_checked_at < START_EVERY_SECONDS then
    return
  end
  start_checked_at = now
  if M.state() then
    return
  end
  local script = paths.in_notes(table.unpack(SCRIPT)) or paths.in_home(DEFAULT_NOTES_DIR, table.unpack(SCRIPT))
  if not files.exists(script) then
    log.error_once('the background worker is not at ' .. script)
    return
  end
  local program = python()
  local started, err = process.run_background({ program, script })
  if not started then
    log.error_once(('cannot start the background worker with %s: %s'):format(program, err))
  end
end

--- What is wrong with pc_remote: a key, which each problem is said once by, and the text; nil when all
--- is well.
---@param state table
---@return string? key, string? text
local function pc_remote_problem(state)
  if state.running == false then
    local err = state.error or ''
    if err ~= '' and err ~= 'stopped' then
      return 'stopped', 'pc_remote stopped: ' .. err
    end
    return nil
  end
  local tailscale = type(state.tailscale) == 'table' and state.tailscale or {}
  if not tailscale.checked then
    return nil
  elseif tailscale.state == 'missing' then
    return 'missing', 'pc_remote: tailscale is not installed, the phone can only reach this pc over ntfy'
  elseif tailscale.state == 'disconnected' and tailscale.listener == 'live' then
    return 'disconnected', 'pc_remote: tailscale disconnected, its listener answers again once it is back'
  elseif tailscale.state == 'disconnected' then
    return 'disconnected', 'pc_remote: tailscale is not connected, its listener starts once it is'
  end
end

local pc_remote_checked_at = 0

---@param window table
local function check_pc_remote(window)
  local now = os.time()
  if not settings.get('pc_remote_warnings') or now - pc_remote_checked_at < PC_REMOTE_EVERY_SECONDS then
    return
  end
  pc_remote_checked_at = now
  local state = files.read_json(PC_REMOTE_FILE)
  if not state or not is_recent(state, PC_REMOTE_MAX_AGE_SECONDS) then
    return
  end
  local key, text = pc_remote_problem(state)
  -- GLOBAL: once per wezterm, not once per reload
  local said = 'pc_remote_said_' .. tostring(key)
  if not text or wezterm.GLOBAL[said] then
    return
  end
  wezterm.GLOBAL[said] = true
  local detail = type(state.tailscale) == 'table' and state.tailscale.detail or state.error
  log.warn(('%s (%s)'):format(text, detail))
  message.notify(window, PC_REMOTE_TITLE, text, message.kinds.WARNING, { timeout_ms = PC_REMOTE_MESSAGE_MS })
end

--- On every status tick: it also starts a worker again that died, and on Linux, which has no
--- gui-startup, the first one.
---@param window table
function M.poll(window)
  check_pc_remote(window)
  M.start()
end

return M
