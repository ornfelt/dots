-- nvconf.picker: the API, the telescope adapter driven by keys, the fzf-lua / fzf / select
-- adapters against stand-ins of their plugin calls (their drawn UI is checked in tmux), the
-- telescope setup's keys and the document symbols list.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local F = require('nvconf.core.flags')
local picker = require('nvconf.picker')
local registry = require('nvconf.core.registry')
local settings = require('nvconf.settings')

local PICKER_SETTING = 'SelectedFilePicker'
local COMMANDS_SETTING = 'UseFilePickerForCommands'
local WAIT_MS = 3000
local TYPE_WAIT_MS = 300
local POLL_MS = 20
local LSP_WAIT_MS = 20000

---Runs fn with a setting changed, then restores it.
local function with_setting(key, value, fn)
  local old = settings.get(key)
  settings.set(key, value, { quiet = true })
  local ok, err = pcall(fn)
  settings.set(key, old, { quiet = true })
  if not ok then
    error(err, 0)
  end
end

---Feeds keys to telescope's prompt and lets it process them.
local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'xt', false)
  vim.wait(TYPE_WAIT_MS)
end

---Waits for telescope's prompt and its first entry (the list fills after the prompt opens).
local function wait_prompt()
  vim.wait(WAIT_MS, function()
    return vim.bo.filetype == 'TelescopePrompt' and require('telescope.actions.state').get_selected_entry() ~= nil
  end)
  t.eq('TelescopePrompt', vim.bo.filetype, 'telescope prompt open')
end

---Types text into telescope's prompt and waits for the entry it leaves on top. The list comes from a
---timer and a job, later than TYPE_WAIT_MS on a busy PC.
---@param text string
---@param top? string the entry's text or file name; nil: no entry matches
local function type_for(text, top)
  feed(text)
  local entry
  vim.wait(WAIT_MS, function()
    entry = require('telescope.actions.state').get_selected_entry()
    if top == nil or entry == nil then
      return top == entry
    end
    return entry.ordinal == top or (type(entry.value) == 'table' and entry.value.text == top)
  end, POLL_MS)
  t.eq(top == nil, entry == nil, ('the entry after typing %s: %s'):format(text, vim.inspect(entry and entry.ordinal)))
end

---Closes the telescope picker a test left open.
local function close_picker()
  vim.cmd.stopinsert()
  if vim.bo.filetype == 'TelescopePrompt' then
    require('telescope.actions').close(vim.api.nvim_get_current_buf())
  end
  vim.wait(TYPE_WAIT_MS)
end

