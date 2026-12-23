-- The message about sessions that have ended: which, where they are, and which still wait.
--
--   💥 Error in gfx (rate_limit, tab 1, pane 11)  ·  ✨ Finished in notes (wezterm 5052, tab 2, pane 4)
local wezterm = require('wezterm')
local agents = require('wezconf.agents')
local message = require('wezconf.status.message')
local settings = require('wezconf.core.settings')
local text = require('wezconf.core.text')

local M = {}

M.TIMEOUT_MS = message.TIMEOUT_MS + 1000 -- a little longer than other messages

-- Also in front of the tab's title. '🤖 ' sits lower than the text: its antenna fills the box.
M.icons = { DONE = '✨ ', FAILED = '💥 ' }
-- A desktop notification has a font of its own, where only ASCII is sure to be there
local TOAST_ICONS = { DONE = '\\o/ ', FAILED = ':( ' }

local SEPARATOR = '  ·  ' -- between the failed, the finished and the waiting ones
local SHORT_LABEL_COLUMNS = 15

---@class wezconf.MarkerWords
---@field part string # a place: its name, its number
---@field separator string # between the details of a session
---@field finished string
---@field names table<string, string>? # shorter names of places

---@type wezconf.MarkerWords
local LONG = { part = '%s %s', separator = ', ', finished = 'Finished in ' }
---@type wezconf.MarkerWords
local SHORT = {
  part = '%s%s',
  separator = ' ',
  finished = '',
  names = { wezterm = 'w', window = 'win', tab = 't', pane = 'p' },
}

--- A pane of this wezterm, nil when there is none with this id.
---@param pane_id integer
---@return table?
function M.mux_pane(pane_id)
  local ok, pane = pcall(wezterm.mux.get_pane, pane_id)
  return ok and pane or nil
end

--- The position of the element whose method returns id.
---@param list table[]
---@param method string
---@param id integer
---@return integer?
local function position(list, method, id)
  for index, element in ipairs(list) do
    if element[method](element) == id then
      return index
    end
  end
end

--- The numbers of the window, only when there are several, and the tab a pane of this wezterm is in now:
--- tabs may have moved since the hook ran.
---@param pane_id integer
---@return integer? window, integer? tab
local function place_now(pane_id)
  local pane = M.mux_pane(pane_id)
  local window, tab = pane and pane:window(), pane and pane:tab()
  if not window or not tab then
    return nil
  end
  local windows = wezterm.mux.all_windows()
  return #windows > 1 and position(windows, 'window_id', window:window_id()) or nil,
    position(window:tabs(), 'tab_id', tab:tab_id())
end

--- 'gfx (rate_limit, tab 3, pane 18)'
---@param marker wezconf.Marker
---@param words wezconf.MarkerWords
---@return string
local function describe(marker, words)
  local details = { marker.error }
  local function add(name, number)
    if number then
      details[#details + 1] = words.part:format((words.names or {})[name] or name, number)
    end
  end
  if marker.mine then
    local window, tab = place_now(marker.pane_id)
    add('window', window)
    add('tab', tab)
  else
    add('wezterm', marker.instance)
    add('window', marker.window ~= '1' and marker.window or nil)
    add('tab', marker.tab)
  end
  add('pane', marker.pane_id)

  local label = marker.label or agents.named(marker.agent).label
  if words == SHORT then
    label = text.shorten(label, SHORT_LABEL_COLUMNS)
  end
  return ('%s (%s)'):format(label, table.concat(details, words.separator))
end

---@param markers wezconf.Marker[]
---@param words wezconf.MarkerWords
---@return string
local function describe_all(markers, words)
  table.sort(markers, function(a, b)
    return a.name < b.name
  end)
  local parts = {}
  for i, marker in ipairs(markers) do
    parts[i] = describe(marker, words)
  end
  return table.concat(parts, ', ')
end

--- The window the user looks at, else the first one.
---@param fallback table
---@return table
local function target_window(fallback)
  local windows = wezterm.gui.gui_windows()
  for _, window in ipairs(windows) do
    if window:is_focused() then
      return window
    end
  end
  return windows[1] or fallback
end

--- The title of a desktop notification: the agent's, the default one's when several have ended.
---@param markers wezconf.Marker[]
---@return string
local function title_of(markers)
  local agent = agents.named(markers[1].agent)
  for _, marker in ipairs(markers) do
    if agents.named(marker.agent) ~= agent then
      return agents.named().title
    end
  end
  return agent.title
end

--- One message for all the sessions that have just ended. The failed ones lead and make it a warning.
--- Every wezterm says it on its status line; a desktop notification comes only from one that has a pane
--- of these.
---@param fresh wezconf.Marker[] # not empty
---@param waiting wezconf.Marker[] # ended earlier, not visited yet
---@param window table # the one whose tick found them
function M.announce(fresh, waiting, window)
  local words = settings.get('agent_short_messages') and SHORT or LONG
  local target = target_window(window)
  local icons = message.visible(target) and M.icons or TOAST_ICONS

  local done, failed, any_mine = {}, {}, false
  for _, marker in ipairs(fresh) do
    table.insert(marker.failed and failed or done, marker)
    any_mine = any_mine or marker.mine
  end

  local parts = {}
  if #failed > 0 then
    parts[#parts + 1] = icons.FAILED .. 'Error in ' .. describe_all(failed, words)
  end
  if #done > 0 then
    parts[#parts + 1] = icons.DONE .. words.finished .. describe_all(done, words)
  end
  if #waiting > 0 then
    parts[#parts + 1] = 'waiting: ' .. describe_all(waiting, words)
  end
  message.notify(
    target,
    title_of(fresh),
    table.concat(parts, SEPARATOR),
    #failed > 0 and message.kinds.WARNING or message.kinds.SUCCESS,
    { toast = any_mine, timeout_ms = M.TIMEOUT_MS, prefix = false } -- the icons say how it ended
  )
end

return M
