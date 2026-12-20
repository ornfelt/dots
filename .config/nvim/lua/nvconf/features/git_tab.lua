-- A file as it is on another branch or at another commit, read with `git show` into a scratch
-- buffer named <repo root>/<ref>:<path> (no temp files, I33): read only, gone when hidden; the
-- same ref and file again goes back to its buffer (B76). The buffer keeps where it came from in
-- b:nvconf_git (root, ref, path), so :GitTabHere, :Diffg and the diff commands work from it too
-- (B78).
--
--   :GitTab          pick a branch, then a file of it: a new tab
--   :GitTabHere      pick a branch: this file as it is there
--   :GitTabC [n]     pick one of the last n commits (300) of every ref, then a file
--   :GitTabCHere [n] pick one of the last n commits that changed this file (I34): this file then
--
-- The repo is the buffer's (B72, I55), not the cwd's; names come unquoted (B77).
local buffers = require('nvconf.core.buffers')
local command = require('nvconf.core.command').command
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local GIT = require('nvconf.core.constants').GIT
-- the buffer variable a version buffer keeps its origin in
M.BUF_VAR = 'nvconf_git'
local DEFAULT_COMMITS = 300
-- a commit in labels and buffer names: its first characters
local SHORT_HASH = 10
local COMMIT_LABEL = '%s  %s  %s' -- "<short hash>  <date>  <subject>"
-- <ref>:<path>: git's name of a file at a ref, and the title lists give a version buffer
local REV_PATH = '%s:%s'
-- the version buffer's name, <root>/<ref>:<path>: one per repo, and absolute (nvim would put the
-- cwd in front of a relative one)
local NAME = '%s/%s'
-- git log records: one per commit, its fields, then (with --name-only) the file's path there
local RECORD = '\30'
local FIELD = '\31'
local LOG_FORMAT = '--format=' .. RECORD .. '%H' .. FIELD .. '%ai' .. FIELD .. '%s'
-- git branch's lines: a branch's short name, an empty line for a symbolic ref (origin/HEAD,
-- which would list as "origin"); what is no branch comes in parentheses ("(HEAD detached at
-- 1a2b3c)", "(no branch, rebasing x)"). The old filter dropped every name holding HEAD (N30).
local BRANCH_FORMAT = '--format=%(if)%(symref)%(then)%(else)%(refname:short)%(end)'
local NOT_A_BRANCH = '^%('
-- the default branch of the upstream remote: its HEAD when set (I31: no network), else these
local UPSTREAM = 'upstream'
local UPSTREAM_HEAD = 'refs/remotes/' .. UPSTREAM .. '/HEAD'
local DEFAULT_BRANCHES = { 'main', 'master' }
local ORIGIN = 'origin'

---@class nvconf.GitLocation
---@field root string the repo root
---@field path string repo-relative, forward slashes
---@field ref? string set for a version buffer: the ref it shows

---@param args string[]
---@return string[]
local function git(args)
  return vim.list_extend(vim.list_slice(GIT), args)
end

---@param root string
---@param args string[]
---@return nvconf.RunResult
local function run(root, args)
  local cmd = git(vim.list_extend({ '-C', root }, args))
  log.debug(function()
    return '[git_tab] ' .. table.concat(cmd, ' ')
  end)
  return platform.run(cmd)
end

