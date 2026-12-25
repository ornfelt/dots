-- Dumps what a wezterm config sets up and does, as text two configs can be compared by:
-- options, keys (and the entries a later one overrides), mouse bindings, key tables, event
-- handlers, pane variables, then what every key callback, the status tick and the tab titles
-- do against the fakes of shims.lua. dump.sh runs it, as the config file of a wezterm process.
--
-- Environment:
--   WEZCONF_DUMP_TARGET   the config file to dump
--   WEZCONF_DUMP_OUT      the file to write
--   WEZCONF_DUMP_MODE     dump (default) or times (config load, a cold and a warm status tick)
--   WEZCONF_DUMP_TRIPLE   wezterm.target_triple to pretend, e.g. x86_64-pc-windows-msvc
--   WEZCONF_DUMP_ENV      NAME=value lines os.getenv answers with instead (NAME= : unset)
--                         On Windows wezterm puts the user's variables of the registry over its environment
--   WEZCONF_DUMP_FIXTURES the dir with dump.sh's repos (clean, dirty) and files
--   WEZCONF_DUMP_COMMIT   the commit wezterm.version pretends to be built from (in clean)
local wezterm = require('wezterm')

package.path = wezterm.config_dir .. '/?.lua;' .. package.path
local shims = require('shims')

local real_getenv = os.getenv
local target = assert(real_getenv('WEZCONF_DUMP_TARGET'), 'WEZCONF_DUMP_TARGET is not set')
local out_path = assert(real_getenv('WEZCONF_DUMP_OUT'), 'WEZCONF_DUMP_OUT is not set')
local fixtures = assert(real_getenv('WEZCONF_DUMP_FIXTURES'), 'WEZCONF_DUMP_FIXTURES is not set')
local mode = real_getenv('WEZCONF_DUMP_MODE') or 'dump'

--- A path as a pane reports its cwd: file://host/srv, file://host/C:/srv.
---@param path string
---@return string
local function file_uri(path)
  return 'file://host' .. (path:match('^/') and '' or '/') .. path
end

local STATUS_EVENTS = { 'update-right-status', 'update-status' }
local TICKS_WARM = 20 -- a warm tick is too short to time alone

