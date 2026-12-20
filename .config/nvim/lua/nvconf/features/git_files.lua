-- The git repo's recently committed and currently changed files in a picker. The repo is the
-- cwd's. Paths are read NUL-separated with core.quotePath off, so names with spaces or non-ASCII
-- letters list and open (B77).
--
--   <M-S>    the files of the last commits, newest first: Enter opens, <C-t> in a tab
--   <M-C-s>  the working tree's changes: Enter opens, <C-t> in a tab, <C-d> diffs against HEAD
local buffers = require('nvconf.core.buffers')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local picker = require('nvconf.picker')
local platform = require('nvconf.core.platform')

local M = {}

local GIT = require('nvconf.core.constants').GIT
local RECENT_COMMITS = 100
local RECENT_FILES = 30
local COMMIT_MARK = '@@@'
local LINE = '%d: %s   |   %s' -- "3: lua/x.lua   |   2026-12-19 10:00:00"
local HEAD_REF = 'HEAD'
local DELETED = ' [deleted]'
-- a porcelain status column -> its word, in the order the first match wins
local STATUS_WORDS = {
  { 'A', 'added' },
  { 'D', 'deleted' },
  { 'R', 'renamed' },
  { 'C', 'copied' },
  { 'U', 'unmerged' },
  { 'M', 'modified' },
}
local UNTRACKED = '??'

---@param args string[]
---@return string[]
local function git(args)
  return vim.list_extend(vim.list_slice(GIT), args)
end

---The repo root of the cwd, or nil with a warning.
---@return string?
local function repo_root()
  local root = paths.git_root(paths.cwd())
  if not root then
    require('nvconf.core.log').warn('Not a git repo here.')
  end
  return root
end

---An ISO date as the list shows it: 2026-12-19T10:00:00+01:00 -> 2026-12-19 10:00:00.
---@param iso string
---@return string
local function show_date(iso)
  return (iso:gsub('T', ' '):gsub('[+-]%d%d:%d%d$', ''):gsub('Z$', ''))
end

