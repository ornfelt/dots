-- Diffs on top of nvim's diff mode. Each diff is between two buffers: files, or the version
-- buffers of nvconf.features.git_tab (<ref>:<path>, no temp files: I32, I33).
--
--   :Diff [source] [arg], <leader>di  this buffer and another: a list of the sources that apply
--               here, or the one named (R9): windows, tab, buffer, patch, file [path], branch,
--               ref [ref]
--   :DiffHere   :Diff windows, else :Diff tab (the next tab's file)
--   :DiffTab    :Diff patch: a patch of this buffer and another open one (unsaved text included)
--   :Diffg      :Diff branch: this file and its version on a picked branch, side by side
--   :Diffgf     :Diff ref: the same, the branch typed (the upstream default branch filled in)
--   :Diffi      the two files a diff header under the cursor names (git diff --no-index output)
--               (the patch text and the header reading: nvconf.features.diff.patch)
--   :DiffCp     copy this file and another window's file to {local_dir}/testing_files/test1/2.txt
local buffers = require('nvconf.core.buffers')
local commands = require('nvconf.core.command')
local git_tab = require('nvconf.features.git_tab')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local patch = require('nvconf.features.diff.patch')
local paths = require('nvconf.core.paths')

local label = patch.label

local M = {}

-- :DiffCp's targets ({local_dir}: $HOME/Documents/local, C:/local); <leader>T opens the first
local TEST_DIR = '{local_dir}/testing_files'
local TEST_FILES = { 'test1.txt', 'test2.txt' }
local URI = '^%a[%w+.-]*://' -- term://, oil://, ...: buffers that are no files
local UPSTREAM_LABEL = '[upstream] %s'
local SOURCE_ITEM = '%-8s %s' -- a :Diff list line: the source's name, its label
local NOT_A_FILE = 'Current buffer is not a file.'
local NO_OTHER_BUFFER = 'No other open file buffers found.'
local NOT_IN_REPO = 'Current file is not in a Git repository.'

---@param win integer
---@return boolean
local function is_normal(win)
  return vim.api.nvim_win_get_config(win).relative == ''
end

---The tab's windows that are not floating (B79: a float counted as a split).
---@return integer[]
local function split_windows()
  return vim.tbl_filter(is_normal, vim.api.nvim_tabpage_list_wins(0))
end

---Puts two windows in diff mode; the cursor stays where it was.
---@param a integer
---@param b integer
function M.diff_windows(a, b)
  for _, win in ipairs({ a, b }) do
    vim.api.nvim_win_call(win, vim.cmd.diffthis)
  end
end

---Diffs the current window with a file in a new vertical split (B74: only these two windows).
---@param path string
function M.diff_with_file(path)
  paths.open(path, paths.OPEN.VDIFF)
  log.info('Diff mode enabled for current buffer and ' .. path)
end

---Diffs the current window with a buffer shown in a new vertical split.
---@param buf integer
function M.diff_with_buffer(buf)
  local win = vim.api.nvim_get_current_win()
  buffers.show(buf, buffers.OPEN.VSPLIT)
  M.diff_windows(win, vim.api.nvim_get_current_win())
end

---Whether a buffer holds a file or a file's version: a named normal buffer (no term://, oil://),
---or a git_tab version buffer.
---@param buf integer
---@return boolean
function M.is_diffable(buf)
  if vim.b[buf][git_tab.BUF_VAR] then
    return true
  end
  local name = vim.api.nvim_buf_get_name(buf)
  return vim.bo[buf].buftype == '' and name ~= '' and not name:match(URI)
end


-- the two windows of the tab --------------------------------------------------------------------

---The tab's two windows; with more, the current and the previous one (B79); nil with one.
---@return integer?, integer?
local function window_pair()
  local wins = split_windows()
  if #wins == 2 then
    return wins[1], wins[2]
  end
  if #wins > 2 then
    local prev = vim.fn.win_getid(vim.fn.winnr('#'))
    local cur = vim.api.nvim_get_current_win()
    if prev ~= 0 and prev ~= cur and is_normal(prev) then
      return cur, prev
    end
  end
  return nil
end

---@param a integer
---@param b integer
local function diff_pair(a, b)
  M.diff_windows(a, b)
  log.info('Diff mode enabled for the two open splits.')
end

---The first file (or version buffer) the next tab page shows, not this buffer; nil and why not.
---@return integer?, string?
local function next_tab_buffer()
  local next_tab = vim.api.nvim_list_tabpages()[vim.fn.tabpagenr() + 1]
  if not next_tab then
    return nil, 'No next tab found.'
  end
  local cur = vim.api.nvim_get_current_buf()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(next_tab)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if buf ~= cur and M.is_diffable(buf) then
      return buf
    end
  end
  return nil, 'No file found in next tab.'
end

---:DiffHere: the tab's two windows; with one window, this buffer and the first file (or version
---buffer) shown in the next tab page. No :edit of this buffer, so unsaved changes stay (B79).
function M.here()
  local a, b = window_pair()
  if a and b then
    diff_pair(a, b)
    return
  end
  if not M.is_diffable(0) then
    log.warn(NOT_A_FILE)
    return
  end
  local buf, why = next_tab_buffer()
  if not buf then
    log.warn(why)
    return
  end
  log.debug('[diff] here: ' .. label(0) .. ' / ' .. label(buf))
  M.diff_with_buffer(buf)
