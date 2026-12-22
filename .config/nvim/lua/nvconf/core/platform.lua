-- The OS, checked once, and the one way to run external commands: list-form vim.system, so no
-- argument is ever parsed by a shell.
--
--   local platform = require('nvconf.core.platform')
--   if platform.is_windows then ... end
--   local res = platform.run({ 'git', 'rev-parse', '--show-toplevel' }, { cwd = dir })
--   platform.run_async({ 'make', target }, { cwd = dir }, function(res) ... end)
local M = {}

local DEFAULT_TIMEOUT_MS = 10000
local BASH = 'bash'
-- Git for Windows' bash, from the dir its git.exe is in (<Git>/cmd or <Git>/bin)
local GIT_BASH = '../bin/bash.exe'

-- the user's scripts run with this (a venv's python first on PATH counts)
M.PYTHON = 'python'
-- Windows PowerShell running a script file, whatever the execution policy: the file comes next
M.POWERSHELL_FILE = { 'powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File' }

M.is_windows = vim.fn.has('win32') == 1
M.is_mac = vim.fn.has('mac') == 1
M.is_linux = not M.is_windows and not M.is_mac
M.is_wsl = vim.fn.has('wsl') == 1
M.path_sep = M.is_windows and '\\' or '/'
-- the terminal nvim runs in, lower case ('wezterm', 'tmux', ...; '' when unknown): $TERM_PROGRAM,
-- which vim.fn.getenv() would give as vim.NIL when unset (B92)
M.term_program = (vim.env.TERM_PROGRAM or ''):lower()

---@class nvconf.RunResult
---@field code integer exit code (-1: not started)
---@field stdout string
---@field stderr string
---@field lines string[] stdout split into lines, carriage returns removed
---@field ok boolean code == 0

---@param res vim.SystemCompleted
---@return nvconf.RunResult
local function result(res)
  local out = res.stdout or ''
  return {
    code = res.code,
    stdout = out,
    stderr = res.stderr or '',
    lines = M.split_lines(out),
    ok = res.code == 0,
  }
end

---Lines of a command's output: \r\n or \n, no trailing empty line.
---@param text string
---@return string[]
function M.split_lines(text)
  local lines = vim.split((text:gsub('\r', '')), '\n', { plain = true })
  if lines[#lines] == '' then
    table.remove(lines)
  end
  return lines
end

---Whether a program is on PATH.
---@param name string
---@return boolean
function M.executable(name)
  return vim.fn.executable(name) == 1
end

---The bash that runs a script. Windows: Git's, which its installer leaves off PATH (a bash found
---there may be WSL's, which knows no C:/ paths), else the one on PATH.
---@return string
function M.bash()
  if M.is_windows then
    local git = vim.fn.exepath('git')
    local bash = vim.fs.normalize(vim.fs.joinpath(vim.fs.dirname(git), GIT_BASH))
    if git ~= '' and M.executable(bash) then
      return bash
    end
  end
  return BASH
end

---Asks a program started with run_async() to end (on Windows it is ended).
---@param proc vim.SystemObj
function M.stop(proc)
  proc:kill('sigterm')
end

local PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
local TICKS_PER_MS = 10000 -- a FILETIME counts in 100 ns
-- own names for the kernel32 functions, so a plugin's declarations cannot clash with these
local KERNEL32 = [[
void *nvconf_OpenProcess(uint32_t access, int inherit, uint32_t pid) __asm__("OpenProcess");
int nvconf_GetProcessTimes(void *process, uint64_t *created, uint64_t *ended, uint64_t *kernel, uint64_t *user) __asm__("GetProcessTimes");
int nvconf_CloseHandle(void *object) __asm__("CloseHandle");
]]
local kernel32_declared = false

---Windows: when a process started (in ms), nil when it is gone or may not be asked.
---@param pid integer
---@return number?
local function started_at(pid)
  local ffi = require('ffi')
  if not kernel32_declared then
    pcall(ffi.cdef, KERNEL32) -- an error only when this module was loaded before
    kernel32_declared = true
  end
  local process = ffi.C.nvconf_OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid)
  if process == nil then
    return nil
  end
  local times = ffi.new('uint64_t[4]')
  local ok = ffi.C.nvconf_GetProcessTimes(process, times, times + 1, times + 2, times + 3) ~= 0
  ffi.C.nvconf_CloseHandle(process)
  return ok and math.floor(tonumber(times[0]) / TICKS_PER_MS) or nil
end

---The processes a process started. Windows keeps the parent's id after the parent has ended and
---gives ids out again, so a program whose parent is long gone can look like a child of a new
---process: a real child is not older than its parent (N72).
---@param p nvconf.Process one that has ended since still finds its children
---@return integer[]
local function children(p)
  local list = vim.api.nvim_get_proc_children(p.pid)
  if not M.is_windows then
    return list
  end
  local now = started_at(p.pid)
  if not p.started or (now and now ~= p.started) then
    return {} -- another process has the id by now
  end
  return vim.tbl_filter(function(child)
    local at = started_at(child)
    return at ~= nil and at >= p.started
  end, list)
