local wezterm = require('wezterm')

--- Replaces a wezterm function while fn runs.
local function with(name, replacement, fn)
  local real = wezterm[name]
  wezterm[name] = replacement
  local ok, err = pcall(fn)
  wezterm[name] = real
  assert(ok, err)
end

return {
  {
    'run returns what the program said, and an error instead of raising one',
    function(t)
      local process = t.load('core.process')
      with('run_child_process', function()
        return true, 'out', 'err'
      end, function()
        t.eq({ process.run({ 'x' }) }, { true, 'out', 'err' })
      end)
      with('run_child_process', function()
        error('No such file')
      end, function()
        local ok, stdout, stderr = process.run({ 'x' })
        t.eq({ ok, stdout }, { false, '' })
        t.contains(stderr, 'No such file')
      end)
    end,
  },
  {
    'run_background says why it could not start',
    function(t)
      local process = t.load('core.process')
      t.eq({ process.run_background({ 'x' }) }, { true })
      with('background_child_process', function()
        error('nope')
      end, function()
        local started, err = process.run_background({ 'x' })
        t.eq(started, false)
        t.contains(err, 'nope')
      end)
    end,
  },
  {
    'git: the dir as a path, the output trimmed, nil and the error when there is none',
    function(t)
      local process = t.load('core.process')
      local args
      with('run_child_process', function(given)
        args = given
        return true, 'main\n', ''
      end, function()
        t.eq({ process.git('C:\\x y\\c#', 'rev-parse', 'HEAD') }, { 'main' })
        t.eq(args, { 'git', '--no-optional-locks', '-C', 'C:/x y/c#', 'rev-parse', 'HEAD' })
      end)
      with('run_child_process', function()
        return false, '', 'fatal: not a repo'
      end, function()
        local output, err = process.git('/x', 'status')
        t.eq({ output or 'nil', err }, { 'nil', 'fatal: not a repo' })
      end)
      with('run_child_process', function()
        return true, '\n', ''
      end, function()
        t.eq((process.git('/x', 'rev-parse', '--show-prefix')), nil)
      end)
    end,
  },
  {
    "a wezterm by its process's name: every build, its mux server too, but not the pid's next owner",
    function(t)
      local process = t.load('core.process')
      local pid = 700
      for name, expected in pairs({
        ['wezterm-gui'] = true,
        ['wecterm-gui'] = true,
        ['WezTerm-Gui.exe'] = true,
        ['wezterm-mux-ser'] = true, -- Linux cuts a name to 15 characters
        ['firefox'] = false,
        [''] = false,
      }) do
        t.shims.parents[pid] = { name = name }
        t.eq(process.wezterm_runs(pid), expected, name)
      end
      t.shims.parents[pid] = nil
      t.eq({ process.wezterm_runs(pid), process.wezterm_runs(nil) }, { false, false })
    end,
  },
  {
    'debug messages are written only with the setting on',
    function(t)
      local log = t.load('core.log')
      log.debug('%s', 'hidden')
      t.eq(t.shims.take(), {})
      t.on('linux', { HOME = '/nonexistent' })
      t.load('core.settings').definitions.debug_messages.default = true
      t.load('core.log').debug('dir %s, ok %s', nil, false)
      local calls = table.concat(t.shims.take(), '\n')
      t.contains(calls, 'log_info("wezconf: dir nil, ok false")')
      t.contains(calls, 'cannot write the log file')
    end,
  },
}
