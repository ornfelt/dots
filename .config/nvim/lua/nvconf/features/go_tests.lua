-- :GoLangTestFiles: the Go test files of the cwd's git repo in a picker with a preview, the
-- current file's own <name>_test.go first, marked (Current). Enter opens one; <C-e> runs its tests
-- and marks it ✅ / ❌ when they end. The tests run as `go test -v -run '^(TestA|TestB)$' .` in
-- the file's dir, so the rest of its package compiles with them (B20); the output is printed.
local constants = require('nvconf.core.constants')
local command = require('nvconf.core.command')
local F = require('nvconf.core.flags')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local picker = require('nvconf.picker')

local M = {}

local GO = 'go'
local TEST_SUFFIX = '_test.go'
local TEST_GLOB = '*' .. TEST_SUFFIX
local TEST_FUNC = '^func%s+(Test[%w_]*)%s*%('
local CURRENT = ' (Current)'
local PASSED = ' ✅'
local FAILED = ' ❌'
local TITLE = 'Golang Test Files'

---@type table<string, boolean> test file -> whether its last run passed
local results = {}

---The test functions of a Go test file.
---@param path string
---@return string[]
function M.test_names(path)
  local names = {}
  for _, line in ipairs(paths.read_lines(path) or {}) do
    local name = line:match(TEST_FUNC)
    if name then
      table.insert(names, name)
    end
  end
  return names
end

---The command that runs a test file's tests (the whole package when it has none).
---@param path string
---@return string[]
function M.test_command(path)
  local cmd = { GO, 'test', '-v' }
  local names = M.test_names(path)
  if #names > 0 then
    vim.list_extend(cmd, { '-run', '^(' .. table.concat(names, '|') .. ')$' })
  end
  table.insert(cmd, '.')
  return cmd
end

---The test file of a buffer's file: the file itself when it is one (N18), else <name>_test.go
---beside it.
---@param name string a buffer name ('' for none)
---@return string?
function M.current_test_file(name)
  if name == '' then
    return nil
  end
  if vim.endswith(name, TEST_SUFFIX) then
    return paths.normalize(name)
  end
  return paths.join(vim.fs.dirname(name), vim.fn.fnamemodify(name, ':t:r') .. TEST_SUFFIX)
end

---The repo's test files (tracked and untracked, .gitignore respected), the current file's own
---first.
---@param root string
---@param current? string the current file's <name>_test.go
---@return string[]
function M.test_files(root, current)
  local cmd = vim.list_extend(vim.list_slice(constants.GIT), { '-C', root, 'ls-files', '-z', '--cached', '--others', '--exclude-standard', '--', TEST_GLOB })
  local res = platform.run(cmd)
  local files = {}
  if current and paths.is_file(current) then
    table.insert(files, current)
  end
  for _, rel in ipairs(vim.split(res.stdout, '\0', { trimempty = true })) do
    local path = paths.join(root, rel)
    if path ~= current then
      table.insert(files, path)
    end
  end
  return files
end

---@param files string[]
---@param current? string
---@return nvconf.PickItem[]
local function items(files, current)
  local list = {}
  for _, path in ipairs(files) do
    local text = vim.fn.fnamemodify(path, ':.')
    if path == current then
      text = text .. CURRENT
    end
    if results[path] ~= nil then
      text = text .. (results[path] and PASSED or FAILED)
    end
    table.insert(list, { text = text, path = path, value = path })
  end
  return list
end

---Runs a test file's tests, printing the output; done(passed) after.
---@param path string
---@param done? fun(passed: boolean)
function M.run(path, done)
  platform.run_async(M.test_command(path), {
    cwd = vim.fs.dirname(path),
    on_output = function(lines)
      for _, line in ipairs(lines) do
        if line ~= '' then
          print(line)
        end
      end
    end,
  }, function(res)
    results[path] = res.ok
    print(res.ok and 'Tests passed successfully!' or ('Tests failed with exit code: ' .. res.code))
    if done then
      done(res.ok)
    end
  end)
end

local function open(chosen)
  paths.open(chosen[1].path)
end

local current_list ---@type fun(): nvconf.PickItem[] the shown list, rebuilt after a run

local KEYS = picker.actions('go test files', {
  {
    '<C-e>',
    function(chosen, ctx)
      M.run(chosen[1].path, function()
        ctx.refresh(current_list())
      end)
    end,
    keep_open = true,
    desc = "Run the file's tests (its package's other files compiled too) and mark it",
  },
  { '<leader>T', open, mode = F.mode.N, desc = 'Open the file (as Enter)' },
})

---Picks among the repo's Go test files.
function M.pick()
  local root = paths.git_root(paths.cwd())
  if not root then
    require('nvconf.core.log').warn('Not in a git repository')
    return
  end
  local wanted = M.current_test_file(vim.api.nvim_buf_get_name(0))
  local files = M.test_files(root, wanted)
  local current = files[1] == wanted and wanted or nil -- nil when it does not exist
  current_list = function()
    return items(files, current)
  end
  picker.pick(current_list(), { title = TITLE, on_choice = open, actions = KEYS, preview = true })
end

function M.setup()
  command.command('GoLangTestFiles', M.pick, { desc = "Pick a Go test file of the repo; <C-e> runs its tests" })
end

return M
