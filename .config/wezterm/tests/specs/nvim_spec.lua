local wezterm = require('wezterm')

local DIR = '/home/tester/.wezterm/nvim-servers/'
local LOG = '/home/tester/wez_nvim_log.txt'
local ON = { WEZ_NVIM_SERVERS = '1' }
local LOCALAPPDATA = 'C:/Users/tester/AppData/Local'
local WINDOWS_FORK = LOCALAPPDATA .. '/nvim-fork/bin/nvim.exe'
local LINUX_FORK = '/home/tester/dev/c/neovim/build/bin/nvim'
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
    local name = call:match('^background%(%[.-"%-%-listen", ".-(nvim%-wez%-[%w-]+)')
    table.insert(name and names or others, name or call)
  end
  return names, others
end

--- The contents of every file.
local function disk_texts(disk)
  local texts = {}
  for _, contents in pairs(disk) do
    texts[#texts + 1] = contents
  end
  return texts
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
    'two windows that are there when wezterm starts fill the pool once',
    function(t)
      for _, refill in ipairs({ false, true }) do
        on(t, 'linux', { nvim_pool_refill = refill, nvim_pool_size = 2 })
        wezterm.GLOBAL.nvim_pool_filled_at = nil -- a new wezterm each time, not a reload
        local poll, glob = t.load('nvim').poll, wezterm.glob
        wezterm.glob = function(pattern)
          wezterm.glob = glob
          poll() -- the other window's tick, which goes on while this one waits for the list
          return glob(pattern)
        end
        poll()
        t.eq(#started(t), 2)
      end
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
    'Windows: servers or not, and of which nvim, for every way the three switches can be set',
    function(t)
      local UNSET, NONE, INSTALLED, FORK = nil, 'none', 'installed', 'fork'
      for _, case in ipairs({
        -- NVIM_USE_FORK, WEZ_NVIM_SERVERS, NVIM_FAST_START, the servers, those without a fork
        { UNSET, UNSET, UNSET, NONE, INSTALLED },
        { UNSET, UNSET, '1', NONE, INSTALLED },
        { UNSET, UNSET, 'Off', INSTALLED, INSTALLED },
        { UNSET, '1', UNSET, FORK, INSTALLED },
        { UNSET, '1', '0', INSTALLED, INSTALLED },
        { UNSET, '0', UNSET, NONE, NONE },
        { '1', UNSET, UNSET, NONE, INSTALLED },
        { '1', UNSET, '0', FORK, INSTALLED },
        { '1', '1', UNSET, FORK, INSTALLED },
        { '1', '1', '0', FORK, INSTALLED },
        { '1', '0', '0', NONE, NONE },
        { '0', UNSET, UNSET, INSTALLED, INSTALLED },
        { 'no', '1', '1', INSTALLED, INSTALLED },
        { '0', '0', UNSET, NONE, NONE },
        { ' ', ' ', ' ', NONE, INSTALLED },
      }) do
        for _, has_fork in ipairs({ true, false }) do
          t.on('windows', {
            NVIM_USE_FORK = case[1],
            WEZ_NVIM_SERVERS = case[2],
            NVIM_FAST_START = case[3],
            LOCALAPPDATA = LOCALAPPDATA,
          })
          t.disk(has_fork and { [WINDOWS_FORK] = '' } or {})
          wezterm.GLOBAL.nvim_pool_filled_at = nil -- a new wezterm each time, not a reload
          local expected = has_fork and case[4] or not has_fork and case[5]
          local what = ('%s %s %s, fork: %s'):format(case[1], case[2], case[3], has_fork)
          t.eq(next(t.load('nvim').env()) ~= nil, expected ~= NONE, what)
          t.load('nvim').poll()
          local calls = t.shims.take()
          t.eq(#calls, expected == NONE and 0 or 5, what)
          for _, call in ipairs(calls) do
            local exe, name = call:match('^background%(%["(.-)", "%-%-headless".-(nvim%-wez%-[%w-]+)')
            t.eq(exe, expected == FORK and WINDOWS_FORK or 'nvim', what)
            t.eq(name:match('^nvim%-wez%-pool%-fork%-') ~= nil, expected == FORK, what)
          end
        end
      end
      t.on('windows', { NVIM_USE_FORK = '1' }) -- no LOCALAPPDATA
      t.disk({})
      t.eq(t.load('nvim.variant').uses_fork(), false)
    end,
  },
  {
    'Linux: the build of the fork through the nvimswitch wrapper, plain nvim without one',
    function(t)
      local FORK_START = 'background(["env", "NVIM_VARIANT=fork", "nvim", "--headless", '
      local PLAIN_START = 'background(["nvim", "--headless", '
      for _, case in ipairs({
        -- NVIM_USE_FORK, NVIM_FAST_START, the code root, where the build is, how a server is started
        { '1', '0', nil, LINUX_FORK, FORK_START },
        { '1', '0', '/code', '/code/dev/c/neovim/build/bin/nvim', FORK_START },
        { '1', '0', '/code', LINUX_FORK, PLAIN_START },
        { '1', '0', nil, nil, PLAIN_START },
        { nil, '1', nil, LINUX_FORK, FORK_START },
        { '0', '1', nil, LINUX_FORK, PLAIN_START },
        { nil, nil, nil, LINUX_FORK, PLAIN_START },
      }) do
        t.on('linux', {
          WEZ_NVIM_SERVERS = '1',
          NVIM_USE_FORK = case[1],
          NVIM_FAST_START = case[2],
          code_root_dir = case[3],
        })
        t.disk({ [DIR:sub(1, -2)] = '', [case[4] or 'x'] = '' })
        wezterm.GLOBAL.nvim_pool_filled_at = nil -- a new wezterm each time, not a reload
        t.load('nvim').poll()
        local calls = t.shims.take()
        t.eq(#calls, 5)
        t.eq(calls[1]:sub(1, #case[5]), case[5])
      end
    end,
  },
  {
    'the servers of the other nvim do not count: the pool is filled beside them, LEADER+r says so',
    function(t)
      t.on('linux', { WEZ_NVIM_SERVERS = '1', NVIM_USE_FORK = '1' })
      t.shims.parents[NVIM_PID] = { name = 'nvim' }
      t.shims.parents[OTHER_NVIM_PID] = t.shims.parents[NVIM_PID]
      local disk = t.disk({
        [DIR:sub(1, -2)] = '',
        [LINUX_FORK] = '',
        [DIR .. 'nvim-wez-pool-a1.pid'] = tostring(NVIM_PID),
        [DIR .. 'nvim-wez-pool-fork-b2.pid'] = tostring(OTHER_NVIM_PID),
      })
      t.load('nvim').poll()
      t.eq((started(t)), {
        'nvim-wez-pool-fork-4242-1',
        'nvim-wez-pool-fork-4242-2',
        'nvim-wez-pool-fork-4242-3',
        'nvim-wez-pool-fork-4242-4',
      })
      t.shims.new_scene({ tabs = 2 })
      t.contains(t.press('LEADER+r')[1], '✓ pool: 1 free (min 2), 2 total, 2 panes<')
      for _, line in ipairs({
        '  nvim_use_fork      = true  (env NVIM_USE_FORK)\n',
        'nvim:    the fork\n',
        'servers, shared by every wezterm: 1 = 1 free + 0 in use\n',
        '  and 1 of the other nvim (NVIM_USE_FORK)',
        '  nvim-wez-pool-a1                 pid=501     alive           of the other nvim\n',
        '  nvim-wez-pool-fork-b2            pid=502     alive           free\n',
      }) do
        t.contains(disk[LOG], line)
      end
    end,
  },
  {
    'LEADER+r: everything there is, and nothing is changed',
    function(t)
      local there = {
        ['nvim-wez-pool-a1.pid'] = NVIM_PID,
        ['nvim-wez-pool-a1.lease'] = 'pid=9 pane=3\n',
        ['nvim-wez-pool-b2.pid'] = REUSED_PID,
      }
      local disk = on(t, 'linux', {}, there)
      local before = files_of(disk)
      t.shims.new_scene({ tabs = 2 })
      t.contains(t.press('LEADER+r')[1], '✓ pool: 1 free (min 2), 2 total, 2 panes<')
      local text = disk[LOG]
      for _, line in ipairs({
        '  nvim_servers       = true  (env WEZ_NVIM_SERVERS)\n',
        '  nvim_fast_start    = false (os linux)\n',
        '  window 0 (this one): 2 tabs\n    tab 1 (id 1): 1 pane: 11\n',
        'servers, shared by every wezterm: 2 = 1 free + 1 in use\n',
        '  nvim-wez-pool-a1                 pid=501     alive           in use by pid=9 pane=3\n',
        '  nvim-wez-pool-b2                 pid=602     PID NOT RUNNING free\n',
        '  few are free: the next `vim` starts another one\n',
        '1 server ended without removing the files',
        '\nresult: pool: 1 free',
      }) do
        t.contains(text, line)
      end
      t.eq(files_of(disk), before)

      t.on('linux')
      t.disk({})
      t.contains(t.press('LEADER+r')[1], '✓ switched off; 2 panes<')

      t.on('windows', { LOCALAPPDATA = LOCALAPPDATA })
      disk = t.disk({ [WINDOWS_FORK] = '' })
      t.contains(t.press('LEADER+r')[1], '✓ switched off, vim is the nvim fork; 2 panes<')
      t.contains(table.concat(disk_texts(disk)), 'starts the nvim fork itself')
    end,
  },
  {
    'LEADER+r counts the panes of its own window, and says how many the others make it',
    function(t)
      t.on('linux')
      local disk = t.disk({})
      t.shims.new_scene({})
      t.contains(t.press('LEADER+r')[1], '"switched off; 1 pane"') -- one tab: no status line, so a notification

      local other = t.shims.new_scene({}).mux_window
      other.window_id = function()
        return 7
      end
      local scene = t.shims.new_scene({ tabs = 2 })
      table.insert(scene.mux_windows, other)
      t.contains(t.press('LEADER+r')[1], '✓ switched off; 2 panes (3 in 2 windows)<')
      t.contains(disk[LOG], '  window 0 (this one): 2 tabs\n')
      t.contains(disk[LOG], '  window 7: 1 tab\n')
      t.contains(disk[LOG], '\nresult: switched off; 2 panes (3 in 2 windows)\n')
    end,
  },
  {
    'LEADER+r: the servers are there too when wezterm cannot say which panes there are',
    function(t)
      local disk = on(t, 'linux', {}, { ['nvim-wez-pool-a1.pid'] = NVIM_PID })
      local scene = t.shims.new_scene({ tabs = 2 })
      scene.mux_window.tabs = function()
        error('window id 0 not found in mux')
      end
      t.press('LEADER+r')
      t.contains(disk[LOG], 'cannot list the panes: ')
      t.contains(disk[LOG], '\nresult: pool: 1 free (min 2), 1 total, panes unknown\n')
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
      t.contains(t.press('LEADER+r')[1], '✗ the report failed, see ~/wez_nvim_log.txt<')
      t.contains(disk[LOG], '\nERROR: ')
      t.contains(disk[LOG], 'boom\n')
      t.eq(wezterm.GLOBAL.nvim_pool_filled_at, nil)
    end,
  },
}
