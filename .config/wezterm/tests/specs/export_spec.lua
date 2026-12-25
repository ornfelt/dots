local wezterm = require('wezterm')
local act = wezterm.action

-- Bindings as they are written, and what the keybind tool calls them
local KEYS = {
  { 'Q', 'LEADER', 'leader-shift-q' },
  { ',', 'LEADER_ALT', 'leader-alt-,' },
  { '-', 'LEADER_ALT', 'leader-alt--' },
  { 'Enter', 'LEADER', 'leader-enter' },
  { ' ', 'ALT_SHIFT', 'alt-shift-space' },
  { 'Tab', 'CTRL_SHIFT', 'ctrl-shift-tab' },
  { 'h', 'ALT', 'alt-h' },
  { 'F5', 'NONE', 'f5' },
}

local NOWHERE = '/dev/null/x' -- a state dir nothing can be written to: an attempt is logged

return {
  {
    "the tool's notation",
    function(t)
      local map, export = t.load('core.map'), t.load('core.export')
      for _, key in ipairs(KEYS) do
        map.key(key[1], map.mods[key[2]], act.Nop, { desc = 'Test' })
      end
      for i, entry in ipairs(t.load('core.registry').list('key')) do
        t.eq(export.notation(entry), KEYS[i][3])
      end
      map.mouse({ Up = { streak = 1, button = 'Left' } }, map.mods.CTRL, act.Nop, { desc = 'Test' })
      map.mouse({ Down = { streak = 3, button = 'Left' } }, map.mods.NONE, act.Nop, { desc = 'Test' })
      local mouse = t.load('core.registry').list('mouse')
      t.eq({ export.notation(mouse[1]), export.notation(mouse[2]) }, { 'mouse-ctrl-left-up', 'mouse-left-down(3)' })
    end,
  },
  {
    'both lists have every binding, also those that are off here, and nothing else',
    function(t)
      t.load('').build()
      local registry, export = t.load('core.registry'), t.load('core.export')
      local count = #registry.list('key') + #registry.list('mouse')
      t.eq(select(2, export.as_text():gsub(' | lua/wezconf/[^\n]*:%d+\n', '')), count)
      t.eq(select(2, export.as_markdown():gsub('\n| `', '')), count)
      t.contains(export.as_text(), '\n## Panes\n')
      t.contains(export.as_text(), '\nleader-ctrl-a | Press the leader twice: the program gets it [os windows] | ')
      t.contains(export.as_text(), '\nleader-ctrl-b | Press the leader twice: the program gets it [os linux] | ')
      t.contains(export.as_markdown(), '](lua/wezconf/keys/panes.md) |\n')
    end,
  },
  {
    'the list is the same on every OS and build',
    function(t)
      t.load('').build()
      local linux = t.load('core.export').as_text()
      t.on('windows', { WEZTERM_EXECUTABLE = 'C:/x/wecterm-gui.exe' })
      t.load('').build()
      t.eq(t.load('core.export').as_text(), linux)
    end,
  },
  {
    'written once after a load, when it changed, and not with the setting off',
    function(t)
      t.on('linux', { WEZCONF_STATE_DIR = NOWHERE })
      t.load('').build()
      t.shims.new_scene({ tabs = 2 })
      t.shims.emit('update-right-status', t.shims.scene.window, t.shims.scene.pane)
      t.contains(table.concat(t.shims.take()), 'cannot write the list of keys')
      t.shims.emit('update-right-status', t.shims.scene.window, t.shims.scene.pane)
      t.eq(t.shims.take(), { 'window:set_right_status("")' })

      t.on('linux', { WEZCONF_STATE_DIR = NOWHERE })
      t.load('core.settings').definitions.keymap_export.default = false
      t.load('').build()
      t.shims.emit('update-right-status', t.shims.scene.window, t.shims.scene.pane)
      t.eq(t.shims.take(), { 'window:set_right_status("")' })
    end,
  },
  {
    'WEZCONF_EXPORT writes while loading',
    function(t)
      local path = os.tmpname()
      for _, variant in ipairs({ { '', '# WezTerm Keybindings\n' }, { '.md', '| Keys | Does |' } }) do
        t.on('linux', { WEZCONF_EXPORT = path .. variant[1] })
        t.load('').build()
        local text = t.load('core.files').read(path .. variant[1]):gsub('\r\n', '\n')
        t.eq(text:sub(1, #variant[2]), variant[2])
        os.remove(path .. variant[1])
      end
      os.remove(path)
    end,
  },
  {
    'a list that says the same is not written again',
    function(t)
      local dir, name = t.temp_file()
      local path = dir .. '/' .. name
      t.on('linux', { WEZCONF_EXPORT = path })
      t.load('').build()
      local files, writes = t.load('core.files'), 0
      local write = files.write
      files.write = function(...)
        writes = writes + 1
        return write(...)
      end
      t.load('core.export').setup()
      t.eq(writes, 0)
      write(path, 'something else')
      t.load('core.export').setup()
      t.eq(writes, 1)
      os.remove(path)
    end,
  },
}
