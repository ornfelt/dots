local SMORGAS = 'sm\u{f6}rg\u{e5}s'
local SMORGAS_URI = 'sm%C3%B6rg%C3%A5s'
local PROVIDER_URI = 'file:///Microsoft.PowerShell.Core%5CFileSystem::'

---@param cases table<string, string>
local function check(t, fn, cases)
  for input, expected in pairs(cases) do
    t.eq(fn(input), expected, input)
  end
end

return {
  {
    'from_uri on Linux',
    function(t)
      check(t, t.load('core.paths').from_uri, {
        ['file://host/home/tester/dev'] = '/home/tester/dev',
        ['file:///srv/a%20b/'] = '/srv/a b/',
        ['file://host/srv/c%23/a+b/100%25/$x'] = '/srv/c#/a+b/100%/$x',
        ['file://host/srv/' .. SMORGAS_URI] = '/srv/' .. SMORGAS,
        ['file://host/'] = '/',
        -- an ssh session's cwd: the path on that machine
        ['file://server/share/dir'] = '/share/dir',
      })
    end,
  },
  {
    'from_uri on Windows: drives, UNC paths, the provider prefix',
    function(t)
      t.on('windows')
      check(t, t.load('core.paths').from_uri, {
        ['file:///C:/'] = 'C:/',
        ['file://PC/C:/Users/tester/dev/c%23'] = 'C:/Users/tester/dev/c#',
        ['file://other/d:/a%20b'] = 'd:/a b',
        -- a WSL shell in this PC
        ['file://PC/home/tester'] = '/home/tester',
        ['file://fileserver/share/dir'] = '//fileserver/share/dir',
        ['file://fileserver.corp.example/home$/user-01/' .. SMORGAS_URI] = '//fileserver.corp.example/home$/user-01/'
          .. SMORGAS,
        -- as the PowerShell prompt sends a UNC cwd
        ['file://PC///fileserver/share/a%20b'] = '//fileserver/share/a b',
        [PROVIDER_URI .. '%5C%5Cfileserver%5Cshare%5Cdir'] = '//fileserver/share/dir',
        [PROVIDER_URI .. 'C:%5Cdir'] = 'C:/dir',
      })
    end,
  },
  {
    'from_uri takes a Url object and knows no cwd without one',
    function(t)
      local paths = t.load('core.paths')
      local url = setmetatable({}, {
        __tostring = function()
          return 'file://host/srv/c%23'
        end,
      })
      t.eq(paths.from_uri(url), '/srv/c#')
      t.eq(paths.from_uri(nil), nil)
      t.eq(paths.from_uri('nil'), nil)
      t.eq(paths.from_uri('https://example.com/a'), nil)
    end,
  },
  {
    'normalize',
    function(t)
      check(t, t.load('core.paths').normalize, {
        ['a\\b//c/'] = 'a/b/c/',
        ['//srv/x'] = '/srv/x',
        ['microsoft.powershell.core\\filesystem::C:\\x'] = 'C:/x',
      })
      t.on('windows')
      check(t, t.load('core.paths').normalize, {
        ['C:\\Users\\\\tester\\'] = 'C:/Users/tester/',
        ['\\\\fileserver\\share\\\\dir'] = '//fileserver/share/dir',
        ['Microsoft.PowerShell.Core\\FileSystem::\\\\fileserver\\share'] = '//fileserver/share',
      })
    end,
  },
  {
    'strip_slash keeps a root, basename takes the last part',
    function(t)
      local paths = t.load('core.paths')
      check(t, paths.strip_slash, { ['/'] = '/', ['C:/'] = 'C:/', ['/a/b/'] = '/a/b', ['/a'] = '/a' })
      check(t, paths.basename, { ['/a/b/'] = 'b', ['/'] = '/', ['C:\\x\\pwsh.exe'] = 'pwsh.exe', ['nvim'] = 'nvim' })
    end,
  },
  {
    'tilde: the home dir and what is below it, no dir that only starts the same',
    function(t)
      check(t, t.load('core.paths').tilde, {
        [t.HOME] = '~',
        [t.HOME .. '/'] = '~',
        [t.HOME .. '/dev/c#/'] = '~/dev/c#',
        [t.HOME .. '2/dev'] = t.HOME .. '2/dev',
        ['/srv'] = '/srv',
        ['/'] = '/',
      })
      t.on('windows')
      check(t, t.load('core.paths').tilde, {
        ['c:\\users\\TESTER\\dev'] = '~/dev',
        ['C:/'] = 'C:/',
        ['//fileserver/share/'] = '//fileserver/share',
      })
    end,
  },
  {
    'tilde on Windows follows USERPROFILE, the state dir HOME, when they differ',
    function(t)
      t.on('windows', { HOME = 'H:\\' })
      local paths = t.load('core.paths')
      t.eq(paths.tilde('C:/Users/tester/dev'), '~/dev')
      t.eq(paths.state('bg-status.json'), 'H:/.wezterm/bg-status.json')
      t.eq(paths.in_home('wez_log.txt'), 'H:/wez_log.txt')
    end,
  },
  {
    'the state dir can be moved',
    function(t)
      t.eq(t.load('core.paths').state('claude-status', 'x.done'), t.HOME .. '/.wezterm/claude-status/x.done')
      t.on('linux', { WEZCONF_STATE_DIR = '/tmp/a b/state' })
      t.eq(t.load('core.paths').state('bg-status.json'), '/tmp/a b/state/bg-status.json')
    end,
  },
  {
    'an empty variable is an unset one',
    function(t)
      t.on('linux', { EMPTY = '', FULL = 'x' })
      local paths = t.load('core.paths')
      t.eq({ paths.env('EMPTY') or 'nil', paths.env('NONE') or 'nil', paths.env('FULL') }, { 'nil', 'nil', 'x' })
    end,
  },
}
