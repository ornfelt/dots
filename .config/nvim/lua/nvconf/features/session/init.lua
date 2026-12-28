-- Sessions in ~/.vim/sessions. <leader>m saves the open tabs and splits twice: a :mksession file
-- (s_<name>.vim) and a layout file (s_layout_<name>.vim, read by nvcs: layout.lua), named after the
-- project the tabs show. <leader>. picks a saved session and sources it. :RemoveSession picks one
-- and deletes it, its layout file and their backups in {my_notes_path}/.vim
-- (<UserDomain>_<file>, copied there by the user's sync scripts).
local command = require('nvconf.core.command').command
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local layout = require('nvconf.features.session.layout')

local M = {}

local SESSION_DIR = '.vim/sessions' -- under the home dir
local NOTES_DIR = '.vim' -- under my_notes_path: the backups and hard_coded_paths.txt
local PATTERNS_FILE = 'hard_coded_paths.txt'
local SESSION_PREFIX = 's'
local LAYOUT_PREFIX = 's_layout'
local EXT = '.vim'
local NAME_SEP = '_'
local DEFAULT_SESSION = SESSION_PREFIX .. EXT
-- a session needs at least this many tabs (B99: the old rule reduced to this)
local MIN_TABS = 2
-- the first number an unnamed session gets (s2.vim)
local FIRST_NUMBER = 2
-- :mksession writes each window's alternate file (balt) and the argument list ($argadd); loading
-- the session lists those buffers again, so every save would carry more of them
local HISTORY_LINES = { '^balt ', '^%$argadd ' }

local MSG_TOO_FEW = 'Not saving: Less than required tabs are open.'
local MSG_SAVED = 'Session data saved to %s'
local MSG_NO_PATTERNS = 'Could not open file: %s'
local MSG_NONE = 'No session files found in %s'
local MSG_LOADED = 'Session loaded from %s'
local MSG_KEEP_DEFAULT = 'Cannot delete the default session file (s.vim).'
local MSG_DELETED = 'Deleted:\n%s'
local MSG_NOTHING_DELETED = 'No files were deleted.'
local MSG_DELETE_FAILED = 'Error deleting %s: %s'

---The session dir: ~/.vim/sessions, ~ as nvim expands it ($HOME in nvim), normalized. On a Windows
---PC with a network home drive that is $HOMEDRIVE$HOMEPATH (H:\), which nvim never puts into the
---process environment: roots().home, read with os.getenv, is $USERPROFILE there, where the old
---config's sessions never were (N86).
---@return string
function M.dir()
  local home = vim.env.HOME
  return paths.join(home and paths.strip_slash(paths.normalize(home) --[[@as string]]) or paths.roots().home, SESSION_DIR)
end

---The layout file of a session file, one rule for save and remove (B101: s2.vim's layout is
---s_layout_2.vim, which removing it missed): s.vim -> s_layout.vim, s_x_gfx.vim ->
---s_layout_x_gfx.vim, s2.vim -> s_layout_2.vim.
---@param session string a session file's name
---@return string
function M.layout_name(session)
  local rest = session:sub(#SESSION_PREFIX + 1, -#EXT - 1)
  if rest ~= '' and rest:sub(1, 1) ~= NAME_SEP then
    rest = NAME_SEP .. rest
  end
  return LAYOUT_PREFIX .. rest .. EXT
end

---The session file of a name part ('' -> s.vim, 'x_gfx' -> s_x_gfx.vim).
---@param name string
---@return string
local function session_file(name)
  return SESSION_PREFIX .. (name ~= '' and NAME_SEP .. name or '') .. EXT
end

---The saved sessions (s*.vim, not the layout files), by name.
---@return { name: string, path: string }[]
function M.list()
  local dir = M.dir()
  local out = {}
  for name, kind in vim.fs.dir(dir) do
    local lower = name:lower()
    if kind == 'file' and vim.startswith(lower, SESSION_PREFIX) and vim.endswith(lower, EXT) and not lower:find(LAYOUT_PREFIX, 1, true) then
      table.insert(out, { name = name, path = paths.join(dir, name) })
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

---hard_coded_paths.txt's lines (trimmed, no empty ones); a missing file is reported, as before.
---@param notes string?
---@return string[]
local function read_patterns(notes)
  if not notes then
    return {}
  end
  local file = paths.join(notes, NOTES_DIR, PATTERNS_FILE)
  local lines = paths.read_lines(file)
  if not lines then
    log.info(MSG_NO_PATTERNS:format(file))
    return {}
  end
  local out = {}
  for _, line in ipairs(lines) do
    line = vim.trim(line)
    if line ~= '' then
      table.insert(out, line)
    end
  end
  return out
end

---Takes the alternate-file and argument-list lines out of a session file.
---@param path string
local function strip_history(path)
  local lines = assert(paths.read_lines(path))
  local kept = vim.tbl_filter(function(line)
    for _, pat in ipairs(HISTORY_LINES) do
      if line:match(pat) then
        return false
      end
    end
    return true
  end, lines)
  if #kept ~= #lines then
    assert(paths.write_lines(path, kept))
  end
end

---<leader>m: writes the layout file and the session file (both overwritten when they exist).
function M.save()
  local tabs = vim.api.nvim_list_tabpages()
  if #tabs < MIN_TABS then
    log.info(MSG_TOO_FEW)
    return
  end
  local dir = M.dir()
  local notes = paths.roots().my_notes_path
  local name = layout.session_name(layout.files_by_tab(tabs), { notes = notes, patterns = read_patterns(notes) })
  local session
  if name then
    session = session_file(name)
  else
    local n = FIRST_NUMBER
    session = SESSION_PREFIX .. n .. EXT
    while paths.exists(paths.join(dir, session)) or paths.exists(paths.join(dir, M.layout_name(session))) do
      n = n + 1
      session = SESSION_PREFIX .. n .. EXT
    end
  end
  local layout_path = paths.join(dir, M.layout_name(session))
  local session_path = paths.join(dir, session)
  assert(paths.write_lines(layout_path, layout.lines(tabs)))
  log.info(MSG_SAVED:format(layout_path))
  -- escaped (N32: a # in the name, from a dir such as c#, took the alternate file's name)
  vim.cmd('mksession! ' .. paths.ex(session_path))
  strip_history(session_path)
end

---Sources a session file.
---@param path string
function M.load(path)
  vim.cmd('silent source ' .. paths.ex(path))
  log.debug(MSG_LOADED:format(path))
end

---Deletes a session, its layout file and their backups (<UserDomain>_<file> in
---{my_notes_path}/.vim); the default session s.vim is kept.
---@param session string a session file's name
function M.remove(session)
  if session == DEFAULT_SESSION then
    log.info(MSG_KEEP_DEFAULT)
    return
  end
  local dir = M.dir()
  local layout_file = M.layout_name(session)
  local targets = { paths.join(dir, session), paths.join(dir, layout_file) }
  local roots = paths.roots()
  if roots.my_notes_path and roots.user_domain then
    for _, file in ipairs({ session, layout_file }) do
      table.insert(targets, paths.join(roots.my_notes_path, NOTES_DIR, roots.user_domain .. NAME_SEP .. file))
    end
  end
  log.debug(function()
    return 'Deleting: ' .. table.concat(targets, ' ')
  end)
  local removed = {}
  for _, path in ipairs(targets) do
    local ok, err, code = vim.uv.fs_unlink(path)
    if ok then
      table.insert(removed, path)
    elseif code ~= 'ENOENT' then
      log.error(MSG_DELETE_FAILED:format(path, err))
    end
  end
  log.info(#removed > 0 and MSG_DELETED:format(table.concat(removed, '\n')) or MSG_NOTHING_DELETED)
end

---The sessions, or nil (reported) when there are none.
---@return { name: string, path: string }[]?
local function sessions_or_report()
  local list = M.list()
  if #list == 0 then
    log.info(MSG_NONE:format(M.dir()))
    return nil
  end
  return list
end

---<leader>.: pick a session ("1: s_x_gfx.vim", ...) and load it.
function M.pick_load()
  local list = sessions_or_report()
  if not list then
    return
  end
  local items = {}
  for _, s in ipairs(list) do
    table.insert(items, { text = s.name, value = s.path })
  end
  require('nvconf.picker').pick(items, {
    title = 'Select Session',
    command = true,
    numbered = true,
    on_choice = function(chosen)
      M.load(chosen[1].value)
    end,
  })
end

---:RemoveSession: pick a session and delete it.
function M.pick_remove()
  local list = sessions_or_report()
  if not list then
    return
  end
  require('nvconf.picker').pick(vim.tbl_map(function(s)
    return s.name
  end, list), {
    title = 'Remove Session',
    command = true,
    on_choice = function(chosen)
      M.remove(chosen[1].value)
    end,
  })
end

function M.setup()
  keymap.map('<leader>.', M.pick_load, { desc = 'Pick a saved session (~/.vim/sessions) and load it' })
  keymap.map('<leader>m', M.save, { desc = 'Save the tabs and splits as a session named after the project (+ a layout file for nvcs)' })
  command('RemoveSession', M.pick_remove, { desc = 'Pick a saved session and delete it, its layout file and their backups' })
end

return M
