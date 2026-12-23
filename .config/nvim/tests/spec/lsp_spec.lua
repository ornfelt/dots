-- nvconf.lsp and nvconf.completion without real servers: the row checks, the finders, the configs
-- the after/lsp files give, the attach maps and hover on hold (an in-process fake server), the
-- completion setup. tests/spec/lsp_servers_spec.lua runs the real servers.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local F = require('nvconf.core.flags')
local lsp = require('nvconf.lsp')
local servers = require('nvconf.lsp.servers')
local settings = require('nvconf.settings')
local registry = require('nvconf.core.registry')

local platform = require('nvconf.core.platform')
local PROCESS_WAIT_MS = 5000
local OTHER_OS = platform.is_windows and F.os.LINUX or F.os.WINDOWS

---Starts the fake server with hover and definition; hover answers with hover (nil: a JSON null).
---@param buf integer
---@param hover? string
---@return vim.lsp.Client, string[]
local function fake_server(buf, hover)
  return t.fake_lsp(buf, { hoverProvider = true, definitionProvider = true }, {
    ['textDocument/hover'] = function()
      return hover and { contents = { kind = 'plaintext', value = hover } } or nil
    end,
  })
end

---@param mode string
---@param lhs string
---@param buf integer
---@return table
local function buffer_map(mode, lhs, buf)
  return vim.api.nvim_buf_call(buf, function()
    return vim.fn.maparg(lhs, mode, false, true)
  end)
end

