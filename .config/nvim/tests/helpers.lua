-- A small spec runner for the headless tests: run.sh starts nvim with the config, then calls
-- run(<spec file>) after startup. A spec file calls describe / it / eq / truthy / raises from
-- this module and returns nothing; results go to stdout, the exit code says whether all passed.
--
--   local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
--   t.describe('paths.normalize', function()
--     t.it('keeps a UNC root', function()
--       t.eq('//srv/share/x', require('nvconf.core.paths').normalize('\\\\srv\\share\\x'))
--     end)
--   end)
-- one instance per nvim: the runner and every spec's dofile share the results
local CACHE_KEY = 'nvconf_test_helpers'
if package.loaded[CACHE_KEY] then
  return package.loaded[CACHE_KEY]
end

local M = {}
package.loaded[CACHE_KEY] = M

local PASS, FAIL, SKIP = 'ok', 'FAIL', 'skip'
local AFTER_STARTUP_MS = 200
local FAKE_LSP_NAME = 'fake'
local FAKE_LSP_WAIT_MS = 2000

local results = { passed = 0, failed = 0, skipped = 0, lines = {} }
local prefix = {}

---@param s string
local function out(s)
  io.stdout:write(s .. '\n')
end

-- a test that takes longer shows its time
local SLOW_TEST_S = 1

---@param name string
---@param fn fun()
function M.describe(name, fn)
  table.insert(prefix, name)
  fn()
  table.remove(prefix)
end

---@param name string
---@param fn fun()
function M.it(name, fn)
  local full = table.concat(prefix, ' > ') .. ' > ' .. name
  local start = vim.uv.hrtime()
  local ok, err = xpcall(fn, debug.traceback)
  local seconds = (vim.uv.hrtime() - start) / 1e9
  if ok then
    results.passed = results.passed + 1
    out(('  %s  %s%s'):format(PASS, full, seconds >= SLOW_TEST_S and (' (%.1f s)'):format(seconds) or ''))
  else
    results.failed = results.failed + 1
    out(('  %s  %s\n%s'):format(FAIL, full, tostring(err):gsub('\n', '\n      ')))
  end
end

---Reports a test that cannot run here (a program not installed) without failing the run.
---@param name string
---@param reason string
function M.skip(name, reason)
  local full = table.concat(prefix, ' > ') .. ' > ' .. name
  results.skipped = results.skipped + 1
  out(('  %s  %s (%s)'):format(SKIP, full, reason))
end

