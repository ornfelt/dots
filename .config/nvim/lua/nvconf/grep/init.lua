-- The search keys: each asks for a pattern (the word under the cursor or the selection filled in),
-- searches with the program the GrepBackend setting names (vimgrep, ripgrep, git grep or grep;
-- :CycleGrepBackend), fills the quickfix list and jumps to the first hit. The keys differ in where
-- they search (the cwd or the git root), how deep (subdirectories or the top level) and which
-- files (dot files, ignored files, one extension); every backend gets the same scope
-- (nvconf.grep.backends).
--
--   local grep = require('nvconf.grep')
--   grep.run('setqflist', grep.SCOPES.git)          -- no prompt: true when something was found
--   grep.search(grep.SCOPES.cwd_ext)                -- the prompt, as the keys do
local backends = require('nvconf.grep.backends')
local constants = require('nvconf.core.constants')
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

local SETTING = 'GrepBackend'
local B = settings.GREP_BACKENDS
-- fill the prompt with the word under the cursor (or the selection); false: an empty prompt
local USE_WORD_UNDER_CURSOR = true
-- what a git scope searches outside a repo: the cwd, files with these extensions
local CODE_EXTENSIONS = { 'c', 'cpp', 'cs', 'css', 'go', 'h', 'hpp', 'html', 'java', 'js', 'jsx', 'json', 'lua', 'php', 'py', 'rs', 'sql', 'ts', 'tsx', 'xml', 'zig' }
local NO_EXTENSION = 'txt' -- the current-extension scope in a file without one
local CODE_LABEL = 'code files'
-- an external search may take long on a big tree; past this it is stopped
local TIMEOUT_MS = 120000
-- ripgrep, git grep and grep exit 1 when nothing matched, 2 and up on an error
local EXIT_NO_MATCH = 1
local VISUAL_MODES = { v = true, V = true, ['\22'] = true }
local MSG_NO_MATCH = 'No match: %s'
local MSG_PARTIAL = '%s could not read every file (exit %d): the hits found are listed'

---@type table<string, nvconf.GrepScope>
M.SCOPES = {
  cwd = { recursive = true },
  cwd_hidden = { recursive = true, hidden = true },
  cwd_ext = { recursive = true, ext = 'current' },
  cwd_top = { hidden = true },
  git = { git = true, recursive = true },
  git_hidden = { git = true, recursive = true, hidden = true },
  git_all = { git = true, recursive = true, everything = true },
  git_top = { git = true, hidden = true },
}

---Where a scope searches and which files.
---@param scope nvconf.GrepScope
---@return nvconf.GrepTarget
function M.target(scope)
  local cwd = paths.strip_slash(paths.cwd())
  local root, repo = cwd, false
  if scope.git then
    local git_root = paths.git_root(cwd)
    root, repo = git_root and paths.strip_slash(git_root) or cwd, git_root ~= nil
  end
  local extensions
  if scope.ext == 'current' then
    local ext = vim.fn.expand('%:e')
    extensions = { ext ~= '' and ext or NO_EXTENSION }
  elseif scope.git and not repo then
    extensions = CODE_EXTENSIONS
  end
  return { root = root, repo = repo, extensions = extensions }
end

---The prompt's default: the selection when it is on one line (a V selection: the line, trimmed),
---else the word under the cursor (B107: read with getregion, so a multibyte last character stays
---whole).
---@return string
function M.default_text()
  if not USE_WORD_UNDER_CURSOR then
    return ''
  end
  local mode = vim.fn.mode()
  if VISUAL_MODES[mode] then
    local lines = vim.fn.getregion(vim.fn.getpos('v'), vim.fn.getpos('.'), { type = mode })
    if #lines == 1 then
      return mode == 'V' and vim.trim(lines[1]) or lines[1]
    end
  end
  return vim.fn.expand('<cword>')
end

---The prompt: the backend and what it searches ("ripgrep git *.lua top-level +hidden: ").
---@param backend string
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return string
function M.label(backend, scope, target)
  local parts = { backend, target.repo and 'git' or 'cwd' }
  if scope.ext == 'current' then
    table.insert(parts, '*.' .. target.extensions[1])
  elseif target.extensions then
    table.insert(parts, CODE_LABEL)
  end
  if not scope.recursive then
    table.insert(parts, 'top-level')
  end
  if scope.everything then
    table.insert(parts, '+ignored')
  elseif scope.hidden then
    table.insert(parts, '+hidden')
  end
  return table.concat(parts, ' ') .. ': '
end

---Hits into a new quickfix list titled title, then the first one.
---@param items table[]
---@param title string
local function show(items, title)
  vim.fn.setqflist({}, ' ', { title = title, items = items })
  vim.cmd.cfirst()
end

