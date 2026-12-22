-- The command picker (<leader><leader>, nvconf.features.commandpicker) and the keymap cheat sheet
-- (<leader>?, :Keymaps, nvconf.features.showbinds). The picker is stood in for: the rows, what
-- they run and the chosen line's copy are checked; the adapters in picker_spec.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local buffers = require('nvconf.core.buffers')
local cp = require('nvconf.features.commandpicker')
local picker = require('nvconf.picker')
local settings = require('nvconf.settings')
local showbinds = require('nvconf.features.showbinds')

---Runs fn with picker.pick recorded instead of shown; returns the calls.
local function recorded(fn)
  local calls = {}
  local pick = picker.pick
  picker.pick = function(items, opts)
    table.insert(calls, { items = picker.items(items), opts = opts })
  end
  local ok, err = pcall(fn)
  picker.pick = pick
  if not ok then
    error(err, 0)
  end
  return calls
end

---@param label string
---@return nvconf.CommandRow?
local function row(label)
  for _, r in ipairs(cp.rows()) do
    if r[1] == label then
      return r
    end
  end
end

local function close_all()
  vim.cmd('silent! tabonly!')
  vim.cmd('silent! only!')
  vim.cmd('enew!')
end

t.describe('command picker rows', function()
  t.it('labels are unique (fzf and fzf-lua hand back the text)', function()
    local seen = {}
    for _, r in ipairs(cp.rows()) do
      t.eq(nil, seen[r[1]], r[1])
      seen[r[1]] = true
    end
  end)
  t.it('a row whose command does not exist here is left out (B65)', function()
    t.eq(nil, row('Markview'))
    t.eq(nil, row('Reload Configuration'), 'dropped (R21)')
    t.eq(nil, row('SqlsExecuteQuery'), 'sqls.nvim commands only in a buffer it serves')
    t.truthy(row('MakefileTargets'))
    t.truthy(row('Telescope Find files'))
    t.eq('GpRewrite', cp.command_of("'<,'>GpRewrite"))
    t.eq('SkeletonCopy', cp.command_of('SkeletonCopy!'))
    t.eq('vert', cp.command_of('vert diffsplit '))
  end)
  t.it('one row per setting, in its place; a Set row leaves the command line open', function()
    local labels = vim.tbl_map(function(r)
      return r[1]
    end, cp.rows())
    local at = vim.fn.index(labels, 'GoLangTestFiles') + 1
    t.eq('Config - ' .. settings.command_name(settings.defs()[1]), labels[at + 1])
    for _, d in ipairs(settings.defs()) do
      t.truthy(vim.tbl_contains(labels, 'Config - ' .. settings.command_name(d)), d.key)
    end
    t.truthy(row('Config - PrintConfig'))
    t.eq('SetLlamaUrl ', row('Config - SetLlamaUrl').edit)
    t.eq(true, row('Config - CycleGrepBackend').show)
  end)
  t.it('the vim.pack rows only while vim.pack is the plugin manager', function()
    t.truthy(row('VimPackUpdate'))
    settings.set('PluginManager', 'lazy', { quiet = true })
    -- a session row: the running value stays, the gate reads it
    local holds = settings.holds({ setting = 'PluginManager', value = 'pack' })
    settings.set('PluginManager', 'pack', { quiet = true })
    t.eq(true, holds, 'session setting: unchanged until restart')
  end)
  t.it('the diff rows act in the current window and keep it (B64)', function()
    t.eq('diffget', row('diffget').cmd)
    t.eq('diffput', row('diffput').cmd)
    t.eq('diffoff!', row('diffoff').cmd)
    vim.cmd('enew!')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'b' })
    vim.cmd('vnew')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'c' })
    local win = vim.api.nvim_get_current_win()
    cp.run(row('diffthis'))
    t.eq(win, vim.api.nvim_get_current_win(), 'back in the window it started in')
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      t.eq(true, vim.wo[w].diff)
    end
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    cp.run(row('diffget'))
    t.eq({ 'a', 'b' }, vim.api.nvim_buf_get_lines(0, 0, -1, false), 'got into the current window')
    cp.run(row('diffoff'))
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      t.eq(false, vim.wo[w].diff)
    end
    vim.bo.modified = false
    close_all()
  end)
end)

