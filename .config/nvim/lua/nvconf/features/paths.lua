-- Path keys: open the path under the cursor or in the clipboard (gf / gF: env vars, {placeholders},
-- git's a/ b/ prefixes and a :line suffix understood), open a URL or GitHub owner/repo (gx), copy
-- the buffer's path, dir or name, write the paths of a line with forward slashes (<leader>wp) or
-- expanded / collapsed through env vars (<leader>wo), and :ExpandPaths. Paths are read, built and
-- escaped by core.paths.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')

local M = {}

local CLIPBOARD = '+'
-- a word of a line as the path keys see it: no blanks, no quotes
local TOKEN = '[^%s\'"`]+'
local URL_MARK = '://'
-- where a path starts inside a word (key=/x, (C:\x), x={my_notes_path}): the first of these
local PATH_STARTS = { '%a:[/\\]', '[/\\]', '~', '{[%w_]+}', '%$', '%%[%w_]+%%' }
-- what may close a path inside a word: kept apart when collapsing ({my_notes_path}) stays whole)
local TRAILING_PUNCT = '[%)%],;:]*$'
-- gf: a path in quotes is the quoted part; brackets and commas around a path are not part of it
local LEADING_JUNK = '^[%(%[]+'
local TRAILING_JUNK = '[%)%],;]+$'
local QUOTED = { '"(.-)"', "'(.-)'" }
local DRIVE = '%a:[/\\]'
local LOCATION = '^(.-):(%d+):?(%d*):?$' -- file.lua:12, file.lua:12:3
local GIT_DIFF_PREFIX = '^[ab]/' -- git diff's a/x and b/x
local OIL_FILETYPE = 'oil'
-- :ExpandPaths reads a line as a path when it starts like one
local PATH_LINE = { '^%a:[/\\]', '^/', '^[{$]' }
local UTF8_BOM = '^\239\187\191'
-- gx: a word without a scheme is a GitHub owner/repo
local GITHUB = 'https://github.com/'
local GITHUB_HOST = 'github.com'
local GITHUB_REPO = '^(.-/[^/]+/[^/]+)'
-- how long gx (and <M-x> on an html file) waits for the system's opener (xdg-open, open,
-- explorer) to hand the target over, as nvim's own gx does
local OPEN_WAIT_MS = 1000
local MSG = {
  NO_FILE = 'No file in current buffer',
  COPIED = 'Copied to clipboard: %s',
  EMPTY_CLIPBOARD = 'Clipboard is empty!',
  NOT_IN_REPO = 'Current file is not in a Git repository.',
  OPEN_FAILED = 'Cannot open %s: %s',
  UNSET = 'Environment variable %s not found.',
  MISSING = 'Path does not exist: %s',
  NOT_DIR = 'Not a directory: %s',
}

---@param msg string
local function warn(msg)
  require('nvconf.core.log').warn(msg)
end

---Copies text to the clipboard and says so.
---@param text string
local function copy(text)
  vim.fn.setreg(CLIPBOARD, text)
  require('nvconf.core.log').info(MSG.COPIED:format(text))
end

---Calls fn(word) for every word of line (see TOKEN) and puts back what it returns.
---@param line string
---@param fn fun(word: string): string
---@return string
local function map_words(line, fn)
  return (line:gsub(TOKEN, fn))
end

---A word split where its path starts: 'key=' and '/x' for key=/x; '' and the word when it starts
---with the path; nil for a URL.
---@param word string
---@return string?, string?
local function split_word(word)
  if word:find(URL_MARK, 1, true) then
    return nil
  end
  local at
  for _, p in ipairs(PATH_STARTS) do
    local i = word:find(p)
    if i and (not at or i < at) then
      at = i
    end
  end
  if not at then
    return nil
  end
  return word:sub(1, at - 1), word:sub(at)
end

-- <leader>wp ----------------------------------------------------------------------------------

---<leader>wp: every path of the line with forward slashes and single ones; URLs, a UNC path's
---leading // and the text around the paths are left alone (B93: the whole line was rewritten,
---https:// became https:/, and the search pattern was replaced).
---@param line string
---@return string
function M.normalize_line(line)
  return map_words(line, function(word)
    if word:find(URL_MARK, 1, true) or not word:find('[/\\]') then
      return word
    end
    return paths.normalize(word) --[[@as string]]
  end)
end

---Replaces the cursor line with fn(line) when that differs (no change, no undo step).
---@param fn fun(line: string): string
function M.rewrite_line(fn)
  local line = vim.api.nvim_get_current_line()
  local new = fn(line)
  if new ~= line then
    vim.api.nvim_set_current_line(new)
  end
end

-- <leader>wo ------------------------------------------------------------------------------------

---Whether a path holds an env var that resolves ({name}, $name, $env:name, %name%, ~/).
---@param path string
---@return boolean
local function has_var(path)
  return paths.resolve(path) ~= paths.normalize(path)
end