t.describe('picker API', function()
  t.it('turns strings into items and finds an item by its text (the first of a repeat)', function()
    local items = picker.items({ 'a', { text = 'b', value = 2 }, 'a' })
    t.eq({ text = 'a', value = 'a' }, items[1])
    local texts, items_of = picker.texts(items)
    t.eq({ 'a', 'b', 'a' }, texts)
    t.eq({ items[2], items[1] }, items_of({ 'b', 'a' }))
    t.truthy(items_of({ 'a' })[1] == items[1])
    t.eq({}, items_of(nil), 'nothing chosen')
  end)
  t.it("writes keys in fzf's notation, nil for what fzf cannot take", function()
    t.eq('ctrl-t', picker.fzf_key({ '<C-t>' }))
    t.eq('alt-x', picker.fzf_key({ '<M-x>' }))
    t.eq(nil, picker.fzf_key({ '<leader>T' }))
    t.eq(nil, picker.fzf_key({ '<C-e>', mode = F.mode.N }), 'normal mode only: no fzf key')
  end)
  t.it('picks the adapter by SelectedFilePicker, vim.ui.select for commands when told', function()
    for value, name in pairs({ telescope = 'telescope', fzf_lua = 'fzf_lua', fzf = 'fzf' }) do
      with_setting(PICKER_SETTING, value, function()
        t.eq(name, select(2, picker.adapter()))
      end)
    end
    with_setting(COMMANDS_SETTING, false, function()
      t.eq('select', select(2, picker.adapter(true)))
      t.eq('telescope', select(2, picker.adapter(false)))
    end)
  end)
  t.it('declares an action key for the export, at the declaring line, in its own set', function()
    picker.actions('spec list', { { '<C-y>', function() end, desc = 'Spec action' } })
    local e = registry.list({ key = '<C-y>', set = 'picker: spec list' })[1]
    t.truthy(e, 'registered')
    t.eq(F.mode.NI, e.modes)
    t.eq(true, e.prompt, 'a prompt key: no builtin-key warning')
    t.truthy(e.file:match('picker_spec%.lua$'), 'defined here: ' .. tostring(e.file))
    t.eq('Picker_spec', e.category)
  end)
  t.it('does nothing for an empty list', function()
    picker.pick({}, { title = 'Empty', on_choice = error })
  end)
  t.it('numbers the items for a picker, not for vim.ui.select (it numbers them itself)', function()
    local mod = require('nvconf.picker.telescope')
    local orig_pick, orig_select = mod.pick, vim.ui.select
    local shown = {}
    mod.pick = function(list)
      shown.telescope = vim.tbl_map(function(it)
        return it.text
      end, list)
    end
    vim.ui.select = function(list, opts)
      shown.select = vim.tbl_map(opts.format_item, list)
    end
    local items = { { text = 'a.vim' }, { text = 'b.vim' } }
    local ok, err = pcall(function()
      with_setting(PICKER_SETTING, 'telescope', function()
        with_setting(COMMANDS_SETTING, true, function()
          picker.pick(items, { title = 'N', command = true, numbered = true, on_choice = error })
        end)
        with_setting(COMMANDS_SETTING, false, function()
          picker.pick(items, { title = 'N', command = true, numbered = true, on_choice = error })
        end)
      end)
    end)
    mod.pick, vim.ui.select = orig_pick, orig_select
    assert(ok, err)
    t.eq({ '1: a.vim', '2: b.vim' }, shown.telescope)
    t.eq({ 'a.vim', 'b.vim' }, shown.select)
    t.eq('a.vim', items[1].text, "the caller's items unchanged")
  end)
end)