t.describe('command picker: running rows', function()
  t.it('<leader><leader> lists the rows as a command list', function()
    local calls = recorded(function()
      vim.api.nvim_feedkeys(vim.keycode('<Space><Space>'), 'mx', false)
    end)
    t.eq('Choose Command', calls[1].opts.title)
    t.eq(true, calls[1].opts.command)
    t.eq(#cp.rows(), #calls[1].items)
  end)
  t.it('a printing command goes into the output split, reused on the next run', function()
    cp.run(row('Config - PrintConfig'))
    local buf = buffers.find('Command Output')
    t.truthy(buf, 'output buffer')
    t.eq(buf, vim.api.nvim_get_current_buf(), 'the cursor is in it')
    t.truthy(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]:find('Settings file'))
    vim.cmd.wincmd('p')
    cp.run(row('LSP Client Name'))
    t.eq(buf, buffers.find('Command Output'))
    t.eq({ 'no active clients' }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    t.eq(1, #vim.fn.win_findbuf(buf), 'one split')
    close_all()
  end)
  t.it('a toggle prints its new value into the split', function()
    local before = settings.get('DebugPrint')
    cp.run(row('Config - ToggleDebugPrint'))
    local buf = assert(buffers.find('Command Output'))
    t.eq({ 'DebugPrint: ' .. tostring(not before) }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    settings.set('DebugPrint', before, { quiet = true })
    close_all()
  end)
  t.it('an edit row puts its command on the command line', function()
    local typed
    vim.keymap.set('c', '<F31>', function()
      typed = vim.fn.getcmdline()
      return '<C-c>'
    end, { expr = true })
    cp.run(row('diffpatch'))
    vim.api.nvim_feedkeys(vim.keycode('<F31>'), 'mx', false)
    vim.keymap.del('c', '<F31>')
    t.eq('diffpatch ', typed)
  end)
  t.it('a failing command is an error message, not a Lua error', function()
    local seen = t.notifications(function()
      cp.run({ 'broken', cmd = 'NoSuchCommandAnywhere' })
    end)
    t.truthy(seen[1] and seen[1][1]:find('E492'), vim.inspect(seen))
  end)
end)

t.describe('keymap cheat sheet', function()
  t.it("lists the registry's categories (no file read: B103)", function()
    local cats = showbinds.categories()
    t.truthy(cats.Grep and cats.Qf and cats.Md_sync, vim.inspect(vim.tbl_keys(cats)))
    local mdcopy = vim.iter(cats.Md_sync):find(function(line)
      return vim.startswith(line, 'cmd MdCopy | Copy this note into the md viewer')
    end)
    t.truthy(mdcopy and mdcopy:find('| lua/nvconf/features/md_sync.lua:%d+$'), vim.inspect(cats.Md_sync))
  end)
  t.it('parses nvim.txt-style text: headings, comments skipped, long lines cut', function()
    local cats = showbinds.parse({ '# header', 'not an entry', '## Qf', 'm-v | a line (n) | qf.lua:7', '## Other', '', 'x | ' .. ('y'):rep(200) .. ' (n) | a.lua:1', '# a comment' })
    t.eq({ 'm-v | a line (n) | qf.lua:7' }, cats.Qf)
    t.eq(1, #cats.Other)
    t.eq(163, #cats.Other[1], 'cut to 160 + ...')
  end)
  t.it('<leader>? picks a category, then a line, which is copied', function()
    local copied
    local setreg = vim.fn.setreg
    vim.fn.setreg = function(reg, value)
      copied = { reg, value }
    end
    local calls = recorded(function()
      vim.api.nvim_feedkeys(vim.keycode('<Space>?'), 'mx', false)
    end)
    t.eq('Category', calls[1].opts.title)
    t.eq(true, calls[1].opts.command)
    local more = recorded(function()
      calls[1].opts.on_choice({ { text = 'Grep' } })
    end)
    t.eq('Grep', more[1].opts.title)
    local line = more[1].items[1].text
    t.truthy(line:find('^m%-'), line)
    t.notifications(function()
      more[1].opts.on_choice({ { text = line } })
    end)
    vim.fn.setreg = setreg
    t.eq({ '+', line }, copied)
  end)
  t.it(':Keymaps <category> opens that category; completion lists them', function()
    local calls = recorded(function()
      vim.cmd('Keymaps qf')
    end)
    t.eq('Qf', calls[1].opts.title)
    t.truthy(vim.tbl_contains(vim.fn.getcompletion('Keymaps Gr', 'cmdline'), 'Grep'))
  end)
end)