---Runs ripgrep, git grep or grep; the hits go to the quickfix list. Exit 2 with hits keeps them
---(B109: one unreadable file used to drop every hit).
---@param argv string[]?
---@param cwd string
---@param with_column boolean
---@param pattern string
---@return boolean found
local function run_external(argv, cwd, with_column, pattern)
  local log = require('nvconf.core.log')
  if not argv then
    log.warn(MSG_NO_MATCH:format(pattern))
    return false
  end
  local title = table.concat(argv, ' ')
  log.debug(title)
  local res = platform.run(argv, { cwd = cwd, timeout = TIMEOUT_MS })
  local items = {}
  for _, line in ipairs(res.lines) do
    local file, lnum, col, text = backends.parse(line, with_column, cwd)
    if file then
      table.insert(items, { filename = file, lnum = lnum, col = col, text = text })
    end
  end
  if res.code > EXIT_NO_MATCH or res.code < 0 then
    if #items == 0 then
      local err = vim.trim(res.stderr ~= '' and res.stderr or res.stdout)
      log.error(('%s (exit %d)%s'):format(argv[1], res.code, err ~= '' and (': ' .. err) or ''))
      return false
    end
    log.warn(MSG_PARTIAL:format(argv[1], res.code))
  end
  if #items == 0 then
    log.warn(MSG_NO_MATCH:format(pattern))
    return false
  end
  show(items, title)
  return true
end

---Runs :vimgrep. A git scope inside a repo searches the files git lists (no :lcd left behind,
---N19; names unquoted, N20); elsewhere wildcards under the root. g: every match of a line; no j,
---so it jumps to the first.
---@param pattern string
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return boolean found
local function run_vimgrep(pattern, scope, target)
  local log = require('nvconf.core.log')
  local files
  if target.repo then
    local res = platform.run(vim.list_extend(vim.list_slice(constants.GIT), backends.ls_files_args(scope)), { cwd = target.root, timeout = TIMEOUT_MS })
    if not res.ok then
      log.error('git ls-files: ' .. vim.trim(res.stderr))
      return false
    end
    files = vim.tbl_map(function(name)
      return paths.ex(paths.join(target.root, name))
    end, res.lines)
    if #files == 0 then
      log.warn(MSG_NO_MATCH:format(pattern))
      return false
    end
  else
    files = backends.vimgrep_globs(scope, target)
  end
  local cmd = backends.vimgrep_command(pattern, files)
  log.debug(cmd)
  local ok, err = pcall(vim.cmd, cmd)
  if not ok then
    log.warn(tostring(err):match('E%d+:[^\n]*') or tostring(err))
    return false
  end
  return true
end

---Searches for pattern in a scope with a backend (default: the GrepBackend setting); returns
---whether anything was found (the quickfix list filled, the first hit open).
---@param pattern string as typed: a regex of the backend's dialect
---@param scope nvconf.GrepScope
---@param backend? string
---@return boolean
function M.run(pattern, scope, backend)
  backend = backend or settings.get(SETTING) --[[@as string]]
  local target = M.target(scope)
  if backend == B.RIPGREP then
    return run_external(backends.ripgrep(pattern, scope, target), target.root, true, pattern)
  elseif backend == B.GITGREP then
    local argv, cwd = backends.gitgrep(pattern, scope, target)
    return run_external(argv, cwd, true, pattern)
  elseif backend == B.GREP then
    local argv, cwd = backends.grep(pattern, scope, target)
    return run_external(argv, cwd, false, pattern)
  end
  return run_vimgrep(pattern, scope, target)
end

---Asks for the pattern (labelled with the backend and scope), then searches. An empty answer or
---<Esc> does nothing.
---@param scope nvconf.GrepScope
function M.search(scope)
  local backend = settings.get(SETTING) --[[@as string]]
  local target = M.target(scope)
  vim.ui.input({ prompt = M.label(backend, scope, target), default = M.default_text() }, function(input)
    if input and input ~= '' then
      M.run(input, scope, backend)
    end
  end)
end

-- the keys, in normal and visual mode (the selection fills the prompt); not select mode, where typing
-- replaces the selection (R20)
local KEYS = {
  { '<M-f>', 'cwd', 'Grep every file below the cwd' },
  { '<M-F>', 'cwd_hidden', 'Grep every file below the cwd, dot files included' },
  { '<M-C-f>', 'cwd_ext', "Grep the files below the cwd with the current file's extension" },
  { '<M-C-d>', 'cwd_top', "Grep the cwd's own files (no subdirectories), dot files included" },
  { '<M-g>', 'git', 'Grep the files of the git repo around the cwd (outside one: code files below the cwd)' },
  { '<M-G>', 'git_hidden', "Grep the git repo's files, dot files included" },
  { '<M-C-g>', 'git_all', "Grep the git repo's files, ignored and untracked ones included" },
  { '<M-C-r>', 'git_top', "Grep the git root's own files (no subdirectories), dot files included" },
}

function M.setup()
  for _, k in ipairs(KEYS) do
    local scope = M.SCOPES[k[2]]
    keymap.map(k[1], function()
      M.search(scope)
    end, { mode = flags.mode.NX, desc = k[3] })
  end
end

return M
