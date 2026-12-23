local wezterm = require('wezterm')

local DIR = '/home/tester/.wezterm/sessions'
local FILE = DIR .. '/wezterm_state_coding.json'
local OK, BAD, PROGRESS = '<#98971a>✓ ', '<#cc241d>✗ ', '<#83a598>'

--- A window that can be saved: four tabs in different dirs, two panes in the first.
local BUSY = {
  tabs = 4,
  panes = 2,
  cwds = { 'file://host/srv/a%20b', 'file://host/srv/c%23', 'file://host/srv/100%25', 'file://host/srv/c%23' },
}

local function pane(fields)
  local base = { left = 0, top = 0, width = 80, height = 40, cwd = 'file://host/srv', tty = '/usr/bin/zsh' }
  for name, value in pairs(fields or {}) do
    base[name] = value
  end
  return base
end

--- What LEADER+. does with this session file, on this OS.
local function restore(t, os_name, contents, scene)
  t.on(os_name)
  t.disk({ [FILE] = contents, ['C:/Users/tester/.wezterm/sessions/wezterm_state_coding.json'] = contents })
  t.shims.new_scene(scene or {})
  return t.press('LEADER+.')
end

local function session(...)
  return wezterm.json_encode({ name = 'coding', tabs = { ... } })
end

