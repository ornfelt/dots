-- The background worker's icons on the status line: the nvim servers and the keyboard. ../worker.lua
-- starts it and reads its answer.
local constants = require('wezconf.core.constants')
local settings = require('wezconf.core.settings')
local worker = require('wezconf.worker')

local M = {}

local colors = constants.colors

local SEPARATOR = '  ' -- after the last icon
local ICON_SEPARATOR = ' '
-- wezterm draws a glyph wider than its cell only into a space of the same text; without one it shrinks
-- the icon to the cell
local ROOM = ' '

---@class wezconf.WorkerIcon
---@field text string
---@field dim boolean? # italic and dim pick the icon's size: options/fonts.lua

-- Glyphs of the nerd font wezterm brings along
---@type table<string, wezconf.WorkerIcon>
local ICONS = {
  nvim = { text = utf8.char(0xe62b), dim = true }, -- nf-dev-vim; or 0xe6ae, nf-custom-neovim
  keyboard = { text = utf8.char(0xf11c) }, -- nf-fa-keyboard_o; or 0xf030c, nf-md-keyboard
}
local UNKNOWN_ICON = utf8.char(0xf128) -- nf-fa-question

local OUT_OF_DATE_TEXT = 'nvim servers out of date'
local REFERENCE_NEWER_TEXT = 'nvim dotfiles newer than servers'

---@param items (table|string)[]
---@param text string
---@param color string
---@param attributes table[]? # format items
local function add(items, text, color, attributes)
  items[#items + 1] = { Foreground = { Color = color } }
  for _, attribute in ipairs(attributes or {}) do
    items[#items + 1] = attribute
  end
  items[#items + 1] = { Text = text }
  items[#items + 1] = 'ResetAttributes'
end

--- The nvim icon's color, nil for no icon: nothing to see, or no server that could be out of date.
---@param nvim table
---@return string? color, integer? stale how many servers are
local function nvim_color(nvim)
  if not nvim.enabled or (nvim.servers or 0) == 0 then
    return nil
  elseif nvim.reference_newer then
    return colors.blue_bright, nvim.stale_servers -- a lua file in the dotfiles copy is newer
  elseif nvim.out_of_date then
    return colors.orange_bright, nvim.stale_servers -- the config is newer than the servers
  end
  return settings.get('worker_ok_icons') and colors.green or nil
end

--- The keyboard icon's color, nil for no icon.
---@param keyboard table
---@return string?
local function keyboard_color(keyboard)
  if not keyboard.enabled or keyboard.keychron == nil then
    return nil
  end
  local ahk_runs = (keyboard.ahk or 0) > 0
  if keyboard.keychron == ahk_runs then
    return colors.orange_bright -- caps lock is mapped twice or not at all, normally for one tick
  end
  if keyboard.keychron then
    return colors.blue_bright -- it remaps itself
  end
  return settings.get('worker_ok_icons') and colors.green or nil -- AutoHotkey does
end

---@param state table
---@return table[]
local function icons(state)
  local shown = {} ---@type { icon: wezconf.WorkerIcon, color: string, stale: integer? }[]
  local color, stale = nvim_color(state.nvim or {})
  if color then
    shown[#shown + 1] = { icon = ICONS.nvim, color = color, stale = stale }
  end
  color = keyboard_color(state.keyboard or {})
  if color then
    shown[#shown + 1] = { icon = ICONS.keyboard, color = color }
  end

  local items, separator = {}, ''
  for i, item in ipairs(shown) do
    if i > 1 then
      items[#items + 1] = { Text = ICON_SEPARATOR }
    end
    local attributes = { { Attribute = { Italic = true } } }
    if item.icon.dim then
      attributes[2] = { Attribute = { Intensity = 'Half' } }
    end
    add(items, item.icon.text .. ROOM, item.color, attributes)
    separator = SEPARATOR:sub(#ROOM + 1) -- the icon's room is a part of it
    if settings.get('worker_counts') and (item.stale or 0) > 0 then
      -- A text of its own: next to digits the glyph would be drawn wider
      add(items, ' ' .. item.stale, item.color)
      separator = SEPARATOR
    end
  end
  if #items > 0 then
    items[#items + 1] = { Text = separator }
  end
  return items
end

--- Without the icons: a text, only while something is out of date.
---@param nvim table
---@return table[]
local function warning(nvim)
  local text, color
  if nvim.reference_newer then
    text, color = REFERENCE_NEWER_TEXT, colors.blue_bright
  elseif nvim.out_of_date then
    text, color = OUT_OF_DATE_TEXT, colors.orange_bright
  else
    return {}
  end
  if settings.get('worker_counts') then
    text = ('%s (%d/%d)'):format(text, nvim.stale_servers or 0, nvim.servers or 0)
  end
  local items = {}
  add(items, text, color)
  items[#items + 1] = { Text = SEPARATOR }
  return items
end

---@return table[] # format items
function M.segments()
  if not worker.enabled() then
    return {}
  end
  local state = worker.state()
  if not settings.get('worker_icons') then
    return warning(state and state.nvim or {})
  elseif state then
    return icons(state)
  end
  local items = {}
  if settings.get('worker_unknown_icon') then
    add(items, UNKNOWN_ICON, colors.gray)
    items[#items + 1] = { Text = SEPARATOR }
  end
  return items
end

return M
