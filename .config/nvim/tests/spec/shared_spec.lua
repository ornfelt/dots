-- The pieces several modules share: core.git, core.clipboard, command completion, the registry's
-- gates, paths.write_changed and :checkhealth nvconf.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local clipboard = require('nvconf.core.clipboard')
local command = require('nvconf.core.command')
local git = require('nvconf.core.git')
local paths = require('nvconf.core.paths')
local registry = require('nvconf.core.registry')

local GATED_COMMAND = 'NvconfGatedCmd'
local LIST_COMMAND = 'NvconfListCmd'

---@param cmdline string
---@return string[]
local function complete(cmdline)
  return vim.fn.getcompletion(cmdline, 'cmdline')
end

t.describe('core.git', function()
  t.it('starts every command with unquoted paths, in root when given', function()
    t.eq({ 'git', '-c', 'core.quotePath=false', 'status' }, git.cmd({ 'status' }))
    t.eq({ 'git', '-c', 'core.quotePath=false', '-C', '/r', 'log', '-z' }, git.cmd({ 'log', '-z' }, '/r'))
  end)
  t.it('leaves the arguments given alone', function()
    local args = { 'log' }
    git.cmd(args, '/r')
    t.eq({ 'log' }, args)
  end)
  t.it('reads -z output field by field, empty fields kept, none after the last NUL', function()
    t.eq({ 'a', '', 'b c' }, vim.iter(git.fields('a\0\0b c\0')):totable())
    t.eq({}, vim.iter(git.fields('')):totable())
    t.eq({ 'no NUL' }, vim.iter(git.fields('no NUL')):totable())
  end)
  t.it('lists a non-ASCII name as it is', function()
    local dir = t.tmpdir('git_core')
    git.run(dir, { 'init', '-q' })
    vim.fn.writefile({ 'x' }, dir .. '/ö b.txt')
    local res = git.run(dir, { 'ls-files', '-z', '--others' })
    t.eq({ 'ö b.txt' }, vim.iter(git.fields(res.stdout)):totable())
    t.eq({ 'ö b.txt' }, git.run(dir, { 'ls-files', '--others' }).lines, 'unquoted without -z too')
  end)
end)

t.describe('core.clipboard', function()
  t.it('copies with a message, sets without one', function()
    local seen = t.notifications(function()
      clipboard.copy('one')
      clipboard.set('two')
    end)
    t.eq({ 'Copied to clipboard: one' }, vim.tbl_map(function(n)
      return n[1]
    end, seen))
    t.eq('two', clipboard.get())
  end)
  t.it('says when it is empty: only blanks count as empty when trimmed', function()
    clipboard.set(' ')
    t.eq(' ', clipboard.get())
    local seen = t.notifications(function()
      t.eq(nil, clipboard.get({ trim = true }))
    end)
    t.eq('Clipboard is empty!', seen[1][1])
  end)
end)

t.describe('command completion', function()
  t.it('narrows a list to what is typed, any case (N51)', function()
    command.command(LIST_COMMAND, function() end, { nargs = '?', complete = { 'json', 'Meta', 'metadata' }, desc = 'list' })
    t.eq({ 'json', 'Meta', 'metadata' }, complete(LIST_COMMAND .. ' '))
    t.eq({ 'Meta', 'metadata' }, complete(LIST_COMMAND .. ' me'))
    t.eq({}, complete(LIST_COMMAND .. ' x'))
    command.delete(LIST_COMMAND)
  end)
  t.it(':SkeletonCopy and :SqlMiniSwitch complete only what fits (N51)', function()
    t.eq({ 'meta', 'metadata' }, complete('SkeletonCopy me'))
    t.eq(1, #complete('SqlMiniSwitch 2'))
  end)
end)

t.describe('registry gates', function()
  t.it("keeps a command's setting gate (N52)", function()
    t.eq(false, command.command(GATED_COMMAND, function() end, { when = { setting = 'AiMode', value = 'none' }, desc = 'gated' }))
    t.eq('setting:AiMode="none"', registry.list({ key = GATED_COMMAND })[1].gate)
    t.eq(0, vim.fn.exists(':' .. GATED_COMMAND))
  end)
  t.it('names the file of a definition relative to the config', function()
    t.eq('lua/nvconf/core/registry.lua', registry.list({ key = 'KeymapExport' })[1].file)
  end)
end)

t.describe('paths.write_changed', function()
  t.it('writes only when the lines differ', function()
    local file = t.tmpdir('write_changed') .. '/a.txt'
    t.eq(true, paths.write_changed(file, { 'a', 'b' }))
    t.eq(false, paths.write_changed(file, { 'a', 'b' }))
    t.eq(true, paths.write_changed(file, { 'a' }))
    t.eq({ 'a' }, paths.read_lines(file))
  end)
  t.it('gives the error of a failed write', function()
    local dir = t.tmpdir('write_changed')
    local written, err = paths.write_changed(dir, { 'a' }) -- a dir cannot be replaced by a file
    t.eq(false, written)
    t.truthy(err)
  end)
end)

t.describe("nvim's python provider (R46)", function()
  local PYTHON_ENV = 'PYTHON_PATH'
  ---The provider's two variables as options.lua sets them with $PYTHON_PATH = python.
  ---@param python string?
  ---@return string? host, integer? loaded
  local function set_with(python)
    local env, host, loaded = vim.env[PYTHON_ENV], vim.g.python3_host_prog, vim.g.loaded_python3_provider
    vim.env[PYTHON_ENV], vim.g.python3_host_prog, vim.g.loaded_python3_provider = python, nil, nil
    local ok, err = pcall(require('nvconf.options').python_provider)
    local new_host, new_loaded = vim.g.python3_host_prog, vim.g.loaded_python3_provider
    vim.env[PYTHON_ENV], vim.g.python3_host_prog, vim.g.loaded_python3_provider = env, host, loaded
    t.truthy(ok, err)
    return new_host, new_loaded
  end
  t.it('is off without $PYTHON_PATH', function()
    t.eq({ nil, 0 }, { set_with(nil) })
  end)
  t.it('is on with it, running that python', function()
    t.eq({ '/opt/py thon/python3' }, { set_with('/opt/py thon/python3') })
  end)
end)

local HEALTH_WAIT_MS = 20000

t.describe(':checkhealth nvconf', function()
  ---@return string
  local function report()
    vim.cmd('checkhealth nvconf')
    -- nvim 0.13 runs the checks in the background and locks the buffer when they are done
    vim.wait(HEALTH_WAIT_MS, function()
      return not vim.bo.modifiable
    end, 20)
    local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
    vim.cmd.bwipeout()
    return text
  end
  t.it('runs every section without an error', function()
    local text = report()
    for _, section in ipairs({ 'nvim and files', 'path roots', 'settings', 'programs', 'plugins', 'language servers', 'keymaps' }) do
      t.truthy(text:find('nvconf: ' .. section, 1, true), section)
    end
    t.eq(nil, text:match('[^\n]*ERROR[^\n]*'), text)
    t.truthy(text:find('no key taken twice', 1, true), text)
  end)
  t.it('warns about a setting value that is not allowed', function()
    t.with_setting('SelectedFilePicker', 'telescope', function()
      local store = require('nvconf.settings.store')
      store.write('SelectedFilePicker', 'nope')
      local text = report()
      t.truthy(text:find('SelectedFilePicker: "nope" is not allowed, telescope is used', 1, true), text)
    end)
  end)
end)