end

-- a typed file or dir ----------------------------------------------------------------------------

---Diffs this buffer with a typed path: a file side by side, a file picked in a dir first.
---{name}, $name and ~ are expanded (I54, B74).
---@param input string
local function diff_with_path(input)
  local path = paths.resolve(vim.trim(input)) --[[@as string]]
  log.debug('[diff] input resolved: ' .. path)
  if paths.is_dir(path) then
    require('nvconf.picker').files({
      cwd = path,
      title = 'Select a file to diff',
      popup = true,
      on_choice = M.diff_with_file,
    })
  elseif paths.is_file(path) then
    M.diff_with_file(path)
  else
    log.warn('Invalid file or directory path: ' .. path)
  end
end

---:Diff file [path]: this buffer and a file, or a file of a dir; without a path it asks (with file
---completion).
---@param path? string
function M.with_path(path)
  if path and vim.trim(path) ~= '' then
    diff_with_path(path)
    return
  end
  local ask = { prompt = 'Enter file path or directory to diff with current buffer: ', completion = 'file' }
  vim.ui.input(ask, function(input)
    if not input or vim.trim(input) == '' then
      log.info('No file path provided. Diff mode aborted.')
      return
    end
    diff_with_path(input)
  end)
end

-- another open buffer ----------------------------------------------------------------------------

---The other diffable buffers shown in any window of any tab, by label.
---@return { text: string, value: integer }[]
local function other_buffers()
  local cur = vim.api.nvim_get_current_buf()
  local seen, list = {}, {}
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if buf ~= cur and not seen[buf] and M.is_diffable(buf) then
      seen[buf] = true
      table.insert(list, { text = label(buf), value = buf })
    end
  end
  table.sort(list, function(x, y)
    return x.text < y.text
  end)
  return list
end

---Why this buffer cannot be diffed with another shown one; nil when it can.
---@return string?
local function no_other_buffer()
  if not M.is_diffable(0) then
    return NOT_A_FILE
  end
  if #other_buffers() == 0 then
    return NO_OTHER_BUFFER
  end
  return nil
end

---Picks another shown buffer, then calls fn with this buffer and it.
---@param title string
---@param fn fun(cur: integer, other: integer)
local function pick_other(title, fn)
  local why = no_other_buffer()
  if why then
    log[why == NOT_A_FILE and 'warn' or 'info'](why)
    return
  end
  local cur = vim.api.nvim_get_current_buf()
  require('nvconf.picker').pick(other_buffers(), {
    title = title,
    command = true,
    on_choice = function(items)
      fn(cur, items[1].value)
    end,
  })
end

---:Diff buffer: this buffer and another shown one side by side: their two windows when this tab
---shows both, else the other in a vertical split.
function M.with_open_buffer()
  pick_other('Select a buffer to diff', function(_, buf)
    for _, win in ipairs(split_windows()) do
      if vim.api.nvim_win_get_buf(win) == buf then
        diff_pair(vim.api.nvim_get_current_win(), win)
        return
      end
    end
    M.diff_with_buffer(buf)
  end)
end

---:DiffTab, :Diff patch: picks another open file (or version buffer) and opens the patch of this
---buffer and it.
function M.patch_with_open()
  pick_other('Select file to diff', patch.tab)
end

-- a file and its version on a branch ------------------------------------------------------------

---Why this buffer has no place in git (N58: a buffer without a file was called a file outside a
---repo).
---@return string
local function not_located()
  return M.is_diffable(vim.api.nvim_get_current_buf()) and NOT_IN_REPO or NOT_A_FILE
end

---This buffer's place in git, or nil with a warning.
---@return nvconf.GitLocation?
local function located()
  local loc = git_tab.location()
  if not loc then
    log.warn(not_located())
  end
  return loc
end