---@param expected any
---@param actual any
---@param what? string
function M.eq(expected, actual, what)
  if not vim.deep_equal(expected, actual) then
    error(('%sexpected %s, got %s'):format(what and (what .. ': ') or '', vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

---@param value any
---@param what? string
function M.truthy(value, what)
  if not value then
    error((what or 'value') .. ' is not truthy: ' .. vim.inspect(value), 2)
  end
end

---Asserts fn raises an error whose message contains needle.
---@param fn fun()
---@param needle? string
function M.raises(fn, needle)
  local ok, err = pcall(fn)
  if ok then
    error('expected an error' .. (needle and (' containing ' .. needle) or ''), 2)
  end
  if needle and not tostring(err):find(needle, 1, true) then
    error(('error %q does not contain %q'):format(tostring(err), needle), 2)
  end
end

---Captures vim.notify calls while fn runs; returns { { msg, level }, ... }.
---@param fn fun()
---@return { [1]: string, [2]: integer }[]
function M.notifications(fn)
  local seen = {}
  local orig = vim.notify
  vim.notify = function(msg, level)
    table.insert(seen, { msg, level })
  end
  local ok, err = pcall(fn, seen) -- fn may wait on seen
  vim.notify = orig
  if not ok then
    error(err, 2)
  end
  return seen
end

---A fresh scratch dir under the test run's root.
---@param name string
---@return string
function M.tmpdir(name)
  local dir = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT or vim.fn.tempname(), 'tmp', name)
  vim.fn.delete(dir, 'rf')
  vim.fn.mkdir(dir, 'p')
  return dir
end

---@param path string
---@param lines string[]
function M.write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
end

---@param path string
---@return string[]
function M.read(path)
  return vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
end

local IS_WINDOWS = vim.fn.has('win32') == 1

-- Windows starts no script as a program: an .exe beside a bash script runs it with the bash of
-- $NVCONF_BASH, its args passed on as they came. Built by the .NET Framework's compiler, which
-- every Windows has.
local CSC = 'C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe'
local SCRIPT_EXE_CS = [[
using System; using System.Diagnostics; using System.IO; using System.Reflection;
class P { static int Main() {
  string line = Environment.CommandLine;
  int end = line[0] == '"' ? line.IndexOf('"', 1) + 1 : (line + " ").IndexOf(' ');
  string script = Path.ChangeExtension(Assembly.GetExecutingAssembly().Location, null);
  var info = new ProcessStartInfo(Environment.GetEnvironmentVariable("NVCONF_BASH"), "\"" + script + "\"" + line.Substring(end));
  info.UseShellExecute = false;
  using (var p = Process.Start(info)) { p.WaitForExit(); return p.ExitCode; }
} }]]
local script_exe

---Makes a bash script startable as a program: executable, on Windows with an .exe beside it.
---@param script string
function M.make_program(script)
  if not IS_WINDOWS then
    vim.fn.setfperm(script, 'rwxr-xr-x')
    return
  end
  if not script_exe then
    local dir = M.tmpdir('script_exe')
    M.write(dir .. '/script.cs', vim.split(SCRIPT_EXE_CS, '\n'))
    local res = vim.system({ CSC, '-nologo', '-out:' .. M.native(dir .. '/script.exe'), M.native(dir .. '/script.cs') }, { text = true }):wait()
    assert(res.code == 0, res.stdout)
    script_exe = dir .. '/script.exe'
  end
  assert(vim.uv.fs_copyfile(script_exe, script .. '.exe'))
end

-- the stand-in programs
local FAKES = { 'curl', 'grip', 'pdflatex', 'python' }

---The env vars that put the stand-in programs (tests/fixtures/fakebin, bash scripts) first on PATH,
---on Windows run by Git's bash. nil: no bash.
---@return table<string, string>?
function M.fake_env()
  local dir = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'fakebin')
  if not IS_WINDOWS then
    return { PATH = dir .. ':' .. vim.env.PATH }
  end
  local bash = require('nvconf.core.platform').bash()
  if vim.fn.executable(bash) == 0 then
    return nil
  end
  for _, name in ipairs(FAKES) do
    M.make_program(vim.fs.joinpath(dir, name))
  end
  return { PATH = dir .. ';' .. vim.env.PATH, NVCONF_BASH = bash }
end

---One of two values by OS.
---@generic T
---@param unix T
---@param windows T
---@return T
function M.per_os(unix, windows)
  if IS_WINDOWS then
    return windows
  end
  return unix
end

---A path as nvim shows it on this OS (expand('%:p'), completion), with / on Windows too: to
---compare with a path a spec built.
---@param path string
---@return string
function M.slashes(path)
  return IS_WINDOWS and (path:gsub('\\', '/')) or path
end

---A path in the OS's own form: with \ on Windows.
---@param path string
---@return string
function M.native(path)
  return IS_WINDOWS and (path:gsub('/', '\\')) or path
end

---A path as core.paths.shell puts it in a :! line. On Windows it holds \ and is always in double
---quotes; elsewhere only one with a space is quoted, in single quotes.
---@param path string
---@return string
function M.shell_path(path)
  if IS_WINDOWS then
    return '"' .. (path:find('^%a:') and M.native(path) or path) .. '"'
  end
  return path:find(' ', 1, true) and "'" .. path .. "'" or path
end

---Feeds keys as typed, maps applied (<leader> and other <> names work), and waits for them.
---@param keys string
function M.feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
end

---A fresh scratch buffer holding lines, the cursor at pos ({ line, col }, col 0-based; default
---the start).
---@param lines string[]
---@param pos? integer[]
function M.buf(lines, pos)
  vim.cmd('enew!')
  vim.bo.bufhidden = 'wipe'
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, pos or { 1, 0 })
end

---@return string[]
function M.lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