---@class nvconf.GitFile
---@field file string repo-relative
---@field time? integer the commit's author time (recent files)
---@field date? string the author date as shown
---@field status? string the porcelain XY (changed files)
---@field exists boolean
---@field root? string the repo root (the picker's items)
---@field order? integer the position in git's output (recent files)

---Parses `git log -z --name-status --pretty=format:@@@%at %ad` (a rename's new name counts).
---@param out string
---@return { file: string, time: integer, date: string }[] in log order, repeats included
function M.parse_log(out)
  local list, time, date = {}, 0, ''
  local tokens = vim.split(out, '\0', { plain = true })
  local i = 1
  while i <= #tokens do
    local tok = tokens[i]
    i = i + 1
    local head, rest = tok:match('^' .. COMMIT_MARK .. '([^\n]*)\n?(.*)$')
    if head then
      local t, d = head:match('^(%d+) (.*)$')
      time, date, tok = tonumber(t) or 0, d or '', rest
    end
    if tok ~= '' and tokens[i] then
      local file = tokens[i]
      i = i + 1
      if tok:match('^[RC]') and tokens[i] then
        file = tokens[i]
        i = i + 1
      end
      table.insert(list, { file = file, time = time, date = date })
    end
  end
  return list
end

---The files of the last commits that still exist, newest first (by the commit's author time,
---N16), at most max_files.
---@param root string
---@param max_commits? integer
---@param max_files? integer
---@return nvconf.GitFile[]?
function M.recent(root, max_commits, max_files)
  local cmd = git({ '-C', root, 'log', '-n', tostring(max_commits or RECENT_COMMITS), '-z', '--name-status', '--date=iso-strict', '--pretty=format:' .. COMMIT_MARK .. '%at %ad' })
  local res = platform.run(cmd)
  if not res.ok or res.stdout == '' then
    require('nvconf.core.log').warn('git log failed or returned no lines.')
    return nil
  end
  local out, seen = {}, {}
  for _, e in ipairs(M.parse_log(res.stdout)) do
    if not seen[e.file] and paths.exists(paths.join(root, e.file)) then
      seen[e.file] = true
      table.insert(out, { file = e.file, time = e.time, date = show_date(e.date), exists = true })
      if #out >= (max_files or RECENT_FILES) then
        break
      end
    end
  end
  for i, f in ipairs(out) do
    f.order = i
  end
  -- newest first; files of one commit keep git's order
  table.sort(out, function(a, b)
    if a.time ~= b.time then
      return a.time > b.time
    end
    return a.order < b.order
  end)
  return out
end

---The word for a porcelain XY status.
---@param xy string
---@return string
function M.status_word(xy)
  if xy == UNTRACKED then
    return 'untracked'
  end
  for _, sw in ipairs(STATUS_WORDS) do
    if xy:find(sw[1], 1, true) then
      return sw[2]
    end
  end
  return xy
end

---Parses `git status --porcelain=v1 -z`: "XY path\0", a rename "XY new\0old\0".
---@param out string
---@return { file: string, status: string }[]
function M.parse_status(out)
  local list = {}
  local tokens = vim.split(out, '\0', { plain = true })
  local i = 1
  while i <= #tokens do
    local tok = tokens[i]
    i = i + 1
    if #tok > 3 then
      local xy = tok:sub(1, 2)
      table.insert(list, { file = tok:sub(4), status = xy })
      if xy:match('[RC]') then
        i = i + 1 -- the old name
      end
    end
  end
  return list
end

---The working tree's changes: staged, unstaged and untracked files.
---@param root string
---@return nvconf.GitFile[]?
function M.changed(root)
  local log = require('nvconf.core.log')
  local res = platform.run(git({ '-C', root, 'status', '--porcelain=v1', '-z', '--untracked-files=all' }))
  if not res.ok then
    log.warn('git status failed.')
    return nil
  end
  local out = {}
  for _, e in ipairs(M.parse_status(res.stdout)) do
    table.insert(out, { file = e.file, status = e.status, exists = paths.exists(paths.join(root, e.file)) })
  end
  if #out == 0 then
    log.info('No changes in working tree.')
    return nil
  end
  return out
end

---Shows the HEAD version of a repo file (left) and the working file (right) in diff mode, in a
---new tab; the same file again goes back to its tab (B76). No temp file: the HEAD version is a
---scratch buffer.
---@param root string
---@param rel string
function M.diff_head(root, rel)
  local name = HEAD_REF .. ':' .. rel
  local res = platform.run(git({ '-C', root, 'show', name }))
  if not res.ok then
    require('nvconf.core.log').warn('Could not retrieve HEAD version of ' .. rel)
    return
  end
  local buf = buffers.find(name)
  local wins = buf and vim.fn.win_findbuf(buf) or {}
  if buf and #wins > 0 then
    vim.fn.win_gotoid(wins[1])
    buffers.set(buf, res.lines)
    vim.cmd.diffupdate()
    return
  end
  buffers.scratch(name, res.lines, { open = buffers.OPEN.TAB, filetype = vim.filetype.match({ filename = rel }) })
  vim.cmd.diffthis()
  paths.open(paths.join(root, rel), paths.OPEN.VDIFF)
end

---@param how string a paths.OPEN command
---@return fun(items: nvconf.PickItem[])
local function opener(how)
  return function(chosen)
    for _, it in ipairs(chosen) do
      local path = paths.join(it.value.root, it.value.file)
      if paths.exists(path) then
        paths.open(path, how)
      else
        require('nvconf.core.log').warn("Cannot open '" .. path .. "': file no longer exists on disk.")
      end
    end
  end
end

---@param root string
---@param files nvconf.GitFile[]
---@param right fun(f: nvconf.GitFile): string the part after the path
---@return nvconf.PickItem[]
local function items(root, files, right)
  local list = {}
  for i, f in ipairs(files) do
    f.root = root
    table.insert(list, { text = LINE:format(i, f.file, right(f)), value = f, path = paths.join(root, f.file) })
  end
  return list
end

local RECENT_KEYS = picker.actions('recent git files', {
  { '<C-t>', opener(paths.OPEN.TAB), desc = 'Open the file in a new tab' },
})

local CHANGED_KEYS = picker.actions('changed git files', {
  { '<C-t>', opener(paths.OPEN.TAB), desc = 'Open the file in a new tab' },
  {
    '<C-d>',
    function(chosen)
      for _, it in ipairs(chosen) do
        M.diff_head(it.value.root, it.value.file)
      end
    end,
    desc = 'Diff the file against HEAD in a new tab',
  },
})

---Picks among the files of the last commits.
function M.pick_recent()
  local root = repo_root()
  local files = root and M.recent(root)
  if not files or #files == 0 then
    return
  end
  picker.pick(
    items(root --[[@as string]], files, function(f)
      return f.date
    end),
    { title = 'Recent git files', on_choice = opener(paths.OPEN.EDIT), actions = RECENT_KEYS, multi = true }
  )
end

---Picks among the working tree's changed files.
function M.pick_changed()
  local root = repo_root()
  local files = root and M.changed(root)
  if not files then
    return
  end
  picker.pick(
    items(root --[[@as string]], files, function(f)
      return ('%s (%s)%s'):format(f.status, M.status_word(f.status), f.exists and '' or DELETED)
    end),
    { title = 'Changed git files', on_choice = opener(paths.OPEN.EDIT), actions = CHANGED_KEYS, multi = true }
  )
end

function M.setup()
  keymap.map('<M-S>', M.pick_recent, { desc = 'Git: pick a file of the last 100 commits (newest first)' })
  keymap.map('<M-C-s>', M.pick_changed, { desc = 'Git: pick a changed file (<C-d> diffs it against HEAD)' })
end

return M
