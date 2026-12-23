local wezterm = require('wezterm')

local DIR = '/home/tester/.wezterm/nvim-servers/'
local LOG = '/home/tester/wez_nvim_log.txt'
local ON = { WEZ_NVIM_SERVERS = '1' }
local NVIM_PID, OTHER_NVIM_PID, WECTERM_PID, REUSED_PID = 501, 502, 601, 602

--- The config with the servers on, these other settings, and these files in the servers' dir.
local function on(t, os_name, definitions, files)
  t.on(os_name, ON)
  t.shims.parents[NVIM_PID] = { name = os_name == 'windows' and 'nvim.exe' or 'nvim' }
  t.shims.parents[OTHER_NVIM_PID] = t.shims.parents[NVIM_PID]
  t.shims.parents[WECTERM_PID] = { name = 'wecterm-gui' }
  t.shims.parents[REUSED_PID] = { name = 'firefox' }
  for name, value in pairs(definitions or {}) do
    t.load('core.settings').definitions[name].default = value
  end
  local disk = { [DIR:sub(1, -2)] = '' } -- the dir itself
  for name, contents in pairs(files or {}) do
    disk[DIR .. name] = tostring(contents)
  end
  return t.disk(disk)
end

--- The names of the servers that were started since the last look, and every other call.
local function started(t)
  local names, others = {}, {}
  for _, call in ipairs(t.shims.take()) do
    local name = call:match('^background%(%["nvim".-(nvim%-wez%-[%w-]+)')
    table.insert(name and names or others, name or call)
  end
  return names, others
end