---Swaps the clipboard provider for one in memory (the + and * registers work headless); returns
---its store: store['+'] = { lines, regtype }. run() does it for every spec: 'clipboard' is
---unnamedplus, so any yank or delete would replace what the user has copied (N80).
---@return table<string, table>
function M.fake_clipboard()
  local store = { ['+'] = { { '' }, 'v' }, ['*'] = { { '' }, 'v' } }
  local function copy(reg)
    return function(lines, regtype)
      store[reg] = { lines, regtype }
    end
  end
  local function paste(reg)
    return function()
      return store[reg]
    end
  end
  vim.g.clipboard = {
    name = 'nvconf-test',
    copy = { ['+'] = copy('+'), ['*'] = copy('*') },
    paste = { ['+'] = paste('+'), ['*'] = paste('*') },
    cache_enabled = 0,
  }
  vim.g.loaded_clipboard_provider = nil
  vim.cmd('runtime autoload/provider/clipboard.vim')
  return store
end

---Sets env vars (false unsets) while fn runs, then puts the old values back; core.paths' cached
---roots are dropped both times.
---@param vars table<string, string|false>
---@param fn fun()
function M.with_env(vars, fn)
  local paths = require('nvconf.core.paths')
  local old = {}
  for k, v in pairs(vars) do
    old[k] = vim.env[k] or false
    vim.env[k] = v or nil
  end
  paths.reset()
  local ok, err = pcall(fn)
  for k, v in pairs(old) do
    vim.env[k] = v or nil
  end
  paths.reset()
  if not ok then
    error(err, 0)
  end
end

---Gives a setting a value while fn runs, also a session row (whose running value set() leaves
---alone): settings.get answers it, the store is not written.
---@param key string
---@param value boolean|string
---@param fn fun()
function M.with_setting(key, value, fn)
  local settings = require('nvconf.settings')
  local get = settings.get
  settings.get = function(k)
    if k == key then
      return value
    end
    return get(k)
  end
  local ok, err = pcall(fn)
  settings.get = get
  if not ok then
    error(err, 0)
  end
end

---Turns every configured language server's auto-start off, for a spec that sets filetypes on
---many short-lived buffers (a start scheduled for a wiped buffer errors, and an error inside a
---mapping flushes the keys still to be typed).
function M.no_servers()
  for _, s in ipairs(require('nvconf.lsp.servers').list) do
    pcall(vim.lsp.enable, s.name, false)
  end
end

---Starts an in-process language server on buf. It answers initialize with capabilities, a method
---in handlers with what its function returns for the params (nil reaches the client as a JSON
---null) and shutdown with nil. Returns the initialized client and the methods it was asked, in
---order. name stands in for a real server's (default 'fake'); later answers after the request has
---returned, as a real server does (nvim's completion needs that).
---@param buf integer
---@param capabilities table
---@param handlers? table<string, fun(params: table): any>
---@param name? string
---@param later? boolean
---@return vim.lsp.Client, string[]
function M.fake_lsp(buf, capabilities, handlers, name, later)
  local asked = {}
  local id = vim.lsp.start({
    name = name or FAKE_LSP_NAME,
    cmd = function(dispatchers)
      local closing = false
      return {
        request = function(method, params, callback)
          table.insert(asked, method)
          if method == 'initialize' then
            callback(nil, { capabilities = capabilities })
          elseif handlers and handlers[method] then
            local answer = later and vim.schedule_wrap(callback) or callback
            answer(nil, handlers[method](params))
          elseif method == 'shutdown' then
            callback(nil, nil)
          end
          return true, #asked
        end,
        notify = function(method)
          if method == 'exit' then
            dispatchers.on_exit(0, 15)
          end
          return true
        end,
        is_closing = function()
          return closing
        end,
        terminate = function()
          closing = true
        end,
      }
    end,
  }, { bufnr = buf })
  local client = assert(vim.lsp.get_client_by_id(assert(id)))
  M.truthy(vim.wait(FAKE_LSP_WAIT_MS, function()
    return client.initialized
  end), 'fake server initialized')
  return client, asked
end

---Runs a spec file after startup, prints the summary and quits (exit 1 on a failure).
---@param file string
function M.run(file)
  vim.api.nvim_create_autocmd('VimEnter', {
    once = true,
    callback = function()
      vim.defer_fn(function()
        out('== ' .. vim.fs.basename(file))
        M.fake_clipboard()
        local ok, err = xpcall(dofile, debug.traceback, file)
        if not ok then
          results.failed = results.failed + 1
          out(('  %s  loading the spec: %s'):format(FAIL, err))
        end
        out(('   %d passed, %d failed, %d skipped'):format(results.passed, results.failed, results.skipped))
        vim.cmd(results.failed == 0 and 'qa!' or 'cq!')
      end, AFTER_STARTUP_MS)
    end,
  })
end

return M
