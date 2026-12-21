-- nvconf.features.compile and sql_exec: <M-x>'s commands per filetype logged by a stand-in 'shell'
-- (nothing is built or run), grip and the SQL runners as stand-ins (tests/fixtures/fakebin, Unix
-- only), the build script priority, the quoting (B68) and the SQL output split (B67, N38).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')
local compile = require('nvconf.features.compile')
local sql = require('nvconf.features.sql_exec')

local FAKEBIN = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'fakebin')
local UNIX = vim.fn.has('win32') == 0
local WAIT_MS = 5000

t.describe('compile.expand', function()
  t.it('fills {%...} in, quoting only a name that needs it, text after a placeholder in the same word', function()
    local dir = t.tmpdir('exp')
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/plain.c'))
    vim.cmd('cd ' .. vim.fn.fnameescape(dir))
    t.eq('gcc plain.c -o plain', compile.expand('gcc {%} -o {%<}'))
    t.eq('run ' .. dir .. '/plain.exe', compile.expand('run {%:p:r}.exe'))
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/my prog #2.c'))
    t.eq([[gcc 'my prog \#2.c' -o 'my prog \#2']], compile.expand('gcc {%} -o {%<}'))
    t.eq([['my prog \#2.exe']], compile.expand('{%:r}.exe'))
    vim.cmd('cd -')
  end)
end)

t.describe('the keys', function()
  t.it('<M-x> in normal and visual mode, not select mode (R20); <M-S-X> in normal mode', function()
    t.eq({ true, true, false }, { vim.fn.maparg('<M-x>', 'n') ~= '', vim.fn.maparg('<M-x>', 'x') ~= '', vim.fn.maparg('<M-x>', 's') ~= '' })
    t.truthy(vim.fn.maparg('<M-S-X>', 'n') ~= '')
  end)
  t.it('a filetype without a runner says so', function()
    vim.cmd('enew!')
    vim.cmd('silent! file ' .. vim.fn.fnameescape(t.tmpdir('none') .. '/x.unknown'))
    vim.bo.filetype = 'nolang'
    vim.cmd('messages clear')
    t.feed('<M-x>')
    t.truthy(vim.fn.execute('messages'):find('Compilation of nolang extensions not configured..', 1, true))
  end)
  if UNIX then
    t.it('<M-S-X> makes the file executable', function()
      local f = vim.fs.joinpath(t.tmpdir('chmod'), 'run.sh')
      t.write(f, { 'echo hi' })
      vim.cmd('edit! ' .. vim.fn.fnameescape(f))
      t.feed('<M-S-X>')
      t.eq(1, vim.fn.executable(f))
    end)
  end
end)

if not UNIX then
  t.skip('<M-x> per filetype', "the stand-in 'shell' is a bash script")
  return
end

---Opens dir/name (written, its filetype detected) with the stand-in 'shell' and the fake programs
---on PATH, runs <M-x>, and returns the commands the shell got.
---@param dir string
---@param name string
---@param opts? { fail?: string, cwd?: string, lines?: string[] }
---@return string[]
local function compiled(dir, name, opts)
  opts = opts or {}
  local log = vim.fs.joinpath(dir, 'shell.log')
  vim.fn.delete(log)
  local f = vim.fs.joinpath(dir, name)
  t.write(f, opts.lines or { '' })
  local shell, flag = vim.o.shell, vim.o.shellcmdflag
  vim.o.shell, vim.o.shellcmdflag = vim.fs.joinpath(FAKEBIN, 'logshell'), '-c'
  t.with_env({ FAKE_LOG = log, FAKE_FAIL = opts.fail or false, PATH = FAKEBIN .. ':' .. vim.env.PATH }, function()
    vim.cmd('cd ' .. vim.fn.fnameescape(opts.cwd or dir))
    vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
    t.feed('<M-x>')
    vim.cmd('cd -')
  end)
  vim.o.shell, vim.o.shellcmdflag = shell, flag
  return t.read(log)
end

