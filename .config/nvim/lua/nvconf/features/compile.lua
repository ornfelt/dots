-- <M-x>: saves the file, then builds and / or runs it by filetype with :! commands (Linux and mac
-- time the run), a SQL file through the SqlExec runner (nvconf.features.sql_exec); with
-- PrioritizeBuildScript on, a ./build.sh (./build.ps1 on Windows) in the cwd runs instead for the
-- filetypes of a project. <M-X>, not on Windows: chmod +x on the file.
--
-- The commands are data (RUNNERS): {%...} is the file through expand() ({%}, {%<}, {%:p:r}, ...),
-- relative to the cwd unless it asks for the full path (:p), quoted for the shell only when it needs
-- it (B68: a space or # in a name), and text right after a placeholder ({%:r}.exe) belongs to the
-- same word. A multi-step command stops at a failed step, so a failed build never runs the previous
-- binary (B66).
local command = require('nvconf.core.command').command
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

local SETTING = 'PrioritizeBuildScript'
local PLACEHOLDER = '{(%%[^}]*)}(%S*)' -- {%:p:r} and any text right after it
local PACKAGE_JSON = './package.json'
local MSG_NOT_CONFIGURED = 'Compilation of %s extensions not configured..'
local MSG_GRIP = 'grip: previewing %s in the browser (stopped when nvim exits or on the next <M-x> here)'

-- the build script and how it runs, per OS
M.BUILD_SCRIPT = platform.is_windows and { file = './build.ps1', cmd = table.concat(platform.POWERSHELL_FILE, ' ') .. ' build.ps1' }
  or { file = './build.sh', cmd = 'bash ./build.sh' }
-- the filetypes of a project that has a build script
M.BUILD_SCRIPT_FILETYPES = {
  'c', 'cpp', 'cs', 'css', 'go', 'h', 'hpp', 'html', 'java', 'js', 'javascript', 'jsx',
  'javascriptreact', 'lua', 'php', 'py', 'python', 'rs', 'rust', 'ts', 'typescript', 'tsx',
  'typescriptreact', 'zig',
}

---@class nvconf.Runner
---@field unix? string[] the :! commands on Linux and mac
---@field windows? string[] on Windows
---@field all? string[] on any OS
---@field run? fun() a runner of its own instead of :! commands

local TS_FILE = { unix = { 'tsc {%:p} && time node {%:p:r}.js' }, windows = { 'tsc {%:p}', 'node {%:p:r}.js' } }
local TS_PROJECT = { unix = { 'time npm start' }, windows = { 'npm start' } }
local DOTNET = { all = { 'dotnet build && dotnet run' } }

---@type table<string, nvconf.Runner> filetype -> how <M-x> runs it
M.RUNNERS = {
  -- the libraries after the source, or the linker drops them (B66)
  c = { unix = { 'gcc -Wall {%} -o {%<} -lm -lcurl', 'time {%:p:r}' }, windows = { 'gcc -Wall {%} -o {%<}', '{%:r}.exe' } },
  cpp = {
    unix = { 'g++ -O2 -Wall {%} -o {%<} -std=c++17 -lcurl -lcpprest -lcrypto -lssl -lpthread', 'time {%:p:r}' },
    windows = { 'g++ -O2 -Wall {%} -o {%<} -std=c++17 -pthread', '{%:r}.exe' },
  },
  java = { unix = { 'time java {%}' }, windows = { 'javac {%}', 'java -cp {%:p:h} {%:t:r}' } },
  sh = { unix = { 'time bash {%}' } }, -- Windows: below
  python = { unix = { 'time python {%}' }, windows = { 'python {%}' } },
  php = { unix = { 'time php {%}' }, windows = { 'php {%}' } },
  javascript = { unix = { 'time node {%}' }, windows = { 'node {%}' } },
  -- with a package.json in the cwd the project starts instead (see run())
  typescript = TS_FILE,
  -- `go build <name>` asks for a package of that name: it never built anything (B69)
  go = { unix = { 'time go run {%}' }, windows = { 'go run {%}' } },
  rust = { all = { 'cargo build && cargo run' } },
  lua = { unix = { 'time lua {%}' }, windows = { 'lua {%}' } },
  cs = DOTNET,
  fsharp = DOTNET,
  vb = DOTNET,
  sql = {
    run = function()
      require('nvconf.features.sql_exec').run()
    end,
  },
}
-- filetypes run the way another one is (some are only extensions, kept from the old list)
local SAME_AS = {
  javascriptreact = 'javascript',
  jsx = 'javascript',
  typescriptreact = 'typescript',
  tsx = 'typescript',
  fs = 'fsharp',
  fsx = 'fsharp',
  plaintex = 'tex',
  mkd = 'markdown',
  mk = 'markdown',
}

---The file a placeholder stands for, relative to the cwd (:.) unless it asks for the full path (:p).
---A buffer opened by the full path may keep that as its name, so % alone is not always relative (N82).
---@param mods string %, %<, %:p:r, ...
---@return string
local function placeholder_file(mods)
  mods = mods:gsub('^%%<$', '%%:r') -- the same, and it takes more modifiers
  if not mods:find('^%%:p') then
    mods = mods:gsub('^%%', '%%:.')
  end
  return vim.fn.expand(mods)
end

---A command template with its placeholders filled in.
---@param template string
---@return string
function M.expand(template)
  return (template:gsub(PLACEHOLDER, function(mods, rest)
    return paths.shell(placeholder_file(mods) .. rest, true)
  end))
end

---Runs fn with a cwd cmd.exe can work in: on a UNC path it falls back to C:/Windows and finds no
---file (N67), so a share mapped to a drive (the work PC's H:) is entered by its drive meanwhile.
---@generic T
---@param fn fun(): T
---@return T
local function in_drive_cwd(fn)
  local cwd = paths.cwd()
  local dir = platform.is_windows and paths.is_unc(cwd) and paths.to_drive(cwd) or cwd
  if dir == cwd then
    return fn()
  end
  vim.fn.chdir(dir)
  local ok, res = pcall(fn)
  vim.fn.chdir(cwd)
  if not ok then
    error(res, 0)
  end
  return res
end

---Runs :! commands in order, stopping at the first that fails. False when one did.
---@param cmds string[]
---@return boolean
local function run_all(cmds)
  for _, c in ipairs(cmds) do
    local ok, err = pcall(vim.cmd, '!' .. M.expand(c))
    if not ok then
      log.error(log.vim_message(err))
      return false
    end
    if vim.v.shell_error ~= 0 then
      return false
    end
  end
  return true
end

---@param r nvconf.Runner
---@return string[]?
local function commands_of(r)
  return r.all or (platform.is_windows and r.windows or r.unix)
end

---@param cmds string[]
---@return boolean
local function bang(cmds)
  return in_drive_cwd(function()
    return run_all(cmds)
  end)
end

local grips = {} ---@type table<string, vim.SystemObj> file -> its grip

---Markdown: grip serves the file and opens it in the browser, in the background (B70: it served
---the cwd's README and nvim waited until it was stopped).
local function preview_markdown()
  local file = vim.api.nvim_buf_get_name(0)
  if grips[file] then
    platform.stop(grips[file])
  end
  if vim.tbl_isempty(grips) then
    local au = require('nvconf.core.autocmd')
    au.autocmd('VimLeavePre', {
      group = au.augroup('nvconf.compile.grip'),
      callback = function()
        for _, p in pairs(grips) do
          platform.stop(p)
        end
      end,
      desc = 'Stop the markdown previews (grip) when nvim exits',
    })
  end
  local proc
  proc = platform.run_async({ 'grip', file, '--browser' }, {}, function(res)
    if grips[file] == proc then
      grips[file] = nil
    end
    if res.code < 0 then
      log.warn('grip: ' .. res.stderr)
    end
  end)
  if proc then
    grips[file] = proc
    log.info(MSG_GRIP:format(vim.fn.fnamemodify(file, ':t')))
  end
end
M.RUNNERS.markdown = { run = preview_markdown }

---LaTeX: pdflatex, then (Linux / mac) zathura on the pdf unless one already shows it.
local function typeset()
  if not bang({ 'pdflatex {%}' }) or platform.is_windows then
    return
  end
  local pdf = vim.fn.expand('%:p:r') .. '.pdf'
  for _, line in ipairs(platform.run({ 'pgrep', '-af', 'zathura' }).lines) do
    if line:find(pdf, 1, true) then
      return
    end
  end
  bang({ 'zathura {%:p:r}.pdf &' })
end
M.RUNNERS.tex = { run = typeset }

-- html: the system's default browser on every OS (R32: `firefox % &` named one browser, and
-- firefox is not on PATH on Windows)
M.RUNNERS.html = {
  run = function()
    require('nvconf.features.paths').open_external(vim.api.nvim_buf_get_name(0))
  end,
}
for ft, like in pairs(SAME_AS) do
  M.RUNNERS[ft] = M.RUNNERS[like]
end

-- a shell script on Windows: Git's bash; cmd's `time` is the clock, not a timer (N65)
if platform.is_windows then
  M.RUNNERS.sh = {
    run = function()
      bang({ paths.shell(platform.bash(), true) .. ' {%}' })
    end,
  }
end

---<M-x>: save, then the build script or the filetype's runner.
function M.run()
  local ok, err = pcall(vim.cmd.write)
  if not ok then
    log.error(log.vim_message(err))
    return
  end
  local ft = vim.bo.filetype
  if settings.get(SETTING) and vim.tbl_contains(M.BUILD_SCRIPT_FILETYPES, ft) and vim.fn.filereadable(M.BUILD_SCRIPT.file) == 1 then
    bang({ M.BUILD_SCRIPT.cmd })
    return
  end
  local r = M.RUNNERS[ft]
  if r == M.RUNNERS.typescript and vim.fn.filereadable(PACKAGE_JSON) == 1 then
    r = TS_PROJECT
  end
  if not r then
    print(MSG_NOT_CONFIGURED:format(ft))
  elseif r.run then
    r.run()
  else
    bang(commands_of(r) or {})
  end
end

---<M-X>: the file gets the executable bit.
function M.make_executable()
  local file = vim.api.nvim_buf_get_name(0)
  local res = platform.run({ 'chmod', '+x', file })
  if res.ok then
    log.info('chmod +x ' .. vim.fn.fnamemodify(file, ':t'))
  else
    log.error('chmod +x failed: ' .. vim.trim(res.stderr))
  end
end

function M.setup()
  keymap.map('<M-x>', M.run, { mode = F.mode.NX, desc = 'Save, then build and run the file by filetype (SQL: the line or the selection through SqlExec)' })
  keymap.map('<M-S-X>', M.make_executable, { os = F.os.UNIX, desc = 'chmod +x on the file' }) -- no such bit on Windows (R36)
  command('CompileRun', M.run, { desc = 'What the Alt-x key does: save, then build and run the file by filetype' })
end

return M
