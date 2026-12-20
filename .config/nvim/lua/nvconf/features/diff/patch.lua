-- The diff text of nvconf.features.diff: :DiffTab's patch of two buffers, in git's format, and
-- :Diffi's reading of a diff header (a patch's, git diff's) back into its two files.
local git_tab = require('nvconf.features.git_tab')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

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
-- the C-style escapes git quotes a path with, besides \ooo octal bytes
local ESCAPES = { n = '\n', t = '\t', ['"'] = '"', ['\\'] = '\\' }

---What a buffer is called in lists and patch names: a file's path, a version buffer's <ref>:<path>.
---@param buf integer
---@return string
function M.label(buf)
  return git_tab.title(buf) or paths.normalize(vim.api.nvim_buf_get_name(buf)) --[[@as string]]
end

-- a patch of two buffers ---------------------------------------------------------------------------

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
  local pa, pb = header_path(M.label(a)), header_path(M.label(b))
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
function M.tab(a, b)
  local lines = M.patch(a, b)
  if not lines then
    log.info(('No differences: %s and %s'):format(M.label(a), M.label(b)))
    return
  end
  local function stem(buf)
    return (vim.fn.fnamemodify(M.label(buf), ':t:r'):gsub('[^%w%._-]', '_'))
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

return M
