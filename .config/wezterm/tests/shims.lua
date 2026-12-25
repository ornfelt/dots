-- Fake wezterm objects for the tests: windows, tabs and panes whose calls are recorded, and
-- the wezterm functions with side effects replaced by recorders. Nothing here starts a
-- program (only git and the harmless ones a test allows), sleeps or opens anything.
local wezterm = require('wezterm')

local M = {}

local CALLBACK_PREFIX = 'callback-'
local ALLOWED_PROGRAMS = { git = true } -- run_child_process really runs these
local FAKE_NOW = 1800000000 -- what os.time() returns, so nothing depends on the clock
-- What the other programs print; a scene with tools = false has none of them
local CANNED_OUTPUT = {
  tmux = '/srv/tmux dir\n',
  timeout = 'clip text\r\n\n', -- the clipboard readers and notifiers run under timeout
  ['win32yank.exe'] = 'clip text\r\n\n',
  ps = 'zsh\nfirefox-esr\n',
  tasklist = '"chrome.exe","12","Console","1","1 K"\r\n',
}

M.calls = {} -- every recorded call since the last take()
M.handlers = {} -- event name -> list of functions, in wezterm.on order
M.callbacks = {} -- 'callback-<n>' -> function given to wezterm.action_callback
M.now = FAKE_NOW
M.on_sleep = nil ---@type fun()? what happens elsewhere while a handler sleeps
M.parents = {} -- pid -> process info, for wezterm.procinfo.get_info_for_pid
M.PID = 4242 -- what wezterm.procinfo.pid() returns
M.HOSTNAME = 'host' -- wezterm.hostname(), and this PC in the tests' file:// URIs

-- ---------------------------------------------------------------------------
-- Text
-- ---------------------------------------------------------------------------

