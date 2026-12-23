-- nvconf.features.compile and sql_exec: <M-x>'s commands per filetype logged by a stand-in 'shell'
-- (nothing is built or run), grip and the SQL runners as stand-ins (tests/fixtures/fakebin, Unix
-- only), the build script priority, the quoting (B68) and the SQL output split (B67, N38).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')
local compile = require('nvconf.features.compile')
local sql = require('nvconf.features.sql_exec')

local paths = require('nvconf.core.paths')

t.no_servers()

local FAKEBIN = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'fakebin')
local UNIX = vim.fn.has('win32') == 0
local WAIT_MS = 15000 -- only as long as needed; a busy PC starts the stand-ins slowly
local NO_SPLIT_MS = 500

t.describe('compile.expand', function()
  t.it('fills {%...} in, quoting only a name that needs it, text after a placeholder in the same word', function()
    local dir = t.tmpdir('exp')
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/plain.c'))
    vim.cmd('cd ' .. vim.fn.fnameescape(dir))
    t.eq('gcc plain.c -o plain', compile.expand('gcc {%} -o {%<}'))
    t.eq('run ' .. t.shell_path(dir .. '/plain.exe'), compile.expand('run {%:p:r}.exe'))
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/my prog #2.c'))
    t.eq(('gcc %s -o %s'):format(t.shell_path([[my prog \#2.c]]), t.shell_path([[my prog \#2]])), compile.expand('gcc {%} -o {%<}'))
    t.eq(t.shell_path([[my prog \#2.exe]]), compile.expand('{%:r}.exe'))
    vim.cmd('cd -')
  end)
  t.it('names the file from the cwd when its buffer has the full path (N82)', function()
    local dir = t.tmpdir('expfull')
    local file = 'full.c'
    local autochdir = vim.o.autochdir
    vim.cmd('cd ' .. vim.fn.fnameescape(dir))
    -- with it nvim 0.12 makes the name relative on every :edit, 0.14 only when the cwd changes
    vim.o.autochdir = false
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/' .. file))
    local name = vim.fn.expand('%')
    local got = { compile.expand('gcc {%} -o {%<}'), compile.expand('{%:r}.exe') }
    vim.cmd('cd -')
    vim.o.autochdir = autochdir
    t.truthy(name ~= file, 'the full path as the name')
    t.eq({ 'gcc full.c -o full', 'full.exe' }, got)
  end)
end)

t.describe('a cwd on a network share (N67)', function()
  local SHARE = '//localhost/C$' -- the C: drive over the network, for an administrator
  local dir = t.tmpdir('net home')
  local unc = SHARE .. dir:sub(3)
  if UNIX or not paths.is_dir(unc) then
    t.skip('the build runs in its drive form', 'needs Windows and ' .. SHARE)
    return
  end
  t.it('runs in its drive form, the cwd stays', function()
    local cwd = vim.fn.getcwd()
    t.write(dir .. '/a b.py', { 'import os', 'open("ran.txt", "w").write(os.getcwd())' })
    paths.set_drive_map({ { drive = 'C:', unc = SHARE } })
    vim.cmd.cd(paths.ex(unc))
    paths.open(unc .. '/a b.py')
    vim.cmd('silent lua require("nvconf.features.compile").run()')
    local after = vim.fn.getcwd()
    vim.cmd.cd(paths.ex(cwd))
    paths.set_drive_map(nil)
    t.eq({ t.native(dir) }, t.read(dir .. '/ran.txt'))
    t.eq(t.native(unc), t.native(after))
  end)
end)

t.describe('the keys', function()
  t.it('<M-x> in normal and visual mode, not select mode (R20); <M-S-X> in normal mode, not on Windows (R36)', function()
    t.eq({ true, true, false }, { vim.fn.maparg('<M-x>', 'n') ~= '', vim.fn.maparg('<M-x>', 'x') ~= '', vim.fn.maparg('<M-x>', 's') ~= '' })
    t.eq(UNIX, vim.fn.maparg('<M-S-X>', 'n') ~= '')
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

-- the python ftplugin asks for the python provider: found now, not through the stand-in python
vim.fn.has('python3')
local FAKE_ENV = t.fake_env()
if not FAKE_ENV then
  t.skip('<M-x> per filetype', "the stand-in 'shell' is a bash script, and there is no bash")
  return
end

---The stand-in programs on PATH and more env vars.
---@param vars table<string, string|false>
local function fakes(vars)
  return vim.tbl_extend('force', FAKE_ENV, vars)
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
  local shell, flag, xquote = vim.o.shell, vim.o.shellcmdflag, vim.o.shellxquote
  local logshell = vim.fs.joinpath(FAKEBIN, 'logshell')
  if UNIX then
    vim.o.shell, vim.o.shellcmdflag = logshell, '-c'
  else -- Windows starts no script: its bash is the shell
    vim.o.shell, vim.o.shellcmdflag, vim.o.shellxquote = '"' .. FAKE_ENV.NVCONF_BASH .. '"', logshell .. ' -c', ''
  end
  t.with_env(fakes({ FAKE_LOG = log, FAKE_FAIL = opts.fail or false }), function()
    vim.cmd('cd ' .. vim.fn.fnameescape(opts.cwd or dir))
    vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
    t.feed('<M-x>')
    vim.cmd('cd -')
  end)
  vim.o.shell, vim.o.shellcmdflag, vim.o.shellxquote = shell, flag, xquote
  return t.read(log)
end

-- cmd has no timer (its `time` is the clock), and Git's bash is not on PATH there (N65)
local TIME = t.per_os('time ', '')
local SH = t.per_os('time bash', FAKE_ENV.NVCONF_BASH and require('nvconf.core.paths').shell(FAKE_ENV.NVCONF_BASH))

t.describe('<M-x> per filetype', function()
  t.it('C: the libraries after the source (B66), then the binary by its full path', function()
    local d = t.tmpdir('c')
    t.eq(t.per_os({ 'gcc -Wall hull.c -o hull -lm -lcurl', 'time ' .. d .. '/hull' }, { 'gcc -Wall hull.c -o hull', 'hull.exe' }), compiled(d, 'hull.c'))
  end)
  t.it('a failed build does not run the old binary (B66)', function()
    local d = t.tmpdir('cfail')
    t.eq({ t.per_os('gcc -Wall hull.c -o hull -lm -lcurl', 'gcc -Wall hull.c -o hull') }, compiled(d, 'hull.c', { fail = 'gcc' }))
  end)
  t.it('C++, Java, shell, Python, PHP, JS, Lua, Rust, C#: the old commands', function()
    local d = t.tmpdir('many')
    t.eq(
      t.per_os({ 'g++ -O2 -Wall v.cpp -o v -std=c++17 -lcurl -lcpprest -lcrypto -lssl -lpthread', 'time ' .. d .. '/v' }, { 'g++ -O2 -Wall v.cpp -o v -std=c++17 -pthread', 'v.exe' }),
      compiled(d, 'v.cpp')
    )
    t.eq(t.per_os({ 'time java Mast.java' }, { 'javac Mast.java', 'java -cp ' .. t.shell_path(d) .. ' Mast' }), compiled(d, 'Mast.java'))
    t.eq({ SH .. ' s.sh' }, compiled(d, 's.sh'))
    t.eq({ TIME .. 'python p.py' }, compiled(d, 'p.py'))
    t.eq({ TIME .. 'php l.php' }, compiled(d, 'l.php', { lines = { '<?php' } }))
    t.eq({ TIME .. 'node c.js' }, compiled(d, 'c.js'))
    t.eq({ TIME .. 'node c.jsx' }, compiled(d, 'c.jsx'))
    t.eq({ TIME .. 'lua m.lua' }, compiled(d, 'm.lua'))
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
    t.eq({ TIME .. 'go run hello.go' }, compiled(t.tmpdir('go'), 'hello.go'))
  end)
  t.it('TypeScript: tsc then node on the .js; npm start with a package.json in the cwd', function()
    local d = t.tmpdir('ts')
    local function built(ts, js)
      ts, js = t.shell_path(d .. '/' .. ts), t.shell_path(d .. '/' .. js)
      return t.per_os({ ('tsc %s && time node %s'):format(ts, js) }, { 'tsc ' .. ts, 'node ' .. js })
    end
    t.eq(built('app.ts', 'app.js'), compiled(d, 'app.ts'))
    t.eq(built('view.tsx', 'view.js'), compiled(d, 'view.tsx'))
    t.write(d .. '/package.json', { '{}' })
    t.eq({ TIME .. 'npm start' }, compiled(d, 'app.ts'))
  end)
  t.it('LaTeX: pdflatex, then (not on Windows) zathura on the pdf in the background', function()
    local d = t.tmpdir('tex')
    t.eq(t.per_os({ 'pdflatex doc.tex', ('zathura %s/doc.pdf &'):format(d) }, { 'pdflatex doc.tex' }), compiled(d, 'doc.tex', { lines = { '\\documentclass{article}' } }))
  end)
  t.it('a space or # in the name is quoted (B68)', function()
    local d = t.tmpdir('my proj')
    t.eq(t.per_os({ "gcc -Wall 'a b.c' -o 'a b' -lm -lcurl", "time '" .. d .. "/a b'" }, { 'gcc -Wall "a b.c" -o "a b"', '"a b.exe"' }), compiled(d, 'a b.c'))
  end)
  t.it('PrioritizeBuildScript: ./build.sh (build.ps1) in the cwd runs instead, for a project filetype only', function()
    local d = t.tmpdir('bs')
    t.write(d .. t.per_os('/build.sh', '/build.ps1'), { 'echo build' })
    local before = settings.get('PrioritizeBuildScript')
    settings.set('PrioritizeBuildScript', true, { quiet = true })
    t.eq({ t.per_os('bash ./build.sh', 'powershell -NoProfile -ExecutionPolicy Bypass -File build.ps1') }, compiled(d, 'm.lua'))
    t.eq({ SH .. ' s.sh' }, compiled(d, 's.sh'))
    settings.set('PrioritizeBuildScript', false, { quiet = true })
    t.eq({ TIME .. 'lua m.lua' }, compiled(d, 'm.lua'))
    settings.set('PrioritizeBuildScript', before, { quiet = true })
  end)
  t.it('Markdown: grip on the file in the background (B70), nvim not waiting', function()
    local d = t.tmpdir('md')
    local f = vim.fs.joinpath(d, 'README.md')
    local log = vim.fs.joinpath(d, 'grip.log')
    t.write(f, { '# hi' })
    t.with_env(fakes({ FAKE_LOG = log }), function()
      vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
      local start = vim.uv.hrtime()
      t.feed('<M-x>')
      t.truthy((vim.uv.hrtime() - start) / 1e6 < 1000, 'returned at once')
      vim.wait(WAIT_MS, function()
        return #t.read(log) > 0
      end)
    end)
    t.eq({ '[' .. f .. '][--browser]' }, vim.tbl_map(t.slashes, t.read(log)))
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
    t.make_program(f)
  end
  return root
end

---Runs <M-x> (keys) on a .sql file with $code_root_dir at root; returns the output split's lines,
---its buffer type and height.
---@param root string
---@param keys string
---@param lang? string SqlExecLang
---@param wait_ms? integer how long the split is waited for
---@return string[]?, string?, integer?
local function sql_run(root, keys, lang, wait_ms)
  local before = settings.get('SqlExecLang')
  settings.set('SqlExecLang', lang or 'cs', { quiet = true })
  local lines, bt, height
  t.with_env(fakes({ code_root_dir = root, FAKE_LOG = root .. '/py.log' }), function()
    vim.cmd('silent! only!')
    local f = vim.fs.joinpath(t.tmpdir('sqlfile'), 'q.sql')
    t.write(f, { 'select 1;', 'select 2;', 'select 3;' })
    vim.cmd('silent edit! ' .. vim.fn.fnameescape(f))
    t.feed(keys)
    vim.wait(wait_ms or WAIT_MS, function()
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
      t.eq(nil, (sql_run(root, '<M-x>', nil, NO_SPLIT_MS)))
    end)
    t.truthy(seen[1] and seen[1][1]:match('^SqlExec: no build found under'), seen[1] and seen[1][1])
  end)
end)