--- The files in the servers' dir, sorted.
local function files_of(disk)
  local names = {}
  for path in pairs(disk) do
    names[#names + 1] = path:match('nvim%-servers/(.*)$')
  end
  table.sort(names)
  return names
end

return {
  {
    'a server: its command and address on each OS, as the shells start theirs',
    function(t)
      local bootstrap = 'lua local d=[[%s]] local p=[[%s/x.pid]] vim.fn.mkdir(d,[[p]]) '
        .. 'vim.fn.writefile({tostring(vim.fn.getpid())},p) '
        .. "vim.api.nvim_create_autocmd('VimLeavePre',{callback=function() vim.fn.delete(p) end})"
      for os_name, expected in pairs({
        linux = { DIR .. 'x.sock', DIR:sub(1, -2) },
        windows = { '\\\\.\\pipe\\x', 'C:/Users/tester/.wezterm/nvim-servers' },
      }) do
        local disk = on(t, os_name)
        if os_name == 'linux' then
          disk[DIR:sub(1, -2)] = nil
          t.load('nvim.servers').start('new')
          t.eq(
            t.shims.take()[1],
            'run(["mkdir", "-p", "' .. DIR:sub(1, -2) .. '"])',
            'nvim needs the dir for its socket'
          )
          disk[DIR:sub(1, -2)] = ''
        end
        t.load('nvim.servers').start('x')
        local command = bootstrap:format(expected[2], expected[2])
        t.eq(t.shims.take(), {
          'background(["nvim", "--headless", "--listen", "' .. expected[1] .. '", "--cmd", "' .. command .. '"])',
        })
      end
    end,
  },
  {
    'the variables of the panes; none while the servers are off',
    function(t)
      on(t, 'linux')
      t.eq(t.load('').build().set_environment_variables, {
        WEZ_NVIM_MODE = 'pool',
        WEZ_NVIM_INSTANCE = '4242',
        WEZ_NVIM_DIR = DIR:sub(1, -2),
        WEZ_NVIM_POOL_SIZE = '5',
        WEZ_NVIM_POOL_MIN_FREE = '2',
      })
      t.on('linux')
      t.eq(t.load('').build().set_environment_variables, {})
      t.load('nvim').poll()
      t.eq(t.shims.take(), {})
    end,
  },
  {
    'the pool is filled once per wezterm, a reload included; what is there already counts',
    function(t)
      local there = { ['nvim-wez-pool-0123456789ab.pid'] = NVIM_PID, ['nvim-wez-pool-4242-2.pid'] = OTHER_NVIM_PID }
      on(t, 'linux', {}, there)
      t.load('nvim').poll()
      -- -2 is taken: left by an older wezterm that had this pid
      t.eq((started(t)), { 'nvim-wez-pool-4242-1', 'nvim-wez-pool-4242-3', 'nvim-wez-pool-4242-4' })
      t.load('nvim').poll()
      on(t, 'linux', {}, {}) -- a reload, and the servers were killed by hand
      t.load('nvim').poll()
      t.eq({ started(t) }, { {}, {} })
    end,
  },
  {
    'nvim_pool_refill fills it again, but waits for the ones that are starting',
    function(t)
      local settings = { nvim_pool_refill = true, nvim_pool_size = 2 }
      local disk = on(t, 'linux', settings)
      local poll = t.load('nvim').poll
      poll()
      t.eq(#started(t), 2)
      poll()
      t.eq(#started(t), 0, 'still starting')
      disk[DIR .. 'nvim-wez-pool-4242-1.pid'] = tostring(NVIM_PID)
      disk[DIR .. 'nvim-wez-pool-4242-2.pid'] = tostring(OTHER_NVIM_PID)
      t.shims.now = t.shims.now + 60
      poll()
      t.eq(#started(t), 0, 'full')
      disk[DIR .. 'nvim-wez-pool-4242-1.pid'] = nil
      poll()
      t.eq((started(t)), { 'nvim-wez-pool-4242-3' })
      disk[DIR .. 'nvim-wez-pool-4242-2.pid'] = nil
      t.shims.now = t.shims.now - 3600 -- the clock was set back
      poll()
      t.eq(#started(t), 2)
      t.shims.now = t.shims.now + 3600
    end,
  },
  {
    'files of a server that has died go, those of a pid with a new owner too',
    function(t)
      local disk = on(t, 'linux', { nvim_pool_size = 0 }, {
        ['nvim-wez-pool-a1.pid'] = NVIM_PID,
        ['nvim-wez-pool-a1.lease'] = 'pid=1 pane=2',
        ['nvim-wez-pool-b2.pid'] = REUSED_PID,
        ['nvim-wez-pool-b2.sock'] = '',
        ['nvim-wez-pool-b2.lease'] = 'pid=1 pane=3',
        ['nvim-wez-pool-c3.pid'] = 'half written',
        ['something-else.pid'] = 1,
      })
      t.load('nvim').poll()
      t.eq(files_of(disk), { 'nvim-wez-pool-a1.lease', 'nvim-wez-pool-a1.pid', 'something-else.pid' })
    end,
  },
  {
    'WecTerm: pids are checked there too, and nothing is removed where they cannot be',
    function(t)
      local own = t.shims.parents[t.shims.PID]
      for name, kept in pairs({ ['wecterm-gui'] = {}, ['wezterm-gui'] = {}, ['x'] = { 'nvim-wez-pool-b2.pid' } }) do
        local disk = on(t, 'linux', { nvim_pool_size = 0 }, { ['nvim-wez-pool-b2.pid'] = REUSED_PID })
        t.shims.parents[t.shims.PID] = { name = name }
        wezterm.GLOBAL.nvim_pool_filled_at = nil -- a new wezterm each time, not a reload
        t.load('nvim').poll()
        local _, others = started(t)
        t.shims.parents[t.shims.PID] = own
        t.eq(files_of(disk), kept, name)
        t.eq(#others, #kept) -- the error in the log
      end
    end,
  },
  {
    'pool mode and servers off: the keys are plain actions',
    function(t)
      on(t, 'linux')
      local function plain()
        local actions = {}
        for _, entry in ipairs(t.load('').build().keys) do
          actions[entry.mods .. '+' .. entry.key] = t.shims.dump(entry.action)
        end
        return { actions['LEADER+q'], actions['LEADER+t'], actions['LEADER|SHIFT+q'] }
      end
      local expected = { '{CloseCurrentPane={confirm=false}}', '{SpawnTab="DefaultDomain"}', '"QuitApplication"' }
      t.eq(plain(), expected)
      t.on('linux')
      t.eq(plain(), expected)
    end,
  },
  {
    'pane mode: a key that opens a pane starts its server; one that closes it ends it, quitting all',
    function(t)
      local disk = on(t, 'linux', { nvim_server_mode = 'pane' }, { ['nvim-wez-4242-12.pid'] = OTHER_NVIM_PID })
      t.shims.new_scene({ panes = 2 }) -- the panes 11 and 12
      local calls = t.press('LEADER+Enter')
      t.contains(calls[1], 'window:perform_action({SplitPane=')
      t.eq(calls[2], 'call_after(0.15)')
      t.contains(calls[3], 'nvim-wez-4242-11.sock"')
      t.eq(#calls, 3)

      disk[DIR .. 'nvim-wez-4242-11.pid'] = tostring(NVIM_PID)
      disk[DIR .. 'nvim-wez-601-11.pid'] = tostring(OTHER_NVIM_PID) -- the same pane id in another wezterm
      calls = t.press('LEADER+q')
      t.eq(calls[1], 'background(["kill", "-9", "501"])')
      t.contains(calls[2], 'CloseCurrentPane')
      t.eq(files_of(disk), { 'nvim-wez-4242-12.pid', 'nvim-wez-601-11.pid' })

      disk[DIR .. 'nvim-wez-4242-11.pid'] = tostring(NVIM_PID)
      calls = t.press('LEADER|SHIFT+q')
      -- run, not background: nothing runs after wezterm has quit
      t.eq(calls, { 'run(["kill", "-9", "501", "502"])', 'window:perform_action("QuitApplication")' })
      t.eq(files_of(disk), { 'nvim-wez-601-11.pid' })
    end,
  },
  {
    'pane mode: orphans end at the third look, those of a wezterm that is gone too; WecTerm is none',
    function(t)
      local disk = on(t, 'windows', { nvim_server_mode = 'pane', nvim_sync_seconds = 2 })
      disk['C:/Users/tester/.wezterm/nvim-servers/nvim-wez-4242-11.pid'] = tostring(NVIM_PID)
      for name, pid in pairs({ ['4242-99'] = 71, ['601-1'] = 72, ['602-1'] = 73, ['x99-1'] = 74 }) do
        disk['C:/Users/tester/.wezterm/nvim-servers/nvim-wez-' .. name .. '.pid'] = tostring(pid)
      end
      t.shims.new_scene({})
      local poll = t.load('nvim').poll
      for look = 1, 3 do
        t.eq(t.shims.take(), {}, 'look ' .. look)
        t.shims.now = t.shims.now + 1
        poll()
        t.shims.now = t.shims.now + 1
        poll() -- not every tick
      end
      t.eq(t.shims.take(), { 'background(["taskkill", "/F", "/PID", "71", "/PID", "73"])' })
      t.eq(files_of(disk), { 'nvim-wez-4242-11.pid', 'nvim-wez-601-1.pid', 'nvim-wez-x99-1.pid' })
    end,
  },
  {
    'pane mode: nothing is ended while wezterm cannot say which panes there are',
    function(t)
      on(t, 'linux', { nvim_server_mode = 'pane', nvim_sync_seconds = 1 }, { ['nvim-wez-4242-99.pid'] = NVIM_PID })
      local scene = t.shims.new_scene({ tabs = 2 })
      scene.mux_window.tabs = function()
        error('window id 0 not found in mux')
      end
      for _ = 1, 5 do
        t.shims.now = t.shims.now + 1
        t.load('nvim').poll()
      end
      t.eq(t.shims.take(), {})
    end,
  },
  {
    'LEADER+n: pane mode compares at once and says what it did; the pool has nothing to compare',
    function(t)
      local disk = on(t, 'linux', { nvim_server_mode = 'pane' }, {
        ['nvim-wez-4242-11.pid'] = NVIM_PID,
        ['nvim-wez-4242-21.pid'] = REUSED_PID,
      })
      t.shims.new_scene({ tabs = 2 })
      local calls = t.press('LEADER+n')
      t.contains(calls[1], 'nvim-wez-4242-21.sock"')
      t.contains(calls[2], '✗ 2 pane(s), 1 server(s): spawned 1, killed 0<')
      t.contains(disk[LOG], '  manual sync  instance=4242  mode=pane ===\n')
      t.contains(
        disk[LOG],
        '\nfiles removed of one that has ended: nvim-wez-4242-21\nstarted: nvim-wez-4242-21\nresult: '
      )
      disk[DIR .. 'nvim-wez-4242-21.pid'] = tostring(OTHER_NVIM_PID)
      t.contains(t.press('LEADER+n')[1], '✓ in sync: 2 pane(s), 2 server(s)<')

      on(t, 'linux')
      t.shims.new_scene({ tabs = 2 })
      t.contains(t.press('LEADER+n')[1], '✓ pool mode: nothing to reconcile<')
      t.on('linux')
      t.disk({})
      t.contains(t.press('LEADER+n')[1], '✗ nvim servers are disabled<')
    end,
  },
  {
    'LEADER+r: everything there is, and nothing is changed',
    function(t)
      local there = {
        ['nvim-wez-pool-a1.pid'] = NVIM_PID,
        ['nvim-wez-pool-a1.lease'] = 'pid=9 pane=3\n',
        ['nvim-wez-pool-b2.pid'] = REUSED_PID,
        ['nvim-wez-4242-99.pid'] = OTHER_NVIM_PID,
        ['nvim-wez-601-1.pid'] = NVIM_PID,
      }
      local disk = on(t, 'linux', {}, there)
      local before = files_of(disk)
      t.shims.new_scene({ tabs = 2 })
      t.contains(t.press('LEADER+r')[1], '✓ pool: 1 free (min 2), 2 total, 2 pane(s)<')
      local text = disk[LOG]
      for _, line in ipairs({
        '  nvim_servers       = true  (env WEZ_NVIM_SERVERS)\n',
        '  window 0: 2 tab(s)\n    tab 1 (id 1): 1 pane(s) [11]\n',
        'pool servers, shared by every wezterm: 2 = 1 free + 1 in use\n',
        '  nvim-wez-pool-a1                 pid=501     alive           in use by pid=9 pane=3\n',
        '  nvim-wez-pool-b2                 pid=602     PID NOT RUNNING free\n',
        'REDUNDANT, seen so 0 of 3 times\n',
        '1 server(s) have ended without removing their files',
        'servers of the panes of other wezterms',
      }) do
        t.contains(text, line)
      end
      t.eq(files_of(disk), before)

      on(t, 'linux', { nvim_server_mode = 'pane' }, there)
      t.contains(t.press('LEADER+r')[1], '✗ 2 pane(s), 1 server(s): 2 missing, 1 redundant<')
      t.on('linux')
      t.disk({})
      t.contains(t.press('LEADER+r')[1], '✓ switched off; 2 pane(s)<')
    end,
  },
  {
    'LEADER+r: an error is said and written down',
    function(t)
      local disk = on(t, 'linux')
      t.shims.new_scene({ tabs = 2 })
      t.load('nvim.servers').list = function()
        error('boom')
      end
      t.contains(t.press('LEADER+r')[1], '✗ report (read-only) failed, see ~/wez_nvim_log.txt<')
      t.contains(disk[LOG], 'boom\n')
      t.eq(wezterm.GLOBAL.nvim_pool_filled_at, nil)
    end,
  },
}