t.describe('<M-x> per filetype', function()
  t.it('C: the libraries after the source (B66), then the binary by its full path', function()
    local d = t.tmpdir('c')
    t.eq({ 'gcc -Wall hull.c -o hull -lm -lcurl', 'time ' .. d .. '/hull' }, compiled(d, 'hull.c'))
  end)
  t.it('a failed build does not run the old binary (B66)', function()
    local d = t.tmpdir('cfail')
    t.eq({ 'gcc -Wall hull.c -o hull -lm -lcurl' }, compiled(d, 'hull.c', { fail = 'gcc' }))
  end)
  t.it('C++, Java, shell, Python, PHP, JS, Lua, Rust, C#: the old commands', function()
    local d = t.tmpdir('many')
    t.eq({ 'g++ -O2 -Wall v.cpp -o v -std=c++17 -lcurl -lcpprest -lcrypto -lssl -lpthread', 'time ' .. d .. '/v' }, compiled(d, 'v.cpp'))
    t.eq({ 'time java Mast.java' }, compiled(d, 'Mast.java'))
    t.eq({ 'time bash s.sh' }, compiled(d, 's.sh'))
    t.eq({ 'time python p.py' }, compiled(d, 'p.py'))
    t.eq({ 'time php l.php' }, compiled(d, 'l.php', { lines = { '<?php' } }))
    t.eq({ 'time node c.js' }, compiled(d, 'c.js'))
    t.eq({ 'time node c.jsx' }, compiled(d, 'c.jsx'))
    t.eq({ 'time lua m.lua' }, compiled(d, 'm.lua'))
    t.eq({ 'cargo build && cargo run' }, compiled(d, 'main.rs'))
    t.eq({ 'dotnet build && dotnet run' }, compiled(d, 'Program.cs'))
  end)
  t.it("html: the file in the system's default browser, no shell command (R32)", function()
    local d = t.tmpdir('html')
    local orig, opened = vim.ui.open, nil
    vim.ui.open = function(target)
      opened = target
      return { wait = function() return { code = 0 } end }, nil
    end
    local ok, ran = pcall(compiled, d, 'page.html')
    vim.ui.open = orig
    t.truthy(ok, ran)
    t.eq({}, ran)
    t.eq(vim.fs.joinpath(d, 'page.html'), opened and vim.fs.normalize(opened))
  end)
  t.it('Go: go run only (B69: `go build <name>` asked for a package)', function()
    t.eq({ 'time go run hello.go' }, compiled(t.tmpdir('go'), 'hello.go'))
  end)
  t.it('TypeScript: tsc then node on the .js; npm start with a package.json in the cwd', function()
    local d = t.tmpdir('ts')
    t.eq({ ('tsc %s/app.ts && time node %s/app.js'):format(d, d) }, compiled(d, 'app.ts'))
    t.eq({ ('tsc %s/view.tsx && time node %s/view.js'):format(d, d) }, compiled(d, 'view.tsx'))
    t.write(d .. '/package.json', { '{}' })
    t.eq({ 'time npm start' }, compiled(d, 'app.ts'))
  end)
  t.it('LaTeX: pdflatex, then zathura on the pdf in the background', function()
    local d = t.tmpdir('tex')
    t.eq({ 'pdflatex doc.tex', ('zathura %s/doc.pdf &'):format(d) }, compiled(d, 'doc.tex', { lines = { '\\documentclass{article}' } }))
  end)
  t.it('a space or # in the name is quoted (B68)', function()
    local d = t.tmpdir('my proj')
    t.eq({ "gcc -Wall 'a b.c' -o 'a b' -lm -lcurl", "time '" .. d .. "/a b'" }, compiled(d, 'a b.c'))
  end)
  t.it('PrioritizeBuildScript: ./build.sh in the cwd runs instead, for a project filetype only', function()
    local d = t.tmpdir('bs')
    t.write(d .. '/build.sh', { 'echo build' })
    local before = settings.get('PrioritizeBuildScript')
    settings.set('PrioritizeBuildScript', true, { quiet = true })
    t.eq({ 'bash ./build.sh' }, compiled(d, 'm.lua'))
    t.eq({ 'time bash s.sh' }, compiled(d, 's.sh'))
    settings.set('PrioritizeBuildScript', false, { quiet = true })
    t.eq({ 'time lua m.lua' }, compiled(d, 'm.lua'))
    settings.set('PrioritizeBuildScript', before, { quiet = true })
  end)
  t.it('Markdown: grip on the file in the background (B70), nvim not waiting', function()
    local d = t.tmpdir('md')
    local f = vim.fs.joinpath(d, 'README.md')
    local log = vim.fs.joinpath(d, 'grip.log')
    t.write(f, { '# hi' })
    t.with_env({ FAKE_LOG = log, PATH = FAKEBIN .. ':' .. vim.env.PATH }, function()
      vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
      local start = vim.uv.hrtime()
      t.feed('<M-x>')
      t.truthy((vim.uv.hrtime() - start) / 1e6 < 1000, 'returned at once')
      vim.wait(WAIT_MS, function()
        return #t.read(log) > 0
      end)
    end)
    t.eq({ '[' .. f .. '][--browser]' }, t.read(log))
    -- the stand-in stays up like a server: stopped as nvim would stop it on exit
    vim.api.nvim_exec_autocmds('VimLeavePre', {})
  end)
end)

