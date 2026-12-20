-- The search keys (nvconf.grep): the prompt's default text, the argument lists of each backend,
-- and every installed backend over a fixture repo per scope, with the old findings' repros.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local backends = require('nvconf.grep.backends')
local grep = require('nvconf.grep')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local GIT_ID = { '-c', 'user.name=t', '-c', 'user.email=t@t' }
local PROGRAMS = { ripgrep = 'rg', gitgrep = 'git', grep = 'grep' }

local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
end

---The files of the quickfix list, relative to root, sorted, each once.
local function found(root)
  local seen, out = {}, {}
  for _, it in ipairs(vim.fn.getqflist()) do
    local name = paths.normalize(vim.api.nvim_buf_get_name(it.bufnr)) --[[@as string]]
    local rel = name:sub(#root + 2)
    if not seen[rel] then
      seen[rel] = true
      table.insert(out, rel)
    end
  end
  table.sort(out)
  return out
end

local function reset()
  vim.cmd('silent! %bwipeout!')
  vim.fn.setqflist({}, 'r')
end

t.describe('grep: default text', function()
  t.it("a v selection ending on a multibyte character stays whole (B107)", function()
    reset()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'foo åäö', '  the line  ', 'two' })
    vim.api.nvim_win_set_cursor(0, { 1, 4 })
    local text
    vim.keymap.set('x', '<F30>', function()
      text = grep.default_text()
    end)
    feed('v$h<F30><Esc>')
    t.eq('åäö', text)
    vim.api.nvim_win_set_cursor(0, { 2, 3 })
    feed('V<F30><Esc>')
    t.eq('the line', text, 'V: the line, trimmed')
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    feed('vj<F30><Esc>')
    t.eq('the', text, 'two lines: the word under the cursor')
    vim.keymap.del('x', '<F30>')
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    t.eq('two', grep.default_text(), 'normal mode')
  end)
end)