---The line with its paths written the other way: when one of them holds an env var that resolves,
---every such path is expanded; else every absolute path under a root is collapsed - the user's
---roots as {name}, then the system dirs and the home dir as the shell writes them ($HOME,
---$env:LOCALAPPDATA). A root matches with or without a trailing slash; two presses go there and
---back. Only the paths change (URLs and the rest of the line stay as written).
---@param line string
---@return string
function M.toggle_line(line)
  local expand = false
  map_words(line, function(word)
    local _, path = split_word(word)
    expand = expand or (path ~= nil and has_var(path))
    return word
  end)
  return map_words(line, function(word)
    local prefix, path = split_word(word)
    if not path then
      return word
    end
    if expand then
      return has_var(path) and (prefix .. paths.resolve(path)) or word
    end
    local tail = path:match(TRAILING_PUNCT)
    local body = path:sub(1, #path - #tail)
    if not paths.is_absolute(body) then
      return word
    end
    local collapsed = paths.collapse(body, { system = true })
    return collapsed ~= paths.normalize(body) and (prefix .. collapsed .. tail) or word
  end)
end

-- copying ----------------------------------------------------------------------------------------

---The current buffer's path, normalized (an oil buffer: the dir it shows); nil for no file.
---@return string?
function M.buffer_path()
  if vim.bo.filetype == OIL_FILETYPE then
    local ok, oil = pcall(require, 'oil')
    local dir = ok and oil.get_current_dir() or nil
    return dir and paths.normalize(dir) or nil
  end
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    return nil
  end
  local path = paths.normalize(vim.fn.fnamemodify(name, ':p')) --[[@as string]]
  return (path:gsub('^%l:', string.upper)) -- c:/x -> C:/x
end

---<leader>- (normal): the buffer's path with the user's roots as {placeholders} (not the home dir):
---{my_notes_path}/x, {code_root_dir}/dev/x. <leader>- (visual): the buffer's dir, as it is,
---with a trailing slash.
---@param placeholders boolean
function M.copy_path(placeholders)
  keymap.exit_visual()
  local path = M.buffer_path()
  if not path then
    warn(MSG.NO_FILE)
    return
  end
  if placeholders then
    path = paths.collapse(path, { home = false })
  else
    path = path:match('^(.*/)') or path
  end
  copy(path)
end

---<leader>_: the buffer's file name (without_extension: its last extension dropped).
---@param without_extension boolean
function M.copy_name(without_extension)
  keymap.exit_visual()
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    warn(MSG.NO_FILE)
    return
  end
  copy(vim.fn.fnamemodify(name, without_extension and ':t:r' or ':t'))
end

-- gf / gF ----------------------------------------------------------------------------------------

---@class nvconf.PathTarget
---@field path string normalized, env vars resolved
---@field line? integer
---@field col? integer

---What gf opens for a text: the quoted part when there is one, brackets and commas around it
---dropped, anything before a drive letter cut (diff lines), a :line[:col] suffix split off, git's
---a/ b/ resolved against the cwd's repo, env vars and {placeholders} resolved. Spaces are kept
---(B95: a clipboard path with spaces broke, and file.lua:12 became a:12). nil and a message when
---it cannot be.
---@param text string
---@return nvconf.PathTarget?, string?
function M.parse_target(text)
  text = vim.trim(text)
  for _, q in ipairs(QUOTED) do
    local inner = text:match(q)
    if inner and inner ~= '' then
      text = inner
      break
    end
  end
  text = text:gsub(LEADING_JUNK, ''):gsub(TRAILING_JUNK, ''):gsub('^[\'"]+', ''):gsub('[\'"]+$', '')
  local drive_at = text:find(DRIVE)
  if drive_at then
    text = text:sub(drive_at)
  end
  local line, col
  local path, l, c = text:match(LOCATION)
  if path and path ~= '' then
    text, line, col = path, tonumber(l), tonumber(c)
  end
  if text:match(GIT_DIFF_PREFIX) then
    local root = paths.git_root(paths.cwd())
    if not root then
      return nil, MSG.NOT_IN_REPO
    end
    text = paths.join(root, text:sub(3))
  end
  local resolved, missing = paths.resolve(text, { missing = 'fail' })
  if not resolved then
    return nil, MSG.UNSET:format(missing)
  end
  return { path = resolved, line = line, col = col }
end

---Opens a target in a new tab when it exists, the cursor on its line (and column) if it has one.
---@param target nvconf.PathTarget
function M.open_target(target)
  if not paths.exists(target.path) then
    warn(MSG.MISSING:format(target.path))
    return
  end
  paths.open(target.path, paths.OPEN.TAB)
  if target.line then
    local line = math.min(target.line, vim.api.nvim_buf_line_count(0))
    vim.api.nvim_win_set_cursor(0, { line, math.max((target.col or 1) - 1, 0) })
  end
end

---gf (the WORD under the cursor) / gF (the clipboard): open the path in a new tab.
---@param from_clipboard? boolean
function M.open_under_cursor(from_clipboard)
  local text
  if from_clipboard then
    text = vim.fn.getreg(CLIPBOARD)
    if vim.trim(text) == '' then
      warn(MSG.EMPTY_CLIPBOARD)
      return
    end
  else
    text = vim.fn.expand('<cWORD>')
  end
  local target, err = M.parse_target(text)
  require('nvconf.core.log').debug(function()
    return ('gf: %q -> %s'):format(text, target and target.path or tostring(err))
  end)
  if not target then
    warn(err --[[@as string]])
    return
  end
  M.open_target(target)
end

---The dir a WORD names: env vars resolved, the dir of a file, the cwd for a word with no path in
---it; nil and a message when that dir does not exist. For the wezterm keys (nvconf.features.mux).
---@param word string
---@return string?, string?
function M.dir_of(word)
  local target, err = M.parse_target(word)
  if not target then
    return nil, err
  end
  local dir = paths.normalize(vim.fn.fnamemodify(target.path, ':p:h')) --[[@as string]]
  if not paths.is_dir(dir) then
    return nil, MSG.NOT_DIR:format(dir)
  end
  return dir
end

-- gx ---------------------------------------------------------------------------------------------

---The URL gx opens for a WORD: one with a scheme or a colon as it is; otherwise its quoted part
---(or the word) as a GitHub path: owner/repo, or github.com/owner/repo/... cut to the repo.
---@param word string
---@return string
function M.url_of(word)
  if word:find('http', 1, true) or word:find(':', 1, true) then
    return word
  end
  local repo = word:match(QUOTED[1]) or word:match(QUOTED[2]) or word
  if repo:lower():find(GITHUB_HOST, 1, true) then
    return repo:match(GITHUB_REPO) or repo
  end
  return GITHUB .. repo
end

---A URL or a file in the system's default program for it (vim.ui.open: xdg-open, open,
---explorer), detached; warns with the opener's error when it fails. Used by gx and by <M-x> on an
---html file (R32).
---@param target string
function M.open_external(target)
  local cmd, err = vim.ui.open(target)
  local res = cmd and cmd:wait(OPEN_WAIT_MS) or nil
  if res and res.code ~= 0 then
    err = vim.trim(res.stderr or '') ~= '' and vim.trim(res.stderr) or ('exit code ' .. res.code)
  end
  if err then
    warn(MSG.OPEN_FAILED:format(target, err))
  end
