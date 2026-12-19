-- The OS, checked once, and the one way to run external commands: list-form vim.system, so no
-- argument is ever parsed by a shell.
--
--   local platform = require('nvconf.core.platform')
--   if platform.is_windows then ... end
--   local res = platform.run({ 'git', 'rev-parse', '--show-toplevel' }, { cwd = dir })
--   platform.run_async({ 'make', target }, { cwd = dir }, function(res) ... end)
local M = {}

local DEFAULT_TIMEOUT_MS = 10000

M.is_windows = vim.fn.has('win32') == 1
M.is_mac = vim.fn.has('mac') == 1
M.is_linux = not M.is_windows and not M.is_mac
M.is_wsl = vim.fn.has('wsl') == 1
M.path_sep = M.is_windows and '\\' or '/'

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

---@class nvconf.RunOpts
---@field cwd? string
---@field env? table<string,string>
---@field stdin? string|string[]
---@field timeout? integer ms, run() only (default 10 s)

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

---Runs a command without blocking; on_exit gets the result on the main loop (safe for any API).
---@param cmd string[]
---@param opts? nvconf.RunOpts
---@param on_exit fun(res: nvconf.RunResult)
---@return vim.SystemObj?
function M.run_async(cmd, opts, on_exit)
  opts = opts or {}
  local ok, proc = pcall(vim.system, cmd, { cwd = opts.cwd, env = opts.env, stdin = opts.stdin, text = true }, function(res)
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
