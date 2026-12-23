-- The language servers, one row each. nvconf.lsp enables a row's server when its OS flag and
-- setting gate hold and its program is found (and disables it otherwise, also when a plugin
-- enabled it). Everything else about a server lives in its config: nvim-lspconfig's
-- lsp/<name>.lua supplies the defaults, the config's after/lsp/<name>.lua (later on the
-- runtimepath, so it wins) only what differs; a server with nothing to change has no file.
--
-- Adding one: a row here (name = the vim.lsp.config name), after/lsp/<name>.lua when its
-- defaults need changing, a project under tests/fixtures/lsp/ for its check.
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

---@class nvconf.ServerCheck what tests/spec/lsp_servers_spec.lua does with the server
---@field dir string the project under tests/fixtures/lsp/
---@field file string|string[] the file opened, relative to dir (a list: the first one whose
---filetype the server takes, as a setting may change that)
---@field symbol? string hover and go to definition at its last use: the definition is its first
---line (nil: attach only, the server needs a database or has nothing to show)
---@field timeout_ms? integer how long attach and the requests may take (default 30 s)

---@class nvconf.ServerDef
---@field name string the vim.lsp.config name
---@field exe string|string[]|fun():(any, string?) the program on PATH; or candidates in order (names
---on PATH, paths with ~ or env vars): a found path replaces the default cmd's first word; or a
---function returning what it found (read by after/lsp/<name>.lua through nvconf.lsp.found()) or
---nil and why not
---@field os? integer flags.os (default any)
---@field when? nvconf.Gate
---@field why_off? string what :LspServers says when a function gate keeps the row off
---@field skip_paths? string[] buffers whose path holds one of these (any case) get no client
---@field enabled_by? string the plugin/ file that enables the server itself; nvim sources it after the
---config, so a row that is not READY is disabled again after it
---@field exits_with_error? boolean ends with an error code even when asked to end: not reported (tsc
---always does; luals and roslyn, which their exit_timeout stops by force, and jdtls when it takes
---longer than its own)
---@field check? nvconf.ServerCheck

