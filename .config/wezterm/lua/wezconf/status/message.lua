-- Short messages on the status line, in front of what it normally shows, instead of desktop
-- notifications:
--
--   message.progress(window, 'Saving session...')                      stays until the result
--   message.notify(window, 'Sessions', 'Saved', message.kinds.SUCCESS) goes away by itself
--
-- The status line is part of the tab bar. While that is hidden (one tab), or with the
-- status_messages setting off, notify() raises a desktop notification and progress() does nothing.
--
-- There is one message at a time, in one window; a newer one replaces it. The status tick, once a
-- second, draws the line through render(), which is also what lets a message expire.
local wezterm = require('wezterm')
local constants = require('wezconf.core.constants')
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')

local M = {}

local colors = constants.colors

---@alias wezconf.MessageKind 'progress'|'success'|'failure'|'warning'
M.kinds = {
  PROGRESS = 'progress',
  SUCCESS = 'success',
  FAILURE = 'failure',
  WARNING = 'warning', -- something went wrong outside wezterm
}
local LOOKS = {
  [M.kinds.PROGRESS] = { color = colors.blue_bright, prefix = '' },
  [M.kinds.SUCCESS] = { color = colors.green, prefix = '✓ ' },
  [M.kinds.FAILURE] = { color = colors.red, prefix = '✗ ' },
  [M.kinds.WARNING] = { color = colors.orange_bright, prefix = '⚠ ' },
}

M.TIMEOUT_MS = 3000
local TOAST_TIMEOUT_MS = platform.is_linux and 3000 or 2000
local SEPARATOR = '  ' -- between the message and the rest of the line, as between its parts

---@class wezconf.Message
---@field text string
---@field color string
---@field window_id integer
---@field expires_at integer? # os.time(); nil: stays until the next message
local current = nil ---@type wezconf.Message?

-- The rest of the line as last drawn, per window: a message is drawn at once, not on the next tick
local last_tail = {} ---@type table<integer, table[]>

--- Whether a message would show on the window's status line. A desktop notification can't draw
--- wezterm's nerd font icons, so a caller may want plain text for it.
---@param window table
---@return boolean
function M.visible(window)
  if not settings.get('status_messages') then
    return false
  elseif not settings.get('hide_tab_bar_with_one_tab') then
    return true
  end
  local ok, tabs = pcall(function()
    return window:mux_window():tabs()
  end)
  return ok and #tabs > 1
end

--- Draws the line: the message when it is this window's, then the rest.
---@param window table
local function redraw(window)
  local id = window:window_id()
  local segments = {}
  if current and current.window_id == id then
    segments = {
      { Foreground = { Color = current.color } },
      { Text = current.text },
      'ResetAttributes',
      { Text = SEPARATOR },
    }
  end
  for _, segment in ipairs(last_tail[id] or {}) do
    segments[#segments + 1] = segment
  end
  window:set_right_status(wezterm.format(segments))
end

---@param window table
---@param kind wezconf.MessageKind
---@param text string
---@param opts { timeout_ms: integer?, prefix: boolean? }
local function show(window, kind, text, opts)
  local look = LOOKS[kind]
  local lasts = kind ~= M.kinds.PROGRESS
  current = {
    text = (opts.prefix == false and '' or look.prefix) .. text,
    color = look.color,
    window_id = window:window_id(),
    -- The tick is a second apart and os.time() counts whole seconds
    expires_at = lasts and os.time() + math.max(1, math.ceil((opts.timeout_ms or M.TIMEOUT_MS) / 1000)) or nil,
  }
  redraw(window)
end

--- Shows what is going on, until notify() replaces it.
---@param window table
---@param text string
function M.progress(window, text)
  if M.visible(window) then
    show(window, M.kinds.PROGRESS, text, {})
  end
end

---@class wezconf.NotifyOptions
---@field timeout_ms integer? # on the status line; a desktop notification has its own
---@field prefix boolean? # false: without the kind's symbol, for a text with an icon of its own
---@field toast boolean? # false: no desktop notification when the line is hidden

--- Shows a result.
---@param window table
---@param title string # of the desktop notification
---@param text string
---@param kind wezconf.MessageKind
---@param opts wezconf.NotifyOptions?
function M.notify(window, title, text, kind, opts)
  opts = opts or {}
  if M.visible(window) then
    show(window, kind, text, opts)
    return
  end
  if current then
    current = nil
    redraw(window)
  end
  if opts.toast ~= false then
    window:toast_notification(title, text, nil, TOAST_TIMEOUT_MS)
  end
end

--- Draws the status line with these segments, the message in front of them. Only the status tick
--- calls this, instead of window:set_right_status().
---@param window table
---@param tail table[]
function M.render(window, tail)
  last_tail[window:window_id()] = tail
  if current and current.expires_at and os.time() >= current.expires_at then
    current = nil
  end
  redraw(window)
end

return M