---Where a buffer's text lives in git: a version buffer's root, ref and path; a file's repo root
---and its path there; nil outside a repo (or for a buffer without a file).
---@param buf? integer default the current buffer
---@return nvconf.GitLocation?
function M.location(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local origin = vim.b[buf][M.BUF_VAR]
  if origin then
    return { root = origin.root, path = origin.path, ref = origin.ref }
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' or vim.bo[buf].buftype ~= '' then
    return nil
  end
  local file = paths.normalize(name) --[[@as string]]
  local root = paths.git_root(vim.fs.dirname(file))
  local rel = root and vim.fs.relpath(root, file)
  if not rel or rel == '.' then
    return nil
  end
  return { root = root --[[@as string]], path = rel }
end

---The lines of a file at a ref (`git show <ref>:<path>`), or nil and git's error.
---@param root string
---@param ref string
---@param path string repo-relative
---@return string[]?, string?
function M.show(root, ref, path)
  local res = run(root, { 'show', REV_PATH:format(ref, path) })
  if not res.ok then
    return nil, vim.trim(res.stderr)
  end
  return res.lines
end

---A ref as buffer names and messages show it: a full commit hash shortened, else as it is.
---@param ref string
---@return string
function M.label(ref)
  return ref:match('^%x+$') and #ref > SHORT_HASH and ref:sub(1, SHORT_HASH) or ref
end

---What lists and patch headers call a version buffer: <ref>:<path> (a commit's short hash); nil
---for any other buffer.
---@param buf integer
---@return string?
function M.title(buf)
  local origin = vim.b[buf][M.BUF_VAR]
  return origin and REV_PATH:format(M.label(origin.ref), origin.path) or nil
end

---The scratch buffer holding a file at a ref (made, or refreshed when it exists), not shown; nil
---with a warning when git cannot give it.
---@param root string
---@param ref string
---@param path string repo-relative
---@return integer?
function M.buffer(root, ref, path)
  local lines, err = M.show(root, ref, path)
  if not lines then
    log.warn(('Failed to retrieve %s from %s: %s'):format(path, M.label(ref), err))
    return nil
  end
  local name = NAME:format(root, REV_PATH:format(M.label(ref), path))
  local fresh = buffers.find(name) == nil
  local buf = buffers.scratch(name, lines, { open = false })
  vim.b[buf][M.BUF_VAR] = { root = root, ref = ref, path = path }
  if fresh then
    -- after the lines, so the filetype's plugins and the syntax tree see the text
    vim.bo[buf].filetype = vim.filetype.match({ filename = path, contents = lines }) or ''
  end
  return buf
end

---Opens a file at a ref in a new tab, or goes to it when a window shows it already.
---@param root string
---@param ref string
---@param path string
---@return integer? buf
function M.open(root, ref, path)
  local buf = M.buffer(root, ref, path)
  if buf and not buffers.focus(buf) then
    buffers.show(buf, buffers.OPEN.TAB)
  end
  return buf
end

---The branches git branch lists with extra args, the newest commit first.
---@param root string
---@param args string[]
---@return string[]
local function list_branches(root, args)
  local res = run(root, vim.list_extend({ 'branch', '--sort=-committerdate', BRANCH_FORMAT }, args))
  return vim.tbl_filter(function(b)
    return b ~= '' and not b:match(NOT_A_BRANCH)
  end, res.ok and res.lines or {})
end

---Every branch, local and remote, the newest commit first.
---@param root string
---@return string[]
function M.branches(root)
  return list_branches(root, { '-a' })
end

---Whether a ref exists, read locally.
---@param root string
---@param ref string a full ref name (refs/remotes/origin/main)
---@return boolean
local function has_ref(root, ref)
  return run(root, { 'rev-parse', '--verify', '-q', ref }).ok
end

---The local branches, the newest commit first (the current one too), then origin/<b> for each
---local default branch (master, then main, as before) that origin has (N31: listed without it).
---@param root string
---@return string[]
function M.local_branches(root)
  local list = list_branches(root, {})
  for i = #DEFAULT_BRANCHES, 1, -1 do
    local b = DEFAULT_BRANCHES[i]
    local remote = ORIGIN .. '/' .. b
    if vim.list_contains(list, b) and has_ref(root, 'refs/remotes/' .. remote) then
      table.insert(list, remote)
    end
  end
  return list
end

---The upstream remote's default branch (upstream/main), read locally: its HEAD when git knows it,
---else upstream/main or upstream/master when fetched; nil without one.
---@param root string
---@return string?
function M.default_branch(root)
  local res = run(root, { 'symbolic-ref', '--short', '-q', UPSTREAM_HEAD })
  if res.ok and res.lines[1] then
    return res.lines[1]
  end
  for _, b in ipairs(DEFAULT_BRANCHES) do
    local ref = UPSTREAM .. '/' .. b
    if has_ref(root, 'refs/remotes/' .. ref) then
      return ref
    end
  end
  return nil
end

---@class nvconf.GitCommit
---@field hash string
---@field label string "<short hash>  <date>  <subject>"
---@field path? string the file's path at this commit (a log of one file: it follows renames)

---Parses `git log <LOG_FORMAT> [--name-only]`.
---@param out string
---@return nvconf.GitCommit[]
function M.parse_log(out)
  local list = {}
  for record in vim.gsplit(out, RECORD, { plain = true }) do
    local head, files = record:match('^([^\n]*)\n?(.*)$')
    local hash, date, subject = (head or ''):match('^(%x+)' .. FIELD .. '([^' .. FIELD .. ']*)' .. FIELD .. '(.*)$')
    if hash then
      local path = vim.trim(files or ''):match('^[^\n]+')
      local label = COMMIT_LABEL:format(hash:sub(1, SHORT_HASH), date, subject)
      table.insert(list, { hash = hash, label = label, path = path })
    end
  end
  return list
end

---The last commits of every ref; with path, only those that changed the file (renames followed,
---deletions left out: I34).
---@param root string
---@param limit integer
---@param path? string repo-relative
---@return nvconf.GitCommit[]
function M.commits(root, limit, path)
  local args = { 'log', '--all', '-n', tostring(limit), LOG_FORMAT }
  if path then
    vim.list_extend(args, { '--follow', '--diff-filter=d', '--name-only', '--', path })
  end
  local res = run(root, args)
  if not res.ok then
    log.warn('Failed to list commits: ' .. vim.trim(res.stderr))
    return {}
  end
  return M.parse_log(res.stdout)
end

---Every file of a ref, repo-relative.
---@param root string
---@param ref string
---@return string[]
function M.files(root, ref)
  local res = run(root, { 'ls-tree', '-r', '--name-only', '-z', ref })
  if not res.ok then
    log.warn(('Failed to list files for ref %s: %s'):format(M.label(ref), vim.trim(res.stderr)))
    return {}
  end
  return vim.tbl_filter(function(f)
    return f ~= ''
  end, vim.split(res.stdout, '\0', { plain = true }))
end

---Picks a file of a ref, then opens it.
---@param root string
---@param ref string
local function pick_file(root, ref)
  local files = M.files(root, ref)
  if #files == 0 then
    log.info('No files found in ' .. M.label(ref))
    return
  end
  require('nvconf.picker').pick(files, {
    title = ('Select File (%s)'):format(M.label(ref)),
    command = true,
    on_choice = function(items)
      M.open(root, ref, items[1].value)
    end,
  })
end

---Picks a branch or a commit of the buffer's repo, then opens this file there (here) or a file
---picked from it. A file outside the repo falls back to the file picker, as before.
---@param kind 'branch'|'commit'
---@param here boolean
---@param limit? integer the commits listed (default 300)
function M.pick(kind, here, limit)
  local loc = M.location()
  local root = loc and loc.root or paths.git_root()
  if not root then
    log.warn('Not inside a Git repository.')
    return
  end
  local path = here and loc and loc.path or nil
  if here and not path then
    log.info('The current file is not in the repo: pick a file after the ref.')
  end

  local items, title
  if kind == 'branch' then
    items, title = M.branches(root), 'Select Branch'
  else
    items, title = {}, 'Select Commit'
    for _, c in ipairs(M.commits(root, limit or DEFAULT_COMMITS, path)) do
      table.insert(items, { text = c.label, value = c })
    end
  end
  if #items == 0 then
    log.info(kind == 'branch' and 'No branches found.' or 'No commits found.')
    return
  end

  require('nvconf.picker').pick(items, {
    title = title,
    command = true,
    on_choice = function(chosen)
      local v = chosen[1].value
      local ref = type(v) == 'table' and v.hash or v
      if path then
        -- a commit log of one file knows the file's name at each commit
        M.open(root, ref, type(v) == 'table' and v.path or path)
      else
        pick_file(root, ref)
      end
    end,
  })
end

---The commit count a :GitTabC argument gives; nil (with a warning) when it is not a number.
---@param arg string
---@return integer?
local function limit_arg(arg)
  if arg == '' then
    return DEFAULT_COMMITS
  end
  local n = tonumber(arg)
  if not n or n < 1 or n ~= math.floor(n) then
    log.warn('Not a commit count: ' .. arg)
    return nil
  end
  return n
end

function M.setup()
  command('GitTab', function()
    M.pick('branch', false)
  end, { desc = 'Open a file as it is on a picked branch, in a new read-only tab' })
  command('GitTabHere', function()
    M.pick('branch', true)
  end, { desc = 'Open this file as it is on a picked branch, in a new read-only tab' })
  command('GitTabC', function(a)
    local n = limit_arg(a.args)
    if n then
      M.pick('commit', false, n)
    end
  end, { nargs = '?', desc = 'Open a file as it was at a picked commit (the last [n] of every ref, 300)' })
  command('GitTabCHere', function(a)
    local n = limit_arg(a.args)
    if n then
      M.pick('commit', true, n)
    end
  end, { nargs = '?', desc = 'Open this file as it was at a picked commit that changed it (the last [n], 300)' })
end

return M
