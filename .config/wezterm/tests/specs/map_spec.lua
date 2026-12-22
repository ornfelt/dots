local wezterm = require('wezterm')
local act = wezterm.action

local DESC = { desc = 'Test' }

return {
  {
    'modifier flags as wezterm writes them',
    function(t)
      local map = t.load('core.map')
      local mods = map.mods
      t.eq(map.mods_text(mods.NONE), 'NONE')
      t.eq(map.mods_text(mods.LEADER_SHIFT), 'LEADER|SHIFT')
      t.eq(map.mods_text(mods.CTRL | mods.ALT | mods.SHIFT), 'ALT|CTRL|SHIFT')
      t.eq(mods.CTRL | mods.ALT | mods.SHIFT, mods.ALT_CTRL_SHIFT)
    end,
  },
  {
    'a capital letter is the small one with SHIFT',
    function(t)
      local map = t.load('core.map')
      map.key('Q', map.mods.LEADER, act.QuitApplication, DESC)
      map.key('<', map.mods.LEADER, act.Nop, DESC)
      local config = {}
      map.apply(config)
      t.eq({ config.keys[1].key, config.keys[1].mods }, { 'q', 'LEADER|SHIFT' })
      t.eq({ config.keys[2].key, config.keys[2].mods }, { '<', 'LEADER' })
    end,
  },
  {
    'a key bound twice is reported, however it is written, unless the two never meet',
    function(t)
      local map = t.load('core.map')
      map.key('g', map.mods.LEADER, act.Nop, { desc = 'Linux', when = { os = 'linux' } })
      map.key('g', map.mods.LEADER, act.Nop, { desc = 'Windows', when = { os = 'windows' } })
      t.eq(map.conflicts(), {})
      map.key('Q', map.mods.LEADER, act.Nop, DESC)
      map.key('q', map.mods.LEADER_SHIFT, act.Nop, DESC)
      t.eq(#map.conflicts(), 1)
      t.contains(map.conflicts()[1], 'key LEADER|SHIFT+q is bound twice: ')
      t.contains(table.concat(t.shims.take()), 'log_warn("wezconf: key LEADER|SHIFT+q is bound twice')
      local link = { Up = { streak = 1, button = 'Left' } }
      map.mouse(link, map.mods.CTRL, act.Nop, DESC)
      map.mouse(link, map.mods.CTRL, act.Nop, DESC)
      t.eq(#map.conflicts(), 2)
    end,
  },
  {
    'a gated-off key is registered but not bound',
    function(t)
      local map = t.load('core.map')
      map.key('w', map.mods.LEADER, act.Nop, { desc = 'Windows only', when = { os = 'windows' } })
      local config = {}
      map.apply(config)
      t.eq(#config.keys, 0)
      local entries = t.load('core.registry').list('key')
      t.eq({ entries[1].name, entries[1].desc }, { 'LEADER+w', 'Windows only' })
    end,
  },
  {
    'a function becomes a callback, and a failing one is logged',
    function(t)
      local map = t.load('core.map')
      map.key('x', map.mods.ALT, function()
        error('broken')
      end, DESC)
      local config = {}
      map.apply(config)
      t.shims.callbacks[config.keys[1].action.EmitEvent]()
      t.contains(table.concat(t.shims.take()), 'ALT+x: ')
    end,
  },
  {
    'a binding without a desc is an error that says where',
    function(t)
      local map = t.load('core.map')
      local err = t.error_of(map.key, 'x', map.mods.ALT, act.Nop, {})
      t.contains(err, 'key ALT+x (')
      t.contains(err, 'has no desc')
    end,
  },
  {
    'the place of a binding is the line that made it',
    function(t)
      t.load('options.mouse').apply()
      local entry = t.load('core.registry').list('mouse')[1]
      t.eq({ entry.file, entry.category }, { 'lua/wezconf/options/mouse.lua', 'Mouse' })
      local lines, number = {}, 0
      for line in io.lines(t.CONFIG_DIR .. '/' .. entry.file) do
        number = number + 1
        lines[number] = line
      end
      t.contains(lines[entry.line], 'map.mouse(')
    end,
  },
}
