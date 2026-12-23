-- Shows a saved session, its tabs and panes as a small tree: in a desktop notification, or in a list over
-- the pane where there is no program for one (Windows).
local wezterm = require('wezterm')
local constants = require('wezconf.core.constants')
local map = require('wezconf.core.map')
local notifier = require('wezconf.adapters.notifier')
local paths = require('wezconf.core.paths')
local programs = require('wezconf.sessions.programs')
local store = require('wezconf.sessions.store')

local M = {}

local colors = constants.colors

local TITLE = 'WezTerm session: '
local NOTIFICATION = { app = 'wezterm-session', id = 7312, timeout_ms = 15000 }
local COLORS = {
  tab = colors.yellow_bright,
  active = colors.aqua_bright,
  program = colors.purple_bright,
  dim = colors.gray_light,
}
local ACTIVE_MARK = '●'
local BRANCH, LAST_BRANCH = '├ ', '└ '
local UNKNOWN_DIR = '?'

-- A line is a list of these; both ways to show it are made from the same lines
---@class wezconf.Span
---@field text string
---@field color string?
---@field bold boolean?

---@param session wezconf.Session
---@return string # 'saved 2026-11-14 13:20 · 4 tabs, 6 panes'
local function summary(session)
  local panes = 0
  for _, tab in ipairs(session.tabs) do
    panes = panes + #tab.panes
  end
  local counts = ('%d tabs, %d panes'):format(#session.tabs, panes)
  return session.saved_at and ('saved %s · %s'):format(session.saved_at, counts) or counts
end

---@param line wezconf.Span[]
local function mark_active(line)
  line[#line + 1] = { text = ' ' }
  line[#line + 1] = { text = ACTIVE_MARK, color = COLORS.active }
end

---@param session wezconf.Session
---@return wezconf.Span[][]
local function lines_of(session)
  local lines = { { { text = summary(session), color = COLORS.dim } } }
  for number, tab in ipairs(session.tabs) do
    local line = { { text = 'Tab ' .. number, color = COLORS.tab, bold = true } }
    if tab.is_active then
      mark_active(line)
    end
    lines[#lines + 1] = line

    for i, pane in ipairs(tab.panes) do
      local dir, program = store.dir_of(pane), programs.in_pane(pane)
      line = {
        { text = i == #tab.panes and LAST_BRANCH or BRANCH, color = COLORS.dim },
        { text = dir and paths.tilde(dir) or UNKNOWN_DIR },
      }
      if program then
        line[#line + 1] = { text = ' ' }
        line[#line + 1] = { text = '[' .. program .. ']', color = COLORS.program }
      end
      if pane.is_active and #tab.panes > 1 then
        mark_active(line)
      end
      lines[#lines + 1] = line
    end
  end
  lines[#lines + 1] = { { text = paths.tilde(store.path(session.name)), color = COLORS.dim } }
  return lines
end

---@param lines wezconf.Span[][]
---@return string # Pango markup
local function as_markup(lines)
  local out = {}
  for i, line in ipairs(lines) do
    local parts = {}
    for j, span in ipairs(line) do
      local text = notifier.escape(span.text)
      text = span.bold and '<b>' .. text .. '</b>' or text
      parts[j] = span.color and ('<span foreground="%s">%s</span>'):format(span.color, text) or text
    end
    out[i] = table.concat(parts)
  end
  return table.concat(out, '\n')
end

---@param lines wezconf.Span[][]
---@return { label: string }[] # an InputSelector's
local function as_choices(lines)
  local choices = {}
  for i, line in ipairs(lines) do
    local items = {}
    for _, span in ipairs(line) do
      items[#items + 1] = 'ResetAttributes'
      if span.color then
        items[#items + 1] = { Foreground = { Color = span.color } }
      end
      if span.bold then
        items[#items + 1] = { Attribute = { Intensity = 'Bold' } }
      end
      items[#items + 1] = { Text = span.text }
    end
    choices[i] = { label = wezterm.format(items) }
  end
  return choices
end

---@param window table
---@param pane table
---@param session wezconf.Session
function M.show(window, pane, session)
  local title, lines = TITLE .. session.name, lines_of(session)
  if
    notifier.send({
      app = NOTIFICATION.app,
      id = NOTIFICATION.id,
      timeout_ms = NOTIFICATION.timeout_ms,
      title = title,
      markup = as_markup(lines),
    })
  then
    return
  end
  local nothing = map.callback(title, function() end) -- Enter only closes the list
  window:perform_action(
    wezterm.action.InputSelector({ title = title, choices = as_choices(lines), action = nothing }),
    pane
  )
end

return M
