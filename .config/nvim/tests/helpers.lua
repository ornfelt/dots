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
  local ok, err = xpcall(fn, debug.traceback)
  if ok then
    results.passed = results.passed + 1
    out(('  %s  %s'):format(PASS, full))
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
---its store: store['+'] = { lines, regtype }.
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
---order. name stands in for a real server's (default 'fake').
---@param buf integer
---@param capabilities table
---@param handlers? table<string, fun(params: table): any>
---@param name? string
---@return vim.lsp.Client, string[]
function M.fake_lsp(buf, capabilities, handlers, name)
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
            callback(nil, handlers[method](params))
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