t.describe('telescope adapter', function()
  t.it('Enter chooses the item the prompt narrows to', function()
    local got
    picker.pick({ 'alpha', 'beta', 'gamma' }, {
      title = 'Spec',
      on_choice = function(items)
        got = items[1].text
      end,
    })
    wait_prompt()
    type_for('bet', 'beta')
    feed('<CR>')
    vim.wait(WAIT_MS, function()
      return got ~= nil
    end)
    t.eq('beta', got)
    t.eq('n', vim.api.nvim_get_mode().mode, 'insert mode left')
  end)
  t.it('Enter on a prompt that matches nothing closes without an error (B102)', function()
    local called = false
    picker.pick({ 'alpha' }, {
      title = 'Spec',
      on_choice = function()
        called = true
      end,
    })
    wait_prompt()
    type_for('zzzz', nil)
    feed('<CR>')
    vim.wait(TYPE_WAIT_MS)
    t.eq(false, called)
    t.truthy(vim.bo.filetype ~= 'TelescopePrompt', 'closed')
  end)
  t.it('an action key gets the marked items; <C-t> on a list without files chooses', function()
    local got, tab
    picker.pick({ 'one', 'two', 'three' }, {
      title = 'Spec',
      on_choice = function(items)
        tab = items[1].text
      end,
      actions = {
        {
          '<C-y>',
          function(items)
            got = vim.tbl_map(function(i)
              return i.text
            end, items)
          end,
          desc = 'x',
        },
      },
    })
    wait_prompt()
    feed('<Tab>') -- marks one, the cursor moves on
    feed('<Tab>') -- marks two
    feed('<C-y>')
    vim.wait(WAIT_MS, function()
      return got ~= nil
    end)
    t.eq(2, #got)
    picker.pick({ 'one', 'two' }, {
      title = 'Spec',
      on_choice = function(items)
        tab = items[1].text
      end,
    })
    wait_prompt()
    type_for('two', 'two')
    feed('<C-t>')
    vim.wait(WAIT_MS, function()
      return tab ~= nil
    end)
    t.eq('two', tab)
  end)
  t.it('a keep_open action refreshes the list in place', function()
    local runs = 0
    picker.pick({ 'a1', 'a2' }, {
      title = 'Spec',
      on_choice = function() end,
      actions = {
        {
          '<C-y>',
          function(_, ctx)
            runs = runs + 1
            ctx.refresh({ 'a1 done', 'a2' })
          end,
          keep_open = true,
          desc = 'x',
        },
      },
    })
    wait_prompt()
    feed('<C-y>')
    vim.wait(TYPE_WAIT_MS)
    t.eq(1, runs)
    t.eq('TelescopePrompt', vim.bo.filetype, 'still open')
    local state = require('telescope.actions.state')
    vim.wait(WAIT_MS, function()
      local e = state.get_selected_entry()
      return e and e.value.text == 'a1 done'
    end)
    t.eq('a1 done', state.get_selected_entry().value.text)
    close_picker()
  end)
  t.it('files(): find_files in the dir, git_files in a repo', function()
    local builtin = require('telescope.builtin')
    local calls = {}
    local orig_find, orig_git = builtin.find_files, builtin.git_files
    builtin.find_files = function(o)
      table.insert(calls, { 'find', o })
    end
    builtin.git_files = function(o)
      table.insert(calls, { 'git', o })
    end
    local dir = t.tmpdir('tele files')
    local ok, err = pcall(function()
      picker.files({ cwd = dir, git = true, hidden = true, title = 'T' })
      vim.fn.mkdir(dir .. '/.git', 'p')
      picker.files({ cwd = dir, git = true })
    end)
    builtin.find_files, builtin.git_files = orig_find, orig_git
    assert(ok, err)
    t.eq({ 'find', dir, true, 'T' }, { calls[1][1], calls[1][2].cwd, calls[1][2].hidden, calls[1][2].prompt_title })
    t.eq('git', calls[2][1])
  end)
end)

t.describe('files() with on_choice (<leader>di)', function()
  local dir = t.tmpdir('files choice #1')
  t.write(dir .. '/01.txt', { 'one' })
  t.write(dir .. '/_init.lua', { 'init' })
  t.it('telescope: Enter hands the absolute path back, nothing opens', function()
    local got
    local buf = vim.api.nvim_get_current_buf()
    picker.files({
      cwd = dir,
      on_choice = function(path)
        got = path
      end,
    })
    wait_prompt()
    type_for('01', '01.txt')
    feed('<CR>')
    vim.wait(WAIT_MS, function()
      return got ~= nil
    end)
    t.eq(dir .. '/01.txt', got)
    t.eq(buf, vim.api.nvim_get_current_buf(), 'not opened')
  end)
  t.it('fzf-lua: the entry without its icon, joined to cwd (B74)', function()
    local fzf = require('fzf-lua')
    local orig = fzf.files
    local seen
    fzf.files = function(opts)
      seen = opts
    end
    local got
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf_lua', function()
      picker.files({
        cwd = dir,
        on_choice = function(path)
          got = path
        end,
      })
    end)
    fzf.files = orig
    assert(ok, err)
    local nbsp = require('fzf-lua.utils').nbsp
    seen.actions.enter({ 'X' .. nbsp .. '_init.lua' }, { cwd = dir })
    t.eq(dir .. '/_init.lua', got)
  end)
  t.it('fzf: fzf#run in the dir, a popup when asked, the line joined to cwd', function()
    local orig = vim.fn['fzf#run']
    local spec
    vim.fn['fzf#run'] = function(s)
      spec = s
    end
    local got
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf', function()
      picker.files({
        cwd = dir,
        popup = true,
        on_choice = function(path)
          got = path
        end,
      })
    end)
    vim.fn['fzf#run'] = orig
    assert(ok, err)
    t.eq(dir, spec.dir)
    t.truthy(spec.window, 'popup')
    t.truthy(not vim.list_contains(spec.options, '--multi'), 'one file')
    spec.sinklist({ '01.txt' })
    t.eq(dir .. '/01.txt', got)
  end)
  t.it('vim.ui.select: the file listed, its path handed back', function()
    local orig = vim.ui.select
    vim.ui.select = function(items, _, cb)
      for _, it in ipairs(items) do
        if it.text == '01.txt' then
          cb(it)
        end
      end
    end
    local got
    local ok, err = pcall(function()
      require('nvconf.picker.select').files({
        cwd = dir,
        on_choice = function(path)
          got = path
        end,
      })
    end)
    vim.ui.select = orig
    assert(ok, err)
    t.eq(dir .. '/01.txt', got)
  end)
