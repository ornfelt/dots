local CLIPBOARD_CALL = 'run(["timeout", "2", "xclip", "-out", "-selection", "clipboard"])'
local URL = 'https://example.com/x'

return {
  {
    'tmux: only on Linux, and the key goes on to it',
    function(t)
      for _, os_name in ipairs({ 'linux', 'windows' }) do
        t.on(os_name)
        local tmux, mods = t.load('adapters.tmux'), t.load('core.map').mods
        local scene = t.shims.new_scene({ process = { name = 'tmux: client' } })
        t.eq(tmux.runs_in(scene.pane), os_name == 'linux')
        tmux.key_or('h', mods.ALT, function()
          t.shims.record('else')
        end)(scene.window, scene.pane)
        t.eq(t.shims.take(), {
          os_name == 'linux' and 'window:perform_action({SendKey={key="h", mods="ALT"}})' or 'else()',
        })
      end
    end,
  },
  {
    'tmux: its dir, nil without tmux',
    function(t)
      local tmux = t.load('adapters.tmux')
      t.shims.new_scene({})
      t.eq(tmux.cwd(), '/srv/tmux dir')
      t.shims.new_scene({ tools = false })
      t.eq(tmux.cwd(), nil)
      tmux.cycle_windows(-1)
      t.contains(table.concat(t.shims.take()), 'log_error("wezconf: tmux previous-window: tmux: not found")')
    end,
  },
  {
    'clipboard: pasted without the newlines at its end',
    function(t)
      t.shims.new_scene({})
      t.eq(t.press('ALT|SHIFT+v'), {
        CLIPBOARD_CALL,
        'pane:paste("clip text")',
        'window:perform_action("ScrollToBottom")',
      })
      t.shims.new_scene({ tools = false })
      t.eq(t.press('ALT|SHIFT+v'), { CLIPBOARD_CALL, 'window:perform_action({PasteFrom="Clipboard"})' })
    end,
  },
  {
    'browsers: the first preferred one that runs, else the default one',
    function(t)
      t.on('windows')
      local browsers = t.load('adapters.browsers')
      t.shims.new_scene({})
      t.eq(browsers.open(URL), 'chrome')
      t.eq(t.shims.take()[2], ('background(["cmd.exe", "/c", "start", "", "chrome.exe", "%s"])'):format(URL))
      t.shims.new_scene({ tools = false })
      t.eq(browsers.open(URL), browsers.DEFAULT_NAME)
      t.eq(t.shims.take()[2], ('open_with("%s")'):format(URL))
    end,
  },
}