end

---@class nvconf.Process
---@field pid integer
---@field started? number Windows: started_at(pid)

---A process and every process it started, and theirs, the nearest first.
---@param pid integer
---@return nvconf.Process[]
function M.tree(pid)
  local list = { { pid = pid, started = M.is_windows and started_at(pid) or nil } }
  local i = 1
  while list[i] do
    for _, child in ipairs(children(list[i])) do
      table.insert(list, { pid = child, started = M.is_windows and started_at(child) or nil })
    end
    i = i + 1
  end
  return list
end

---Every process a process started, and theirs, the nearest first.
---@param pid integer
---@return integer[]
function M.descendants(pid)
  return vim.tbl_map(function(p)
    return p.pid
  end, vim.list_slice(M.tree(pid), 2))
end

---Whether a process of tree() still runs: that very one, not another that got its id since.
---@param p nvconf.Process
---@return boolean
function M.is_running(p)
  return vim.uv.kill(p.pid, 0) == 0 and (not M.is_windows or (p.started ~= nil and started_at(p.pid) == p.started))
end

local KILLED_WAIT_MS = 200

---Ends a process and all it started. On Windows ending a launcher leaves the program it runs, also
---one it was just starting: once all are gone their children are listed again (N71).
---@param pid integer
function M.kill_tree(pid)
  local all = M.tree(pid)
  for _, p in ipairs(all) do
    vim.uv.kill(p.pid, 'sigkill')
  end
  if not M.is_windows then
    return
  end
  local waited = 0
  for _, p in ipairs(all) do
    while waited < KILLED_WAIT_MS and M.is_running(p) do
      vim.uv.sleep(1)
      waited = waited + 1
    end
  end
  for _, p in ipairs(all) do
    for _, child in ipairs(children(p)) do
      if vim.uv.kill(child, 0) == 0 then
        M.kill_tree(child)
      end
    end
  end
end

---@class nvconf.RunOpts
---@field cwd? string
---@field env? table<string,string>
---@field stdin? string|string[]
---@field timeout? integer ms, run() only (default 10 s)
---@field detach? boolean run_async() only: the program keeps running after nvim exits (a browser)
---@field on_output? fun(lines: string[]) run_async() only: stdout and stderr as they come, whole
---lines, on the main loop (the result's stdout / stderr are then empty)
---@field on_stderr? fun(lines: string[]) run_async() only, with on_output: stderr goes here instead

---Runs a command and waits for it. A program that is not installed gives code -1 and its error
---in stderr instead of raising.
---@param cmd string[]
---@param opts? nvconf.RunOpts
---@return nvconf.RunResult
function M.run(cmd, opts)
  opts = opts or {}
  local ok, proc = pcall(vim.system, cmd, { cwd = opts.cwd, env = opts.env, stdin = opts.stdin, text = true })
  if not ok then
    return { code = -1, stdout = '', stderr = tostring(proc), lines = {}, ok = false }
  end
  return result(proc:wait(opts.timeout or DEFAULT_TIMEOUT_MS))
end

---A vim.system stream handler that hands whole lines to on_lines on the main loop, and a flush
---for the last partial line.
---@param on_lines fun(lines: string[])
---@return fun(err: string?, data: string?), fun()
local function line_stream(on_lines)
  local partial = ''
  local function emit(lines)
    if #lines > 0 then
      vim.schedule(function()
        on_lines(lines)
      end)
    end
  end
  return function(_, data)
    if not data then
      return
    end
    local lines = vim.split(partial .. data:gsub('\r', ''), '\n', { plain = true })
    partial = table.remove(lines)
    emit(lines)
  end, function()
    if partial ~= '' then
      emit({ partial })
      partial = ''
    end
  end
end

---Runs a command without blocking; on_exit gets the result on the main loop (safe for any API),
---after the last opts.on_output call.
---@param cmd string[]
---@param opts? nvconf.RunOpts
---@param on_exit fun(res: nvconf.RunResult)
---@return vim.SystemObj?
function M.run_async(cmd, opts, on_exit)
  opts = opts or {}
  local sopts = { cwd = opts.cwd, env = opts.env, stdin = opts.stdin, text = true, detach = opts.detach }
  local flushes = {}
  if opts.on_output then
    local out, flush_out = line_stream(opts.on_output)
    local err, flush_err = line_stream(opts.on_stderr or opts.on_output)
    sopts.stdout, sopts.stderr = out, err
    flushes = { flush_out, flush_err }
  end
  local ok, proc = pcall(vim.system, cmd, sopts, function(res)
    for _, flush in ipairs(flushes) do
      flush()
    end
    vim.schedule(function()
      on_exit(result(res))
    end)
  end)
  if not ok then
    vim.schedule(function()
      on_exit({ code = -1, stdout = '', stderr = tostring(proc), lines = {}, ok = false })
    end)
    return nil
  end
  return proc
end

return M