end)

t.describe('fzf-lua adapter', function()
  t.it('maps Enter and the action keys, hands back the chosen items', function()
    local fzf = require('fzf-lua')
    local orig = fzf.fzf_exec
    local seen
    fzf.fzf_exec = function(contents, opts)
      seen = { contents = contents, opts = opts }
    end
    local chosen, tabbed
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf_lua', function()
      picker.pick({ 'x a', 'x b' }, {
        title = 'Spec',
        on_choice = function(items)
          chosen = items
        end,
        actions = {
          {
            '<C-t>',
            function(items)
              tabbed = items
            end,
            desc = 'x',
          },
          { '<leader>T', error, mode = F.mode.N, desc = 'not for fzf' },
        },
      })
    end)
    fzf.fzf_exec = orig
    assert(ok, err)
    t.eq({ 'x a', 'x b' }, seen.contents)
    t.eq('Spec> ', seen.opts.prompt)
    t.eq({ 'ctrl-t', 'enter' }, vim.fn.sort(vim.tbl_keys(seen.opts.actions)))
    seen.opts.actions.enter({ 'x b' })
    seen.opts.actions['ctrl-t']({ 'x a', 'x b' })
    t.eq('x b', chosen[1].text)
    t.eq(2, #tabbed)
  end)
end)

t.describe('fzf adapter', function()
  t.it('runs fzf#run with --expect and splits the key line off', function()
    local orig = vim.fn['fzf#run']
    local spec
    vim.fn['fzf#run'] = function(s)
      spec = s
    end
    local chosen, acted
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf', function()
      picker.pick({ 'p', 'q' }, {
        title = 'Spec',
        multi = true,
        popup = true,
        on_choice = function(items)
          chosen = items
        end,
        actions = {
          {
            '<C-d>',
            function(items)
              acted = items
            end,
            desc = 'x',
          },
        },
      })
    end)
    vim.fn['fzf#run'] = orig
    assert(ok, err)
    t.eq({ '--prompt', 'Spec> ', '--multi', '--expect', 'ctrl-d' }, spec.options)
    t.truthy(spec.window, 'popup')
    spec.sinklist({ '', 'q' })
    spec.sinklist({ 'ctrl-d', 'p', 'q' })
    t.eq('q', chosen[1].text)
    t.eq(2, #acted)
  end)
  t.it("files() ends the prompt's dir with one slash (N69)", function()
    local orig = vim.fn['fzf#run']
    local prompts = {}
    local root = t.per_os('/', 'C:/')
    vim.fn['fzf#run'] = function(s)
      table.insert(prompts, s.options[4])
    end
    local dir = t.tmpdir('fzf_prompt')
    local shown = vim.fn.fnamemodify(dir, ':~') .. '/'
    local columns = vim.o.columns
    vim.o.columns = 300 -- a dir too long for the screen is no prompt
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf', function()
      for _, cwd in ipairs({ dir, dir .. '/', root }) do
        picker.files({ cwd = cwd, on_choice = function() end })
      end
    end)
    vim.fn['fzf#run'] = orig
    vim.o.columns = columns
    assert(ok, err)
    t.eq({ shown, shown, root }, prompts)
  end)
  t.it('files() runs fzf#wrap with the dir as is (no :FZF parsing of # or %), its sink a funcref', function()
    -- fzf#run captured on the Vimscript side (a Lua stub would not see the Vimscript call)
    vim.cmd([[
      function! fzf#run(dict) abort
        let g:spec_fzf_dict = a:dict
      endfunction
    ]])
    local dir = t.tmpdir('fzf #b/50%')
    t.write(dir .. '/a.txt', { 'from fzf' })
    local ok, err = pcall(with_setting, PICKER_SETTING, 'fzf', function()
      picker.files({ cwd = dir })
    end)
    -- the real fzf#run back
    vim.cmd('unlet g:loaded_fzf | runtime plugin/fzf.vim')
    assert(ok, err)
    t.eq(dir, vim.g.spec_fzf_dict.dir)
    t.eq(vim.v.t_func, vim.fn.eval("type(g:spec_fzf_dict['sink*'])"), 'a funcref (E718)')
    -- fzf's own output; the sink takes an absolute path in the OS's form only
    vim.fn.setreg('z', t.native(dir .. '/a.txt'))
    vim.cmd([[call g:spec_fzf_dict['sink*'](['', @z])]])
    t.eq('from fzf', vim.api.nvim_get_current_line())
    vim.g.spec_fzf_dict = nil
  end)
