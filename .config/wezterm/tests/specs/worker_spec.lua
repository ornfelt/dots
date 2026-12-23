local wezterm = require('wezterm')

local STATE = '/home/tester/.wezterm/bg-status.json'
local PC_REMOTE = '/home/tester/.wezterm/pc-remote-status.json'
local NOTES = '/notes'
local SCRIPT = NOTES .. '/scripts/bg/wez_bg_tasks.py'
local ON = { WEZ_BG_TASKS = '1', my_notes_path = NOTES }
local ICONS, ALL_ICONS = { worker_icons = true }, { worker_icons = true, worker_ok_icons = true }
local VIM, KEYBOARD = utf8.char(0xe62b) .. ' ', utf8.char(0xf11c) .. ' '

--- A disk with the worker's answer of right now, plus the script.
local function disk_with(t, state)
  state.updated = state.updated or t.shims.now
  return { [STATE] = wezterm.json_encode(state), [SCRIPT] = '' }
end

--- The status line's part for this answer.
local function look(t, state, definitions)
  t.on('linux', ON)
  t.disk(disk_with(t, state))
  for name, value in pairs(definitions or {}) do
    t.load('core.settings').definitions[name].default = value
  end
  return t.look(t.load('status.worker').segments())
end

local function vim(color)
  return '<' .. color .. '><italic><intensity=Half>' .. VIM .. '<reset>'
end

