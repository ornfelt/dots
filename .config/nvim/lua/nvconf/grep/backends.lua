-- The four programs behind nvconf.grep, as argument lists: ripgrep, git grep and grep (run in list
-- form, no shell) and vim's own :vimgrep (an Ex command). Each gets the same scope, so switching
-- the backend changes the speed and the regex dialect (vim's for vimgrep, ERE for the others),
-- not the files searched. Pure functions: nothing here runs a search.
--
--   local backends = require('nvconf.grep.backends')
--   local argv, cwd = backends.ripgrep('foo', { recursive = true }, { root = '/src', repo = false })
--   local file, lnum, col, text = backends.parse('C:/x/a.lua:3:7:foo', true, '/src')
local constants = require('nvconf.core.constants')
local paths = require('nvconf.core.paths')

local M = {}

local GIT_DIR = '.git'
local DOT = '.*'

---@class nvconf.GrepScope
---@field git? boolean from the git root of the cwd; outside a repo the cwd, code files only
---@field recursive? boolean subdirectories too (else the root's own files)
---@field hidden? boolean dot files too
---@field everything? boolean ignored and untracked files too (dot files included)
---@field ext? 'current' only files with the current file's extension

---@class nvconf.GrepTarget
---@field root string where the search starts: normalized, no trailing slash
---@field repo boolean a git scope inside a work tree: .gitignore applies, git lists the files
---@field extensions? string[] only these extensions

---Whether a search ignores case: 'ignorecase', and with 'smartcase' only while the pattern has no
---capital (the form every external program understands; vimgrep reads the options itself).
---@param pattern string
---@return boolean
function M.ignore_case(pattern)
  if not vim.o.ignorecase then
    return false
  end
  return not (vim.o.smartcase and pattern:match('%u'))
end

---@param scope nvconf.GrepScope
---@return boolean
local function with_dot_files(scope)
  return scope.hidden or scope.everything or false
end

---The 'wildignore' patterns (vim file patterns, where '*' crosses directories).
---@return string[]
local function wildignore()
  local ok, list = pcall(function()
    return vim.opt.wildignore:get()
  end)
  return ok and type(list) == 'table' and list or {}
end

---ripgrep: --vimgrep prints file:line:col:text. Returns the argv and the dir to run it in.
---@param pattern string
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return string[] argv, string cwd
function M.ripgrep(pattern, scope, target)
  local argv = { 'rg', '--vimgrep', '--no-heading', '--color=never', '--no-messages' }
  table.insert(argv, M.ignore_case(pattern) and '--ignore-case' or '--case-sensitive')
  if not scope.recursive then
    table.insert(argv, '--max-depth=1')
  end
  -- .gitignore only counts for a git scope inside a repo, and not when everything is asked for
  if scope.everything or not target.repo then
    table.insert(argv, '--no-ignore')
  end
  if with_dot_files(scope) then
    table.insert(argv, '--hidden')
  end
  table.insert(argv, '--glob=!' .. GIT_DIR .. '/')
  for _, ext in ipairs(target.extensions or {}) do
    table.insert(argv, '--glob=*.' .. ext)
  end
  if not with_dot_files(scope) then
    -- an explicit --glob overrides ripgrep's own hidden-file filter: spell the dot files out
    table.insert(argv, '--glob=!' .. DOT)
  end
  for _, p in ipairs(wildignore()) do
    -- a ripgrep glob uses ** where a wildignore pattern with a / uses *
    table.insert(argv, '--glob=!' .. (p:find('/') and p:gsub('%*+', '**') or p))
  end
  vim.list_extend(argv, { '-e', pattern, target.root })
  return argv, target.root
end

---git grep, run in the root (its paths are relative to it). --no-index searches a plain dir: a
---cwd scope, or a git scope outside a repo. Paths unquoted (constants.GIT, N20).
---@param pattern string
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return string[] argv, string cwd
function M.gitgrep(pattern, scope, target)
  local argv = vim.list_extend(vim.list_slice(constants.GIT), { '--no-pager', 'grep', '--line-number', '--column', '--no-color', '-I', '-E' })
  if M.ignore_case(pattern) then
    table.insert(argv, '--ignore-case')
  end
  if not target.repo then
    table.insert(argv, '--no-index')
  elseif scope.everything then
    -- --untracked fails with submodule.recurse set in the git config (N21)
    vim.list_extend(argv, { '--untracked', '--no-exclude-standard', '--no-recurse-submodules' })
  end
  vim.list_extend(argv, { '-e', pattern, '--' })
  if target.extensions then
    for _, ext in ipairs(target.extensions) do
      table.insert(argv, (scope.recursive and '*.' or ':(glob)*.') .. ext)
    end
  elseif not scope.recursive then
    table.insert(argv, ':(glob)*')
  end
  if not with_dot_files(scope) then
    vim.list_extend(argv, { ':(exclude)' .. DOT, ':(exclude)*/' .. DOT })
  end
  for _, p in ipairs(wildignore()) do
    -- a pathspec's * crosses dirs like vim's, but a leading */ still wants a dir: add the top form
    table.insert(argv, ':(exclude)' .. p)
    local top = p:match('^%*/(.+)$')
    if top then
      table.insert(argv, ':(exclude)' .. top)
    end
  end
  return argv, target.root
end

---Whether a file matches a 'wildignore' pattern (by its name or its whole path, as vim's own
---expansion matches them).
---@param path string
---@return boolean
local function wildignored(path)
  for _, p in ipairs(wildignore()) do
    local re = vim.regex(vim.fn.glob2regpat(p))
    if re:match_str(path) or re:match_str(vim.fs.basename(path)) then
      return true
    end
  end
  return false
end

---The files directly in root, sorted (grep has no depth limit: a top-level search names them);
---'wildignore' applied as vim's glob would.
---@param root string
---@param extensions? string[]
---@param dot_files boolean
---@return string[]
local function toplevel_files(root, extensions, dot_files)
  local files = {}
  for name, kind in vim.fs.dir(root) do
    local path = paths.join(root, name)
    local file = kind == 'file' or (kind == 'link' and paths.is_file(path))
    local ext = name:match('%.([^.]+)$')
    if file and (dot_files or name:sub(1, 1) ~= '.') and (not extensions or vim.tbl_contains(extensions, ext)) and not wildignored(path) then
      table.insert(files, path)
    end
  end
  table.sort(files)
  return files
end

---grep (no git awareness: a git scope walks the root as a cwd scope does). A recursive search runs
---in the root with no dir operand: GNU grep applies --exclude-dir=.* to a named dir too, so a root
---named .config was skipped whole (B110). nil when a top-level search has no files.
---@param pattern string
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return string[]? argv, string cwd
function M.grep(pattern, scope, target)
  local argv = { 'grep', '--line-number', '--with-filename', '--binary-files=without-match', '--no-messages', '-E' }
  if M.ignore_case(pattern) then
    table.insert(argv, '--ignore-case')
  end
  if not scope.recursive then
    local files = toplevel_files(target.root, target.extensions, with_dot_files(scope))
    if #files == 0 then
      return nil, target.root
    end
    vim.list_extend(argv, { '-e', pattern })
    return vim.list_extend(argv, files), target.root
  end
  table.insert(argv, '--recursive')
  -- every --include before the excludes: grep reads them as one ordered list
  for _, ext in ipairs(target.extensions or {}) do
    table.insert(argv, '--include=*.' .. ext)
  end
  table.insert(argv, '--exclude-dir=' .. GIT_DIR)
  if not with_dot_files(scope) then
    vim.list_extend(argv, { '--exclude-dir=' .. DOT, '--exclude=' .. DOT })
  end
  for _, p in ipairs(wildignore()) do
    -- grep takes a dir name or a file pattern, never a path pattern
    local dir = p:match('^%*/(.+)/%*$')
    table.insert(argv, dir and ('--exclude-dir=' .. dir) or ('--exclude=' .. p))
  end
  vim.list_extend(argv, { '-e', pattern })
  return argv, target.root
end

---One output line: file:line:col:text (ripgrep, git grep) or file:line:text (grep, column 1); a
---Windows drive kept out of the ':' split; a relative path joined to root.
---@param line string
---@param with_column boolean
---@param root string
---@return string? file, integer lnum, integer col, string text
function M.parse(line, with_column, root)
  local drive, rest = line:match('^(%a:[/\\])(.*)$')
  if not drive then
    drive, rest = '', line
  end
  local file, lnum, col, text
  if with_column then
    file, lnum, col, text = rest:match('^(.-):(%d+):(%d+):(.*)$')
  else
    file, lnum, text = rest:match('^(.-):(%d+):(.*)$')
    col = 1
  end
  if not file or file == '' then
    return nil, 0, 0, ''
  end
  file = drive .. file
  if not paths.is_absolute(file) then
    file = paths.join(root, file)
  end
  return file, tonumber(lnum) --[[@as integer]], tonumber(col) --[[@as integer]], text
end

---The git ls-files arguments that list a git scope's files (vimgrep searches them).
---@param scope nvconf.GrepScope
---@return string[]
function M.ls_files_args(scope)
  if scope.everything then
    return { 'ls-files', '--cached', '--others' }
  elseif not scope.recursive then
    return { 'ls-files', '--', ':(glob)*' }
  elseif not scope.hidden then
    return { 'ls-files', '--', ':(exclude)' .. DOT, ':(exclude)*/' .. DOT }
  end
  return { 'ls-files' }
end

---:vimgrep's file arguments outside a repo: wildcards under the root (which also makes
---'wildignore' apply), the root's own characters escaped.
---@param scope nvconf.GrepScope
---@param target nvconf.GrepTarget
---@return string[]
function M.vimgrep_globs(scope, target)
  local suffix = '*'
  local exts = target.extensions
  if exts then
    suffix = #exts == 1 and ('*.' .. exts[1]) or ('*.{' .. table.concat(exts, ',') .. '}')
  end
  local base = paths.ex(target.root) .. '/' .. (scope.recursive and '**/' or '')
  local args = { base .. suffix }
  if with_dot_files(scope) then
    -- vim's ** does not enter a dot dir: this reaches the dot files of the dirs it visits
    table.insert(args, base .. '.' .. suffix)
  end
  return args
end

---The :vimgrep command line for a pattern and its file arguments (already escaped). The pattern
---goes in /.../ with its own / escaped; a | stays part of it (B108: not a bug).
---@param pattern string
---@param files string[]
---@return string
function M.vimgrep_command(pattern, files)
  return ('vimgrep /%s/g %s'):format((pattern:gsub('/', '\\/')), table.concat(files, ' '))
end

return M