--- One line of text for any value: sorted keys, whole floats as integers, bytes that are not
--- valid UTF-8 escaped, a callback as <callback> (its number depends on the load order).
function M.dump(value)
  local kind = type(value)
  if kind == 'number' then
    return ('%.10g'):format(value)
  elseif kind == 'string' then
    if value:sub(1, #CALLBACK_PREFIX) == CALLBACK_PREFIX and M.callbacks[value] then
      return '<callback>'
    end
    if not utf8.len(value) then
      value = value:gsub('[\128-\255]', function(c)
        return ('\\x%02x'):format(c:byte())
      end)
    end
    return '"' .. value:gsub('\27', '\\e'):gsub('\r', '\\r'):gsub('\n', '\\n') .. '"'
  elseif kind == 'function' then
    return '<function>'
  elseif kind ~= 'table' then
    local ok, text = pcall(wezterm.to_string, value)
    return ok and text or tostring(value)
  end
  if value.EmitEvent and M.callbacks[value.EmitEvent] then
    return '<callback>'
  end
  local parts, count = {}, 0
  for _ in pairs(value) do
    count = count + 1
  end
  if count == #value then
    for _, item in ipairs(value) do
      parts[#parts + 1] = M.dump(item)
    end
    return '[' .. table.concat(parts, ', ') .. ']'
  end
  local keys = {}
  for key in pairs(value) do
    keys[#keys + 1] = key
  end
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, key in ipairs(keys) do
    parts[#parts + 1] = tostring(key) .. '=' .. M.dump(value[key])
  end
  return '{' .. table.concat(parts, ', ') .. '}'
end

--- wezterm.format's input as readable text: <#98971a>, <italic>, <reset>, then the text.
local function format_segments(segments)
  local out = {}
  for _, segment in ipairs(segments) do
    if type(segment) == 'string' then
      out[#out + 1] = segment == 'ResetAttributes' and '<reset>' or '<' .. segment .. '>'
    elseif segment.Text then
      out[#out + 1] = segment.Text
    elseif segment.Foreground then
      out[#out + 1] = '<' .. (segment.Foreground.Color or segment.Foreground.AnsiColor) .. '>'
    elseif segment.Attribute then
      local name, value = next(segment.Attribute)
      out[#out + 1] = '<' .. name:lower() .. (value == true and '' or '=' .. tostring(value)) .. '>'
    else
      out[#out + 1] = M.dump(segment)
    end
  end
  return table.concat(out)
end

function M.record(name, ...)
  local args = {}
  for i = 1, select('#', ...) do
    args[i] = M.dump((select(i, ...)))
  end
  M.calls[#M.calls + 1] = name .. '(' .. table.concat(args, ', ') .. ')'
end

--- The calls since the last take(), and forgets them.
function M.take()
  local calls = M.calls
  M.calls = {}
  return calls
end

-- ---------------------------------------------------------------------------
-- wezterm functions
-- ---------------------------------------------------------------------------

function M.emit(name, ...)
  for _, handler in ipairs(M.handlers[name] or {}) do
    if handler(...) == false then
      return false
    end
  end
  return true
end

--- Replaces what has side effects. opts.real_clock keeps os.time (for timing runs).
function M.install(opts)
  opts = opts or {}
  local real_run = wezterm.run_child_process
  local callback_count, timer_depth = 0, 0

  wezterm.on = function(name, handler)
    M.handlers[name] = M.handlers[name] or {}
    table.insert(M.handlers[name], handler)
  end
  wezterm.emit = M.emit
  wezterm.action_callback = function(callback)
    callback_count = callback_count + 1
    local id = CALLBACK_PREFIX .. callback_count
    M.callbacks[id] = callback
    return { EmitEvent = id }
  end
  wezterm.format = format_segments
  wezterm.hostname = function()
    return M.HOSTNAME
  end
  wezterm.run_child_process = function(args)
    M.record('run', args)
    if ALLOWED_PROGRAMS[args[1]] then
      return real_run(args)
    end
    local output = M.scene and M.scene.tools and CANNED_OUTPUT[args[1]]
    if output then
      return true, output, ''
    end
    return false, '', args[1] .. ': not found'
  end
  wezterm.background_child_process = function(args)
    M.record('background', args)
  end
  wezterm.open_with = function(...)
    M.record('open_with', ...)
  end
  wezterm.sleep_ms = function(ms)
    M.record('sleep_ms', ms)
    if M.on_sleep then
      M.on_sleep()
    end
  end
  for _, level in ipairs({ 'info', 'warn', 'error' }) do
    wezterm['log_' .. level] = function(...)
      M.record('log_' .. level, ...)
    end
  end
  -- A timer fires at once, but one that arms another only records it
  wezterm.time.call_after = function(seconds, callback)
    M.record('call_after', seconds)
    if timer_depth == 0 then
      timer_depth = 1
      pcall(callback)
      timer_depth = 0
    end
  end
  -- This process under its fake pid, by its real name
  M.parents[M.PID] = wezterm.procinfo.get_info_for_pid(wezterm.procinfo.pid())
  wezterm.procinfo.pid = function()
    return M.PID
  end
  wezterm.procinfo.get_info_for_pid = function(pid)
    return M.parents[pid]
  end
  wezterm.mux.rename_workspace = function(...)
    M.record('mux.rename_workspace', ...)
  end
  wezterm.mux.spawn_window = function(args)
    M.record('mux.spawn_window', args)
    return M.scene.mux_window:active_tab(), M.scene.pane, M.scene.mux_window
  end
  wezterm.mux.all_windows = function()
    return M.scene and M.scene.mux_windows or {}
  end
  wezterm.mux.get_pane = function(id)
    for _, pane in ipairs(M.scene and M.scene.all_panes or {}) do
      if pane:pane_id() == id then
        return pane
      end
    end
  end
  if wezterm.gui then
    wezterm.gui.gui_windows = function()
      return M.scene and { M.scene.window } or {}
    end
  end

  if not opts.real_clock then
    local real_time, real_date = os.time, os.date
    os.time = function(when)
      return when and real_time(when) or M.now
    end
    os.date = function(format, when)
      return real_date(format, when or M.now)
    end
    wezterm.strftime = function()
      return '<now>'
    end
  end
end

-- ---------------------------------------------------------------------------
-- Windows, tabs and panes
-- ---------------------------------------------------------------------------

--- An object with getters (fixed return values) and recorded methods.
local function object(name, getters, recorded)
  local self = {}
  for method, value in pairs(getters) do
    self[method] = type(value) == 'function' and value or function()
      return value
    end
  end
  for _, method in ipairs(recorded) do
    self[method] = function(_, ...)
      local args = { ... }
      for i = 1, #args do
        if type(args[i]) == 'table' and args[i].pane_id then
          args[i] = nil -- the pane an action goes to: always the scene's
        end
      end
      M.record(name .. ':' .. method, table.unpack(args))
    end
  end
  return self
end

--- Builds a scene and makes it the current one.
--- spec: cwd (URI text or nil), cwds (one per tab instead), process ({ name, children, ppid }), tabs (count), panes (count
--- in the active tab, side by side), zoomed, text (the scrollback), selection, alt_screen,
--- tools (false: no other program is installed)
function M.new_scene(spec)
  local scene = { all_panes = {}, tools = spec.tools ~= false }
  local process = spec.process or { name = 'zsh' }
  local tabs = {}

  local function new_pane(id, tab_ref)
    local pane = object('pane', {
      pane_id = id,
      get_foreground_process_info = process,
      get_foreground_process_name = '/usr/bin/' .. process.name,
      get_dimensions = { cols = 120, viewport_rows = 40, scrollback_rows = 500 },
      get_lines_as_text = spec.text or '',
      is_alt_screen_active = spec.alt_screen or false,
      get_title = process.name,
      tab = function()
        return tab_ref.tab
      end,
      window = function()
        return scene.mux_window
      end,
    }, { 'send_text', 'paste', 'activate' })
    pane.get_current_working_dir = function()
      return tab_ref.cwd
    end
    pane.split = function(_, args)
      M.record('pane:split', args)
      return new_pane(id + 100, tab_ref)
    end
    table.insert(scene.all_panes, pane)
    return pane
  end

  local function new_tab(id, pane_count)
    local tab_ref, panes, infos = { cwd = (spec.cwds or {})[id] or spec.cwd }, {}, {}
    for i = 1, pane_count do
      panes[i] = new_pane(id * 10 + i, tab_ref)
      infos[i] = {
        pane = panes[i],
        index = i - 1,
        is_active = i == 1,
        is_zoomed = (spec.zoomed and i == 1) or false,
        left = (i - 1) * 61,
        top = 0,
        width = 60,
        height = 40,
        pixel_width = 600,
        pixel_height = 800,
      }
    end
    tab_ref.tab = object('tab', {
      tab_id = id,
      panes = function()
        return panes
      end,
      panes_with_info = function()
        return infos
      end,
      active_pane = panes[1],
      -- Side by side: only Right / Next / Prev exist from the first pane
      get_pane_direction = function(_, direction)
        if pane_count > 1 and (direction == 'Right' or direction == 'Next' or direction == 'Prev') then
          return panes[2]
        end
      end,
    }, { 'set_title', 'activate' })
    return tab_ref.tab
  end

  for i = 1, spec.tabs or 1 do
    tabs[i] = new_tab(i, i == 1 and (spec.panes or 1) or 1)
  end

  scene.mux_window = object('mux_window', {
    window_id = 0,
    tabs = function()
      return tabs
    end,
    active_tab = tabs[1],
    active_pane = function()
      return tabs[1]:active_pane()
    end,
    get_workspace = 'default',
    gui_window = function()
      return scene.window
    end,
  }, {})
  scene.mux_windows = { scene.mux_window } -- a test can add another scene's
  scene.mux_window.spawn_tab = function(_, args)
    M.record('mux_window:spawn_tab', args)
    return new_tab(#tabs + 10, 1)
  end
  scene.window = object('window', {
    window_id = 0,
    mux_window = scene.mux_window,
    active_tab = tabs[1],
    active_pane = function()
      return tabs[1]:active_pane()
    end,
    is_focused = true,
    get_selection_text_for_pane = spec.selection or '',
  }, {
    'perform_action',
    'set_right_status',
    'set_left_status',
    'toast_notification',
    'copy_to_clipboard',
    'maximize',
  })
  scene.pane = tabs[1]:active_pane()
  M.scene = scene
  return scene
end

--- The TabInformation object format-tab-title gets.
function M.tab_information(cwd)
  local pane = { pane_id = 11, current_working_dir = cwd, title = 'zsh' }
  return { tab_id = 1, tab_index = 0, is_active = true, active_pane = pane, panes = { pane } }
end

return M