---A scratch $code_root_dir holding SQL runners: each a stand-in that prints its name and args.
---@param runners table<string, boolean> path under dev/sql/my_sql -> make it
---@return string root
local function sql_root(name, runners)
  local root = t.tmpdir(name)
  for rel in pairs(runners) do
    local f = vim.fs.joinpath(root, 'dev/sql/my_sql', rel)
    t.write(f, { '#!/usr/bin/env bash', 'echo "' .. rel .. '"', 'for a in "$@"; do echo "$a"; done' })
    vim.fn.setfperm(f, 'rwxr-xr-x')
  end
  return root
end

---Runs <M-x> (keys) on a .sql file with $code_root_dir at root; returns the output split's lines,
---its buffer type and height.
---@param root string
---@param keys string
---@param lang? string SqlExecLang
---@return string[]?, string?, integer?
local function sql_run(root, keys, lang)
  local before = settings.get('SqlExecLang')
  settings.set('SqlExecLang', lang or 'cs', { quiet = true })
  local lines, bt, height
  t.with_env({ code_root_dir = root, PATH = FAKEBIN .. ':' .. vim.env.PATH, FAKE_LOG = root .. '/py.log' }, function()
    vim.cmd('silent! only!')
    local f = vim.fs.joinpath(t.tmpdir('sqlfile'), 'q.sql')
    t.write(f, { 'select 1;', 'select 2;', 'select 3;' })
    vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
    t.feed(keys)
    vim.wait(WAIT_MS, function()
      return #vim.api.nvim_tabpage_list_wins(0) > 1
    end)
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then
      lines, bt, height = t.lines(), vim.bo.buftype, vim.api.nvim_win_get_height(0)
    end
    vim.cmd('silent! only!')
    vim.cmd('silent! bwipeout! ' .. vim.fn.bufnr(f))
  end)
  settings.set('SqlExecLang', before, { quiet = true })
  return lines, bt, height
end

local CS9 = 'SqlExec/SqlExec/bin/Debug/net9.0/SqlExec'
local CS8 = 'SqlExec/SqlExec/bin/Debug/net8.0/SqlExec'

t.describe('SqlExec (<M-x> in a SQL file)', function()
  t.it('the newest C# build on the cursor line; the output a scratch split of 15 lines (B67)', function()
    local root = sql_root('sql1', { [CS9] = true, [CS8] = true })
    local lines, bt, height = sql_run(root, '2G<M-x>')
    t.eq(CS9, lines and lines[1])
    t.eq('2', lines[3])
    t.eq('nofile', bt)
    t.eq(15, height)
  end)
  t.it('the selected lines, blockwise too (N38)', function()
    local root = sql_root('sql2', { [CS8] = true })
    t.eq({ '1', '3' }, vim.list_slice(sql_run(root, '3GVgg<M-x>') or {}, 3, 4))
    t.eq({ '2', '3' }, vim.list_slice(sql_run(root, '2G<C-v>j<M-x>') or {}, 3, 4))
  end)
  t.it('SqlExecLang: its build, the Debug one when there is no Release one, else C#', function()
    local root = sql_root('sql3', { [CS8] = true, ['sql_exec/cpp/build/Debug/SqlExec'] = true, ['sql_exec/go/sql_exec'] = true })
    t.eq('sql_exec/cpp/build/Debug/SqlExec', (sql_run(root, '<M-x>', 'cpp') or {})[1])
    t.eq('sql_exec/go/sql_exec', (sql_run(root, '<M-x>', 'go') or {})[1])
    t.eq(CS8, (sql_run(root, '<M-x>', 'rust') or {})[1])
  end)
  t.it('a script build through its interpreter (python main.py)', function()
    local root = sql_root('sql4', { ['sql_exec/py/main.py'] = true })
    local lines = sql_run(root, '<M-x>', 'python') or {}
    t.truthy((lines[1] or ''):match('^ran main%.py$'), lines[1])
  end)
  t.it('a space in $code_root_dir (B68)', function()
    local root = sql_root('sql 5', { [CS9] = true })
    t.eq(CS9, (sql_run(root, '<M-x>') or {})[1])
  end)
  t.it('nothing built: a warning, no split', function()
    local root = sql_root('sql6', {})
    t.with_env({ code_root_dir = root }, function()
      t.eq(nil, sql.runner())
    end)
    local seen = t.notifications(function()
      t.eq(nil, (sql_run(root, '<M-x>')))
    end)
    t.truthy(seen[1] and seen[1][1]:match('^SqlExec: no build found under'), seen[1] and seen[1][1])
  end)
end)
