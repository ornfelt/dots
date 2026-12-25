-- The config in a real window, with probes that use it as its own handlers do and probes that press
-- keys (gui.sh: xdotool, on the screen it made for it; gui_windows.py presses them itself). Each probe runs on its own status tick; one with
-- keys presses them first and looks from the next tick on. Results go to WEZCONF_TEST_OUT, as run.lua's do.
local wezterm = require('wezterm')

-- NAME=value lines os.getenv answers with instead. On Windows wezterm puts the user's variables of the
-- registry over its environment, my_notes_path too, and the background worker is started from there.
local answers = {}
for name, value in (os.getenv('WEZCONF_TEST_ENV') or ''):gmatch('([%w_]+)=([^\n]*)') do
  answers[name] = value
end
local real_getenv = os.getenv
os.getenv = function(name)
  return answers[name] or real_getenv(name)
end

-- As ../wezterm.lua does, which would look for lua/ in this dir
local lua_dir = wezterm.config_dir .. '/../lua/'
package.path = lua_dir .. '?.lua;' .. lua_dir .. '?/init.lua;' .. package.path
require('wezconf.core.settings').definitions.nvim_pool_size.default = 2
local config = require('wezconf').build()

local clipboard = require('wezconf.adapters.clipboard')
local events = require('wezconf.core.events')
local files = require('wezconf.core.files')
local markers = require('wezconf.agents.markers')
local message = require('wezconf.status.message')
local nvim_servers = require('wezconf.nvim.servers')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')
local settings = require('wezconf.core.settings')
local worker = require('wezconf.worker')

-- What each OS has for the same thing
local OS = {
  linux = {
    shell = { '/bin/sh' },
    hello = { 'echo', 'hello' },
    program = 'sleep', -- runs in a pane, and how
    program_line = 'sleep 1000',
    split_dir = '/',
    kill = { 'kill', '-9' },
  },
  windows = {
    -- The prompt is the profile's, which isn't read: nothing of the user's is
    shell = {
      'powershell.exe',
      '-NoLogo',
      '-NoProfile',
      '-NoExit',
      '-Command',
      "function prompt { \"$($env:USERNAME): $($PWD.Path -replace '\\\\', '/')> \" }",
    },
    hello = { 'cmd.exe', '/c', 'echo hello' },
    program = 'ping.exe',
    program_line = 'ping -n 1000 127.0.0.1',
    split_dir = 'C:/',
    kill = { 'taskkill', '/F', '/PID' },
  },
}
local here = OS[platform.os]
local SHELL = here.shell
local MESSAGE = 'A message'
local LEADER = 'ctrl+' .. settings.get('leader_key')
local TICK_MS = 200 -- wezterm's default is a second
local TRIES = 15 -- ticks a probe has to come true: a split or a paste takes a moment
local COPIED = 'echo pasted'
local DIRS = { 'a b', 'c#1', '100%' } -- in the home dir: a tab in each is saved and restored
local PROGRAM = here.program -- runs in the first of them
local NEW_DIR_FILE = paths.in_home('new_wez_dir.txt')
-- How gui_windows.py is asked for a key, and its answer
local KEYS_FILE, KEYS_DONE_FILE = paths.in_home('keys.txt'), paths.in_home('keys_done.txt')
local KEY_WAIT_MS, KEY_STEP_MS = 5000, 10

config.status_update_interval = TICK_MS
config.debug_key_events = true -- the log tells which keys arrived, and as what
config.leader.timeout_milliseconds = KEY_WAIT_MS -- the runs take turns at pressing a key
config.default_prog = SHELL -- not the user's shell: nothing of theirs is read or written

local seen = {} ---@type table<string, any> # what a probe leaves for the next one

---@param window table
---@return table[]
local function panes(window)
  return window:active_tab():panes_with_info()
end

---@param window table
---@return integer
local function tab_id(window)
  return window:active_tab():tab_id()
end

--- The first pane of a tab.
---@param window table
---@param number integer
---@return integer
local function pane_of_tab(window, number)
  return window:mux_window():tabs()[number]:panes()[1]:pane_id()
end

--- What an agent's hook does when a response ends in that pane.
---@param pane_id integer
---@param kind 'done'|'failed'
---@return string path
local function write_marker(pane_id, kind)
  local path = paths.state('claude-status', ('%d-%d.%s'):format(wezterm.procinfo.pid(), pane_id, kind))
  files.write(path, 'label=demo\n')
  return path
end

