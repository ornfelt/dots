local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local manager = require('nvconf.plugins.manager')
local registry = require('nvconf.core.registry')

local FIXTURES = vim.env.NVCONF_TEST_ROOT .. '/fixtures'
-- a plugin moved to a fork in the config (and the lock file) while this PC's clone kept upstream
local UPSTREAM_SRC = 'https://example.test/upstream/cmp-path'
local FORK_SRC = 'https://example.test/fork/cmp-path'
local KEPT_SRC = 'https://example.test/someone/kept.nvim'
local REMOTE = 'origin'

---@return table<string, nvconf.PluginState>
local function state()
  local st = {}
  for _, s in ipairs(manager.list()) do
    st[s.name] = s
  end
  return st
end

---@param keys string
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
end

t.describe('plugins at startup', function()
  t.it('loads the eager plugins and their dependencies, not the lazy ones', function()
    local st = state()
    for _, name in ipairs({ 'treesj', 'undotree', 'treewalker.nvim' }) do
      t.truthy(st[name].lazy and not st[name].loaded, name .. ' lazy, not loaded')
    end
    t.eq(nil, package.loaded.treesj)
    t.truthy(st['nvim-treesitter'].loaded, 'nvim-treesitter: treesj is lazy, textobjects not')
    -- only lazy plugins need it since the AI plugins are lazy (telescope, undotree, ChatGPT.nvim);
    -- its own spec is lazy too, loaded by its test commands
    t.truthy(st['plenary.nvim'].lazy and not st['plenary.nvim'].loaded, 'plenary: lazy, not loaded')
    t.eq(2, vim.fn.exists(':PlenaryBustedFile'), 'its stub command')
    t.eq(nil, package.loaded.telescope, 'telescope not loaded at startup')
    t.truthy(st['screenkey.nvim'].optional and not st['screenkey.nvim'].loaded, 'screenkey optional')
  end)
  t.it("keeps a lazy plugin's commands there before it loads (stubs)", function()
    for _, cmd in ipairs({ 'TSJToggle', 'TSJSplit', 'TSJJoin', 'Treewalker', 'Screenkey', 'SmearCursorToggle' }) do
      t.eq(2, vim.fn.exists(':' .. cmd), cmd)
    end
  end)
  t.it('ran the setups after the colorscheme: plugin highlights stay', function()
    t.eq('gruvbox', vim.g.colors_name)
    local st = state()
    for _, name in ipairs({ 'Comment.nvim', 'trouble.nvim', 'oil.nvim', 'nvim-colorizer.lua' }) do
      t.truthy(st[name].set_up, name .. ' set up')
    end
  end)
  t.it('loads gitgraph and actions-preview on their first key, highlights kept', function()
    local st = state()
    for _, name in ipairs({ 'gitgraph.nvim', 'actions-preview.nvim' }) do
      t.eq(false, st[name].set_up, name .. ' not set up at startup')
    end
    t.truthy(vim.fn.maparg('<leader>gl', 'n') ~= '', '<leader>gl mapped')
    t.truthy(vim.fn.maparg('<leader>ca', 'x') ~= '', '<leader>ca mapped in visual mode')
    require('nvconf.plugins.manager').load('gitgraph.nvim')
    t.truthy(state()['gitgraph.nvim'].set_up, 'gitgraph set up when loaded')
    t.truthy(next(vim.api.nvim_get_hl(0, { name = 'GitGraphHash' })), 'GitGraphHash defined')
  end)
  t.it('stops the builtin plugins by their real guards (B15)', function()
    t.eq(0, vim.fn.exists(':TOhtml'), ':TOhtml')
    t.eq(0, vim.fn.exists(':Tutor'), ':Tutor')
    t.eq(0, vim.fn.exists(':Explore'), ':Explore (netrw)')
  end)
  t.it('keeps the optional plugins out of vim.pack until used (I57)', function()
    t.eq(2, vim.fn.exists(':Screenkey'), 'the stub command')
    t.eq(2, vim.fn.exists(':SmearCursorToggle'), 'the stub command')
    for _, name in ipairs({ 'screenkey.nvim', 'smear-cursor.nvim', 'gen.nvim', 'vim-emoji' }) do
      t.truthy(not pcall(vim.pack.get, { name }, { info = false }), name .. ' not managed')
    end
  end)
  t.it('puts no ~/.vim or ~/.fzf on the runtimepath (R3)', function()
    for _, p in ipairs(vim.api.nvim_list_runtime_paths()) do
      t.truthy(not p:match('/%.vim$') and not p:match('/%.fzf$'), p)
    end
  end)
  t.it('registers the plugin maps with their desc and category', function()
    local want = { ['<C-k>'] = 'Comment', ['<leader>tsm'] = 'Treesj', ['<leader>twj'] = 'Treewalker', ['<leader>u'] = 'Undotree' }
    for key, cat in pairs(want) do
      local found
      for _, e in ipairs(registry.list({ kind = 'map' })) do
        if e.key == key and e.category == cat then
          found = e
        end
      end
      t.truthy(found and found.desc, key .. ' in ' .. cat)
    end
    local oil = vim.tbl_filter(function(e)
      return e.scope == 'ft:oil'
    end, registry.list({ kind = 'map' }))
    t.eq(3, #oil, "oil's declared keys")
  end)
  t.it('keeps the stub commands out of the export', function()
    local text = table.concat(registry.export_lines(), '\n')
    t.truthy(not text:find('cmd Treewalker ', 1, true), 'no stub in the export')
    t.eq('', vim.fn.maparg('<Space>twj', 's'), 'treewalker moves not in select mode (R20)')
    t.truthy(vim.fn.maparg('<Space>twj', 'x') ~= '')
    t.truthy(text:find('cmd SmearCursorInfo ', 1, true), 'SmearCursorInfo exported')
  end)
end)

t.describe('lazy.nvim adapter', function()
  t.it('writes a version range in the form lazy.nvim knows (N68)', function()
    local spec = require('nvconf.plugins.manager.lazy').spec
    local function version(v)
      local s = spec({ name = 'x', src = 'https://example.test/x', version = v })
      return s.version or s.branch
    end
    t.eq('1.0.0 - 2.0.0', version(vim.version.range('1')))
    t.eq('>=1.2.0', version(vim.version.range('>=1.2.0')))
    t.eq('main', version('main'))
    t.eq(nil, version(nil))
  end)
end)

t.describe('vim.pack adapter', function()
  t.it("points a clone at the config's src before an update, a lock file from another PC naming it already", function()
    local git = require('nvconf.core.git')
    local pack = require('nvconf.plugins.manager.pack')
    local root = t.tmpdir('pack origins')
    ---@return vim.pack.PlugData
    local function plug(name, src, fetches_from)
      local path = vim.fs.joinpath(root, name)
      vim.fn.mkdir(path, 'p')
      if fetches_from then
        assert(git.run(path, { 'init', '-q' }).ok)
        assert(git.run(path, { 'remote', 'add', REMOTE, fetches_from }).ok)
      end
      return { spec = { name = name, src = src }, path = path, active = true, rev = '' }
    end
    local function origin(p)
      return git.run(p.path, { 'remote', 'get-url', REMOTE }).lines[1]
    end
    local forked = plug('cmp-path', FORK_SRC, UPSTREAM_SRC)
    local kept = plug('kept.nvim', KEPT_SRC, KEPT_SRC)
    local no_git = plug('no-git', FORK_SRC, nil)

    t.eq({ { name = 'cmp-path', from = UPSTREAM_SRC, to = FORK_SRC } }, pack.sync_origins({ forked, kept, no_git }))
    t.eq(FORK_SRC, origin(forked))
    t.eq(KEPT_SRC, origin(kept))
    t.eq({}, pack.sync_origins({ forked, kept, no_git }))
  end)
end)

t.describe('lazy triggers', function()
  t.it('a lazy map loads its plugin and its setup on the first press', function()
    vim.cmd.edit(FIXTURES .. '/sample.lua')
    vim.api.nvim_win_set_cursor(0, { 5, 7 })
    press('<leader>tsm')
    t.truthy(package.loaded.treesj, 'treesj loaded')
    local st = state()
    t.truthy(st.treesj.loaded and st.treesj.set_up, 'treesj set up')
  end)
  t.it('a stub command loads its plugin and runs the real command', function()
    vim.cmd.edit({ FIXTURES .. '/sample.lua', bang = true })
    vim.treesitter.get_parser(0, 'lua'):parse(true)
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd('Treewalker Down')
    t.truthy(state()['treewalker.nvim'].loaded, 'treewalker loaded')
    t.eq(5, vim.api.nvim_win_get_cursor(0)[1], 'moved to the next top-level node')
    local def = vim.api.nvim_get_commands({}).Treewalker
    t.truthy(def and not (def.definition or ''):find('Loads ', 1, true), 'the stub is gone')
  end)
  t.it('undotree loads on <leader>u and opens its window', function()
    local wins = #vim.api.nvim_tabpage_list_wins(0)
    press('<leader>u')
    t.truthy(state().undotree.set_up, 'undotree set up')
    t.truthy(#vim.api.nvim_tabpage_list_wins(0) > wins, 'a window opened')
  end)
end)

t.describe('manager with a fake adapter', function()
  local loaded, built = {}, {}
  local fake
  fake = {
    setup = function(list, on_build)
      fake.list, fake.on_build = list, on_build
    end,
    load = function(p)
      table.insert(loaded, p.name)
      if p.name == 'zz-pat' then
        vim.g.zz_pat_loads = (vim.g.zz_pat_loads or 0) + 1
        if vim.g.zz_pat_fail then
          error('zz-pat failed to load')
        end
        vim.api.nvim_create_user_command('ZzPatRun', function(a)
          vim.g.zz_pat_args = a.args
        end, { nargs = '*' })
      end
      if p.name == 'zz-cmd' then
        vim.api.nvim_create_user_command('ZzFakeCmd', function(a)
          vim.g.zz_fake_args = a.args
        end, { nargs = '*' })
      end
    end,
  }
  local GH = 'https://example.invalid/'
  manager.setup({
    list = {
      { src = GH .. 'zz-eager', deps = { GH .. 'zz-dep' }, build = function()
        table.insert(built, 'zz-eager')
      end },
      { src = GH .. 'zz-lazy', lazy = true, deps = { GH .. 'zz-dep', GH .. 'zz-lazydep' } },
      { src = GH .. 'zz-gated', when = function()
        return false
      end },
      { src = GH .. 'zz-cmd', optional = true, cmd = { 'ZzFakeCmd' } },
      -- a cmd plugin an eager one depends on (telescope under ChatGPT.nvim)
      { src = GH .. 'zz-picker', cmd = { 'ZzFakePicker' } },
      { src = GH .. 'zz-ai', deps = { GH .. 'zz-picker' } },
      -- a plugin loaded by any of its commands (the AI plugins)
      { src = GH .. 'zz-pat', cmd_pattern = { 'ZzPat*' } },
    },
  }, fake)
  local st = state()

  t.it('orders dependencies first and skips gated specs', function()
    local names = vim.tbl_map(function(p)
      return p.name
    end, fake.list)
    t.eq({ 'zz-dep', 'zz-eager', 'zz-lazydep', 'zz-lazy', 'zz-picker', 'zz-ai', 'zz-pat' }, names, 'install order, optional left out')
    t.truthy(manager.known('zz-gated') and not st['zz-gated'], 'gated: known, not listed')
  end)
  t.it("loads an eager plugin's dependencies at startup, a lazy-only dependency later", function()
    t.truthy(st['zz-dep'].loaded and not st['zz-dep'].lazy, 'zz-dep eager')
    t.truthy(st['zz-lazydep'].lazy and not st['zz-lazydep'].loaded, 'zz-lazydep lazy')
    manager.load('zz-lazy')
    t.eq({ 'zz-lazydep', 'zz-lazy' }, loaded)
  end)
  t.it('a cmd plugin an eager plugin needs loads at startup, without stub commands', function()
    t.truthy(st['zz-picker'].loaded and not st['zz-picker'].lazy, 'zz-picker eager')
    t.eq(0, vim.fn.exists(':ZzFakePicker'), 'no stub')
  end)
  t.it('an optional stub command loads, then runs the command with its args', function()
    loaded = {}
    vim.cmd('ZzFakeCmd one two')
    t.eq({ 'zz-cmd' }, loaded)
    t.eq('one two', vim.g.zz_fake_args)
  end)
  t.it('available(): load() can take it (in the list, optional ones too), not gated off', function()
    t.eq({ true, true, false, false }, { manager.available('zz-pat'), manager.available('zz-cmd'), manager.available('zz-gated'), manager.available('nope') })
  end)
  t.it('a cmd_pattern plugin is lazy and loads on any matching command, which then runs', function()
    t.truthy(st['zz-pat'].lazy and not st['zz-pat'].loaded, 'lazy, not loaded')
    vim.g.zz_pat_fail = true
    t.truthy(not pcall(vim.cmd, 'ZzPatRun a'), 'a failed load fails the command')
    vim.g.zz_pat_fail = false
    vim.cmd('ZzPatRun a b')
    t.eq('a b', vim.g.zz_pat_args, 'the trigger outlived the failed load')
    t.eq(2, vim.g.zz_pat_loads)
    t.eq(0, #vim.api.nvim_get_autocmds({ group = 'nvconf.plugins.cmd_pattern', pattern = 'ZzPat*' }), 'gone once loaded')
  end)
  t.it('runs a build step with the plugin put on the runtimepath', function()
    local put = false
    fake.on_build('zz-eager', function()
      put = true
    end)
    fake.on_build('zz-dep', function()
      error('a plugin without a build step is not touched')
    end)
    t.truthy(put, 'put on the runtimepath')
    t.eq({ 'zz-eager' }, built)
  end)
end)

t.describe('Comment keys (same results as the old config)', function()
  local CASES = {
    { { 'local a = 1', 'local b = 2' }, 'gcAx<Esc>', { 'local a = 1 --x', 'local b = 2' } },
    { { 'local a = 1', 'local b = 2' }, 'gcox<Esc>', { 'local a = 1', '--x', 'local b = 2' } },
    { { 'local a = 1', 'local b = 2' }, 'gcOx<Esc>', { '--x', 'local a = 1', 'local b = 2' } },
    { { 'local a = 1', 'local b = 2' }, '<C-k>', { '--local a = 1', 'local b = 2' } },
    { { 'local a = 1', 'local b = 2', 'local c = 3' }, '2<C-k>', { '--local a = 1', '--local b = 2', 'local c = 3' } },
    { { 'local a = 1', 'local b = 2', 'local c = 3' }, 'Vj<C-k>', { '--local a = 1', '--local b = 2', 'local c = 3' } },
    { { 'local a = 1', 'local b = 2' }, 'gb', { '--[[local a = 1]]', 'local b = 2' } },
  }
  vim.cmd.enew({ bang = true })
  vim.bo.filetype = 'lua'
  for _, case in ipairs(CASES) do
    local lines, keys, want = case[1], case[2], case[3]
    t.it(keys, function()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
      vim.api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
      vim.cmd.stopinsert()
      t.eq(want, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    end)
  end
end)
