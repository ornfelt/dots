-- Diffs on top of nvim's diff mode. Each diff is between two buffers: files, or the version
-- buffers of nvconf.features.git_tab (<ref>:<path>, no temp files: I32, I33).
--
--   <leader>di  the tab's two windows; else this buffer and a file typed (or picked in a dir typed)
--   :DiffHere   the tab's two windows; with one window, this buffer and the next tab's file
--   :DiffTab    a patch of this buffer and another open one, in a new tab (unsaved text included)
--   :Diffg      this file and its version on a picked branch, side by side
--   :Diffgf     the same, the branch typed (the upstream default branch filled in)
--   :Diffi      the two files a diff header under the cursor names (git diff --no-index output)
--   :DiffCp     copy this file and another window's file to {local_dir}/testing_files/test1/2.txt
local buffers = require('nvconf.core.buffers')
local command = require('nvconf.core.command').command
local git_tab = require('nvconf.features.git_tab')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

-- :DiffCp's targets ({local_dir}: $HOME/Documents/local, C:/local); <leader>T opens the first
local TEST_DIR = '{local_dir}/testing_files'
local TEST_FILES = { 'test1.txt', 'test2.txt' }
-- :DiffTab's patches, under stdpath('cache')
local PATCH_DIR = 'git_noindex_diff'
local PATCH_NAME = '%s_VS_%s.diff'
local PATCH_CONTEXT = 3 -- lines around a change, as git diff
-- :Diffi reads the cursor line and the lines below it (diff --git, index, ---, +++ and the
-- extended lines of a new / deleted / renamed file), up to this many, before a hunk
local HEADER_LINES = 6
local HUNK_START = '^@@'
local NEXT_HEADER = '^diff '
local HEADER_PATH = '^[ab]/(.+)$' -- a/<path>, b/<path> in a diff header
local FILE_LINE = '^[-+][-+][-+] (.+)$' -- --- a/<path>, +++ b/<path> (a hunk ends the header first)
local TRAILING_TAB = '\t$'
local URI = '^%a[%w+.-]*://' -- term://, oil://, ...: buffers that are no files
local UPSTREAM_LABEL = '[upstream] %s'
-- the C-style escapes git quotes a path with, besides \ooo octal bytes
local ESCAPES = { n = '\n', t = '\t', ['"'] = '"', ['\\'] = '\\' }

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

---What a buffer is called in lists and patch names: a file's path, a version buffer's <ref>:<path>.
---@param buf integer
---@return string
local function label(buf)
  return git_tab.title(buf) or paths.normalize(vim.api.nvim_buf_get_name(buf)) --[[@as string]]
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

---<leader>di: the tab's two windows, else this buffer and a file the user types; a dir typed
---opens a file picker there. {name}, $name and ~ in the input are expanded (I54, B74).
function M.buffers_or_file()
  local wins = split_windows()
  if #wins == 2 then
    M.diff_windows(wins[1], wins[2])
    log.info('Diff mode enabled for the two open splits.')
    return
  end
  local ask = { prompt = 'Enter file path or directory to diff with current buffer: ', completion = 'file' }
  vim.ui.input(ask, function(input)
    if not input or vim.trim(input) == '' then
      log.info('No file path provided. Diff mode aborted.')
      return
    end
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
  end)
end

---:DiffHere: the tab's two windows; with one window, this buffer and the first file (or version
---buffer) shown in the next tab page. No :edit of this buffer, so unsaved changes stay (B79).
function M.here()
  local a, b = window_pair()
  if a and b then
    M.diff_windows(a, b)
    log.info('Diff mode enabled for the two open splits.')
    return
  end
  if not M.is_diffable(0) then
    log.warn('Current buffer is not a file.')
    return
  end
  local tabs = vim.api.nvim_list_tabpages()
  local next_tab = tabs[vim.fn.tabpagenr() + 1]
  if not next_tab then
    log.warn('No next tab found.')
    return
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(next_tab)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if M.is_diffable(buf) and buf ~= vim.api.nvim_get_current_buf() then
      log.debug('[diff] here: ' .. label(0) .. ' / ' .. label(buf))
      M.diff_with_buffer(buf)
      return
    end
  end
  log.warn('No file found in next tab.')
end

-- a patch of two buffers -----------------------------------------------------------------------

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