end

---gx: the URL under the cursor in the system's default browser (vim.ui.open, R12).
function M.open_url()
  M.open_external(M.url_of(vim.fn.expand('<cWORD>')))
end

-- :ExpandPaths -----------------------------------------------------------------------------------

---:ExpandPaths: after every line that names a readable file (C:/x, /x, {name}/x, $name/x), that
---file's lines and a blank line. Directories and missing files are passed over (B96).
function M.expand_buffer()
  local result = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    table.insert(result, line)
    local trimmed = vim.trim(line)
    local is_path = false
    for _, p in ipairs(PATH_LINE) do
      is_path = is_path or trimmed:match(p) ~= nil
    end
    local file = is_path and paths.resolve(trimmed) or nil
    local content = file and paths.is_file(file) and paths.read_lines(file) or nil
    if content then
      if content[1] then
        content[1] = content[1]:gsub(UTF8_BOM, '')
      end
      vim.list_extend(result, content)
      table.insert(result, '')
    end
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, result)
end

function M.setup()
  keymap.map_list({
    {
      '<leader>wp',
      function()
        M.rewrite_line(M.normalize_line)
      end,
      desc = 'Write the paths of the line with single forward slashes',
    },
    {
      '<leader>-',
      function()
        M.copy_path(true)
      end,
      desc = 'Copy the file path, {my_notes_path} / {code_root_dir} / ... for their dirs',
    },
    {
      '<leader>-',
      function()
        M.copy_path(false)
      end,
      mode = F.mode.X,
      desc = "Copy the file's dir path",
    },
    {
      '<leader>_',
      function()
        M.copy_name(false)
      end,
      desc = 'Copy the file name',
    },
    {
      '<leader>_',
      function()
        M.copy_name(true)
      end,
      mode = F.mode.X,
      desc = 'Copy the file name without its extension',
    },
    {
      'gf',
      function()
        M.open_under_cursor(false)
      end,
      overrides = true,
      desc = 'Open the path under the cursor in a new tab (env vars, {placeholders}, a/ b/, :line)',
    },
    {
      'gF',
      function()
        M.open_under_cursor(true)
      end,
      overrides = true,
      desc = 'Open the path in the clipboard in a new tab (env vars, {placeholders}, a/ b/, :line)',
    },
    {
      '<leader>wo',
      function()
        M.rewrite_line(M.toggle_line)
      end,
      desc = 'Expand the env vars in the paths of the line, or write its paths with them ({my_notes_path}, $HOME)',
    },
    { 'gx', M.open_url, overrides = true, desc = 'Open the URL or GitHub owner/repo under the cursor in the browser' },
  })
  require('nvconf.core.command').command('ExpandPaths', M.expand_buffer, {
    desc = 'After each line naming a file, insert that file',
  })
end

return M
