-- The tab titles: the name given with LEADER+ALT+,, else the pane's dir; in front of it an icon while a
-- coding agent in the tab has finished and the tab hasn't been visited.
local wezterm = require('wezterm')
local events = require('wezconf.core.events')
local markers = require('wezconf.agents.markers')
local paths = require('wezconf.core.paths')
local settings = require('wezconf.core.settings')
local text = require('wezconf.core.text')

local M = {}

local MIN_COLUMNS = 12
local MARGINS = 2 -- a space on each side
local HOME_TITLE = '~/'

--- The end of a text, where a path says most.
---@param title string
---@param columns integer
---@return string
local function cut_start(title, columns)
  if wezterm.column_width(title) <= columns then
    return title
  end
  return text.ELLIPSIS .. wezterm.truncate_left(title, columns - 1)
end

---@param dir string
---@return string
local function dir_title(dir)
  local title = paths.tilde(dir)
  if title == '~' then
    return HOME_TITLE
  end
  if not settings.get('tab_title_full_path') then
    title = paths.basename(title)
  end
  -- No room for the slashes a path starts with
  return (title:gsub('^/+(.)', '%1'))
end

--- A tab's title, at most this wide.
---@param tab table
---@param columns integer
---@return string
local function title_of(tab, columns)
  local name = tab.tab_title or ''
  if name ~= '' then
    return text.shorten(name, columns - 1)
  end
  local pane = tab.active_pane or {}
  local dir = paths.from_uri(pane.current_working_dir)
  -- A pane without a dir: the debug overlay, a program that never told
  return cut_start(dir and dir_title(dir) or pane.title or '', columns)
end

---@param tab table # wezterm's TabInformation
---@return table[] # format items
local function format_title(tab)
  local icon, icon_color = markers.tab_icon(tab)
  icon = icon or ''
  local icon_columns = wezterm.column_width(icon)
  local title = title_of(tab, settings.get('tab_max_width') - MARGINS - icon_columns)

  local free = math.max(MARGINS, MIN_COLUMNS - icon_columns - wezterm.column_width(title))
  local left, right = (' '):rep(free // 2), (' '):rep(free - free // 2)
  if not icon_color then
    return { { Text = left .. icon .. title .. right } }
  end
  return {
    { Text = left },
    { Foreground = { Color = icon_color } },
    { Text = icon },
    'ResetAttributes',
    { Text = title .. right },
  }
end

function M.setup()
  events.on('format-tab-title', format_title, 'Draw a tab title')
end

return M