--- Runs a line of shell, without waiting for it.
---@param script string
local function shell(script)
  process.run_background({ 'sh', '-c', script })
end

--- Ends a process at once.
---@param pid integer
local function kill(pid)
  local args = { table.unpack(here.kill) }
  args[#args + 1] = tostring(pid)
  process.run(args)
end

--- Another program copies this text and two newlines.
---@param text string
local function copy_elsewhere(text)
  if platform.is_windows then
    process.run({ 'powershell.exe', '-NoProfile', '-Command', ("Set-Clipboard -Value ('%s' + \"`n`n\")"):format(text) })
    return
  end
  shell(("printf '%s\\n\\n' | xclip -in -selection clipboard"):format(text))
  wezterm.sleep_ms(300)
end

--- nvim's side of LEADER+d: the dir is in the file a moment after the key, which removes it first.
---@param dir string
local function save_dir_soon(dir)
  if platform.is_windows then -- PowerShell takes a while to start: again and again for some seconds
    local line = ('1..30 | %% { [IO.File]::WriteAllText("%s", "%s`n"); Start-Sleep -Milliseconds 100 }'):format(
      NEW_DIR_FILE,
      dir
    )
    process.run_background({ 'powershell.exe', '-NoProfile', '-Command', line })
    return
  end
  shell(('sleep 0.6; echo %s > ~/new_wez_dir.txt'):format(dir))
end

local keys_asked = 0

---@param key string # as xdotool names it
local function press(key)
  if platform.is_linux then
    process.run({ 'xdotool', 'key', key })
    wezterm.sleep_ms(50)
    return
  end
  keys_asked = keys_asked + 1
  files.write(KEYS_FILE, ('%d %s'):format(keys_asked, key))
  for _ = KEY_STEP_MS, KEY_WAIT_MS, KEY_STEP_MS do
    wezterm.sleep_ms(KEY_STEP_MS)
    if files.read(KEYS_DONE_FILE) == tostring(keys_asked) then
      return
    end
  end
  error('nobody pressed ' .. key)
end

--- The window's tabs as the restore should make them: 'dir:panes', a program's name, a mark at the active.
---@param window table
---@return string
local function tabs_as_text(window)
  local active = window:active_tab():tab_id()
  local tabs = {}
  for i, tab in ipairs(window:mux_window():tabs()) do
    local first = tab:panes_with_info()[1].pane
    local program = paths.basename(first:get_foreground_process_name() or ''):lower()
    local dir = paths.basename(paths.from_uri(first:get_current_working_dir()) or '')
    tabs[i] = ('%s:%d%s%s'):format(
      dir,
      #tab:panes(),
      program == PROGRAM and ' ' .. program or '',
      tab:tab_id() == active and ' *' or ''
    )
  end
  return table.concat(tabs, ', ')
end

---@class wezconf.Probe
---@field [1] string # what holds
---@field [2] fun(window: table, pane: table): boolean?, string? # and what it saw, for a failure
---@field keys string[]? # pressed a tick before, as xdotool names them
---@field before fun(window: table, pane: table)? # runs before the keys

-- Each part has a window of its own, at the same time as the others
---@type table<string, wezconf.Probe[]>
local PARTS = {}

PARTS.keys = {
  {
    'on Windows the first window is in the workspace of old',
    function(window)
      return platform.is_linux or window:mux_window():get_workspace() == 'coding'
    end,
  },
  {
    'a handler can wait for a program',
    function()
      local ok, stdout = process.run(here.hello)
      return ok and stdout:gsub('\r', '') == 'hello\n'
    end,
  },
  {
    'a program that is not there is no error',
    function()
      local ok, _, stderr = process.run({ 'no-such-program' })
      return not ok and stderr ~= ''
    end,
  },
  {
    'git answers, and says so when it cannot',
    function()
      return process.git('/no/such/dir', 'status') == nil and process.git('/', 'version') ~= nil
    end,
  },
  {
    'two tabs: messages go on the status line',
    function(window)
      message.notify(window, 'Test', MESSAGE, message.kinds.SUCCESS, { timeout_ms = 60000 })
      return message.visible(window)
    end,
  },
  {
    'LEADER+Enter splits',
    function(window)
      return #panes(window) == 2
    end,
    keys = { LEADER, 'Return' },
  },
  {
    'ALT+h goes to the pane on the left, and past the edge to the right one again',
    function(window)
      seen.left = panes(window)[1].is_active
      return seen.left
    end,
    keys = { 'alt+h' },
  },
  {
    'LEADER+z zooms',
    function(window)
      return panes(window)[1].is_zoomed
    end,
    keys = { LEADER, 'z' },
  },
  {
    'LEADER+SHIFT+f does too, and back',
    function(window)
      return not panes(window)[1].is_zoomed
    end,
    keys = { LEADER, 'shift+f' },
  },
  {
    'ALT+o moves the border',
    function(window)
      return panes(window)[1].width == seen.width + 1
    end,
    before = function(window)
      seen.width = panes(window)[1].width
    end,
    keys = { 'alt+o' },
  },
  {
    'ALT+SHIFT+v pastes without the newlines, so nothing runs',
    function(_, pane)
      local text = pane:get_lines_as_text()
      return text:find(COPIED, 1, true) ~= nil and text:find('\npasted', 1, true) == nil
    end,
    before = function()
      copy_elsewhere(COPIED)
    end,
    keys = { 'alt+shift+v' },
  },
  {
    'ALT+CTRL+SHIFT+j copies the latest lines',
    function()
      local text = clipboard.read() or ''
      return text ~= COPIED and text:find(COPIED, 1, true) ~= nil
    end,
    keys = { 'alt+ctrl+shift+j' },
  },
  {
    'LEADER+f opens the search',
    function(window)
      return window:active_key_table() == 'search_mode'
    end,
    keys = { LEADER, 'f' },
  },
  {
    'LEADER+v opens copy mode',
    function(window)
      return window:active_key_table() == 'copy_mode'
    end,
    keys = { 'Escape', LEADER, 'v' },
  },
  {
    "LEADER+d splits in the dir that comes from nvim's side",
    function(window)
      return #panes(window) == 3
    end,
    before = function()
      save_dir_soon(here.split_dir)
    end,
    keys = { 'q', LEADER, 'd' },
  },
  {
    'LEADER+q closes a pane',
    function(window)
      return #panes(window) == 2
    end,
    keys = { LEADER, 'q' },
  },
  {
    'CTRL+Tab goes to the other tab',
    function(window)
      return tab_id(window) ~= seen.tab
    end,
    before = function(window)
      seen.tab = tab_id(window)
    end,
    keys = { 'ctrl+Tab' },
  },
  {
    'LEADER+1 goes to the first tab',
    function(window)
      return tab_id(window) == window:mux_window():tabs()[1]:tab_id()
    end,
    keys = { LEADER, '1' },
  },
  {
    'the background worker was started and has answered',
    function()
      return worker.state() ~= nil
    end,
  },
  {
    'LEADER+c turns the usage on and asks the worker for it',
    function()
      return files.read(paths.state('claude-usage.toggle')) == 'on'
        and files.exists(paths.state('claude-usage.request'))
    end,
    -- On by default on Windows: off, then on
    keys = platform.is_linux and { LEADER, 'c' } or { LEADER, 'c', LEADER, 'c' },
  },
  {
    'an agent finished in the other tab: that tab has an icon, the marker waits',
    function()
      return markers.tab_icon({ panes = { { pane_id = seen.pane } } }) ~= nil and files.exists(seen.marker)
    end,
    before = function(window)
      seen.pane = pane_of_tab(window, 2)
      seen.marker = write_marker(seen.pane, 'done')
    end,
    keys = {},
  },
  {
    'visiting it removes the marker',
    function()
      return not files.exists(seen.marker)
    end,
    keys = { LEADER, '2' },
  },
  {
    -- Both are there for the screenshot: a named tab, an icon and a message
    'a tab can have a name; the first one has failed',
    function(window)
      return window:active_tab():get_title() == 'named' and files.exists(seen.marker)
    end,
    before = function(window)
      window:active_tab():set_title('named')
      seen.marker = write_marker(pane_of_tab(window, 1), 'failed')
    end,
    keys = {},
  },
  {
    'the list of keys is written',
    function()
      return (files.read(paths.state('wezterm_keybinds.txt')) or ''):find('\nleader-enter | ', 1, true) ~= nil
    end,
  },
}

PARTS.sessions = {
  {
    'LEADER+m saves the tabs',
    function()
      return files.exists(paths.state('sessions', 'wezterm_state_coding.json')), seen.saved
    end,
    before = function(window)
      for i, name in ipairs(DIRS) do
        local dir = paths.in_home(name)
        process.make_dir(dir)
        local tab, pane = window:mux_window():spawn_tab({ cwd = dir }) -- with args, wezterm ignores the cwd
        if i == 1 then
          pane:send_text(here.program_line .. '\r')
        elseif i == 2 then
          pane:split({ direction = 'Right', cwd = dir })
          seen.saved_active = tab
        end
      end
      seen.saved_active:activate()
      wezterm.sleep_ms(1000) -- the program is there
      seen.saved = tabs_as_text(window)
    end,
    keys = { LEADER, 'm' },
  },
  {
    'LEADER+. restores them in an empty window, and its first pane goes',
    function(window)
      seen.restored = tabs_as_text(window)
      -- Windows gets the panes, not their programs
      local expected = platform.is_linux and seen.saved or seen.saved:gsub(' ' .. PROGRAM:gsub('%p', '%%%0'), '')
      return seen.restored == expected, ('%d tab before it, then %s'):format(seen.before_restore, seen.restored)
    end,
    before = function(window)
      local spare = window:mux_window():spawn_tab({ args = SHELL })
      local old = window:mux_window():tabs()
      spare:activate()
      for _, tab in ipairs(old) do
        if tab:tab_id() ~= spare:tab_id() then
          for _, pane in ipairs(tab:panes()) do
            kill(pane:get_foreground_process_info().pid)
            -- Gone already when the shell itself was in front
            pcall(pane.send_text, pane, 'exit\r')
          end
        end
      end
      for _ = 1, 30 do
        wezterm.sleep_ms(100)
        if #window:mux_window():tabs() == 1 then
          break
        end
      end
      seen.before_restore = #window:mux_window():tabs()
    end,
    keys = { LEADER, 'period' },
  },
  {
    'the pool of nvim servers is there, and a client gets an answer',
    function()
      local pool = nvim_servers.list()
      if #pool ~= 2 or not (pool[1].alive and pool[2].alive) then
        return false
      end
      local address = nvim_servers.address(pool[1].name)
      local ok, stdout = process.run({ 'nvim', '--headless', '--server', address, '--remote-expr', '6*7' })
      return ok and stdout:match('%d+') == '42'
    end,
  },
  {
    'LEADER+r reports them',
    function()
      local text = files.read(paths.in_home('wez_nvim_log.txt')) or ''
      return text:find('result: pool: 2 free (min 2), 2 total', 1, true) ~= nil
    end,
    keys = { LEADER, 'r' },
  },
  {
    'ended servers take their files with them',
    function()
      return #nvim_servers.running() == 0
    end,
    before = function()
      for _, server in ipairs(nvim_servers.list()) do
        kill(server.pid)
      end
    end,
    keys = {},
  },
}

local PROBES = PARTS[os.getenv('WEZCONF_TEST_PART')]
local lines, next_probe, pressed, busy, tries = {}, 1, false, false, 0

--- One step of the probes: presses the keys of the next one, or looks at what became of them.
local function step(window, pane)
  local probe = PROBES[next_probe]
  if not probe then
    return
  end
  if probe.keys and not pressed then
    pressed = true
    if probe.before then
      probe.before(window, pane)
    end
    if platform.is_linux then
      process.run({ 'xdotool', 'search', '--name', '.', 'windowfocus' }) -- no window manager gives it the focus
    end
    for _, key in ipairs(probe.keys) do
      press(key)
    end
    return
  end
  local ok, result, saw = pcall(probe[2], window, pane)
  tries = tries + 1
  if not (ok and result) and tries < TRIES then
    return
  end
  pressed, tries = false, 0
  next_probe = next_probe + 1
  if ok and result then
    lines[#lines + 1] = 'ok ' .. probe[1]
  else
    lines[#lines + 1] = ('FAIL %s: %s'):format(probe[1], tostring(ok and saw or result))
  end
  if next_probe > #PROBES then
    lines[#lines + 1] = 'done'
    files.write(assert(os.getenv('WEZCONF_TEST_OUT')), table.concat(lines, '\n') .. '\n')
  end
end

wezterm.on('gui-startup', function()
  local window = wezterm.mux.all_windows()[1] -- on Windows the config's own handler has opened it
  if not window then
    _, _, window = wezterm.mux.spawn_window({ args = SHELL })
  end
  window:spawn_tab({ args = SHELL })
end)

events.on('update-right-status', function(window, pane)
  if busy then -- a step waits for programs, and the ticks go on
    return
  end
  busy = true
  local ok, err = pcall(step, window, pane)
  busy = false
  assert(ok, err)
end, 'Run the next probe')

return config
