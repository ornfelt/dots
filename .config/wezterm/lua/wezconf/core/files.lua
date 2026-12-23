-- Small text files, read and written whole. Nothing here raises: a file that can't be opened is nil
-- and the reason.
local wezterm = require('wezterm')

local M = {}

local NEW_SUFFIX = '.new' -- of the file replace() writes first

---@param path string
---@return string? text, string? err
function M.read(path)
  local file, err = io.open(path, 'rb')
  if not file then
    return nil, err
  end
  local text = file:read('a')
  file:close()
  return text
end

--- A json file's object or list; nil when the file is missing, half written or something else.
---@param path string
---@return table?
function M.read_json(path)
  local ok, value = pcall(wezterm.json_parse, M.read(path) or '')
  return ok and type(value) == 'table' and value or nil
end

---@param path string
---@param mode 'w'|'a'
---@param text string
---@return boolean ok, string? err
local function put(path, mode, text)
  local file, err = io.open(path, mode)
  if not file then
    return false, err
  end
  local written, write_err = file:write(text)
  local closed, close_err = file:close()
  return written ~= nil and closed == true, write_err or close_err
end

--- Replaces a file's contents.
---@param path string
---@param text string
---@return boolean ok, string? err
function M.write(path, text)
  return put(path, 'w', text)
end

--- Replaces a file's contents by way of a new file beside it: after a crash halfway the old contents are
--- still there, never half of the new ones.
---@param path string
---@param text string
---@return boolean ok, string? err
function M.replace(path, text)
  local new_path = path .. NEW_SUFFIX
  local ok, err = M.write(new_path, text)
  if not ok then
    return false, err
  end
  local renamed, rename_err = os.rename(new_path, path)
  if not renamed then
    os.remove(path) -- Windows doesn't rename onto a file that is there
    renamed, rename_err = os.rename(new_path, path)
  end
  return renamed == true, rename_err
end

---@param path string
---@param text string
---@return boolean ok, string? err
function M.append(path, text)
  return put(path, 'a', text)
end

---@param path string
---@return boolean
function M.exists(path)
  local file = io.open(path, 'rb')
  if file then
    file:close()
  end
  return file ~= nil
end

return M
