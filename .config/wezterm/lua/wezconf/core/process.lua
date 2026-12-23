-- The only place programs are started from. Arguments are lists, no shell is involved.
local wezterm = require('wezterm')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')

local M = {}

-- Without a shell in between; they make the dirs above it too, and one that is there is no problem
local MAKE_DIR = { linux = { 'mkdir', '-p' }, windows = { 'cmd.exe', '/c', 'mkdir' } }
-- What the names of wezterm's own processes contain, whatever the build: the window, the mux server
local WEZTERM_NAMES = { 'wezterm', 'wecterm' }
local PATH_DIR = platform.is_windows and '[^;]+' or '[^:]+' -- one entry of PATH

--- Runs a program and waits for it. It blocks the window meanwhile, so nothing slow belongs here.
--- Never raises: a program that isn't installed is ok = false with the reason in stderr. Works in
--- event handlers and callbacks, not while the config loads.
---@param args string[]
---@return boolean ok, string stdout, string stderr
function M.run(args)
  local called, ok, stdout, stderr = pcall(wezterm.run_child_process, args)
  if not called then
    return false, '', tostring(ok)
  end
  return ok, stdout or '', stderr or ''
end

--- Starts a program without waiting for it.
---@param args string[]
---@return boolean started, string? err
function M.run_background(args)
  local started, err = pcall(wezterm.background_child_process, args)
  return started, not started and tostring(err) or nil
end

--- Makes a dir, which Lua can't.
---@param dir string
---@return boolean ok, string? err
function M.make_dir(dir)
  local args = { table.unpack(MAKE_DIR[platform.os]) }
  args[#args + 1] = platform.is_windows and dir:gsub('/', '\\') or dir -- cmd takes /x for a switch
  local ok, _, stderr = M.run(args)
  return ok, stderr
end

--- The pid of this wezterm.
---@return integer
function M.own_pid()
  return wezterm.procinfo.pid()
end

--- What the system knows about a process (name, ppid, argv, children); nil when there is none.
---@param pid integer?
---@return table?
function M.info(pid)
  if not pid then
    return nil
  end
  local ok, info = pcall(wezterm.procinfo.get_info_for_pid, pid)
  return ok and info or nil
end

--- Whether a process name is a wezterm's (any build).
---@param name string?
---@return boolean
function M.is_wezterm(name)
  for _, part in ipairs(WEZTERM_NAMES) do
    if (name or ''):lower():find(part, 1, true) then
      return true
    end
  end
  return false
end

--- Whether a wezterm runs under this pid. Files outlive the wezterm they name, and its pid gets a new
--- owner.
---@param pid integer?
---@return boolean
function M.wezterm_runs(pid)
  local info = M.info(pid)
  return info ~= nil and M.is_wezterm(info.name)
end

--- The full path of a program on PATH, nil when it isn't there. On Windows with its extension.
---@param name string
---@return string?
function M.on_path(name)
  for dir in (paths.env('PATH') or ''):gmatch(PATH_DIR) do
    local candidate = paths.join(dir, name)
    if files.exists(candidate) then
      return candidate
    end
  end
end

--- What git prints in a dir, without the newline at the end; nil and git's error when it failed or
--- printed nothing.
---
--- "git -C" needs no shell. A "cd /d <dir> & git ..." through cmd.exe can't report a failed cd: git
--- then runs in some other dir, and that repo's answer comes back as if nothing was wrong.
--- --no-optional-locks: never waits for a git command running in a pane, never touches the index.
---@param dir string
---@param ... string # git's arguments
---@return string? output, string? err
function M.git(dir, ...)
  local args = { 'git', '--no-optional-locks', '-C', paths.normalize(dir), ... }
  local ok, stdout, stderr = M.run(args)
  log.debug('%s -> ok=%s stdout=[%s] stderr=[%s]', table.concat(args, ' '), ok, stdout, stderr)
  local output = stdout:gsub('%s+$', '')
  if not ok or output == '' then
    return nil, stderr
  end
  return output
end

return M
