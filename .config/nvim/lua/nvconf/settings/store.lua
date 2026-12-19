-- The settings file, stdpath('data')/nvim_config.txt: one "Key: value" per line, kept as the
-- old config wrote it so every PC keeps its values. Seeded from
-- {my_notes_path}/scripts/files/nvim_config.txt when missing. $NVIM_CONFIG_STORE points it
-- elsewhere (the tests use a scratch file).
--
-- Keys match case-insensitively, the space after the colon is optional, the value is the rest of
-- the line trimmed. Lines that are not "Key: value" are kept as they are on a write.
local constants = require('nvconf.core.constants')
local paths = require('nvconf.core.paths')

local M = {}

local LINE_PATTERN = '^%s*([%w_]+)%s*:%s*(.-)%s*$'
local LINE_FORMAT = '%s: %s'

---@type { values: table<string, string>, mtime: integer?, size: integer? }?
local cache

---The settings file's path.
---@return string
function M.path()
  local env = paths.env(constants.ENV.SETTINGS_STORE)
  if env then
    return env
  end
  return vim.fs.joinpath(vim.fn.stdpath('data'), constants.SETTINGS_FILE)
end

---The seed file in the user's notes, or nil when $my_notes_path is unset.
---@return string?
function M.seed_path()
  local notes = paths.roots().my_notes_path
  return notes and paths.join(notes, constants.SETTINGS_SEED) or nil
end

---Copies the seed file to the store when the store is missing. Returns whether it copied.
---@return boolean
function M.seed()
  local path = M.path()
  local seed = M.seed_path()
  if paths.exists(path) or not seed or not paths.is_file(seed) then
    return false
  end
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  return vim.uv.fs_copyfile(seed, path) == true
end

---@param path string
---@return uv.fs_stat.result?
local function stat(path)
  return vim.uv.fs_stat(path)
end

---Parses "Key: value" lines; keys lower-cased, the first line of a key wins.
---@param lines string[]
---@return table<string, string>
function M.parse(lines)
  local values = {}
  for _, line in ipairs(lines) do
    local key, value = line:match(LINE_PATTERN)
    if key and values[key:lower()] == nil then
      values[key:lower()] = value
    end
  end
  return values
end

---The file's values by lower-cased key; read again only when the file changed (another nvim
---may write it).
---@return table<string, string>
function M.values()
  local path = M.path()
  local st = stat(path)
  local mtime = st and st.mtime.sec * 1e9 + st.mtime.nsec or nil
  local size = st and st.size or nil
  if cache and cache.mtime == mtime and cache.size == size then
    return cache.values
  end
  local lines = st and paths.read_lines(path) or {}
  cache = { values = M.parse(lines or {}), mtime = mtime, size = size }
  return cache.values
end

---The raw value of a key, or nil when the file has no such line.
---@param key string
---@return string?
function M.read(key)
  return M.values()[key:lower()]
end

---Writes a key's value: its line replaced in place (the first one; later duplicates dropped),
---or appended. Creates the file. Returns true, or false and the error.
---@param key string
---@param value string
---@return boolean, string?
function M.write(key, value)
  local path = M.path()
  local lines = paths.read_lines(path) or {}
  local out, done = {}, false
  for _, line in ipairs(lines) do
    local k = line:match(LINE_PATTERN)
    if k and k:lower() == key:lower() then
      if not done then
        table.insert(out, LINE_FORMAT:format(key, value))
        done = true
      end
    else
      table.insert(out, line)
    end
  end
  if not done then
    table.insert(out, LINE_FORMAT:format(key, value))
  end
  local ok, err = paths.write_lines(path, out)
  cache = nil
  return ok, err
end

---Forgets the cached values (tests).
function M.reset()
  cache = nil
end

return M