local lines = {}
local function add(text)
  lines[#lines + 1] = text
end
local function section(name)
  add('')
  add('== ' .. name)
end

-- ---------------------------------------------------------------------------
-- The variant, then the config under test
-- ---------------------------------------------------------------------------

local fake_env = {}
for name, value in (real_getenv('WEZCONF_DUMP_ENV') or ''):gmatch('([%w_]+)=([^\n]*)') do
  fake_env[name] = value
end
os.getenv = function(name)
  local value = fake_env[name]
  if value == nil then
    return real_getenv(name)
  end
  return value ~= '' and value or nil
end
wezterm.target_triple = real_getenv('WEZCONF_DUMP_TRIPLE') or wezterm.target_triple

wezterm.version = '20260101-120000-' .. (real_getenv('WEZCONF_DUMP_COMMIT') or '00000000')
wezterm.executable_dir = fixtures .. '/clean'
-- On Windows home_dir is the user's profile whatever HOME says, and the old session manager saved there
wezterm.home_dir = assert(real_getenv('HOME'), 'HOME is not set')
wezterm.config_file = target
wezterm.config_dir = target:match('^(.*)[/\\]') or '.'
local builder = wezterm.config_builder()

local function now_ms()
  return tonumber(wezterm.time.now():format('%s.%f')) * 1000
end

-- An option this build doesn't know makes the real load fail; here it is listed and skipped,
-- so the rest of the config can still be compared
local rejected = {}
local new_builder = wezterm.config_builder
wezterm.config_builder = function()
  local real = new_builder()
  return setmetatable({}, {
    __index = function(_, name)
      return real[name]
    end,
    __newindex = function(_, name, value)
      local ok = pcall(function()
        real[name] = value
      end)
      if not ok then
        rejected[#rejected + 1] = name .. ' = ' .. shims.dump(value)
      end
    end,
    __pairs = function()
      return pairs(real)
    end,
  })
end

shims.install({ real_clock = mode == 'times' })
local chunk = assert(loadfile(target))
local started = now_ms()
local loaded, config = pcall(chunk)
local load_ms = now_ms() - started
local load_calls = shims.take()

local function tick(scene)
  for _, event in ipairs(STATUS_EVENTS) do
    shims.emit(event, scene.window, scene.pane)
  end
end

local function finish()
  local text = table.concat(lines, '\n') .. '\n'
  -- Server names in UNC patterns are nobody's business in a committed dump
  text = text:gsub('(\\\\\\\\)%w+(\\%.)', '%1<server>%2')
  local file = assert(io.open(out_path, 'w'))
  file:write(text)
  file:close()
  return builder -- the defaults: show-keys has nothing of ours to print
end

-- show-keys hides a config error (it prints the default keys and exits 0)
if not loaded then
  add('LOAD ERROR ' .. tostring(config))
  return finish()
end

if mode == 'times' then
  local scene = shims.new_scene({ cwd = file_uri(fixtures) .. '/clean', tabs = 3 })
  started = now_ms()
  tick(scene)
  local cold_ms = now_ms() - started
  started = now_ms()
  for _ = 1, TICKS_WARM do
    tick(scene)
  end
  add(('%.3f %.3f %.3f'):format(load_ms, cold_ms, (now_ms() - started) / TICKS_WARM))
  return finish()
end

-- ---------------------------------------------------------------------------
-- What the config sets
-- ---------------------------------------------------------------------------

local SHOWN_BELOW = { keys = true, mouse_bindings = true, key_tables = true, set_environment_variables = true }

--- 'LEADER|SHIFT+q' for a key entry, however its case and modifier order were written.
local function normalized(entry)
  local mods, key = {}, entry.key
  for mod in (entry.mods or 'NONE'):gmatch('[^|%s]+') do
    mods[mod] = true
  end
  if #key == 1 and key:match('%u') then
    mods.SHIFT = true
    key = key:lower()
  end
  mods.NONE = nil
  local names = {}
  for mod in pairs(mods) do
    names[#names + 1] = mod
  end
  table.sort(names)
  return table.concat(names, '|') .. (#names > 0 and '+' or '') .. key
end

--- Prints key entries by name, the last one of a name being the one that works.
local function add_keys(entries)
  local effective, overridden = {}, {}
  for position, entry in ipairs(entries or {}) do
    local name = normalized(entry)
    if effective[name] then
      overridden[#overridden + 1] = effective[name]
    end
    effective[name] = { name = name, position = position, entry = entry }
  end
  local names = {}
  for name in pairs(effective) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    add(name .. ' -> ' .. shims.dump(effective[name].entry.action))
  end
  for _, item in ipairs(overridden) do
    add('overridden: ' .. item.name .. ' -> ' .. shims.dump(item.entry.action))
  end
  return effective, names
end

local options = {}
for name in pairs(config) do
  if not SHOWN_BELOW[name] then
    options[#options + 1] = name
  end
end
table.sort(options)
section('options')
for _, name in ipairs(options) do
  add(name .. ' = ' .. shims.dump(config[name]))
end

section('options this build rejects (the config does not load with one)')
for _, option in ipairs(rejected) do
  add(option)
end

section(('keys (%d entries)'):format(#(config.keys or {})))
local keys, key_names = add_keys(config.keys)

section('mouse bindings')
for _, entry in ipairs(config.mouse_bindings or {}) do
  add((entry.mods or 'NONE') .. ' ' .. shims.dump(entry.event) .. ' -> ' .. shims.dump(entry.action))
end

section('key tables')
for name, entries in pairs(config.key_tables or {}) do
  add('table ' .. name)
  add_keys(entries)
end

section('events')
local events = {}
for name, handlers in pairs(shims.handlers) do
  events[#events + 1] = name .. ' x' .. #handlers
end
table.sort(events)
for _, event in ipairs(events) do
  add(event)
end

section('pane variables')
local variables = {}
for name in pairs(config.set_environment_variables or {}) do
  variables[#variables + 1] = name
end
table.sort(variables)
for _, name in ipairs(variables) do
  add(name .. ' = ' .. shims.dump(config.set_environment_variables[name]))
end

section('calls while loading')
for _, call in ipairs(load_calls) do
  add(call)
end

-- ---------------------------------------------------------------------------
-- What it does
-- ---------------------------------------------------------------------------

local is_windows = wezterm.target_triple:find('windows', 1, true) ~= nil
local clean_repo = file_uri(fixtures) .. '/clean/sub%20dir'
local prompt = is_windows and 'tester: C:/x> ' or 'tester:x/ (main) $ '
local scrollback = table.concat({
  prompt .. 'first',
  'one',
  'two',
  prompt .. 'second',
  'three',
  prompt,
  '',
  '',
}, '\n')

local SCENES = {
  { name = 'shell', cwd = clean_repo, text = scrollback, selection = 'https://example.com/a,b' },
  {
    name = 'split',
    cwd = clean_repo,
    tabs = 4,
    panes = 2,
    cwds = { clean_repo, 'file://host/var/log/', 'file://host/srv/b%23c', 'file://host/srv/b%23c' },
  },
  { name = 'zoomed', cwd = file_uri(fixtures), tabs = 2, panes = 2, zoomed = true },
  { name = 'tmux', cwd = clean_repo, process = { name = 'tmux: client' } },
  { name = 'claude', cwd = clean_repo, process = { name = is_windows and 'node.exe' or 'node', ppid = 40 } },
  {
    name = 'copilot',
    cwd = clean_repo,
    alt_screen = true,
    process = {
      name = 'ccs.sh',
      children = { { name = is_windows and 'copilot.exe' or 'copilot' } },
    },
  },
  { name = 'no-tools', cwd = file_uri(fixtures) .. '/dirty', tabs = 2, tools = false },
}
shims.parents[40] = { name = is_windows and 'claude.exe' or 'claude', ppid = 1 }

--- Adds what fn does in every scene, scenes with the same outcome on one line.
local function add_effects(label, fn)
  local outcomes, order = {}, {}
  for _, spec in ipairs(SCENES) do
    local scene = shims.new_scene(spec)
    shims.take()
    local ok, err = pcall(fn, scene)
    local calls = shims.take()
    if not ok then
      calls[#calls + 1] = 'ERROR ' .. tostring(err):gsub('\n.*', '')
    end
    local outcome = #calls > 0 and table.concat(calls, '; ') or 'nothing'
    if not outcomes[outcome] then
      outcomes[outcome] = {}
      order[#order + 1] = outcome
    end
    table.insert(outcomes[outcome], spec.name)
  end
  for _, outcome in ipairs(order) do
    add(('%s [%s]: %s'):format(label, table.concat(outcomes[outcome], ' '), outcome))
  end
end

--- The function a key action runs: a callback, or the handlers of an event it emits.
local function function_of(action)
  local event = type(action) == 'table' and action.EmitEvent
  if not event then
    return nil
  end
  return shims.callbacks[event] or function(...)
    return shims.emit(event, ...)
  end
end

-- nvim answers the split key's CTRL+w d while the handler sleeps
shims.on_sleep = function()
  local file = assert(io.open(real_getenv('HOME') .. '/new_wez_dir.txt', 'w'))
  file:write('/srv/new dir\n')
  file:close()
end

section('key callbacks')
for _, name in ipairs(key_names) do
  local action = keys[name].entry.action
  local fn = function_of(action)
  if fn then
    add_effects(name, function(scene)
      fn(scene.window, scene.pane)
    end)
  elseif type(action) == 'table' then
    -- PromptInputLine and QuickSelectArgs run a callback on their result
    local _, args = next(action)
    fn = type(args) == 'table' and args.action and function_of(args.action)
    if fn then
      add_effects(name .. ' result', function(scene)
        fn(scene.window, scene.pane, 'typed line')
      end)
    end
  end
end

section('startup')
for _, command in ipairs({ false, { args = { 'top' }, cwd = '/srv' } }) do
  shims.new_scene({})
  shims.emit('gui-startup', command or nil)
  for _, call in ipairs(shims.take()) do
    add((command and 'start -- top: ' or 'no command: ') .. call)
  end
end

section('status')
local function add_tick(label, spec)
  local scene = shims.new_scene(spec)
  shims.now = shims.now + 60 -- past every message and cache
  shims.take()
  local ok, err = pcall(tick, scene)
  for _, call in ipairs(shims.take()) do
    add(label .. ': ' .. call)
  end
  if not ok then
    add(label .. ': ERROR ' .. tostring(err):gsub('\n.*', ''))
  end
end

local function write_file(path, contents)
  local file = assert(io.open(path, 'w'))
  file:write(contents)
  file:close()
end
local real_home = (real_getenv('HOME')):gsub('\\', '/')
local state_dir = real_home .. '/.wezterm/'
local function write_worker_state(state)
  state.updated = shims.now + 60
  write_file(state_dir .. 'bg-status.json', wezterm.json_encode(state))
end

add_tick('no cwd', {})
add_tick('no repo', { cwd = file_uri(fixtures), tabs = 2 })
add_tick('clean repo', { cwd = file_uri(fixtures) .. '/clean', tabs = 2 })
add_tick('dirty repo', { cwd = file_uri(fixtures) .. '/dirty', tabs = 2 })
write_file(state_dir .. 'claude-usage.toggle', 'on')
write_worker_state({
  nvim = { enabled = true, servers = 5, stale_servers = 0 },
  keyboard = { enabled = true, keychron = true, ahk = 0 },
  claude_usage = {
    enabled = true,
    five_hour = { percent = 6 },
    seven_day = { percent = 92 },
    scoped = { { name = 'Fable', percent = 12 } },
    attention = 1,
  },
})
add_tick('worker, usage 92%', { cwd = file_uri(fixtures) .. '/clean', tabs = 2 })
write_worker_state({
  nvim = { enabled = true, servers = 5, stale_servers = 2, out_of_date = true },
  keyboard = { enabled = true, keychron = false, ahk = 1 },
  claude_usage = { enabled = true, error = { code = 'network' } },
})
add_tick('worker, stale nvim, no network', { tabs = 2 })
write_file(
  state_dir .. 'pc-remote-status.json',
  wezterm.json_encode({
    updated = shims.now + 60,
    tailscale = { checked = true, state = 'disconnected', detail = 'x' },
  })
)
add_tick('tailscale down', { tabs = 2 })
write_file(state_dir .. 'claude-status/' .. shims.PID .. '-11.failed', 'label=gfx\nerror=rate_limit\n')
shims.parents[9] = { name = is_windows and 'wezterm-gui.exe' or 'wezterm-gui' } -- the other wezterm still runs
write_file(state_dir .. 'claude-status/9-4.done', 'label=notes\ntab=2\nagent=copilot\n')
add_tick('claude markers', { tabs = 2 })
add_tick('one tab (the bar is hidden)', {})

section('tab titles')
local home_uri = file_uri(real_home)
local TITLE_CWDS = {
  home_uri,
  home_uri .. '/',
  home_uri .. '/dev/x',
  home_uri .. '/dev/C%23/BloogBot',
  home_uri .. '/a%20b',
  'file://host/',
  'file://host/var/log/',
  'file://host/srv/r%C3%A4ksm%C3%B6rg%C3%A5s/%C3%A5%C3%A4%C3%B6',
  'file:///C:/',
  'file:///C:/Users/tester/dev',
  'file://server/share/dir',
  'file://server/share/one/two/three/four',
  'file:///Microsoft.PowerShell.Core%5CFileSystem::%5C%5Cserver%5Cshare%5Cdir',
}
local function add_title(label, tab)
  local ok, title = pcall(function()
    return (shims.handlers['format-tab-title'] or {})[1](tab)
  end)
  add(label .. ' -> ' .. (ok and shims.dump(title) or 'ERROR ' .. tostring(title):gsub('\n.*', '')))
end
for _, cwd in ipairs(TITLE_CWDS) do
  add_title(cwd, shims.tab_information(cwd))
end
add_title('no cwd', shims.tab_information(nil))

return finish()