---Diffs this file with its version at ref, in a vertical split (B72: the file's own repo).
---@param ref string
function M.with_ref(ref)
  local loc = located()
  if not loc then
    return
  end
  local buf = git_tab.buffer(loc.root, ref, loc.path)
  if buf then
    M.diff_with_buffer(buf)
  end
end

---:Diffg, :Diff branch: picks a branch ([upstream] <default> first, then the local ones, newest
---first).
function M.with_branch()
  local loc = located()
  if not loc then
    return
  end
  local items = {}
  local upstream = git_tab.default_branch(loc.root)
  if upstream then
    table.insert(items, { text = UPSTREAM_LABEL:format(upstream), value = upstream })
  end
  for _, b in ipairs(git_tab.local_branches(loc.root)) do
    table.insert(items, { text = b, value = b })
  end
  if #items == 0 then
    log.info('No branches found.')
    return
  end
  require('nvconf.picker').pick(items, {
    title = 'Choose Branch',
    command = true,
    on_choice = function(chosen)
      M.with_ref(chosen[1].value)
    end,
  })
end

---:Diffgf, :Diff ref [ref]: the ref given, else typed with the upstream default branch filled in;
---not checked, so tags, commits and HEAD~3 work too.
---@param ref? string
function M.with_typed_ref(ref)
  local loc = located()
  if not loc then
    return
  end
  if ref and vim.trim(ref) ~= '' then
    M.with_ref(vim.trim(ref))
    return
  end
  local ask = { prompt = 'Enter the Git branch name: ', default = git_tab.default_branch(loc.root) or '' }
  vim.ui.input(ask, function(typed)
    if typed and vim.trim(typed) ~= '' then
      M.with_ref(vim.trim(typed))
    end
  end)
end

-- :Diff: one command, the source picked (R9) ----------------------------------------------------

---@param win integer
---@return string
local function win_tail(win)
  return vim.fn.fnamemodify(label(vim.api.nvim_win_get_buf(win)), ':t')
end

---A file's repo-relative path as a source's detail, or nil and why not.
---@return string?, string?
local function repo_detail()
  local loc = git_tab.location()
  if not loc then
    return nil, not_located()
  end
  return loc.path
end

---@class nvconf.DiffSource
---@field name string the :Diff argument
---@field label string what the list shows
---@field detail fun(): string?, string? the list's detail ('' for none) when the source applies, else nil and why not
---@field run fun(arg?: string)

-- in the list's order: the likeliest first
---@type nvconf.DiffSource[]
M.SOURCES = {
  {
    name = 'windows',
    label = "The tab's two windows",
    detail = function()
      local a, b = window_pair()
      if not a or not b then
        return nil, 'No two windows to diff in this tab.'
      end
      return win_tail(a) .. ', ' .. win_tail(b)
    end,
    run = function()
      local a, b = window_pair()
      diff_pair(a --[[@as integer]], b --[[@as integer]])
    end,
  },
  {
    name = 'tab',
    label = "The next tab's file",
    detail = function()
      if not M.is_diffable(0) then
        return nil, NOT_A_FILE
      end
      local buf, why = next_tab_buffer()
      return buf and vim.fn.fnamemodify(label(buf), ':t') or nil, why
    end,
    run = function()
      M.diff_with_buffer(next_tab_buffer() --[[@as integer]])
    end,
  },
  {
    name = 'buffer',
    label = 'Another open buffer, side by side',
    detail = function()
      local why = no_other_buffer()
      return not why and '' or nil, why
    end,
    run = M.with_open_buffer,
  },
  {
    name = 'patch',
    label = 'Another open buffer, as a patch in a new tab (:DiffTab)',
    detail = function()
      local why = no_other_buffer()
      return not why and '' or nil, why
    end,
    run = M.patch_with_open,
  },
  {
    name = 'file',
    label = 'A file, or a file of a dir (typed)',
    detail = function()
      return ''
    end,
    run = M.with_path,
  },
  { name = 'branch', label = 'This file on a branch (:Diffg)', detail = repo_detail, run = M.with_branch },
  { name = 'ref', label = 'This file at a typed branch / ref (:Diffgf)', detail = repo_detail, run = M.with_typed_ref },
}

---@param name string
---@return nvconf.DiffSource?
local function source_named(name)
  for _, src in ipairs(M.SOURCES) do
    if src.name == name then
      return src
    end
  end
  return nil
end

---@return string[]
local function source_names()
  return vim.tbl_map(function(src)
    return src.name
  end, M.SOURCES)
end

---The sources that apply here, as list items (`<name>  <label>: <detail>`).
---@return { text: string, value: nvconf.DiffSource }[]
function M.sources()
  local items = {}
  for _, src in ipairs(M.SOURCES) do
    local detail = src.detail()
    if detail then
      local text = detail == '' and src.label or (src.label .. ': ' .. detail)
      table.insert(items, { text = SOURCE_ITEM:format(src.name, text), value = src })
    end
  end
  return items
end

---:Diff [source] [arg], <leader>di: diffs this buffer with what the source names (the rest of
---the line is the file's path or the ref); no source: a list of the sources that apply here.
---@param args? string
function M.choose(args)
  local name, rest = vim.trim(args or ''):match('^(%S+)%s*(.*)$')
  if not name then
    require('nvconf.picker').pick(M.sources(), {
      title = 'Diff this buffer with',
      command = true,
      on_choice = function(items)
        items[1].value.run()
      end,
    })
    return
  end
  local src = source_named(name)
  if not src then
    log.warn(('Unknown diff source: %s (%s)'):format(name, table.concat(source_names(), ', ')))
    return
  end
  local detail, why = src.detail()
  if not detail then
    log.warn(why)
    return
  end
  src.run(rest ~= '' and rest or nil)
end

---:Diff's completion: the source names, then a path for `file` and a branch for `ref`.
---@param arglead string
---@param cmdline string
---@return string[]
function M.complete(arglead, cmdline)
  local rest = cmdline:match('Diff%s+(.*)$') or ''
  local source = rest:match('^(%S+)%s')
  if not source then
    return commands.matching(source_names(), arglead)
  elseif source == 'file' then
    return vim.fn.getcompletion(arglead, 'file')
  elseif source == 'ref' then
    local loc = git_tab.location()
    return loc and commands.matching(git_tab.branches(loc.root), arglead) or {}
  end
  return {}
end

-- the test files ---------------------------------------------------------------------------------

---The other buffer :DiffCp copies: the first diffable one in another window of this tab, else
---of any tab (B75: any tab came first).
---@return integer?
local function copy_partner()
  local cur = vim.api.nvim_get_current_buf()
  for _, wins in ipairs({ split_windows(), vim.api.nvim_list_wins() }) do
    for _, win in ipairs(wins) do
      local buf = vim.api.nvim_win_get_buf(win)
      if buf ~= cur and M.is_diffable(buf) then
        return buf
      end
    end
  end
  return nil
end

---Copies a buffer's file to dst (the file on disk, as before); a version buffer's lines.
---@param buf integer
---@param dst string
---@return boolean, string?
local function copy_to(buf, dst)
  if vim.b[buf][git_tab.BUF_VAR] then
    return paths.write_lines(dst, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  end
  local ok, err = vim.uv.fs_copyfile(vim.api.nvim_buf_get_name(buf), dst)
  return ok == true, err
end

---:DiffCp: copies this file and another window's file to test1.txt / test2.txt (B75: checked).
function M.copy_pair()
  local cur = vim.api.nvim_get_current_buf()
  local other = copy_partner()
  if not M.is_diffable(cur) or not other then
    log.warn('Not enough files to copy.')
    return
  end
  local dir = paths.resolve(TEST_DIR, { braces = true }) --[[@as string]]
  vim.fn.mkdir(dir, 'p')
  for i, buf in ipairs({ cur, other }) do
    local dst = paths.join(dir, TEST_FILES[i])
    local ok, err = copy_to(buf, dst)
    if not ok then
      log.error(('Failed to copy %s to %s: %s'):format(label(buf), dst, err))
      return
    end
  end
  log.info('Files copied to ' .. dir)
end

function M.setup()
  local command = commands.command
  -- <leader>d is also the void delete (R19, kept): this waits timeoutlen after it
  keymap.map('<leader>di', function()
    M.choose()
  end, { desc = 'Diff this buffer with another: pick the source (:Diff)' })
  command('Diff', function(a)
    M.choose(a.args)
  end, {
    nargs = '*',
    complete = M.complete,
    desc = 'Diff this buffer with another: [windows|tab|buffer|patch|file [path]|branch|ref [ref]], none: pick',
  })
  command('DiffHere', M.here, {
    desc = "Diff the tab's two windows, or this buffer and the next tab's file (:Diff windows / tab)",
  })
  command('DiffTab', function()
    M.choose('patch')
  end, { desc = 'Patch of this buffer and another open one (unsaved text too), in a new tab (:Diff patch)' })
  command('Diffg', function()
    M.choose('branch')
  end, { desc = 'Diff this file with its version on a picked branch (:Diff branch)' })
  command('Diffgf', function()
    M.choose('ref')
  end, { desc = 'Diff this file with its version on a typed branch / ref (:Diff ref)' })
  command('Diffi', patch.header_files, { desc = 'Diff the two files the diff header at the cursor names' })
  command('DiffCp', M.copy_pair, {
    desc = "Copy this file and another window's file to {local_dir}/testing_files/test1/2.txt",
  })
end

return M
