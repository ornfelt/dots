-- Sessions: a window's tabs, with their panes, dirs and programs, saved to a file and built up again.
--
-- There is one, NAME, whatever the workspace is called, so a new window restores what any window saved.
-- A plugin can take the place of this module: it needs save(window), restore(window) and
-- show(window, pane).
local log = require('wezconf.core.log')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')
local restore = require('wezconf.sessions.restore')
local show = require('wezconf.sessions.show')
local store = require('wezconf.sessions.store')
local text = require('wezconf.core.text')

local M = {}

local NAME = 'coding'
local TITLE = 'WezTerm Session Manager'
local SAVED_AT_FORMAT = '%Y-%m-%d %H:%M'
-- A window with less isn't saved: pressing the key in the wrong one would lose the real session
local MIN_TABS, MIN_DIRS = 3, 3
local BROKEN_FILE = 'invalid or empty state file'

---@param info table # of tab:panes_with_info()
---@return wezconf.SavedPane
local function capture_pane(info)
  local pane = info.pane
  local process = pane:get_foreground_process_info()
  return {
    pane_id = tostring(pane:pane_id()),
    index = info.index,
    is_active = info.is_active,
    is_zoomed = info.is_zoomed,
    left = info.left,
    top = info.top,
    width = info.width,
    height = info.height,
    pixel_width = info.pixel_width,
    pixel_height = info.pixel_height,
    cwd = paths.decode_uri(pane:get_current_working_dir()),
    tty = pane:get_foreground_process_name(),
    argv = process and process.argv,
  }
end

--- What there is to save of a window; nil and the reason when it is too little.
---@param window table
---@return wezconf.Session? session, string? reason
local function capture(window)
  local mux_window = window:mux_window()
  local tabs, active_tab = mux_window:tabs(), mux_window:active_tab()
  if #tabs < MIN_TABS then
    return nil, ('less than %d tabs'):format(MIN_TABS)
  end
  local session = { name = NAME, saved_at = os.date(SAVED_AT_FORMAT), tabs = {} }
  local dirs, dir_count = {}, 0
  for i, tab in ipairs(tabs) do
    local panes = {}
    for j, info in ipairs(tab:panes_with_info()) do
      local pane = capture_pane(info)
      panes[j] = pane
      if pane.cwd and not dirs[pane.cwd] then
        dirs[pane.cwd] = true
        dir_count = dir_count + 1
      end
    end
    session.tabs[i] = {
      tab_id = tostring(tab:tab_id()),
      is_active = active_tab ~= nil and tab:tab_id() == active_tab:tab_id(),
      panes = panes,
    }
  end
  if dir_count < MIN_DIRS then
    return nil, ('less than %d unique dirs'):format(MIN_DIRS)
  end
  return session
end

---@param window table
---@param result string
---@param kind wezconf.MessageKind
local function say(window, result, kind)
  message.notify(window, TITLE, result, kind)
end

--- Says what is going on, then how it went. An error in the work is a result too: without that, the first
--- message would stay.
---@param window table
---@param progress string
---@param failed string # the start of the text for an error
---@param work fun(): boolean, string # good, and the result's text
local function report(window, progress, failed, work)
  message.progress(window, progress)
  local ok, good, result = pcall(work)
  if not ok then
    log.error(TITLE .. ': ' .. tostring(good))
    good, result = false, ('%s (%s)'):format(failed, text.first_line(tostring(good)))
  end
  say(window, result, good and message.kinds.SUCCESS or message.kinds.FAILURE)
end

--- Saves the window's tabs.
---@param window table
function M.save(window)
  local failed = 'Failed to save workspace state'
  report(window, ('Saving session: %s...'):format(NAME), failed, function()
    local session, reason = capture(window)
    if not session then
      return false, ('Skipping save: %s.'):format(reason)
    end
    local ok, err = store.write(session)
    if not ok then
      return false, ('%s (%s)'):format(failed, err)
    end
    return true, 'Workspace state saved successfully'
  end)
end

--- Builds the saved tabs up again, in a window with one tab and pane.
---@param window table
function M.restore(window)
  local failed = 'Workspace state loading failed for workspace: ' .. NAME
  report(window, ('Restoring session: %s...'):format(NAME), failed, function()
    local session, exists = store.read(NAME)
    if not session and not exists then
      return false, 'Workspace state file not found for workspace: ' .. NAME
    end
    local ok, reason = false, BROKEN_FILE ---@type boolean, string?
    if session then
      ok, reason = restore.build(window, session)
    end
    if not ok then
      return false, ('%s (%s)'):format(failed, reason)
    end
    return true, 'Workspace state loaded for workspace: ' .. NAME
  end)
end

--- Shows what restore() would bring back.
---@param window table
---@param pane table
function M.show(window, pane)
  local session, exists = store.read(NAME)
  if session then
    show.show(window, pane, session)
  else
    local problem = exists and 'The saved session is broken: ' or 'No saved session: '
    say(window, problem .. store.path(NAME), message.kinds.FAILURE)
  end
end

return M
