-- The file-finding features (nvconf.features.files, file_list, git_files, make, go_tests) and
-- the scratch buffers they write to (nvconf.core.buffers). Pickers are stood in for: the
-- features' lists and actions are checked, the pickers themselves in picker_spec.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local buffers = require('nvconf.core.buffers')
local paths = require('nvconf.core.paths')
local picker = require('nvconf.picker')
local platform = require('nvconf.core.platform')

local JOB_WAIT_MS = 30000
local GIT_ID = { '-c', 'user.name=t', '-c', 'user.email=t@t' }

---Runs fn with picker.pick / picker.files recorded instead of shown; returns the calls.
local function recorded(fn)
  local calls = {}
  local pick, files = picker.pick, picker.files
  picker.pick = function(items, opts)
    table.insert(calls, { kind = 'pick', items = picker.items(items), opts = opts })
  end
  picker.files = function(opts)
    table.insert(calls, { kind = 'files', opts = opts })
  end
  local ok, err = pcall(fn)
  picker.pick, picker.files = pick, files
  if not ok then
    error(err, 0)
  end
  return calls
end

---@param dir string
---@param args string[]
local function git(dir, args)
  local res = platform.run(vim.list_extend({ 'git', '-C', dir }, vim.list_extend(vim.list_slice(GIT_ID), args)))
  assert(res.ok, table.concat(args, ' ') .. ': ' .. res.stderr)
  return res
end

local function close_tabs()
  vim.cmd('silent! tabonly!')
  vim.cmd('silent! only!')
  vim.cmd('enew!')
end