t.describe('grep: backends', function()
  local target = { root = '/r', repo = false, extensions = { 'lua' } }
  t.it('ripgrep: scope flags, extensions, no dot files, wildignore', function()
    local argv, cwd = backends.ripgrep('Foo', { recursive = true }, target)
    t.eq('/r', cwd)
    t.truthy(vim.tbl_contains(argv, '--no-ignore'), 'no .gitignore outside a repo')
    t.truthy(vim.tbl_contains(argv, '--glob=*.lua'))
    t.truthy(vim.tbl_contains(argv, '--glob=!.*'))
    t.truthy(vim.tbl_contains(argv, '--glob=!**/node_modules/**'), 'wildignore')
    t.eq({ '-e', 'Foo', '/r' }, vim.list_slice(argv, #argv - 2))
  end)
  t.it('git grep: unquoted paths (N20), --no-index outside a repo', function()
    local argv = backends.gitgrep('x', { recursive = true }, target)
    t.eq({ 'git', '-c', 'core.quotePath=false' }, vim.list_slice(argv, 1, 3))
    t.truthy(vim.tbl_contains(argv, '--no-index'))
    local in_repo = backends.gitgrep('x', { recursive = true, everything = true }, { root = '/r', repo = true })
    t.truthy(vim.tbl_contains(in_repo, '--untracked') and not vim.tbl_contains(in_repo, '--no-index'))
    t.truthy(vim.tbl_contains(in_repo, '--no-recurse-submodules'), 'submodule.recurse (N21)')
  end)
  t.it('grep: a recursive search names no dir: it runs in the root (B110)', function()
    local argv, cwd = backends.grep('x', { recursive = true }, target)
    t.eq('/r', cwd)
    t.eq({ '-e', 'x' }, vim.list_slice(argv, #argv - 1))
    t.truthy(vim.tbl_contains(argv, '--include=*.lua'))
  end)
  t.it('parse: drive letters, relative paths joined to the root', function()
    t.eq({ 'C:/x/a.lua', 3, 7, 'foo:bar' }, { backends.parse('C:/x/a.lua:3:7:foo:bar', true, '/r') })
    t.eq({ '/r/sub/b.txt', 2, 1, 'hit' }, { backends.parse('sub/b.txt:2:hit', false, '/r') })
    t.eq(nil, (backends.parse('no location here', true, '/r')))
  end)
  t.it('the vimgrep command keeps a | in the pattern and escapes /', function()
    t.eq('vimgrep /a || b\\/c/g x', backends.vimgrep_command('a || b/c', { 'x' }))
  end)
  t.it('the prompt names the backend and the scope', function()
    t.eq('ripgrep cwd *.lua: ', grep.label('ripgrep', grep.SCOPES.cwd_ext, { root = '/r', repo = false, extensions = { 'lua' } }))
    t.eq('vimgrep git top-level +hidden: ', grep.label('vimgrep', grep.SCOPES.git_top, { root = '/r', repo = true }))
    t.eq('grep cwd code files +ignored: ', grep.label('grep', grep.SCOPES.git_all, { root = '/r', repo = false, extensions = { 'c' } }))
  end)
end)

-- the fixture repo: tracked, untracked, ignored, dot and wildignored files, a non-ASCII name
local repo = t.tmpdir('grep repo')
local FILES = {
  ['a.txt'] = true,
  ['ö.txt'] = true,
  ['sub/b.lua'] = true,
  ['.d.txt'] = true,
  ['.hid/c.txt'] = true,
  ['node_modules/x.txt'] = false,
  ['ignored.log'] = false,
  ['untracked.txt'] = false,
}
for name in pairs(FILES) do
  t.write(repo .. '/' .. name, { 'hit ' .. name })
end
t.write(repo .. '/.gitignore', { 'ignored.log' })
local function git(args)
  return platform.run(vim.list_extend(vim.list_extend({ 'git', '-C', repo }, GIT_ID), args))
end
git({ 'init', '-q' })
for name, tracked in pairs(FILES) do
  if tracked then
    git({ 'add', name })
  end
end
git({ 'add', '.gitignore' })

-- what each scope finds, per backend (vimgrep's ** does not enter a dot dir; ripgrep honours
-- .gitignore but not the index; grep knows nothing of git)
local ALL_PLAIN = { 'a.txt', 'ignored.log', 'sub/b.lua', 'untracked.txt', 'ö.txt' }
local EXPECTED = {
  cwd = { ALL_PLAIN },
  cwd_hidden = { { '.d.txt', '.hid/c.txt', 'a.txt', 'ignored.log', 'sub/b.lua', 'untracked.txt', 'ö.txt' }, vimgrep = { '.d.txt', 'a.txt', 'ignored.log', 'sub/b.lua', 'untracked.txt', 'ö.txt' } },
  cwd_top = { { '.d.txt', 'a.txt', 'ignored.log', 'untracked.txt', 'ö.txt' } },
  git = { { 'a.txt', 'sub/b.lua', 'ö.txt' }, ripgrep = { 'a.txt', 'sub/b.lua', 'untracked.txt', 'ö.txt' }, grep = ALL_PLAIN },
  git_hidden = { { '.d.txt', '.hid/c.txt', 'a.txt', 'sub/b.lua', 'ö.txt' }, ripgrep = { '.d.txt', '.hid/c.txt', 'a.txt', 'sub/b.lua', 'untracked.txt', 'ö.txt' }, grep = { '.d.txt', '.hid/c.txt', 'a.txt', 'ignored.log', 'sub/b.lua', 'untracked.txt', 'ö.txt' } },
  git_all = { { '.d.txt', '.hid/c.txt', 'a.txt', 'ignored.log', 'sub/b.lua', 'untracked.txt', 'ö.txt' } },
  git_top = { { '.d.txt', 'a.txt', 'ö.txt' }, ripgrep = { '.d.txt', 'a.txt', 'untracked.txt', 'ö.txt' }, grep = { '.d.txt', 'a.txt', 'ignored.log', 'untracked.txt', 'ö.txt' } },
}

for _, backend in ipairs({ 'vimgrep', 'ripgrep', 'gitgrep', 'grep' }) do
  t.describe('grep: ' .. backend .. ' over a repo', function()
    if PROGRAMS[backend] and not platform.executable(PROGRAMS[backend]) then
      t.skip('every scope', PROGRAMS[backend] .. ' not installed')
      return
    end
    for _, scope_name in ipairs({ 'cwd', 'cwd_hidden', 'cwd_top', 'git', 'git_hidden', 'git_all', 'git_top' }) do
      t.it(scope_name, function()
        reset()
        vim.cmd.cd(paths.ex(repo))
        local ok
        local seen = t.notifications(function()
          ok = grep.run('hit', grep.SCOPES[scope_name], backend)
        end)
        local want = EXPECTED[scope_name][backend] or EXPECTED[scope_name][1]
        t.eq(want, found(repo), vim.inspect(seen))
        t.truthy(ok)
      end)
    end
    t.it("cwd_ext: only the current file's extension", function()
      reset()
      vim.cmd.cd(paths.ex(repo .. '/sub'))
      vim.cmd.edit(paths.ex(repo .. '/sub/b.lua'))
      vim.cmd.cd(paths.ex(repo))
      grep.run('hit', grep.SCOPES.cwd_ext, backend)
      t.eq({ 'sub/b.lua' }, found(repo))
    end)
    t.it('no match: a warning, the list left alone', function()
      reset()
      vim.cmd.cd(paths.ex(repo))
      local seen = t.notifications(function()
        t.eq(false, grep.run('nothing_matches_this', grep.SCOPES.cwd, backend))
      end)
      t.truthy(seen[1] and seen[1][1]:find('No match'), vim.inspect(seen))
    end)
  end)
end

t.describe('grep: old findings', function()
  t.it("the git scope from a sub dir searches the whole repo and keeps the cwd without 'autochdir' (N19)", function()
    reset()
    -- with 'autochdir' on (the default) the cwd follows the first hit's file anyway
    local acd = vim.o.autochdir
    vim.o.autochdir = false
    vim.cmd.cd(paths.ex(repo .. '/sub'))
    grep.run('hit', grep.SCOPES.git, 'vimgrep')
    t.eq({ 'a.txt', 'sub/b.lua', 'ö.txt' }, found(repo))
    t.eq(paths.normalize(repo .. '/sub'), paths.normalize(vim.fn.getcwd()))
    t.eq(0, vim.fn.haslocaldir())
    vim.o.autochdir = acd
    vim.cmd.cd(paths.ex(repo))
  end)
  local locked = repo .. '/locked.txt'
  t.write(locked, { 'hit locked' })
  vim.fn.setfperm(locked, '---------')
  for _, backend in ipairs({ 'ripgrep', 'grep' }) do
    if platform.executable(PROGRAMS[backend]) and vim.fn.filereadable(locked) == 0 then
      t.it(backend .. ': an unreadable file keeps the other hits (B109)', function()
        reset()
        vim.cmd.cd(paths.ex(repo))
        local seen = t.notifications(function()
          t.truthy(grep.run('hit', grep.SCOPES.cwd_top, backend))
        end)
        t.eq({ '.d.txt', 'a.txt', 'ignored.log', 'untracked.txt', 'ö.txt' }, found(repo))
        t.truthy(seen[1] and seen[1][1]:find('could not read'), vim.inspect(seen))
      end)
    end
  end
  vim.fn.setfperm(locked, 'rw-r--r--')
  vim.fn.delete(locked)
  t.it('every backend finds files below a root named .something (B110)', function()
    local dot = t.tmpdir('.dotroot')
    t.write(dot .. '/c.txt', { 'hit' })
    t.write(dot .. '/sub/d.txt', { 'hit' })
    t.write(dot .. '/.e.txt', { 'hit' })
    for _, backend in ipairs({ 'vimgrep', 'ripgrep', 'gitgrep', 'grep' }) do
      if not PROGRAMS[backend] or platform.executable(PROGRAMS[backend]) then
        reset()
        vim.cmd.cd(paths.ex(dot))
        grep.run('hit', grep.SCOPES.cwd, backend)
        t.eq({ 'c.txt', 'sub/d.txt' }, found(paths.normalize(dot) --[[@as string]]), backend)
      end
    end
  end)
end)

t.describe('grep: the keys', function()
  t.it('prompt with the label and the word, then the search (the setting picks the backend)', function()
    reset()
    vim.cmd.cd(paths.ex(repo))
    settings.set('GrepBackend', 'vimgrep', { quiet = true })
    vim.cmd.edit(paths.ex(repo .. '/a.txt'))
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    local asked
    local orig = vim.ui.input
    vim.ui.input = function(opts, cb)
      asked = opts
      cb(opts.default)
    end
    feed('<M-g>')
    vim.ui.input = orig
    t.eq('vimgrep git: ', asked.prompt)
    t.eq('hit', asked.default)
    t.eq({ 'a.txt', 'sub/b.lua', 'ö.txt' }, found(repo))
  end)
  t.it('all eight keys exist in normal and visual mode, not in select mode (R20)', function()
    for _, lhs in ipairs({ '<M-f>', '<M-F>', '<M-C-f>', '<M-C-d>', '<M-g>', '<M-G>', '<M-C-g>', '<M-C-r>' }) do
      t.truthy(vim.fn.maparg(lhs, 'n') ~= '' and vim.fn.maparg(lhs, 'x') ~= '', lhs)
      t.eq('', vim.fn.maparg(lhs, 's'), lhs)
    end
  end)
end)
