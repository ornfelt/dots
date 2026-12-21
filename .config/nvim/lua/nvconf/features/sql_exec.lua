-- The user's SQL runner on a SQL buffer (<M-x> through nvconf.features.compile): the cursor line,
-- or the selected lines, of the file go to a SqlExec build under
-- {code_root_dir}/dev/sql/my_sql, and its output opens in a 15-line split below. The C# SqlExec
-- (the newest bin/Debug/net<N>.0 build) is the default; the SqlExecLang setting picks another
-- language's build (sql_exec/<lang>) when it is built, with the C# one as the fallback. nvim does
-- not wait for it (I30); the split is a scratch buffer, nothing to save (B67), and the paths need
-- no quoting (B68: a space in $code_root_dir).
local buffers = require('nvconf.core.buffers')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

local SQL_DIR = 'dev/sql/my_sql' -- under $code_root_dir
local CS_BUILDS = 'SqlExec/SqlExec/bin/Debug' -- net<N>.0/SqlExec[.exe] under it
local CS_FRAMEWORK = '^net(%d+)%.0$'
local CS_EXE = 'SqlExec'
local CS = 'cs'
local SETTING = 'SqlExecLang'
local OUTPUT_OPEN = 'belowright 15new'
local EXE = platform.is_windows and '.exe' or ''

---@class nvconf.SqlRunner
---@field path string a build, relative to the SQL dir; {exe} is .exe on Windows
---@field debug? string the Debug build tried when path (Release) is not built
---@field interpreter? fun(path: string): string[] the command that runs a script build

---@type table<string, nvconf.SqlRunner> SqlExecLang -> its build
M.RUNNERS = {
  cpp = { path = 'sql_exec/cpp/build/Release/SqlExec{exe}', debug = 'sql_exec/cpp/build/Debug/SqlExec{exe}' },
  go = { path = 'sql_exec/go/sql_exec{exe}' },
  java = {
    path = platform.is_windows and 'sql_exec/java/build.ps1' or 'sql_exec/java/build.sh',
    interpreter = function(path)
      if platform.is_windows then
        return { 'powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path }
      end
      return { 'bash', path }
    end,
  },
  python = {
    path = 'sql_exec/py/main.py',
    interpreter = function(path)
      return { 'python', path }
    end,
  },
  rust = { path = 'sql_exec/rust/sql_exec/target/release/sql_exec{exe}', debug = 'sql_exec/rust/sql_exec/target/debug/sql_exec{exe}' },
  typescript = {
    path = 'sql_exec/ts/dist/Main.js',
    interpreter = function(path)
      return { 'node', path }
    end,
  },
}

local MSG_NONE = 'SqlExec: no build found under %s'

---@return string
local function sql_dir()
  local roots = paths.roots()
  return paths.join(roots.code_root_dir or roots.home, SQL_DIR)
end

---@param rel string
---@return string
local function at(rel)
  return paths.join(sql_dir(), (rel:gsub('{exe}', EXE)))
end

---The newest C# build (the highest net<N>.0 with the executable in it).
---@return string?
function M.cs_build()
  local dir = at(CS_BUILDS)
  if not paths.is_dir(dir) then
    return nil
  end
  local best, best_n
  for name, kind in vim.fs.dir(dir) do
    local n = kind == 'directory' and tonumber(name:match(CS_FRAMEWORK))
    local exe = n and paths.join(dir, name, CS_EXE .. EXE)
    if exe and paths.is_file(exe) and (not best_n or n > best_n) then
      best, best_n = exe, n
    end
  end
  return best
end

---The command that runs the SqlExecLang build (or the C# one) and the language it is, nil when
---nothing is built.
---@return string[]?, string?
function M.runner()
  local lang = settings.get(SETTING)
  local r = M.RUNNERS[lang]
  if r then
    local path = at(r.path)
    if not paths.is_file(path) and r.debug then
      path = at(r.debug)
      log.debug(('[SqlExec] Release not found, trying %s Debug executable: %s'):format(lang, path))
    end
    if paths.is_file(path) then
      log.debug('[SqlExec] using executable: ' .. path)
      return r.interpreter and r.interpreter(path) or { path }, lang
    end
  end
  log.debug('[SqlExec] override not used, falling back to C#.')
  local exe = M.cs_build()
  if exe then
    log.debug('[SqlExec] using executable: ' .. exe)
    return { exe }, CS
  end
  return nil
end

---Runs the runner on the buffer's file from the cursor line, or on the selected lines (any visual
---mode), and shows the output in a split below when it is done.
function M.run()
  local cmd, lang = M.runner()
  if not cmd then
    log.warn(MSG_NONE:format(sql_dir()))
    return
  end
  table.insert(cmd, vim.api.nvim_buf_get_name(0))
  local cur, other = vim.fn.line('.'), vim.fn.line('v')
  if keymap.VISUAL_MODES[vim.fn.mode()] then
    vim.list_extend(cmd, { tostring(math.min(cur, other)), tostring(math.max(cur, other)) })
    keymap.exit_visual()
  else
    table.insert(cmd, tostring(cur))
  end
  log.debug(('[SqlExec] running (%s): %s'):format(lang, table.concat(cmd, ' ')))
  local win = vim.api.nvim_get_current_win()
  platform.run_async(cmd, {}, function(res)
    local lines = vim.list_extend(res.lines, platform.split_lines(res.stderr))
    if res.code < 0 then
      log.warn(('SqlExec: %s'):format(res.stderr))
    end
    buffers.scratch(nil, lines, { open = OUTPUT_OPEN, from = win })
  end)
end

return M