--- The calls that start with this.
local function starting(calls, start)
  local found = {}
  for _, call in ipairs(calls) do
    if call:sub(1, #start) == start then
      found[#found + 1] = call:sub(#start + 1)
    end
  end
  return found
end

return {
  {
    'save: the tabs, panes, dirs and programs, and what restore makes of that file',
    function(t)
      local disk = t.disk({})
      BUSY.process = { name = 'nvim', argv = { 'nvim', "it's" } }
      t.shims.new_scene(BUSY)
      t.eq(t.press('LEADER+m'), {
        'window:set_right_status("' .. PROGRESS .. 'Saving session: coding...<reset>  ")',
        'window:set_right_status("' .. OK .. 'Workspace state saved successfully<reset>  ")',
      })
      local saved = wezterm.json_parse(disk[FILE])
      t.eq({ saved.name, #saved.tabs, #saved.tabs[1].panes }, { 'coding', 4, 2 })
      t.eq({ saved.tabs[1].is_active, saved.tabs[2].is_active }, { true, false })
      local first = saved.tabs[1].panes[1]
      t.eq({ first.cwd, first.tty, first.argv }, { 'file://host/srv/a b', '/usr/bin/nvim', { 'nvim', "it's" } })
      t.eq(disk[FILE .. '.new'], nil, 'the file it wrote first')

      t.shims.new_scene({})
      local calls = t.press('LEADER+.')
      t.eq(starting(calls, 'mux_window:spawn_tab'), {
        '({cwd="/srv/a b"})',
        '({cwd="/srv/c#"})',
        '({cwd="/srv/100%"})', -- the file isn't percent-encoded: nothing to decode
        '({cwd="/srv/c#"})',
      })
      t.eq(starting(calls, 'pane:send_text')[1], [[("nvim 'it'\''s'\n")]])
    end,
  },
  {
    'save: a window with too little keeps the file as it is',
    function(t)
      local disk = t.disk({ [FILE] = 'the real one' })
      for reason, scene in pairs({
        ['less than 3 tabs'] = { tabs = 2 },
        ['less than 3 unique dirs'] = { tabs = 3, cwds = { 'file:///a', 'file:///b', 'file:///a' } },
      }) do
        t.shims.new_scene(scene)
        t.contains(t.press('LEADER+m')[2], BAD .. 'Skipping save: ' .. reason .. '.<')
      end
      t.shims.new_scene({ tabs = 3 }) -- no dir is known
      t.contains(t.press('LEADER+m')[2], 'less than 3 unique dirs')
      t.eq(disk[FILE], 'the real one')
    end,
  },
  {
    'save: the first one makes the dir; without one it says why',
    function(t)
      for _, os_name in ipairs({ 'linux', 'windows' }) do
        t.on(os_name)
        local disk, has_dir = t.disk({}), false
        local files, process = t.load('core.files'), t.load('core.process')
        local write, made = files.write, nil
        files.write = function(path, text)
          if not has_dir then
            return false, 'No such dir'
          end
          return write(path, text)
        end
        process.run = function(args)
          made = args
          has_dir = args[#args]:find('sessions') ~= nil and os_name == 'linux'
          return has_dir, '', ''
        end
        t.shims.new_scene(BUSY)
        local calls = t.press('LEADER+m')
        if os_name == 'linux' then
          t.eq(made, { 'mkdir', '-p', DIR })
          t.eq(disk[FILE] ~= nil, true)
        else
          t.eq(made, { 'cmd.exe', '/c', 'mkdir', 'C:\\Users\\tester\\.wezterm\\sessions' })
          t.contains(calls[2], 'Failed to save workspace state (No such dir)')
        end
      end
    end,
  },
  {
    'an error while it saves or restores is said, in place of the progress message',
    function(t)
      t.disk({})
      local scene = t.shims.new_scene(BUSY)
      scene.mux_window.active_tab = function()
        error('window 0 is gone')
      end
      local calls = t.press('LEADER+m')
      t.contains(calls[2], 'log_error("wezconf: WezTerm Session Manager: ')
      t.contains(calls[3], BAD .. 'Failed to save workspace state (')
      t.contains(calls[3], 'window 0 is gone)<')
      scene.mux_window.tabs = scene.mux_window.active_tab
      t.disk({ [FILE] = session({ panes = { pane() } }) })
      calls = t.press('LEADER+.')
      t.contains(calls[#calls], 'Workspace state loading failed for workspace: coding (')
    end,
  },
  {
    'restore: each tab with its panes, programs and active pane, then the first pane goes',
    function(t)
      local file = session(
        { panes = { pane({ is_active = true, tty = '/usr/bin/nvim', argv = { 'nvim' } }) } },
        { is_active = true, panes = { pane({ width = 39 }), pane({ left = 40, width = 40, cwd = 'nil' }) } }
      )
      t.eq(restore(t, 'linux', file), {
        'mux_window:spawn_tab({cwd="/srv"})',
        'pane:send_text("nvim .\n")',
        'pane:activate()',
        'mux_window:spawn_tab({cwd="/srv"})',
        'pane:split({direction="Right", size=0.5})',
        'tab:activate()',
        'pane:send_text("exit\r")',
        'window:toast_notification("WezTerm Session Manager", "Workspace state loaded for workspace: coding", nil, 3000)',
      })
      t.eq(starting(restore(t, 'windows', file), 'pane:send_text'), { '("exit\r")' }, 'Windows: no programs')
      local calls = restore(t, 'linux', file, { process = { name = 'ssh' } })
      t.eq(starting(calls, 'pane:send_text'), { '("nvim .\n")' }, 'a first pane that is in use stays')
    end,
  },
  {
    'restore: not into a window with something in it, and a missing or broken file is said',
    function(t)
      local good = session({ panes = { pane() } })
      local failed = 'Workspace state loading failed for workspace: coding '
      for _, scene in ipairs({ { tabs = 2 }, { tabs = 2, panes = 2 } }) do
        local calls = restore(t, 'linux', good, scene)
        t.eq(#calls, 2)
        t.contains(calls[2], BAD .. failed .. '(only possible in a window with a single tab and pane)')
      end
      for _, broken in ipairs({ '', '{"name":"coding","tabs":[', '[]', '{"tabs":[]}', '{"tabs":[{"panes":[]}]}' }) do
        t.contains(restore(t, 'linux', broken)[1], failed .. '(invalid or empty state file)')
      end
      t.contains(restore(t, 'linux', nil)[1], 'Workspace state file not found for workspace: coding')
    end,
  },
  {
    'restore: what fails is said and logged, the rest is made; without any tab the window stays',
    function(t)
      local file = session({ panes = { pane() } }, { panes = { pane({ width = 39 }), pane({ left = 40 }) } })
      local function fail(field)
        t.on('linux')
        t.disk({ [FILE] = file })
        local scene = t.shims.new_scene({})
        if field == 'split' then
          local spawn_tab = scene.mux_window.spawn_tab
          scene.mux_window.spawn_tab = function(...)
            local tab = spawn_tab(...)
            tab:active_pane().split = function()
              error('No space for split!')
            end
            return tab
          end
        else
          scene.mux_window.spawn_tab = function()
            error('no pty\nstack traceback:')
          end
        end
        return t.press('LEADER+.')
      end
      local calls = fail('split')
      t.eq(#starting(calls, 'mux_window:spawn_tab'), 2)
      t.contains(calls[3], 'log_warn("wezconf: session coding: ')
      t.eq(starting(calls, 'pane:send_text'), { '("exit\r")' })
      t.contains(calls[#calls], 'No space for split!)')
      calls = fail('spawn')
      t.eq(starting(calls, 'pane:send_text'), {})
      t.contains(calls[#calls], 'no pty)"')
    end,
  },
  {
    'the line that starts a program again',
    function(t)
      local command = t.load('sessions.programs').command
      for expected, saved in pairs({
        ['nvim .'] = { tty = '/usr/bin/nvim', argv = { 'nvim' } },
        ['nvim -p a.lua'] = { tty = '/usr/bin/nvim', argv = { 'nvim', '-p', 'a.lua' } },
        ['/usr/bin/nvim .'] = { tty = '/usr/bin/nvim' },
        ['npm run dev'] = { tty = '/usr/bin/node', argv = { 'npm run dev' } },
        ["less 'a b' 'it'\\''s' '$HOME' ''"] = {
          tty = '/usr/bin/less',
          argv = { 'less', 'a b', "it's", '$HOME', '' },
        },
        ["'/opt/my app/run'"] = { tty = '/opt/my app/run' },
      }) do
        t.eq(command(saved), expected)
      end
      for _, tty in ipairs({ '/usr/bin/zsh', 'C:\\Program Files\\PowerShell\\7\\PWSH.EXE', '', 'nil', false }) do
        t.eq(command({ tty = tty or nil, argv = { '-x' } }), nil)
      end
      t.eq(t.load('sessions.programs').in_pane({ tty = '/usr/bin/ssh' }), 'ssh', 'not a shell, though it ends in sh')
    end,
  },
  {
    'show: a notification on Linux, by the program that is there',
    function(t)
      local saved = wezterm.json_encode({
        name = 'coding',
        saved_at = '2026-01-01 12:00',
        tabs = {
          {
            is_active = true,
            panes = {
              pane({ cwd = 'file://host/home/tester/a <b> & c/', tty = '/usr/bin/nvim' }),
              pane({ is_active = true, cwd = 'nil', tty = 'nil' }),
            },
          },
          { panes = { pane({ is_active = true }) } },
        },
      })
      t.disk({ [FILE] = saved })
      t.shims.new_scene({})
      local calls = t.press('LEADER|SHIFT+s')
      local dim, active = '<span foreground="#928374">', ' <span foreground="#8ec07c">●</span>'
      local tab = '<span foreground="#fabd2f"><b>Tab %d</b></span>'
      local body = table.concat({
        dim .. 'saved 2026-01-01 12:00 · 2 tabs, 3 panes</span>',
        tab:format(1) .. active,
        dim .. '├ </span>~/a &lt;b&gt; &amp; c <span foreground="#d3869b">[nvim]</span>',
        dim .. '└ </span>?' .. active,
        tab:format(2),
        dim .. '└ </span>/srv',
        dim .. '~/.wezterm/sessions/wezterm_state_coding.json</span>',
      }, '\n')
      t.eq(calls, {
        'run(["timeout", "3", "dunstify", "-a", "wezterm-session", "-r", "7312", "-t", "15000", "WezTerm session: coding", "'
          .. body
          .. '"])',
      })

      t.shims.new_scene({ tools = false })
      calls = t.press('LEADER|SHIFT+s')
      t.contains(calls[2], 'run(["timeout", "3", "notify-send", ')
      t.contains(
        calls[3],
        'window:perform_action({InputSelector={action=<callback>, choices=[{label="<reset><#928374>saved'
      )
      t.contains(calls[3], '{label="<reset><#928374>├ <reset>~/a <b> & c<reset> <reset><#d3869b>[nvim]"}')
    end,
  },
  {
    "show: a list on Windows, a message without a session, tmux's own in tmux",
    function(t)
      local file = 'C:/Users/tester/.wezterm/sessions/wezterm_state_coding.json'
      t.on('windows')
      t.disk({ [file] = session({ panes = { pane({ cwd = 'file:///C:/Users/tester/x' }) } }) })
      t.shims.new_scene({})
      local calls = t.press('LEADER|SHIFT+s')
      t.eq(#calls, 1)
      t.contains(calls[1], '<reset>~/x"}')
      t.disk({})
      t.contains(t.press('LEADER|SHIFT+s')[1], 'No saved session: ' .. file)
      t.disk({ [file] = '{' })
      t.contains(t.press('LEADER|SHIFT+s')[1], 'The saved session is broken: ' .. file)

      t.reset()
      t.disk({})
      t.shims.new_scene({ process = { name = 'tmux: client' } })
      t.eq(t.press('LEADER|SHIFT+s'), {
        'window:perform_action({SendKey={key="a", mods="CTRL"}})',
        'window:perform_action({SendString="S"})',
      })
    end,
  },
}
