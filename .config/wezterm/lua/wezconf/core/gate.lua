-- When a key or a segment exists: `when = { os = 'windows', has = 'smear_cursor' }`. Every field of
-- a gate must hold; no gate always holds. Kept as data so a list of keys can say why one is off.
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')

local M = {}

---@class wezconf.Gate
---@field os wezconf.Os?
---@field build wezconf.Build?
---@field has string? # a capability of core/platform.lua
---@field setting string? # a boolean setting that is on

---@type table<string, fun(value: string): boolean>
local CHECKS = {
  os = function(value)
    return platform.os == value
  end,
  build = function(value)
    return platform.running == value
  end,
  has = platform.has,
  setting = settings.get,
}
local ORDER = { 'os', 'build', 'has', 'setting' }
-- Two gates with different values of these never hold together
local EXCLUSIVE = { 'os', 'build' }

---@param gate wezconf.Gate?
---@return boolean
function M.allows(gate)
  for field, value in pairs(gate or {}) do
    local check = assert(CHECKS[field], 'unknown gate: ' .. tostring(field))
    if not check(value) then
      return false
    end
  end
  return true
end

--- A gate in words, 'os windows, has smear_cursor'; nil without one.
---@param gate wezconf.Gate?
---@return string?
function M.text(gate)
  local parts = {}
  for _, field in ipairs(ORDER) do
    if gate and gate[field] then
      parts[#parts + 1] = field .. ' ' .. gate[field]
    end
  end
  return #parts > 0 and table.concat(parts, ', ') or nil
end

--- Whether two gates can never hold on the same PC.
---@param a wezconf.Gate?
---@param b wezconf.Gate?
---@return boolean
function M.exclusive(a, b)
  for _, field in ipairs(EXCLUSIVE) do
    local left, right = a and a[field], b and b[field]
    if left and right and left ~= right then
      return true
    end
  end
  return false
end

return M
