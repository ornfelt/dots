-- From the places of a tab's saved panes back to the splits that make them. Only numbers in here.
local M = {}

---@class wezconf.Axis
---@field start 'left'|'top'
---@field length 'width'|'height'
---@field direction 'Right'|'Bottom' # where a split puts the new pane

---@type wezconf.Axis[]
local AXES = {
  { start = 'left', length = 'width', direction = 'Right' },
  { start = 'top', length = 'height', direction = 'Bottom' },
}

---@class wezconf.Cut
---@field before wezconf.SavedPane[] # what stays in the pane that is split
---@field after wezconf.SavedPane[] # what goes in the new one
---@field direction 'Right'|'Bottom'
---@field share number # of the new pane, 0 - 1; not cells, as the window may have another size now

---@param panes wezconf.SavedPane[]
---@return boolean
local function has_places(panes)
  for _, pane in ipairs(panes) do
    for _, axis in ipairs(AXES) do
      if type(pane[axis.start]) ~= 'number' or type(pane[axis.length]) ~= 'number' then
        return false
      end
    end
  end
  return true
end

--- Whether a line at this place runs through one of the panes.
---@param panes wezconf.SavedPane[]
---@param axis wezconf.Axis
---@param place number
---@return boolean
local function crosses(panes, axis, place)
  for _, pane in ipairs(panes) do
    local start = pane[axis.start]
    if start < place and start + pane[axis.length] > place then
      return true
    end
  end
  return false
end

---@param panes wezconf.SavedPane[]
---@param axis wezconf.Axis
---@return wezconf.Cut?
local function cut_along(panes, axis)
  local first, last = math.huge, -math.huge
  for _, pane in ipairs(panes) do
    first = math.min(first, pane[axis.start])
    last = math.max(last, pane[axis.start] + pane[axis.length])
  end
  for _, candidate in ipairs(panes) do
    local place = candidate[axis.start]
    if place > first and not crosses(panes, axis, place) then
      local cut = { before = {}, after = {}, direction = axis.direction, share = (last - place) / (last - first) }
      for _, pane in ipairs(panes) do
        table.insert(pane[axis.start] < place and cut.before or cut.after, pane)
      end
      return cut
    end
  end
end

--- How to split a group of two or more panes in two: along a line that runs through none of them. There
--- always is one, as wezterm's panes come from splits. Panes without usable places go side by side.
---@param panes wezconf.SavedPane[]
---@return wezconf.Cut
function M.cut(panes)
  if has_places(panes) then
    for _, axis in ipairs(AXES) do
      local cut = cut_along(panes, axis)
      if cut then
        return cut
      end
    end
  end
  return { before = { panes[1] }, after = { table.unpack(panes, 2) }, direction = 'Right', share = 1 - 1 / #panes }
end

--- The pane in the top left corner: the one that is there before a group is split, as a split leaves the
--- old pane on the left or on top.
---@param panes wezconf.SavedPane[]
---@return wezconf.SavedPane
function M.corner(panes)
  local corner = panes[1]
  for _, pane in ipairs(panes) do
    local top, left = pane.top or 0, pane.left or 0
    local corner_top, corner_left = corner.top or 0, corner.left or 0
    if top < corner_top or (top == corner_top and left < corner_left) then
      corner = pane
    end
  end
  return corner
end

return M
