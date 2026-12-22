local FORK_EXE = '/x/dev/rs/wezterm/target/release/wezterm-gui'

return {
  {
    'the OS comes from the target triple',
    function(t)
      t.eq({ t.load('core.platform').os, t.load('core.platform').is_linux }, { 'linux', true })
      t.on('windows')
      t.eq({ t.load('core.platform').os, t.load('core.platform').is_windows }, { 'windows', true })
    end,
  },
  {
    'the build comes from the executable, either slash, any case',
    function(t)
      local builds = {
        [''] = 'installed',
        ['/usr/bin/wezterm-gui'] = 'installed',
        [FORK_EXE] = 'fork',
        ['C:\\Dev\\dev\\rs\\wezterm\\target\\release\\wezterm-gui.exe'] = 'fork',
        ['/x/WecTerm/build-rel/bin/wecterm-gui'] = 'wecterm',
        ['C:\\x\\WecTerm-GUI.exe'] = 'wecterm',
      }
      for exe, build in pairs(builds) do
        t.on('linux', { WEZTERM_EXECUTABLE = exe })
        t.eq(t.load('core.platform').running, build, exe)
      end
    end,
  },
  {
    'a host rule matches a part of USERDOMAIN, any case',
    function(t)
      for domain, host in pairs({ LENOVO2 = 'lenovo2', ['x-Jonasus'] = 'jonasus' }) do
        t.on('windows', { USERDOMAIN = domain })
        t.eq(t.load('core.platform').host, host)
      end
      t.on('windows', { USERDOMAIN = 'SOMECORP' })
      t.eq(t.load('core.platform').host, nil)
    end,
  },
  {
    'the names of this PC: none, localhost, the host name, COMPUTERNAME',
    function(t)
      t.on('windows')
      local platform = t.load('core.platform')
      for _, name in ipairs({ '', 'localhost', t.shims.HOSTNAME:upper(), 'pc' }) do
        t.eq(platform.is_this_host(name), true, name)
      end
      t.eq(platform.is_this_host('fileserver'), false)
    end,
  },
  {
    'an unknown capability is an error',
    function(t)
      t.contains(t.error_of(t.load('core.platform').has, 'nope'), 'unknown capability: nope')
    end,
  },
  {
    'a gate holds when all of it does; two on different systems exclude each other',
    function(t)
      local gate = t.load('core.gate')
      t.eq(gate.allows(nil), true)
      t.eq(gate.allows({ os = 'linux' }), true)
      t.eq(gate.allows({ os = 'linux', build = 'fork' }), false)
      t.eq(gate.allows({ setting = 'status_messages' }), true)
      t.eq(gate.allows({ setting = 'debug_messages' }), false)
      t.eq(gate.exclusive({ os = 'linux' }, { os = 'windows' }), true)
      t.eq(gate.exclusive({ os = 'linux' }, { build = 'fork' }), false)
      t.eq(gate.exclusive({ os = 'linux' }, nil), false)
      t.eq(gate.text({ setting = 'debug_messages', os = 'windows' }), 'os windows, setting debug_messages')
      t.eq(gate.text(nil), nil)
      t.contains(t.error_of(gate.allows, { oss = 'linux' }), 'unknown gate: oss')
    end,
  },
}