end)

t.describe('select adapter', function()
  t.it('lists through vim.ui.select when commands skip the picker', function()
    local orig = vim.ui.select
    local got
    vim.ui.select = function(items, opts, cb)
      t.eq('Spec:', opts.prompt)
      t.eq('b', opts.format_item(items[2]))
      cb(items[2])
    end
    local ok, err = pcall(with_setting, COMMANDS_SETTING, false, function()
      picker.pick({ 'a', 'b' }, {
        title = 'Spec',
        command = true,
        on_choice = function(items)
          got = items[1].text
        end,
      })
    end)
    vim.ui.select = orig
    assert(ok, err)
    t.eq('b', got)
  end)
end)

t.describe('telescope setup', function()
  t.it('sets the picker keys once and maps the builtin pickers', function()
    local m = require('telescope.config').values.mappings
    t.truthy(m.i['<C-s>'] and m.n['<C-s>'] and m.i['<C-b>'] and m.n['<C-b>'] and m.i['<Esc>'], 'prompt keys')
    t.eq(nil, m.n['<Esc>'])
    for _, lhs in ipairs({ '<leader>tg', '<leader>tb', '<leader>th', '<leader>td', '<leader>tr', '<leader>gs', '<leader>gb', '<leader>gt', '<leader>gc' }) do
      t.truthy(vim.fn.maparg(lhs, 'n') ~= '', lhs)
    end
    local e = registry.list({ key = '<C-s>', scope = 'ft:TelescopePrompt' })[1]
    t.truthy(e and e.file:match('plugins/setup/telescope%.lua$'), 'declared')
  end)
  t.it('<C-\\><C-n> reaches normal mode, where <C-s> works (B22)', function()
    picker.pick({ 'only' }, { title = 'Spec', on_choice = function() end })
    wait_prompt()
    vim.api.nvim_feedkeys(vim.keycode('<C-\\><C-n>'), 'xt', false)
    vim.wait(TYPE_WAIT_MS)
    t.eq('n', vim.api.nvim_get_mode().mode)
    t.eq('TelescopePrompt', vim.bo.filetype)
    close_picker()
  end)
end)

t.describe('document symbols', function()
  local symbols = require('nvconf.picker.symbols')
  t.it('flattens DocumentSymbol and SymbolInformation answers (B23)', function()
    local range = { start = { line = 2, character = 4 }, ['end'] = { line = 2, character = 9 } }
    local nested = symbols.flatten({ { name = 'M', kind = 2, range = range, selectionRange = range, children = { { name = 'f', kind = 12, range = range, selectionRange = range } } } })
    t.eq({ 'M', 'M.f' }, vim.tbl_map(function(s)
      return s.name
    end, nested))
    t.eq({ 3, 4, 'Function' }, { nested[2].line, nested[2].col, nested[2].kind })
    local flat = symbols.flatten({ { name = 'g', kind = 12, containerName = 'N', location = { uri = 'file:///x', range = range } } })
    t.eq({ 'N.g', 3 }, { flat[1].name, flat[1].line })
  end)
  if vim.fn.executable('lua-language-server') == 0 then
    t.skip('waits for the server of a file no window shows', 'lua-language-server not installed')
    return
  end
  t.it('waits for the server of a file no window shows, then lists its symbols (N15)', function()
    local file = vim.env.NVCONF_TESTS .. '/fixtures/sample.lua'
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_get_name(b) == file then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
    local orig = picker.pick
    local got
    picker.pick = function(items, opts)
      got = { items = items, opts = opts }
    end
    local ok, err = pcall(function()
      symbols.open(file)
      vim.wait(LSP_WAIT_MS, function()
        return got ~= nil
      end, 100)
    end)
    picker.pick = orig
    assert(ok, err)
    t.truthy(got, 'symbol list shown')
    t.truthy(#got.items > 0, 'symbols')
    t.eq('Document Symbols: sample.lua', got.opts.title)
    t.truthy(got.items[1].lnum and got.items[1].hl, 'location and kind highlight')
  end)
end)