t.describe('lsp row check', function()
  t.it('a program not on PATH is MISSING', function()
    t.eq(lsp.STATE.MISSING, lsp.check({ name = 'x', exe = 'no-such-program-nvconf' }).state)
  end)
  t.it('another OS is SKIPPED', function()
    t.eq(lsp.STATE.SKIPPED, lsp.check({ name = 'x', exe = 'nvim', os = OTHER_OS }).state)
  end)
  t.it('a setting gate that does not hold is SKIPPED, with the reason', function()
    local st = lsp.check({ name = 'x', exe = 'nvim', when = { setting = 'DebugPrint', value = not settings.get('DebugPrint') } })
    t.eq(lsp.STATE.SKIPPED, st.state)
    t.truthy(st.detail:find('DebugPrint', 1, true), st.detail)
  end)
  t.it('candidates: the first one found, as a full path', function()
    local st = lsp.check({ name = 'x', exe = { 'no-such-program-nvconf', 'nvim' } })
    t.eq(lsp.STATE.READY, st.state)
    t.eq(vim.fn.exepath('nvim'), st.found)
  end)
  t.it('a finder function: its result, or its reason', function()
    t.eq({ 'a', 'b' }, lsp.check({ name = 'x', exe = function()
      return { 'a', 'b' }
    end }).found)
    local st = lsp.check({ name = 'x', exe = function()
      return nil, 'not here'
    end })
    t.eq({ lsp.STATE.MISSING, 'not here' }, { st.state, st.detail })
  end)
  t.it('every after/lsp file belongs to a row', function()
    local dir = vim.fs.joinpath(vim.fn.stdpath('config'), 'after', 'lsp')
    for name in vim.fs.dir(dir) do
      t.truthy(servers.get((name:gsub('%.lua$', ''))), 'row for after/lsp/' .. name)
    end
  end)
  t.it(':LspServers lists every row and the enabled ones', function()
    local lines = lsp.status()
    t.eq(#servers.list + 1, #lines)
    t.truthy(lines[#lines]:match('^ENABLED: '), lines[#lines])
  end)
  t.it('a row that is not READY is not enabled (roslyn.nvim enables roslyn itself)', function()
    for _, line in ipairs(lsp.status()) do
      local state, name = line:match('^(%S+)%s+(%S+)')
      if state and name then
        t.eq(state == lsp.STATE.READY, vim.lsp.is_enabled(name), name)
      end
    end
  end)
end)

t.describe('a server its plugin enables (N61)', function()
  t.it('is off again after the plugin file ran, which nvim does after the config', function()
    local name, file = 'spec_enabled_by', 'spec_plugin/plugin/server.lua'
    local path = vim.fs.joinpath(t.tmpdir('enabled_by'), file)
    t.write(path, { ('vim.lsp.enable(%q)'):format(name) })
    vim.lsp.config(name, { cmd = { 'none' }, filetypes = { 'spec_none' } })
    vim.cmd.source(vim.fn.fnameescape(path))
    t.eq(true, vim.lsp.is_enabled(name), 'on without the guard')
    lsp.keep_disabled({ name = name, enabled_by = file })
    vim.cmd.source(vim.fn.fnameescape(path))
    t.eq(false, vim.lsp.is_enabled(name))
  end)
  t.it('names a plugin file that exists', function()
    for _, s in ipairs(servers.list) do
      if s.enabled_by then
        t.eq(1, #vim.api.nvim_get_runtime_file((s.enabled_by:gsub('^[^/]+/', '')), true), s.name)
      end
    end
  end)
end)

t.describe('a clean stop', function()
  t.it('is no warning, whatever the exit code (N75: tsc ends with 1)', function()
    local name = 'spec_exit_1'
    vim.lsp.config(name, {
      cmd = function(dispatchers)
        return {
          request = function(method, _, callback)
            callback(nil, method == 'initialize' and { capabilities = {} } or nil)
            return true, 1
          end,
          notify = function(method)
            if method == 'exit' then
              dispatchers.on_exit(1, 0)
            end
            return true
          end,
          is_closing = function()
            return false
          end,
          terminate = function() end,
        }
      end,
    })
    lsp.manage_stop(name)
    local seen = t.notifications(function()
      local id = assert(vim.lsp.start(vim.lsp.config[name], { attach = false }))
      vim.wait(PROCESS_WAIT_MS, function()
        return vim.lsp.get_client_by_id(id).initialized
      end, 20)
      vim.lsp.get_client_by_id(id):stop()
      t.truthy(vim.wait(PROCESS_WAIT_MS, function()
        return vim.lsp.get_client_by_id(id) == nil
      end, 20), 'has ended')
    end)
    t.eq({}, seen)
  end)
  t.it('is taken over on every OS for the servers that end with an error', function()
    local names = {}
    for _, s in ipairs(servers.list) do
      if s.exits_with_error then
        table.insert(names, s.name)
      end
    end
    t.eq({ 'luals', 'roslyn', 'jdtls', 'tsc' }, names)
  end)
end)

t.describe('a forced stop (N66)', function()
  if not platform.is_windows then
    t.skip('the process tree', 'Windows only')
    return
  end
  t.it('ends the program it started too, also before the server has answered', function()
    local name = 'spec_launcher'
    -- cmd starts another cmd, which waits: neither answers nor ends by itself
    vim.lsp.config(name, { cmd = { 'cmd.exe', '/d', '/c', 'cmd.exe /d /c ping -n 60 127.0.0.1 >nul' } })
    lsp.manage_stop(name)
    local before = platform.descendants(vim.uv.os_getpid())
    local id = assert(vim.lsp.start(vim.lsp.config[name], { attach = false }))
    local tree = {}
    vim.wait(PROCESS_WAIT_MS, function()
      tree = vim.tbl_filter(function(p)
        return not vim.tbl_contains(before, p)
      end, platform.descendants(vim.uv.os_getpid()))
      return #tree >= 3
    end, 100)
    t.truthy(#tree >= 3, 'cmd, cmd and ping run')
    vim.lsp.get_client_by_id(id):stop(true)
    vim.wait(PROCESS_WAIT_MS, function()
      return not vim.iter(tree):any(function(p)
        return vim.uv.kill(p, 0) == 0
      end)
    end, 100)
    t.eq({}, vim.tbl_filter(function(p)
      return vim.uv.kill(p, 0) == 0
    end, tree))
  end)
  t.it("leaves a program alone that only has the process's id as its old parent's (N72)", function()
    local function sleeper()
      return vim.system({ 'ping.exe', '-n', '60', '127.0.0.1' }, { stdout = false })
    end
    local older = sleeper()
    vim.wait(50)
    local newer = sleeper()
    local get_children = vim.api.nvim_get_proc_children
    local function with_child(parent, child, fn)
      vim.api.nvim_get_proc_children = function(pid) ---@diagnostic disable-line: duplicate-set-field
        return pid == parent.pid and { child.pid } or {}
      end
      local ok, err = pcall(fn)
      vim.api.nvim_get_proc_children = get_children
      t.truthy(ok, err)
    end
    with_child(older, newer, function()
      t.eq({ newer.pid }, platform.descendants(older.pid), 'started after it: its child')
    end)
    with_child(newer, older, function()
      t.eq({}, platform.descendants(newer.pid), 'started before it: not its child')
      platform.kill_tree(newer.pid)
    end)
    t.truthy(newer:wait(PROCESS_WAIT_MS).code ~= 0)
    t.eq(false, older:is_closing(), 'still running')
    platform.kill_tree(older.pid)
    t.truthy(older:wait(PROCESS_WAIT_MS).code ~= 0)
  end)
  t.it('is no warning, but a server that ends by itself with an error is (N70)', function()
    ---The exit warnings of a server run as cmd, stopped by force or left to end.
    local function warnings(name, cmd, stop)
      vim.lsp.config(name, { cmd = cmd })
      lsp.manage_stop(name)
      local msgs, notify = {}, vim.notify
      vim.notify = function(msg) ---@diagnostic disable-line: duplicate-set-field
        table.insert(msgs, msg:match('^Client .- quit with exit code %d+'))
      end
      local id = assert(vim.lsp.start(vim.lsp.config[name], { attach = false }))
      if stop then
        vim.lsp.get_client_by_id(id):stop(true)
      end
      local gone = vim.wait(PROCESS_WAIT_MS, function()
        return vim.lsp.get_client_by_id(id) == nil
      end, 20)
      vim.notify = notify
      t.truthy(gone, name .. ' has ended')
      return msgs
    end
    t.eq({}, warnings('spec_stopped', { 'powershell.exe', '-NoProfile', '-Command', 'Start-Sleep 60' }, true))
    t.eq({ 'Client spec_crashed quit with exit code 3' }, warnings('spec_crashed', { 'cmd.exe', '/d', '/c', 'exit 3' }, false))
  end)
  t.it('is set up for every enabled server (N71)', function()
    for _, s in ipairs(lsp.servers()) do
      if s.state == lsp.STATE.READY then
        t.eq('function', type(vim.lsp.config[s.name].cmd), s.name)
      end
    end
  end)
end)

t.describe('the JDK of jdtls', function()
  t.it('is the newest one of version 25 or later, compared as numbers', function()
    local dir = t.tmpdir('jdks')
    t.eq(nil, servers.find_jdk(dir))
    for _, name in ipairs({ 'jdk-21.0.13+9', 'jdtls', 'jdk-9' }) do
      vim.fn.mkdir(dir .. '/' .. name, 'p')
    end
    t.eq(nil, servers.find_jdk(dir), 'none new enough')
    vim.fn.mkdir(dir .. '/jdk-100.0.1+1', 'p')
    vim.fn.mkdir(dir .. '/jdk-25.0.5.1+2', 'p')
    t.eq(dir .. '/jdk-100.0.1+1', servers.find_jdk(dir))
  end)
end)

t.describe('phpactor finder (N62)', function()
  if not platform.is_windows then
    t.skip('WSL', 'Windows only')
    return
  end
  local run = platform.run
  ---find_phpactor()'s result with a scratch %ProgramW6432% (WSL in it or not) and WSL distributions.
  local function find(installed, distros)
    local programs = t.tmpdir('programs')
    if installed then
      t.write(programs .. '/WSL/wsl.exe', { '' })
    end
    local asked = false
    platform.run = function()
      asked = true
      return { lines = vim.tbl_map(function(d)
        return '    DistributionName    REG_SZ    ' .. d
      end, distros) }
    end
    local found, why
    local ok, err = pcall(t.with_env, { ProgramW6432 = programs, PATH = t.tmpdir('no_programs') .. ';C:/Windows/System32' }, function()
      found, why = servers.find_phpactor()
    end)
    platform.run = run
    assert(ok, err)
    return found, why, asked
  end
  t.it("wsl.exe alone is not enough: Windows has it without WSL", function()
    local found, why, asked = find(false, {})
    t.eq({ 'phpactor not on PATH, WSL is not installed', false }, { why, asked })
    t.eq(nil, found)
  end)
  t.it('WSL without the arch distribution is not enough', function()
    t.eq('phpactor not on PATH, no WSL distribution named arch', (select(2, find(true, { 'Ubuntu', 'archlinux' }))))
  end)
  t.it('runs in the arch distribution', function()
    t.eq({ 'wsl', '-d', 'arch', 'phpactor' }, (find(true, { 'Ubuntu', 'arch' })))
  end)
end)

t.describe("TypeScript's own server (R41)", function()
  ---A tsc and its package.json, laid out as npm does it on this OS.
  ---@param version string
  ---@return string tsc
  local function fake_npm(version)
    local dir = t.tmpdir('npm ' .. version)
    local package = { vim.json.encode({ name = 'typescript', version = version }) }
    if platform.is_windows then
      t.write(dir .. '/tsc.cmd', { '' })
      t.write(dir .. '/node_modules/typescript/package.json', package)
      return dir .. '/tsc.cmd'
    end
    t.write(dir .. '/lib/node_modules/typescript/bin/tsc', { '' })
    t.write(dir .. '/lib/node_modules/typescript/package.json', package)
    vim.fn.mkdir(dir .. '/bin', 'p')
    assert(vim.uv.fs_symlink(dir .. '/lib/node_modules/typescript/bin/tsc', dir .. '/bin/tsc'))
    return dir .. '/bin/tsc'
  end
  t.it('a global tsc 7 or later is one, compared as a number', function()
    for _, version in ipairs({ '7.0.2', '10.1.0' }) do
      local tsc = fake_npm(version)
      t.eq(tsc, servers.find_tsc(tsc))
    end
  end)
  t.it('TypeScript 6 is none, and the reason names it', function()
    local found, why = servers.find_tsc(fake_npm('6.0.3'))
    t.eq(nil, found)
    t.truthy(why:find('TypeScript 6.0.3', 1, true), why)
  end)
  t.it('ts_ls runs only without it', function()
    local find_tsc = servers.find_tsc
    for _, tsc in ipairs({ 'tsc', false }) do
      servers.find_tsc = function()
        return tsc or nil, 'none'
      end
      local ok, st = pcall(lsp.check, servers.get('ts_ls'))
      servers.find_tsc = find_tsc
      t.truthy(ok, st)
      t.eq(tsc and true or false, st.state == lsp.STATE.SKIPPED, st.detail)
    end
  end)
end)

t.describe('the Python servers (R42)', function()
  ---@param value string PythonServer
  ---@param has_ty boolean
  ---@return table<string, string> states by server
  local function states(value, has_ty)
    local out, executable = {}, platform.executable
    platform.executable = function(name)
      if name == 'ty' then
        return has_ty
      end
      return executable(name)
    end
    local ok, err = pcall(t.with_setting, 'PythonServer', value, function()
      for _, name in ipairs({ 'ty', 'ruff', 'pyright' }) do
        out[name] = lsp.check(servers.get(name)).state
      end
    end)
    platform.executable = executable
    t.truthy(ok, err)
    return out
  end
  t.it('ty: pyright is off', function()
    t.eq(lsp.STATE.SKIPPED, states('ty', true).pyright)
  end)
  t.it('pyright: ty and ruff are off', function()
    local st = states('pyright', true)
    t.eq({ lsp.STATE.SKIPPED, lsp.STATE.SKIPPED }, { st.ty, st.ruff })
    t.truthy(st.pyright ~= lsp.STATE.SKIPPED, st.pyright)
  end)
  t.it('a PC without ty keeps pyright', function()
    t.truthy(states('ty', false).pyright ~= lsp.STATE.SKIPPED)
  end)
end)

t.describe('inlay hints (R45)', function()
  t.it('<leader>li turns them on and off in the buffer, and says when no server has them', function()
    vim.cmd.enew({ bang = true })
    local buf = vim.api.nvim_get_current_buf()
    local toggle = require('nvconf.lsp.keymaps').toggle_inlay_hints
    local texts = {}
    local function run()
      for _, n in ipairs(t.notifications(toggle)) do
        table.insert(texts, n[1])
      end
      return vim.lsp.inlay_hint.is_enabled({ bufnr = buf })
    end
    t.eq(false, run())
    local client = t.fake_lsp(buf, { inlayHintProvider = true }, {
      ['textDocument/inlayHint'] = function()
        return {}
      end,
    })
    t.eq({ true, false }, { run(), run() })
    t.eq({ 'No language server of this buffer gives inlay hints', 'Inlay hints: on', 'Inlay hints: off' }, texts)
    client:stop(true)
  end)
end)

t.describe('sqlmini finder (B48)', function()
  t.it('takes the newest net*/ build by version, not by name, one with the program', function()
    local root = t.tmpdir('code_root')
    local build = root .. '/dev/cs/my_csharp/SqlMiniLsp/bin/Debug'
    local exe = platform.is_windows and 'SqlMiniLsp.exe' or 'SqlMiniLsp'
    for _, tfm in ipairs({ 'net8.0', 'net10.0', 'net9.0' }) do
      t.write(build .. '/' .. tfm .. '/' .. exe, { '#!/bin/sh' })
      vim.fn.setfperm(build .. '/' .. tfm .. '/' .. exe, 'rwxr-xr-x')
    end
    vim.fn.mkdir(build .. '/net11.0', 'p') -- a failed build: no program
    local old = vim.env.code_root_dir
    vim.env.code_root_dir = root
    local found = servers.find_sqlmini()
    vim.env.code_root_dir = old
    t.eq({ build .. '/net10.0/' .. exe }, found)
  end)
  t.it('says why when there is no build', function()
    local old = vim.env.code_root_dir
    vim.env.code_root_dir = t.tmpdir('no_builds')
    local found, why = servers.find_sqlmini()
    vim.env.code_root_dir = old
    t.eq(nil, found)
    t.truthy(why:find('no net*/', 1, true), why)
  end)
end)

t.describe('server configs', function()
  t.it('B45: gopls has nvim-lspconfig root_dir, our settings, no GOFLAGS run (I21)', function()
    local cfg = vim.lsp.config.gopls
    t.eq('function', type(cfg.root_dir))
    t.eq(nil, cfg.settings.gopls.buildFlags)
    t.truthy(cfg.settings.gopls.gofumpt)
  end)
  t.it('B51: jdtls, ts_ls, yamlls keep the command functions of nvim-lspconfig', function()
    for _, name in ipairs({ 'jdtls', 'ts_ls', 'yamlls' }) do
      t.eq('function', type(vim.lsp.config[name].cmd), name)
    end
  end)
  t.it('N59: phpactor gets a temp dir of its own, those of nvims that are gone are deleted', function()
    if platform.is_windows then
      return
    end
    local base = vim.fs.joinpath(vim.fn.stdpath('cache'), 'phpactor_tmp')
    local ended = vim.system({ 'true' })
    ended:wait()
    local dead, living = vim.fs.joinpath(base, tostring(ended.pid)), vim.fs.joinpath(base, tostring(vim.uv.os_getppid()))
    t.write(vim.fs.joinpath(dead, 'php1'), { 'left behind' })
    t.write(vim.fs.joinpath(living, 'php2'), { 'in use' })
    local start, cmd, opts = vim.lsp.rpc.start, nil, nil
    vim.lsp.rpc.start = function(c, _, o)
      cmd, opts = c, o
    end
    local ok, err = pcall(vim.lsp.config.phpactor.cmd, {}, { cmd_env = { X = '1' }, cmd_cwd = '/' })
    vim.lsp.rpc.start = start
    t.truthy(ok, err)
    t.eq('language-server', cmd[#cmd])
    t.eq({ cwd = '/', env = { X = '1', TMPDIR = vim.fs.joinpath(base, tostring(vim.uv.os_getpid())) } }, opts)
    t.eq({ 0, 1, 1 }, { vim.fn.isdirectory(dead), vim.fn.isdirectory(living), vim.fn.isdirectory(opts.env.TMPDIR) })
  end)
  t.it('B46: jdtls root markers are the Gradle / Maven files', function()
    t.truthy(vim.tbl_contains(vim.iter(vim.lsp.config.jdtls.root_markers):flatten():totable(), 'build.gradle'))
  end)
  t.it('B49 / N8: no filetype nvim never sets', function()
    t.eq({ 'c', 'cpp', 'objc', 'objcpp', 'cuda' }, vim.lsp.config.clangd.filetypes)
    t.eq({ 'ps1' }, vim.lsp.config.powershell_es.filetypes)
    t.eq({ 'yaml' }, vim.lsp.config.yamlls.filetypes)
    if servers.get('roslyn') and lsp.found('roslyn') then
      t.eq({ 'cs', 'vb' }, vim.lsp.config.roslyn.filetypes)
    end
  end)
  t.it('sqlmini serves sql with UseCustomLspForSql, else csql; csql detected only then', function()
    local custom = settings.get('UseCustomLspForSql')
    t.eq(custom and { 'sql', 'mysql' } or { 'csql' }, vim.lsp.config.sqlmini.filetypes)
    t.eq(not custom and 'csql' or nil, vim.filetype.match({ filename = 'x.csql' }))
  end)
  t.it('B48: the sqlmini root is the nearest *.sqlproj or .git dir', function()
    local dir = t.tmpdir('sqlproj')
    t.write(dir .. '/Db.sqlproj', { '<Project/>' })
    t.write(dir .. '/q/x.sql', { 'SELECT 1;' })
    local buf = vim.fn.bufadd(dir .. '/q/x.sql')
    local got
    vim.lsp.config.sqlmini.root_dir(buf, function(root)
      got = root
    end)
    t.eq(dir, got)
  end)
  t.it('every client announces the completion engine capabilities', function()
    t.truthy(vim.lsp.config['*'].capabilities.textDocument.completion.completionItem.snippetSupport)
  end)
end)

t.describe('roslyn root (B47) and skeleton_stubs', function()
  if not lsp.found('roslyn') then
    t.skip('roslyn root', 'roslyn not found here')
    return
  end
  local dir = t.tmpdir('roslyn_root')
  -- a solution that lists the project (roslyn.nvim skips one that does not)
  t.write(dir .. '/App.sln', {
    'Microsoft Visual Studio Solution File, Format Version 12.00',
    'Project("{9A19103F-16F7-4668-BE54-9A1E7A4F7556}") = "App", "src\\App.csproj", "{11111111-2222-3333-4444-555555555555}"',
    'EndProject',
  })
  t.write(dir .. '/src/App.csproj', { '<Project Sdk="Microsoft.NET.Sdk"/>' })
  t.write(dir .. '/src/A.cs', { 'class A {}' })
  t.write(dir .. '/lib/Lib.csproj', { '<Project Sdk="Microsoft.NET.Sdk"/>' })
  t.write(dir .. '/lib/L.cs', { 'class L {}' })
  t.write(dir .. '/skeleton_stubs/B.cs', { 'class B {}' })
  ---@return string|false|nil root, false when on_dir was never called
  local function root_of(path)
    local got = false
    vim.lsp.config.roslyn.root_dir(vim.fn.bufadd(path), function(root)
      got = root
    end)
    return got
  end
  t.it('a file of a project a *.sln lists gets the solution dir', function()
    t.eq(dir, root_of(dir .. '/src/A.cs'))
  end)
  t.it('a project no solution lists gets its *.csproj dir', function()
    t.eq(dir .. '/lib', root_of(dir .. '/lib/L.cs'))
  end)
  t.it('a file under skeleton_stubs gets no client', function()
    t.eq(false, root_of(dir .. '/skeleton_stubs/B.cs'))
  end)
end)

t.describe('luals root', function()
  t.it('a file directly in the home dir is rooted at the wezterm sidecar, never the home dir', function()
    local paths = require('nvconf.core.paths')
    local file = vim.fs.joinpath(vim.fn.stdpath('config'), 'after', 'lsp', 'luals.lua') -- before HOME moves
    local home = t.tmpdir('home')
    t.write(home .. '/.config/wezterm/types/x.lua', { '' })
    t.write(home .. '/.wezterm.lua', { 'return {}' })
    local old_home, old_profile = vim.env.HOME, vim.env.USERPROFILE
    vim.env.HOME, vim.env.USERPROFILE = home, home
    paths.reset()
    local cfg = dofile(file)
    local got
    cfg.root_dir(vim.fn.bufadd(home .. '/.wezterm.lua'), function(root)
      got = root
    end)
    vim.env.HOME, vim.env.USERPROFILE = old_home, old_profile
    paths.reset()
    t.eq(platform.is_windows and (home .. '/.wezterm') or (home .. '/.config/wezterm'), got)
  end)
end)

t.describe('sqls connections', function()
  t.it('reads driver: dsn lines, skips comments and blanks, lower-cases the driver', function()
    local file = t.tmpdir('sqls') .. '/sqls_config.txt'
    t.write(file, { '# local', '', '  MySQL : u:p@tcp(h:3306)/db ', 'sqlite3: /x/y.db', 'junk' })
    t.eq({
      { driver = 'mysql', dataSourceName = 'u:p@tcp(h:3306)/db' },
      { driver = 'sqlite3', dataSourceName = '/x/y.db' },
    }, require('nvconf.lsp.sqls').connections(file))
  end)
end)

t.describe('attach maps and hover', function()
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(buf, t.tmpdir('attach') .. '/x.cs')
  vim.api.nvim_set_current_buf(buf)
  local client, asked = fake_server(buf, nil)

  t.it('LspAttach sets the LSP maps in the buffer', function()
    for _, lhs in ipairs({ '<M-r>', '<M-d>', '<M-D>', '<leader>la', '<leader>lr', '<leader>lh', '<leader>lo', '<leader>ld', '<leader>lc' }) do
      local m = buffer_map('n', lhs, buf)
      t.eq(1, m.buffer, lhs)
      t.truthy(m.desc and m.desc:match('^LSP: '), lhs)
    end
  end)
  t.it('B41: <leader>lo waits for no longer key; the toggle is <leader>lt', function()
    local e = registry.list({ kind = 'map', set = 'lsp', key = '<leader>lo' })[1]
    t.eq({}, registry.conflicts(e, true))
    t.eq('LSP: toggle hover on hold (the hover window opens when the cursor rests)', vim.fn.maparg('<leader>lt', 'n', false, true).desc)
    t.eq('', vim.fn.maparg('<leader>lot', 'n'))
  end)
  t.it('hover on hold: off at start, no request on CursorHold', function()
    local hover = require('nvconf.lsp.hover')
    t.eq(false, hover.enabled())
    vim.api.nvim_exec_autocmds('CursorHold', { buffer = buf })
    vim.wait(100)
    t.eq(false, vim.tbl_contains(asked, 'textDocument/hover'))
  end)
  t.it('B42 / N9: on, a cs buffer with a hover server gets hover, no message without information', function()
    local hover = require('nvconf.lsp.hover')
    local seen = t.notifications(function()
      hover.toggle(true)
      vim.api.nvim_exec_autocmds('CursorHold', { buffer = buf })
      vim.wait(300, function()
        return vim.tbl_contains(asked, 'textDocument/hover')
      end)
      vim.wait(100)
      hover.toggle(false)
    end)
    t.truthy(vim.tbl_contains(asked, 'textDocument/hover'), 'hover asked')
    local texts = vim.tbl_map(function(n)
      return n[1]
    end, seen)
    t.eq({ 'Hover enabled', 'Hover disabled' }, texts)
  end)
  client:stop(true)
end)

t.describe('completion', function()
  local engine = settings.get('CompletionEngine')
  t.it("'completeopt' is set once, by nvconf.completion (B17)", function()
    local own = engine == settings.COMPLETION_ENGINES.BUILTIN and ',popup,fuzzy' or ''
    t.eq('menu,menuone,noselect' .. own, vim.o.completeopt)
  end)
  t.it('the keys are declared for every engine, beside global maps of the same key', function()
    local keys = vim.tbl_map(function(e)
      return e.key
    end, registry.list({ kind = 'map', set = 'completion' }))
    table.sort(keys)
    t.eq({ '<C-Space>', '<C-b>', '<C-e>', '<C-f>', '<CR>', '<S-Tab>', '<Tab>' }, keys)
    local e = registry.list({ kind = 'map', set = 'completion', key = '<C-e>' })[1]
    t.eq({}, registry.conflicts(e))
  end)
  if engine ~= settings.COMPLETION_ENGINES.CMP then
    t.skip('nvim-cmp sources', 'CompletionEngine is ' .. engine)
    return
  end
  t.it('B43 / R4: nvim-cmp sources are lsp, path, buffer (no vsnip, no cmp_git)', function()
    local names = vim.tbl_map(function(s)
      return s.name
    end, require('cmp').get_config().sources)
    t.eq({ 'nvim_lsp', 'path', 'buffer' }, names)
  end)
  t.it('R4: the : command line completes paths, then commands', function()
    local names = vim.tbl_map(function(s)
      return s.name
    end, require('cmp.config').cmdline[':'].sources)
    t.eq({ 'path', 'cmdline' }, names)
  end)
end)

t.describe('lsp status file (B44)', function()
  t.it('is written under stdpath("log") after startup, the ENABLED line included', function()
    local path = lsp.log_path()
    t.truthy(vim.startswith(path, require('nvconf.core.paths').normalize(vim.fn.stdpath('log'))), path)
    t.truthy(vim.wait(5000, function()
      return vim.fn.filereadable(path) == 1
    end, 100), 'written')
    local lines = t.read(path)
    t.truthy(lines[#lines]:match('^ENABLED: '), lines[#lines])
  end)
end)

t.describe('quitting while a server starts (N50)', function()
  -- a server that never answers initialize and ignores its closed stdin, as pwsh and jdtls do in
  -- their first seconds: an nvim -l script that only waits (its event loop runs, so it ends on the
  -- SIGTERM a forced stop sends, as they do)
  local HANG_S = 120
  local GONE_WAIT_MS = 5000
  local CHILD_WAIT_MS = 60000
  -- run by a child nvim (this run's config and scratch dirs): start the hanging server on a
  -- buffer, write its process, quit while it is still uninitialized
  local CHILD = [[
local tree = require('nvconf.core.platform').tree
local before = {}
for _, p in ipairs(tree(vim.fn.getpid())) do
  before[p.pid] = true
end
local id = vim.lsp.start({ name = 'nvconf_hang', cmd = { vim.v.progpath, '-l', vim.env.HANG_SCRIPT } })
local client = vim.lsp.get_client_by_id(id)
local started = vim.iter(tree(vim.fn.getpid())):find(function(p)
  return not before[p.pid]
end)
vim.fn.writefile({ vim.json.encode(started or 'none'), tostring(client and client.initialized == true) }, vim.env.HANG_PIDS)
vim.cmd('qa!')
]]
  t.it('is not started any more once nvim quits (N71)', function()
    local start = vim.lsp.start
    vim.api.nvim_exec_autocmds('VimLeavePre', { group = 'nvconf.lsp' })
    local before = #platform.tree(vim.uv.os_getpid())
    local id = vim.lsp.start({ name = 'spec_late', cmd = { vim.v.progpath, '-l', '-' } }, { attach = false })
    vim.lsp.start = start
    t.eq(nil, id)
    t.eq(before, #platform.tree(vim.uv.os_getpid()), 'no process started')
  end)
  t.it('stops it with nvim, so no server process is left behind', function()
    local dir = t.tmpdir('hang')
    local hang, child, out = dir .. '/hang.lua', dir .. '/child.lua', dir .. '/pids'
    t.write(hang, { ('vim.wait(%d)'):format(HANG_S * 1000) })
    t.write(child, vim.split(CHILD, '\n'))
    vim.system({ vim.v.progpath, '--headless', '-c', 'luafile ' .. vim.fn.fnameescape(child) }, {
      env = { HANG_SCRIPT = hang, HANG_PIDS = out },
      stdin = '',
    }):wait(CHILD_WAIT_MS)
    local lines = t.read(out)
    local p = vim.json.decode(lines[1]) ---@type nvconf.Process|string
    t.truthy(type(p) == 'table' and lines[2] == 'false', 'the child started an uninitialized server: ' .. table.concat(lines, ' '))
    local gone = vim.wait(GONE_WAIT_MS, function()
      return not platform.is_running(p)
    end, 100)
    if not gone then
      vim.uv.kill(p.pid, 'sigkill')
    end
    t.truthy(gone, 'the hanging server outlived nvim')
  end)
end)
