local wezterm = require('wezterm')

local COMMIT, HEAD = '0a1b2c3d', 'ffffffffffffffff'

--- What the version key shows for a build whose git answers these: { HEAD = ..., count = ... }
local function version(t, executable, answers)
  t.on('linux', { WEZTERM_EXECUTABLE = executable })
  wezterm.version = '20260101-120000-' .. COMMIT
  t.load('core.process').git = function(_, ...)
    local args = { ... }
    if args[1] == 'rev-list' then
      return answers.count
    end
    return args[2] == '--abbrev-ref' and 'main' or answers.HEAD
  end
  t.shims.new_scene({ tabs = 2 })
  return t.press('LEADER|SHIFT+v')[1]:match('"(.*)<reset>')
end

return {
  {
    'the version of each build, compared with its checkout',
    function(t)
      local real = wezterm.version
      local fork, wecterm = '/x/dev/rs/wezterm/target/release/wezterm-gui', '/x/wecterm-gui'
      local built = ' 20260101-120000 @ ' .. COMMIT
      t.eq(version(t, '/usr/bin/wezterm-gui', {}), '<#98971a>✓ WezTerm' .. built)
      t.eq(
        version(t, fork, { HEAD = COMMIT .. 'ffff' }),
        '<#98971a>✓ WezTerm fork' .. built .. ', up to date with ' .. COMMIT .. ' (main)'
      )
      t.eq(
        version(t, wecterm, { HEAD = HEAD, count = '2\t3' }),
        '<#fe8019>⚠ WecTerm' .. built .. ', 3 behind, 2 ahead of HEAD ffffffff (main)'
      )
      t.eq(
        version(t, wecterm, { HEAD = HEAD }),
        '<#fe8019>⚠ WecTerm' .. built .. ', commit not in the repo, HEAD is ffffffff (main)'
      )
      t.contains(version(t, wecterm, {}), ', no git checkout at ')
      wezterm.version = real
    end,
  },
  {
    'the leader pressed twice is sent, each OS its own',
    function(t)
      for os_name, key in pairs({ linux = 'b', windows = 'a' }) do
        t.on(os_name)
        local bound = {}
        for _, entry in ipairs(t.load('').build().keys) do
          bound[entry.mods .. '+' .. entry.key] = entry.action
        end
        t.eq(bound['LEADER|CTRL+' .. key], { SendKey = { key = key, mods = 'CTRL' } })
        t.eq(bound['LEADER|CTRL+' .. (key == 'a' and 'b' or 'a')], nil)
      end
    end,
  },
  {
    'the note: one line, shown and hidden at once',
    function(t)
      local path = os.tmpname()
      local dir, name = path:match('^(.*)/([^/]+)$')
      t.on('linux', { my_notes_path = dir })
      t.load('core.files').write(path, '\xef\xbb\xbf remember\r\n  the milk\n')
      local paths = t.load('core.paths')
      local in_notes = paths.in_notes
      paths.in_notes = function()
        return in_notes(name)
      end
      t.load('core.settings').definitions.keymap_export.default = false -- it would log: no state dir here
      wezterm.GLOBAL.note_visible = false
      t.shims.new_scene({ tabs = 2 })
      t.eq(t.press('LEADER|SHIFT+m'), { 'window:set_right_status("<#d3869b>remember the milk<reset>  ")' })
      t.eq(t.press('LEADER|SHIFT+m'), { 'window:set_right_status("")' })
      os.remove(path)
    end,
  },
}
