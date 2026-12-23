local function commands(t, text)
  return t.load('keys.scrollback').commands_in(text)
end

return {
  {
    'commands and their output, by the prompt',
    function(t)
      t.on('linux', { USER = 'tester' })
      t.eq(commands(t, 'before\ntester:~/x (main) $ ls\na\n\nb\ntester:~/x (main) $ true\ntester:~/x (main) $ '), {
        { input = 'tester:~/x (main) $ ls', output = 'a\nb\n' },
        { input = 'tester:~/x (main) $ true', output = '' },
        { input = 'tester:~/x (main) $ ', output = '' },
      })
    end,
  },
  {
    'a user name with a - in it',
    function(t)
      t.on('linux', { USER = 'test-er' })
      t.eq(#commands(t, 'test-er:~ $ ls\na\n'), 1)
    end,
  },
  {
    'the prompt of a work PC has the middle of the user name',
    function(t)
      t.on('windows', { USERNAME = 'x-tester-1', USERDOMAIN = 'SOMECORP' })
      t.eq(#commands(t, 'tester: C:/x> dir\na\n'), 1)
      t.on('windows', { USERNAME = 'x-tester-1', USERDOMAIN = 'PC' })
      t.eq(#commands(t, 'tester: C:/x> dir\na\n'), 0)
      t.eq(#commands(t, 'x-tester-1: C:/x> dir\na\n'), 1)
    end,
  },
  {
    'the latest lines: at most 300, the blank ones at the end left out',
    function(t)
      local lines = {}
      for i = 1, 400 do
        lines[i] = 'line ' .. i
      end
      t.shims.new_scene({ text = table.concat(lines, '\n') .. ' \n\n  \n' })
      local calls = t.press('ALT|CTRL|SHIFT+j')
      t.contains(calls[1], 'copy_to_clipboard("line 101\\nline 102\\n')
      t.contains(calls[1], '\\nline 400 ", "Clipboard")')
      t.contains(calls[2], 'Latest 300 lines copied.')
      t.shims.new_scene({ text = 'one\n' })
      t.contains(t.press('ALT|CTRL|SHIFT+j')[2], 'Latest 1 line copied.')
    end,
  },
}
