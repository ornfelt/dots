-- The shared quick-open list: {my_notes_path}/files.json, its paths written with {name}
-- placeholders so one list works on every PC (the same rules as up.ps1, up.sh and my_notes'
-- scripts/files/files_json_common.py; core.paths resolves them, I54). The picker shows each entry
-- as written and opens the path it resolves to; Enter opens the chosen files, <C-t> in tabs.
-- <leader>q / <leader>Q (R17: on <leader>w the list waited for the <leader>w* maps, B83).
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local picker = require('nvconf.picker')

local M = {}

local FILES_JSON = 'files.json'
local FILES_KEY = 'files'
local PATH_KEY = 'path'
local COMMENT = '#'
-- show an entry as written ({my_notes_path}/x.txt) instead of the path it resolves to
local SHOW_PLACEHOLDER_PATHS = true
local TITLE = 'Select a file to open (%d%s)'
local MISSING_NOTE = ', %d not here'

---@class nvconf.ListedFile
---@field text string as the picker shows it
---@field path string resolved, absolute

---The raw entries of files.json: data.files or a top-level array, each a string or { path = }.
---@param json string the file
---@return string[]?
local function read_entries(json)
  local log = require('nvconf.core.log')
  local lines = paths.read_lines(json)
  if not lines then
    log.warn(FILES_JSON .. ' not found in ' .. vim.fs.dirname(json))
    return nil
  end
  local ok, data = pcall(vim.json.decode, table.concat(lines, '\n'))
  if not ok or type(data) ~= 'table' then
    log.error('Could not parse ' .. json)
    return nil
  end
  local out = {}
  for _, e in ipairs(data[FILES_KEY] or data) do
    local raw = type(e) == 'table' and e[PATH_KEY] or e
    if type(raw) == 'string' then
      table.insert(out, raw)
    end
  end
  return out
end

---The list's files: resolved, without duplicates (case-insensitive), comments ('#') skipped;
---files missing on this PC left out unless include_missing.
---@param include_missing? boolean
---@param json? string files.json (default {my_notes_path}/files.json)
---@return nvconf.ListedFile[] files, integer missing, integer unresolved
function M.load(include_missing, json)
  local notes = paths.roots().my_notes_path
  json = json or (notes and paths.join(notes, FILES_JSON))
  local raw = json and read_entries(json)
  if not raw then
    return {}, 0, 0
  end
  local files, seen, missing, unresolved = {}, {}, 0, 0
  for _, entry in ipairs(raw) do
    local written = paths.normalize(vim.trim(entry)) --[[@as string]]
    if written ~= '' and written:sub(1, 1) ~= COMMENT then
      local path = paths.resolve(written, { braces = true, missing = 'fail' })
      if not path then
        unresolved = unresolved + 1
      elseif not seen[path:lower()] then
        seen[path:lower()] = true
        if include_missing or paths.exists(path) then
          table.insert(files, { text = SHOW_PLACEHOLDER_PATHS and written or path, path = path })
        else
          missing = missing + 1
        end
      end
    end
  end
  return files, missing, unresolved
end

---@param how string a paths.OPEN command
---@return fun(items: nvconf.PickItem[])
local function opener(how)
  return function(items)
    for _, it in ipairs(items) do
      paths.open(it.path, how)
    end
  end
end

local KEYS = picker.actions('files.json', {
  { '<C-t>', opener(paths.OPEN.TAB), desc = 'Open the file in a new tab' },
})

---Picks files of the list to open.
---@param include_missing? boolean also the entries whose file is not on this PC
function M.open(include_missing)
  local log = require('nvconf.core.log')
  local files, missing, unresolved = M.load(include_missing)
  if #files == 0 then
    log.warn('No files to open from ' .. FILES_JSON)
    return
  end
  if unresolved > 0 then
    log.warn(unresolved .. ' entries use a placeholder that is not set on this machine.')
  end
  local note = missing > 0 and MISSING_NOTE:format(missing) or ''
  picker.pick(files, {
    title = TITLE:format(#files, note),
    on_choice = opener(paths.OPEN.EDIT),
    actions = KEYS,
    multi = true,
    popup = true,
  })
end

function M.setup()
  keymap.map('<leader>q', function()
    M.open(false)
  end, { desc = 'Open a file of {my_notes_path}/files.json' })
  keymap.map('<leader>Q', function()
    M.open(true)
  end, { desc = 'Open a file of {my_notes_path}/files.json, also ones missing on this PC' })
end

return M
