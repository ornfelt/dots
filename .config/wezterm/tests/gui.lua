-- The config in a real window, with probes that use it as its own handlers do; gui.sh runs it under
-- Xvfb. Each probe runs on its own status tick. Results go to WEZCONF_TEST_OUT, as run.lua's do.
local wezterm = require('wezterm')

-- As ../wezterm.lua does, which would look for lua/ in this dir
local lua_dir = wezterm.config_dir .. '/../lua/'
package.path = lua_dir .. '?.lua;' .. lua_dir .. '?/init.lua;' .. package.path
local config = require('wezconf').build()

local events = require('wezconf.core.events')
local message = require('wezconf.status.message')
local process = require('wezconf.core.process')

local SHELL = { '/bin/sh' }
local MESSAGE = 'A message'

config.default_prog = SHELL -- not the user's shell: nothing of theirs is read or written

---@type { [1]: string, [2]: fun(window: table, pane: table): boolean? }[]
local PROBES = {
  {
    'a handler can wait for a program',
    function()
      local ok, stdout = process.run({ 'echo', 'hello' })
      return ok and stdout == 'hello\n'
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
}

local lines, next_probe = {}, 1

wezterm.on('gui-startup', function()
  local _, _, window = wezterm.mux.spawn_window({ args = SHELL })
  window:spawn_tab({ args = SHELL })
end)

events.on('update-right-status', function(window, pane)
  local probe = PROBES[next_probe]
  next_probe = next_probe + 1
  if not probe then
    return
  end
  local ok, result = pcall(probe[2], window, pane)
  lines[#lines + 1] = (ok and result and 'ok ' or 'FAIL ') .. probe[1] .. (ok and '' or ': ' .. tostring(result))
  if next_probe > #PROBES then
    lines[#lines + 1] = 'done'
    local file = assert(io.open(os.getenv('WEZCONF_TEST_OUT'), 'w'))
    file:write(table.concat(lines, '\n'), '\n')
    file:close()
  end
end, 'Run the next probe')

return config