local DOTNET_TOOLS = '~/.dotnet/tools'
local DOWNLOADS = '~/Downloads'
-- roslyn: the dotnet global tool (dotnet tool install --global roslyn-language-server --prerelease),
-- else the language server's nupkg unpacked in Downloads, run by dotnet
local ROSLYN_TOOL = 'roslyn-language-server'
local ROSLYN_TOOL_WINDOWS = { 'roslyn-language-server.exe', 'roslyn-language-server.cmd' }
local ROSLYN_DLL_ENV = 'ROSLYN_LS_DLL'
local ROSLYN_DIR = 'Microsoft.CodeAnalysis.LanguageServer'
local ROSLYN_DLL = 'Microsoft.CodeAnalysis.LanguageServer.dll'
local ROSLYN_RID = platform.is_windows and 'win-x64' or 'linux-x64'
-- PowerShellEditorServices unpacked in Downloads (the release zip), on both systems
local PSES_DIR = 'PowerShellEditorServices'
local PSES_SCRIPT = 'PowerShellEditorServices/Start-EditorServices.ps1'
-- Windows PowerShell 5.1 there (as always), PowerShell 7 elsewhere
local PS_SHELL = platform.is_windows and 'powershell.exe' or 'pwsh'
-- SqlMiniLsp, the user's own SQL server, built under $code_root_dir
local SQLMINI_PROJECT = 'dev/cs/my_csharp/SqlMiniLsp'
local SQLMINI_BUILD = 'bin/Debug'
local SQLMINI_EXE = platform.is_windows and 'SqlMiniLsp.exe' or 'SqlMiniLsp'
local SQLMINI_TFM = '^net(%d+)%.(%d+)$'
local CUSTOM_SQL = { setting = 'UseCustomLspForSql', value = false }
local SKELETON_STUBS = 'skeleton_stubs'
-- Python: ty with ruff, or pyright alone. A PC without ty keeps pyright, whatever the setting says
local PYTHON_SETTING = 'PythonServer'
local PYTHON_SERVERS = settings.PYTHON_SERVERS
local TY = 'ty'
local WITH_TY = { setting = PYTHON_SETTING, value = PYTHON_SERVERS.TY }
-- TypeScript 7 is its own language server (tsc --lsp); the older ones need typescript-language-server
local TSC = 'tsc'
local TSC_SERVER_MAJOR = 7
-- npm's global typescript, seen from its tsc: beside the launcher on Windows, above the script the
-- link leads to elsewhere
local TYPESCRIPT_PACKAGES = { 'node_modules/typescript/package.json', '../package.json' }
-- phpactor on Windows: inside WSL's arch distribution. Every Windows has a wsl.exe on PATH, with or
-- without WSL (N62): WSL's own program says whether it is installed, the registry which
-- distributions there are (25 ms, so asked only then)
local WSL = 'wsl'
local WSL_DISTRO = 'arch'
local WSL_PROGRAM = 'WSL/wsl.exe'
local WSL_DISTROS = { 'reg', 'query', [[HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss]], '/s', '/v', 'DistributionName' }
local WSL_DISTRO_LINE = '^%s*DistributionName%s+REG_SZ%s+(.-)%s*$'
local PHPACTOR = 'phpactor'
-- a JDK for jdtls alone, unpacked under DOWNLOADS (its archive's own dir name: jdk-25.0.5.1+2)
local JDK_DIR = 'lsp'
local JDK_NAME = '^jdk%-(%d+)'
local JDTLS_MIN_JAVA = 25
local SLOW_MS = 120000

---A path with ~ and the env roots expanded.
---@param p string
---@return string
local function expand(p)
  return paths.resolve(p) --[[@as string]]
end

---@return string[]? cmd prefix
---@return string? why not
local function find_roslyn()
  local tools = expand(DOTNET_TOOLS)
  for _, name in ipairs(platform.is_windows and ROSLYN_TOOL_WINDOWS or { ROSLYN_TOOL }) do
    local p = paths.join(tools, name)
    if platform.executable(p) then
      return { p }
    end
  end
  if platform.executable(ROSLYN_TOOL) then
    return { ROSLYN_TOOL }
  end
  local env = paths.env(ROSLYN_DLL_ENV)
  local dll = env and env:match('%.dll$') and env
    or paths.join(expand(DOWNLOADS), ROSLYN_DIR, 'content/LanguageServer', ROSLYN_RID, ROSLYN_DLL)
  if not paths.is_file(dll) then
    return nil, ('no %s tool, no %s'):format(ROSLYN_TOOL, dll)
  end
  if not platform.executable('dotnet') then
    return nil, 'dotnet not on PATH (for ' .. dll .. ')'
  end
  return { 'dotnet', dll }
end

---@return { shell: string, bundle: string, script: string }?
---@return string? why not
local function find_pses()
  local bundle = paths.join(expand(DOWNLOADS), PSES_DIR)
  local script = paths.join(bundle, PSES_SCRIPT)
  if not paths.is_file(script) then
    return nil, 'no ' .. script
  end
  if not platform.executable(PS_SHELL) then
    return nil, PS_SHELL .. ' not on PATH'
  end
  return { shell = PS_SHELL, bundle = bundle, script = script }
end

---The newest build of SqlMiniLsp: bin/Debug/net<major>.<minor>/<exe>, the versions compared as
---numbers (B48: net10.0 is newer than net9.0); a dir without the program (a failed build) is
---passed over.
---@return string[]? cmd prefix
---@return string? why not
function M.find_sqlmini()
  local base = paths.env('code_root_dir') or paths.roots().home
  local build = paths.join(base, SQLMINI_PROJECT, SQLMINI_BUILD)
  local best, best_ver
  for name, kind in vim.fs.dir(build) do
    local major, minor = name:match(SQLMINI_TFM)
    local exe = paths.join(build, name, SQLMINI_EXE)
    if kind == 'directory' and major and platform.executable(exe) then
      local ver = { tonumber(major), tonumber(minor) }
      if not best_ver or ver[1] > best_ver[1] or (ver[1] == best_ver[1] and ver[2] > best_ver[2]) then
        best, best_ver = exe, ver
      end
    end
  end
  if not best then
    return nil, ('no net*/%s under %s'):format(SQLMINI_EXE, build)
  end
  return { best }
end

---Whether WSL is installed with the distribution phpactor runs in.
---@return boolean
---@return string? why not
local function has_wsl_distro()
  local programs = paths.env('ProgramW6432') or paths.env('ProgramFiles')
  if not (programs and paths.is_file(paths.join(programs, WSL_PROGRAM))) then
    return false, 'WSL is not installed'
  end
  for _, line in ipairs(platform.run(WSL_DISTROS).lines) do
    if line:match(WSL_DISTRO_LINE) == WSL_DISTRO then
      return true
    end
  end
  return false, 'no WSL distribution named ' .. WSL_DISTRO
end

---@return string[]? cmd prefix
---@return string? why not
function M.find_phpactor()
  local why
  if platform.is_windows then
    local has
    has, why = has_wsl_distro()
    if has then
      return { WSL, '-d', WSL_DISTRO, PHPACTOR }
    end
  end
  if platform.executable(PHPACTOR) then
    return { vim.fn.exepath(PHPACTOR) }
  end
  return nil, PHPACTOR .. ' not on PATH' .. (why and ', ' .. why or '')
end

---The newest JDK jdtls can run on under ~/Downloads/lsp, for a PC whose own Java is older and has
---to stay so (jdtls exits with code 13 on it). nil: none there, jdtls takes $JAVA_HOME or PATH.
---@param dir? string default ~/Downloads/lsp
---@return string?
function M.find_jdk(dir)
  dir = dir or paths.join(expand(DOWNLOADS), JDK_DIR)
  local best, best_version
  for name, kind in vim.fs.dir(dir) do
    local version = tonumber(name:match(JDK_NAME))
    if kind == 'directory' and version and version >= JDTLS_MIN_JAVA and (not best_version or version > best_version) then
      best, best_version = paths.join(dir, name), version
    end
  end
  return best
end

---The global tsc when it is a language server itself. Its version comes from its package.json: asking
---tsc would cost a program start at every nvim start.
---@param tsc? string default the one on PATH
---@return string?
---@return string? why not
function M.find_tsc(tsc)
  tsc = tsc or vim.fn.exepath(TSC)
  if tsc == '' then
    return nil, TSC .. ' not on PATH'
  end
  local dir = vim.fs.dirname(vim.uv.fs_realpath(tsc) or tsc)
  for _, package in ipairs(TYPESCRIPT_PACKAGES) do
    local file = vim.fs.normalize(paths.join(dir, package))
    if paths.is_file(file) then
      local ok, info = pcall(vim.json.decode, table.concat(paths.read_lines(file) or {}, '\n'))
      local version = ok and type(info) == 'table' and tostring(info.version) or '?'
      if (tonumber(version:match('^(%d+)')) or 0) >= TSC_SERVER_MAJOR then
        return tsc
      end
      return nil, ('TypeScript %s is no language server (%d or later is)'):format(version, TSC_SERVER_MAJOR)
    end
  end
  return nil, 'no package.json of ' .. tsc
end

---@type nvconf.ServerDef[]
M.list = {
  { name = 'luals', exe = 'lua-language-server', exits_with_error = true, check = { dir = 'lua', file = 'main.lua', symbol = 'greet' } },
  { name = 'ty', exe = TY, when = WITH_TY, check = { dir = 'python', file = 'main.py', symbol = 'greet' } },
  { name = 'ruff', exe = 'ruff', when = WITH_TY, check = { dir = 'python', file = 'main.py' } },
  {
    name = 'pyright',
    exe = 'pyright-langserver',
    when = function()
      return settings.get(PYTHON_SETTING) == PYTHON_SERVERS.PYRIGHT or not platform.executable(TY)
    end,
    why_off = PYTHON_SETTING .. ' is ' .. PYTHON_SERVERS.TY,
    check = { dir = 'python', file = 'main.py', symbol = 'greet' },
  },
  { name = 'clangd', exe = 'clangd', check = { dir = 'c', file = 'main.c', symbol = 'greet' } },
  { name = 'gopls', exe = 'gopls', check = { dir = 'go', file = 'main.go', symbol = 'greet' } },
  { name = 'rust_analyzer', exe = 'rust-analyzer', check = { dir = 'rust', file = 'src/main.rs', symbol = 'greet', timeout_ms = SLOW_MS } },
  {
    name = 'roslyn',
    exe = find_roslyn,
    exits_with_error = true,
    skip_paths = { SKELETON_STUBS },
    enabled_by = 'roslyn.nvim/plugin/roslyn.lua',
    check = { dir = 'cs', file = 'Program.cs', symbol = 'Greet', timeout_ms = SLOW_MS },
  },
  -- scoop's jdtls.exe runs python, which runs java
  { name = 'jdtls', exe = 'jdtls', exits_with_error = true, check = { dir = 'java', file = 'src/main/java/demo/Main.java', symbol = 'greet', timeout_ms = SLOW_MS } },
  { name = 'tsc', exe = M.find_tsc, exits_with_error = true, check = { dir = 'ts', file = 'main.ts', symbol = 'greet' } },
  {
    name = 'ts_ls',
    exe = 'typescript-language-server',
    when = function()
      return M.find_tsc() == nil
    end,
    why_off = 'TypeScript 7 has its own server (tsc)',
    check = { dir = 'ts', file = 'main.ts', symbol = 'greet' },
  },
  { name = 'bashls', exe = 'bash-language-server', check = { dir = 'sh', file = 'main.sh', symbol = 'greet' } },
  { name = 'yamlls', exe = 'yaml-language-server', check = { dir = 'yaml', file = 'main.yaml' } },
  -- npm's vscode-langservers-extracted
  { name = 'jsonls', exe = 'vscode-json-language-server', check = { dir = 'json', file = 'main.json' } },
  { name = 'html', exe = 'vscode-html-language-server', check = { dir = 'html', file = 'main.html' } },
  { name = 'cssls', exe = 'vscode-css-language-server', check = { dir = 'css', file = 'main.css' } },
  { name = 'phpactor', exe = M.find_phpactor, check = { dir = 'php', file = 'main.php', symbol = 'greet' } },
  {
    name = 'fsautocomplete',
    exe = { 'fsautocomplete', DOTNET_TOOLS .. '/fsautocomplete' },
    check = { dir = 'fsharp', file = 'main.fsx', symbol = 'greet', timeout_ms = SLOW_MS },
  },
  { name = 'powershell_es', exe = find_pses, check = { dir = 'ps1', file = 'main.ps1', symbol = 'Get-Greeting', timeout_ms = SLOW_MS } },
  -- the SQL servers: sqls, or with UseCustomLspForSql the user's SqlMiniLsp for sql buffers
  -- (otherwise SqlMiniLsp serves only *.csql files, for trying it out)
  { name = 'sqls', exe = 'sqls', when = CUSTOM_SQL, check = { dir = 'sql', file = 'main.sql' } },
  { name = 'sqlmini', exe = M.find_sqlmini, check = { dir = 'sql', file = { 'main.sql', 'main.csql' } } },
}

---@param name string
---@return nvconf.ServerDef?
function M.get(name)
  for _, s in ipairs(M.list) do
    if s.name == name then
      return s
    end
  end
  return nil
end

return M