t.describe('scratch buffers (I53)', function()
  t.it('are nofile, wiped, unmodified: :qa would not stop on them (B18)', function()
    local buf = buffers.scratch('Spec Output: x', { 'a', 'b' })
    t.eq({ 'nofile', 'wipe', false, false, false }, { vim.bo[buf].buftype, vim.bo[buf].bufhidden, vim.bo[buf].swapfile, vim.bo[buf].modified, vim.bo[buf].modifiable })
    t.eq(buf, vim.api.nvim_get_current_buf())
    buffers.append(buf, { 'c' })
    t.eq({ 'a', 'b', 'c' }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    t.eq(false, vim.bo[buf].modified)
    close_tabs()
  end)
  t.it('reuse their name instead of failing with E95 (B76)', function()
    local a = buffers.scratch('Spec Output: y', { '1' })
    local b = buffers.scratch('Spec Output: y', { '2' })
    t.eq(a, b)
    t.eq({ '2' }, vim.api.nvim_buf_get_lines(b, 0, -1, false))
    t.eq(1, #vim.fn.win_findbuf(b), 'shown once')
    close_tabs()
  end)
end)

t.describe(':MakefileTargets', function()
  local make = require('nvconf.features.make')
  local dir = t.tmpdir('make proj')
  t.write(dir .. '/Makefile', {
    'build_all:',
    '\t@echo built',
    'hello-x:',
    '\t@echo hello; echo oops >&2',
    'CC:=gcc',
    'X ::= y',
    'foo.o: foo.c',
    '\t@echo o',
    '.PHONY: build_all',
    'build_all:',
  })
  vim.fn.mkdir(dir .. '/sub', 'p')

  t.it('lists rule targets with _ . - and skips assignments and .PHONY (B24)', function()
    t.eq({ 'build_all', 'hello-x', 'foo.o' }, make.targets(dir .. '/Makefile'))
  end)
  t.it('finds the Makefile of a parent dir', function()
    t.eq(paths.normalize(dir .. '/Makefile'), paths.normalize(make.find_makefile(dir .. '/sub')))
  end)
  if not platform.executable('make') then
    t.skip('runs a target', 'make not installed')
    return
  end
  t.it("runs a target in the Makefile's dir from a subdir, streams into one reused split (B18, B19, I13)", function()
    vim.cmd.cd(paths.ex(dir .. '/sub'))
    local calls = recorded(make.pick)
    t.eq('Makefile Targets', calls[1].opts.title)
    local seen = t.notifications(function(seen)
      for run = 1, 2 do
        calls[1].opts.on_choice({ { text = 'hello-x' } })
        local buf = buffers.find('Make Output: hello-x')
        t.truthy(buf, 'output buffer')
        vim.wait(JOB_WAIT_MS, function()
          return #seen == run
        end, 50)
        local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        table.sort(lines)
        t.eq({ 'hello', 'oops' }, lines, 'stdout and stderr, once')
        t.eq(false, vim.bo[buf].modified)
      end
    end)
    t.eq('make hello-x: done', seen[2][1])
    vim.cmd.cd('-')
    close_tabs()
  end)
end)

t.describe(':GoLangTestFiles', function()
  local go = require('nvconf.features.go_tests')
  local repo = t.tmpdir('go repo')
  t.write(repo .. '/go.mod', { 'module ex', '', 'go 1.21' })
  t.write(repo .. '/add.go', { 'package ex', '', 'func Add(a, b int) int { return a + b }' })
  t.write(repo .. '/add_test.go', { 'package ex', '', 'import "testing"', '', 'func TestAdd(t *testing.T) {', '\tif Add(1, 2) != 3 {', '\t\tt.Fatal("x")', '\t}', '}', '', 'func TestAdd2(t *testing.T) {}' })
  t.write(repo .. '/z/b_test.go', { 'package z', '', 'import "testing"', '', 'func TestB(t *testing.T) {}' })

  t.it('runs only the test functions of the file, in its package (B20)', function()
    t.eq({ 'go', 'test', '-v', '-run', '^(TestAdd|TestAdd2)$', '.' }, go.test_command(repo .. '/add_test.go'))
  end)
  t.it('has <C-e> as its only extra key (R18: <leader>T gone)', function()
    local keys = vim.tbl_map(function(e)
      return e.key
    end, require('nvconf.core.registry').list({ set = 'picker: go test files' }))
    t.eq({ '<C-e>' }, keys)
  end)
  t.it('warns outside a git repo (B21)', function()
    vim.cmd.cd(paths.ex(repo))
    local seen = t.notifications(function()
      t.eq(0, #recorded(go.pick))
    end)
    t.truthy(seen[1] and seen[1][1]:match('Not in a git repository'), 'warned')
    vim.cmd.cd('-')
  end)
  t.it("lists the repo's test files, the current file's own first", function()
    git(repo, { 'init', '-q' })
    vim.cmd('edit ' .. paths.ex(repo .. '/z/b.go'))
    local files = go.test_files(repo, paths.join(repo, 'add_test.go'))
    t.eq({ paths.join(repo, 'add_test.go'), paths.join(repo, 'z/b_test.go') }, files)
    vim.cmd('edit ' .. paths.ex(repo .. '/add.go'))
    local calls = recorded(go.pick)
    t.truthy(calls[1].items[1].text:match('add_test%.go %(Current%)$'), calls[1].items[1].text)
    vim.cmd('edit ' .. paths.ex(repo .. '/add_test.go'))
    calls = recorded(go.pick)
    t.truthy(calls[1].items[1].text:match('add_test%.go %(Current%)$'), 'a test file is its own (N18)')
    vim.cmd('edit ' .. paths.ex(repo .. '/go.mod'))
    calls = recorded(go.pick)
    t.eq(0, #vim.tbl_filter(function(it)
      return it.text:match('Current') ~= nil
    end, calls[1].items), 'no test file of its own: none marked')
    close_tabs()
  end)
  if not platform.executable('go') then
    t.skip('runs a test file', 'go not installed')
    return
  end
  t.it('runs a test file that uses its package and marks it passed', function()
    local done
    local orig = print
    print = function() end -- the test output
    go.run(paths.join(repo, 'add_test.go'), function(passed)
      done = passed
    end)
    vim.wait(JOB_WAIT_MS * 2, function()
      return done ~= nil
    end, 100)
    print = orig
    t.eq(true, done)
  end)
end)

t.describe('files.json list', function()
  local list = require('nvconf.features.file_list')
  local dir = t.tmpdir('files json')
  t.write(dir .. '/a b.txt', { 'a' })
  t.write(dir .. '/#c.txt', { 'c' })
  vim.env.NVCONF_SPEC_DIR = dir
  paths.reset()
  local json = dir .. '/files.json'
  t.write(json, {
    vim.json.encode({
      files = {
        { path = '{NVCONF_SPEC_DIR}/a b.txt' },
        { path = '{NVCONF_SPEC_DIR}\\#c.txt' },
        '{NVCONF_SPEC_DIR}/A B.txt',
        { path = '# a comment' },
        { path = '{NVCONF_SPEC_DIR}/gone.txt' },
        { path = '{NVCONF_UNSET_X}/x.txt' },
      },
    }),
  })

  t.it('resolves {name} entries, skips comments and repeats, counts missing and unset (I54)', function()
    local files, missing, unresolved = list.load(false, json)
    t.eq({ '{NVCONF_SPEC_DIR}/a b.txt', '{NVCONF_SPEC_DIR}/#c.txt' }, vim.tbl_map(function(f)
      return f.text
    end, files))
    t.eq(paths.join(dir, '#c.txt'), files[2].path)
    t.eq({ 1, 1 }, { missing, unresolved })
    t.eq(3, #list.load(true, json), 'missing ones with include_missing')
  end)
  t.it('reads a top-level array too', function()
    local arr = dir .. '/arr.json'
    t.write(arr, { vim.json.encode({ '{NVCONF_SPEC_DIR}/a b.txt' }) })
    t.eq(1, #list.load(false, arr))
  end)
  t.it('opens on <leader>q / <leader>Q, <leader>w left to the <leader>w* maps (R17, B83)', function()
    for _, lhs in ipairs({ '<leader>q', '<leader>Q' }) do
      t.truthy(vim.fn.maparg(lhs, 'n', false, true).desc:match('files%.json'), lhs)
    end
    local w = vim.fn.maparg('<leader>w', 'n', false, true)
    t.truthy(not (w.desc or ''):match('files%.json'), '<leader>w is not the list')
  end)
end)

t.describe('git recent and changed files', function()
  local gf = require('nvconf.features.git_files')
  local repo = t.tmpdir('git files')
  git(repo, { 'init', '-q' })
  t.write(repo .. '/with space.txt', { 'a' })
  t.write(repo .. '/ö.txt', { 'b' })
  t.write(repo .. '/old.txt', { 'c' })
  git(repo, { 'add', '.' })
  -- an earlier commit in UTC, a later one at +01:00 whose clock time reads earlier (N16)
  vim.env.GIT_AUTHOR_DATE = '2026-12-20T10:00:00+00:00'
  git(repo, { 'commit', '-qm', 'one' })
  vim.env.GIT_AUTHOR_DATE = '2026-12-20T10:30:00+01:00'
  t.write(repo .. '/later.txt', { 'd' })
  git(repo, { 'add', '.' })
  git(repo, { 'commit', '-qm', 'two' })
  vim.env.GIT_AUTHOR_DATE = '2026-12-20T09:45:00+00:00'
  git(repo, { 'mv', 'old.txt', 'new ä.txt' })
  git(repo, { 'commit', '-qm', 'three' })
  vim.env.GIT_AUTHOR_DATE = nil
  t.write(repo .. '/with space.txt', { 'a', 'changed' })
  t.write(repo .. '/new ü.txt', { 'u' })

  t.it('parses NUL-separated log and status output', function()
    local log = gf.parse_log('@@@5 d1\nR100\0a\0b\0\0@@@4 d0\nM\0x y\0A\0z\0')
    t.eq({ 'b', 'x y', 'z' }, vim.tbl_map(function(e)
      return e.file
    end, log))
    t.eq({ 5, 4, 4 }, vim.tbl_map(function(e)
      return e.time
    end, log))
    t.eq({ { file = 'new', status = 'R ' }, { file = 'u v', status = '??' } }, gf.parse_status('R  new\0old\0?? u v\0'))
    t.eq('renamed', gf.status_word('RM'))
  end)
  t.it('lists recent files with spaces, non-ASCII and renamed names, newest first by time (B77, N16)', function()
    local files = gf.recent(repo)
    -- a string sort of the dates put later.txt (10:30+01:00, i.e. 09:30 UTC) first
    t.eq({ 'with space.txt', 'ö.txt', 'new ä.txt', 'later.txt' }, vim.tbl_map(function(f)
      return f.file
    end, files))
    t.eq('2026-12-20 10:00:00', files[1].date)
  end)
  t.it('lists changed files unquoted, untracked included (B77)', function()
    local files = gf.changed(repo)
    local by = {}
    for _, f in ipairs(files) do
      by[f.file] = f.status
    end
    t.eq({ ' M', '??' }, { by['with space.txt'], by['new ü.txt'] })
  end)
  t.it('<M-C-s> lists them and <C-d> diffs against HEAD in one tab, twice without E95 (B76)', function()
    vim.cmd.cd(paths.ex(repo))
    local calls = recorded(gf.pick_changed)
    vim.cmd.cd('-')
    local item
    for _, it in ipairs(calls[1].items) do
      if it.value.file == 'with space.txt' then
        item = it
      end
    end
    t.truthy(item and item.text:match('^%d+: with space%.txt   |%s+M %(modified%)$'), item and item.text)
    local diff = calls[1].opts.actions[2]
    t.eq('<C-d>', diff[1])
    local tabs = vim.fn.tabpagenr('$')
    diff[2]({ item })
    t.eq(tabs + 1, vim.fn.tabpagenr('$'))
    -- git_tab's version buffer: <root>/HEAD:<file>
    local head = buffers.find(repo .. '/HEAD:with space.txt')
    t.eq('HEAD:with space.txt', require('nvconf.features.git_tab').title(head))
    t.eq({ 'a' }, vim.api.nvim_buf_get_lines(head, 0, -1, false))
    t.eq('nofile', vim.bo[head].buftype)
    t.eq(2, #vim.tbl_filter(function(w)
      return vim.wo[w].diff
    end, vim.api.nvim_tabpage_list_wins(0)))
    vim.cmd.tabfirst()
    diff[2]({ item })
    t.eq(tabs + 1, vim.fn.tabpagenr('$'), 'back to its tab, no new one')
    t.eq(head, vim.api.nvim_get_current_buf())
    close_tabs()
  end)
end)

t.describe('finding files', function()
  local files = require('nvconf.features.files')
  t.it('<M-A> lists the cwd with every picker (B89), <M-a> the repo root', function()
    local repo = t.tmpdir('find repo')
    vim.fn.mkdir(repo .. '/.git', 'p')
    vim.fn.mkdir(repo .. '/a/b', 'p')
    vim.cmd.cd(paths.ex(repo .. '/a/b'))
    local calls = recorded(function()
      files.cwd_files()
      files.project_files()
    end)
    vim.cmd.cd('-')
    t.eq(paths.normalize(repo .. '/a/b'), calls[1].opts.cwd)
    t.eq({ paths.normalize(repo), true }, { calls[2].opts.cwd, calls[2].opts.git })
  end)
  t.it('<leader>a / s / A / f search under the roots; an unset root is the home dir', function()
    local saved = vim.env.code_root_dir
    vim.env.code_root_dir = nil
    paths.reset()
    local calls = recorded(function()
      files.files_under('code_root_dir', 'dev')
      files.files_under('my_notes_path', nil, true)
    end)
    vim.env.code_root_dir = saved
    paths.reset()
    t.eq(paths.roots().home .. '/dev', calls[1].opts.cwd)
    t.eq('Search in ' .. paths.roots().home .. '/dev', calls[1].opts.title)
    t.eq(true, calls[2].opts.hidden)
  end)
  t.it('<M-s> lists the tabs, the current one marked, and goes to the chosen one', function()
    close_tabs()
    vim.cmd('tabnew')
    local lines = files.tab_lines()
    t.eq({ '  1: ([No Name])', '* 2: ([No Name])' }, lines)
    local calls = recorded(files.tabs)
    calls[1].opts.on_choice({ { text = lines[1] } })
    t.eq(1, vim.fn.tabpagenr())
    close_tabs()
  end)
end)