---@param buf integer
---@return string
local function text_of(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n') .. '\n'
end

---A label as a diff header writes it: git's a/<path> with the path's leading slash dropped (git
---diff --no-index does the same, so :Diffi finds the files again).
---@param name string
---@return string
local function header_path(name)
  return (name:gsub('^/', ''))
end

---The unified diff of two buffers' lines (unsaved changes included: B80), with git's header
---lines; nil when they are equal.
---@param a integer
---@param b integer
---@return string[]?
function M.patch(a, b)
  local hunks = vim.text.diff(text_of(a), text_of(b), { result_type = 'unified', ctxlen = PATCH_CONTEXT })
  if hunks == '' then
    return nil
  end
  local pa, pb = header_path(label(a)), header_path(label(b))
  -- as git: a --- / +++ path holding a space ends with a tab (N29)
  local function file_line(prefix, path)
    return prefix .. path .. (path:find(' ', 1, true) and '\t' or '')
  end
  local lines = { ('diff --git a/%s b/%s'):format(pa, pb), file_line('--- a/', pa), file_line('+++ b/', pb) }
  return vim.list_extend(lines, platform.split_lines(hunks))
end

---Writes the patch of buffers a and b to <cache>/git_noindex_diff/<a>_VS_<b>.diff and opens it
---in a new tab (read again when it was open); equal buffers only say so (B80).
---@param a integer
---@param b integer
function M.patch_tab(a, b)
  local lines = M.patch(a, b)
  if not lines then
    log.info(('No differences: %s and %s'):format(label(a), label(b)))
    return
  end
  local function stem(buf)
    return (vim.fn.fnamemodify(label(buf), ':t:r'):gsub('[^%w%._-]', '_'))
  end
  local target = paths.join(vim.fn.stdpath('cache') --[[@as string]], PATCH_DIR, PATCH_NAME:format(stem(a), stem(b)))
  local ok, err = paths.write_lines(target, lines)
  if not ok then
    log.error(('Failed to write %s: %s'):format(target, err))
    return
  end
  local was_loaded = vim.fn.bufloaded(target) == 1
  paths.open(target, paths.OPEN.TAB)
  if was_loaded then
    vim.cmd.edit({ bang = true })
  end
end

---:DiffTab: picks another open file (or version buffer) and opens the patch of this buffer and it.
function M.patch_with_open()
  local cur = vim.api.nvim_get_current_buf()
  if not M.is_diffable(cur) then
    log.warn('Current buffer is not a file.')
    return
  end
  local others = other_buffers()
  if #others == 0 then
    log.info('No other open file buffers found.')
    return
  end
  require('nvconf.picker').pick(others, {
    title = 'Select file to diff',
    command = true,
    on_choice = function(items)
      M.patch_tab(cur, items[1].value)
    end,
  })
end

-- a file and its version on a branch ------------------------------------------------------------

---Diffs this file with its version at ref, in a vertical split (B72: the file's own repo).
---@param ref string
function M.with_ref(ref)
  local loc = git_tab.location()
  if not loc then
    log.warn('Current file is not in a Git repository.')
    return
  end
  local buf = git_tab.buffer(loc.root, ref, loc.path)
  if buf then
    M.diff_with_buffer(buf)
  end
end

---:Diffg: picks a branch ([upstream] <default> first, then the local ones, newest first).
function M.with_branch()
  local loc = git_tab.location()
  if not loc then
    log.warn('Current file is not in a Git repository.')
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

---:Diffgf: the branch typed, the upstream default branch filled in; not checked, so tags,
---commits and HEAD~3 work too.
function M.with_typed_ref()
  local loc = git_tab.location()
  if not loc then
    log.warn('Current file is not in a Git repository.')
    return
  end
  local ask = { prompt = 'Enter the Git branch name: ', default = git_tab.default_branch(loc.root) or '' }
  vim.ui.input(ask, function(ref)
    if ref and vim.trim(ref) ~= '' then
      M.with_ref(vim.trim(ref))
    end
  end)
end

-- the files of a diff header -------------------------------------------------------------------

---Unquotes a path git wrote in C style ("a/\303\244.txt"), in one pass.
---@param token string
---@return string
local function unquote(token)
  local inner = token:match('^"(.*)"$')
  if not inner then
    return token
  end
  local out, i = {}, 1
  while i <= #inner do
    local c = inner:sub(i, i)
    local octal = c == '\\' and inner:match('^%d%d%d', i + 1)
    if octal then
      table.insert(out, string.char(tonumber(octal, 8)))
      i = i + 4
    elseif c == '\\' then
      local e = inner:sub(i + 1, i + 1)
      table.insert(out, ESCAPES[e] or e)
      i = i + 2
    else
      table.insert(out, c)
      i = i + 1
    end
  end
  return table.concat(out)
end

---The a/ and b/ paths of a diff header, as written (each once, at most two). The --- / +++ lines
---name a whole path (git ends one holding a space with a tab: N29); without both, the words
---that start with a/ or b/ (so lib/x in a line is no b/x).
---@param lines string[]
---@return string[]
function M.header_paths(lines)
  local function collect(each)
    local found, seen = {}, {}
    for _, line in ipairs(lines) do
      for text in each(line) do
        local path = unquote(text):match(HEADER_PATH)
        if path and not seen[path] and #found < 2 then
          seen[path] = true
          table.insert(found, path)
        end
      end
    end
    return found
  end
  local found = collect(function(line)
    local rest = line:match(FILE_LINE)
    return function()
      local r = rest
      rest = nil
      return r and (r:gsub(TRAILING_TAB, ''))
    end
  end)
  if #found == 2 then
    return found
  end
  return collect(function(line)
    return line:gmatch('%S+')
  end)
end

---A diff header path as a file: an absolute one as it is; else under the cwd, the git root or /
---(git diff --no-index /x /y writes a/x b/y), the first that exists (B73).
---@param raw string
---@return string
function M.resolve_header_path(raw)
  if paths.is_absolute(raw) then
    return paths.normalize(raw) --[[@as string]]
  end
  local candidates = { paths.join(paths.cwd(), raw) }
  local root = paths.git_root(paths.cwd())
  if root then
    table.insert(candidates, paths.join(root, raw))
  end
  table.insert(candidates, '/' .. raw)
  for _, c in ipairs(candidates) do
    if paths.exists(c) then
      return c
    end
  end
  return candidates[1]
end

---The header lines from the cursor down: up to HEADER_LINES, ending before a hunk or the next
---file's header.
---@return string[]
local function header_lines()
  local lnum = vim.fn.line('.')
  local lines = {}
  for i, line in ipairs(vim.api.nvim_buf_get_lines(0, lnum - 1, lnum - 1 + HEADER_LINES, false)) do
    if i > 1 and (line:match(HUNK_START) or line:match(NEXT_HEADER)) then
      break
    end
    table.insert(lines, line)
  end
  return lines
end

---:Diffi: opens the two files of the diff header at the cursor side by side in diff mode.
function M.header_files()
  local raw = M.header_paths(header_lines())
  local files = {}
  for _, p in ipairs(raw) do
    local file = M.resolve_header_path(p)
    if not vim.list_contains(files, file) then
      table.insert(files, file)
    end
  end
  log.debug(function()
    return '[diff] header files: ' .. table.concat(files, ', ')
  end)
  if #files < 2 then
    log.warn('Not enough file paths found for diff.')
    return
  end
  paths.open(files[1])
  vim.cmd.diffthis()
  paths.open(files[2], paths.OPEN.VDIFF)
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
  -- <leader>d is also the void delete (R19, kept): this waits timeoutlen after it
  keymap.map('<leader>di', M.buffers_or_file, {
    desc = 'Diff the two windows, or this buffer and a file (a dir: pick one)',
  })
  command('DiffHere', M.here, { desc = "Diff the tab's two windows, or this buffer and the next tab's file" })
  command('DiffTab', M.patch_with_open, {
    desc = 'Patch of this buffer and another open one (unsaved text too), in a new tab',
  })
  command('Diffg', M.with_branch, { desc = 'Diff this file with its version on a picked branch' })
  command('Diffgf', M.with_typed_ref, { desc = 'Diff this file with its version on a typed branch / ref' })
  command('Diffi', M.header_files, { desc = 'Diff the two files the diff header at the cursor names' })
  command('DiffCp', M.copy_pair, {
    desc = "Copy this file and another window's file to {local_dir}/testing_files/test1/2.txt",
  })
end

return M
