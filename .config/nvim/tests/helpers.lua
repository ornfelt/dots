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