return {
  {
    'the icons and their colors; the green ones are a setting of their own',
    function(t)
      local nvim = { enabled = true, servers = 5, stale_servers = 0 }
      t.eq(look(t, { nvim = nvim }, ALL_ICONS), vim('#98971a') .. ' ')
      t.eq(look(t, { nvim = nvim }, ICONS), '')
      nvim.out_of_date, nvim.stale_servers = true, 2
      t.eq(look(t, { nvim = nvim }, ICONS), vim('#fe8019') .. ' ')
      nvim.reference_newer = true
      t.eq(look(t, { nvim = nvim }, ICONS), vim('#83a598') .. ' ')
      t.eq(look(t, { nvim = { enabled = true, servers = 0 } }, ALL_ICONS), '')
      t.eq(look(t, { nvim = { enabled = false, servers = 5 } }, ALL_ICONS), '')

      for color, keyboard in pairs({
        ['#83a598'] = { keychron = true, ahk = 0 },
        ['#98971a'] = { keychron = false, ahk = 1 },
        ['#fe8019'] = { keychron = true, ahk = 1 },
      }) do
        keyboard.enabled = true
        local shown = '<' .. color .. '><italic>' .. KEYBOARD .. '<reset> '
        t.eq(look(t, { keyboard = keyboard }, ALL_ICONS), shown)
        t.eq(look(t, { keyboard = keyboard }, ICONS), color == '#98971a' and '' or shown)
      end
      t.eq(look(t, { keyboard = { enabled = true } }, ALL_ICONS), '')
      t.eq(
        look(t, { nvim = nvim, keyboard = { enabled = true, keychron = true } }, ICONS),
        vim('#83a598') .. ' <#83a598><italic>' .. KEYBOARD .. '<reset> '
      )
    end,
  },
  {
    'the settings: a text in place of the icons, counts, a question mark',
    function(t)
      local stale = { nvim = { enabled = true, servers = 5, stale_servers = 2, out_of_date = true } }
      t.eq(look(t, stale, { worker_icons = true, worker_counts = true }), vim('#fe8019') .. '<#fe8019> 2<reset>  ')
      t.eq(look(t, stale), '<#fe8019>nvim servers out of date<reset>  ')
      t.eq(look(t, stale, { worker_counts = true }), '<#fe8019>nvim servers out of date (2/5)<reset>  ')
      t.eq(look(t, { nvim = { enabled = true, servers = 5 }, keyboard = { enabled = true, keychron = true } }), '')
      local old = { updated = t.shims.now - 60 }
      t.eq(look(t, old, ICONS), '')
      t.eq(
        look(t, old, { worker_icons = true, worker_unknown_icon = true }),
        '<#665c54>' .. utf8.char(0xf128) .. '<reset>  '
      )
    end,
  },
  {
    'an answer counts for 20 seconds, one from the future never; a broken file is none',
    function(t)
      t.on('linux', ON)
      local disk = t.disk(disk_with(t, { n = 1 }))
      local worker = t.load('worker')
      t.eq(worker.state().n, 1)
      t.shims.now = t.shims.now + 20
      t.eq(worker.state().n, 1)
      t.shims.now = t.shims.now + 1
      t.eq(worker.state(), nil)
      t.shims.now = t.shims.now - 61
      t.eq(worker.state(), nil)
      t.shims.now = t.shims.now + 60
      disk[STATE] = '{"updated":'
      t.eq(worker.state(), nil)
    end,
  },
  {
    'started when it does not answer, at most once a minute, and not while it does or is off',
    function(t)
      t.on('linux', ON)
      local disk = t.disk(disk_with(t, {}))
      local worker = t.load('worker')
      worker.start()
      t.eq(t.shims.take(), {}, 'it answers')
      disk[STATE] = nil
      t.shims.now = t.shims.now + 59
      worker.start()
      t.eq(t.shims.take(), {}, 'looked a moment ago')
      t.shims.now = t.shims.now + 1
      worker.start()
      t.eq(t.shims.take(), { 'background(["python3", "' .. SCRIPT .. '"])' })

      t.on('linux', { WEZ_BG_TASKS = 'off', my_notes_path = NOTES })
      t.disk(disk)
      worker = t.load('worker')
      worker.start()
      t.eq(t.shims.take(), {})
      t.eq({ worker.enabled(), worker.switch() }, { false, 'WEZ_BG_TASKS' })
    end,
  },
  {
    'a missing script is logged once',
    function(t)
      t.on('linux', ON)
      t.disk({})
      local worker = t.load('worker')
      worker.start()
      t.eq(t.shims.take(), { 'log_error("wezconf: the background worker is not at ' .. SCRIPT .. '")' })
      t.shims.now = t.shims.now + 60
      worker.start()
      t.eq(t.shims.take(), {})
    end,
  },
  {
    'Windows: the newest Python by its number, without a console',
    function(t)
      local local_dir = 'C:/Users/tester/AppData/Local'
      t.on('windows', { WEZ_BG_TASKS = '1', my_notes_path = NOTES, LOCALAPPDATA = local_dir })
      local disk = t.disk({ [SCRIPT] = '' })
      for _, version in ipairs({ '39', '313', '312-arm64' }) do
        disk[local_dir .. '/Programs/Python/Python' .. version .. '/pythonw.exe'] = ''
      end
      t.load('worker').start()
      t.contains(t.shims.take()[1], '/Python313/pythonw.exe"')
      t.on('windows', { WEZ_BG_TASKS = '1', my_notes_path = NOTES })
      t.disk({ [SCRIPT] = '' })
      t.load('worker').start()
      t.contains(t.shims.take()[1], '["pythonw.exe", ')
    end,
  },
  {
    'pc_remote: a problem is said once, a reload included, and an old file is ignored',
    function(t)
      local window = t.shims.new_scene({ tabs = 2 }).window
      local function poll(info, setting)
        t.on('linux')
        t.disk({ [PC_REMOTE] = wezterm.json_encode(info) })
        if setting ~= nil then
          t.load('core.settings').definitions.pc_remote_warnings.default = setting
        end
        t.load('worker').poll(window)
        return table.concat(t.shims.take(), '; ')
      end
      local now = t.shims.now
      local down = { updated = now, tailscale = { checked = true, state = 'disconnected', detail = 'x' } }
      t.eq(poll(down, false), '')
      local text = 'pc_remote: tailscale is not connected, its listener starts once it is'
      t.eq(
        poll(down),
        'log_warn("wezconf: ' .. text .. ' (x)"); window:set_right_status("<#fe8019>⚠ ' .. text .. '<reset>  ")'
      )
      t.eq(poll(down), '')
      t.contains(poll({ updated = now, running = false, error = 'port in use' }), '⚠ pc_remote stopped: port in use<')
      t.eq(poll({ updated = now, running = false, error = 'stopped' }), '')
      t.eq(poll({ updated = now - 301, tailscale = { checked = true, state = 'missing' } }), '')
      t.contains(poll({ updated = now, tailscale = { checked = true, state = 'missing' } }), 'not installed')
      t.eq(poll({ updated = now, tailscale = { checked = true, state = 'connected' } }), '')
      t.eq(poll({ updated = now }), '')
    end,
  },
}
