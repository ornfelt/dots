-- The fake wezterm is instance 4242; its tab 1 has pane 11 and is the one looked at, tab 2 has pane 21.
local DIR = '/home/tester/.wezterm/claude-status/'
local HERE, OTHER_TAB = DIR .. '4242-11', DIR .. '4242-21'
local OTHER_WEZTERM = DIR .. '77-4'

--- Loads the config's part of it anew, as a reload does, with these files.
local function load(t, disk, tabs)
  t.on('linux')
  t.disk(disk)
  t.shims.parents[77] = { name = 'wezterm-gui' }
  t.shims.parents[88] = { name = 'sh' }
  local scene = t.shims.new_scene({ tabs = tabs or 2 })
  return t.load('agents.markers'), scene
end

--- One tick: the message it shows, nil without one.
local function tick(t, markers, scene)
  markers.poll(scene.window)
  local calls = t.shims.take()
  assert(#calls < 2, table.concat(calls, '; '))
  return calls[1] and (calls[1]:match('^window:set_right_status%("(.*)<reset>  "%)$') or calls[1])
end

--- The icon tab 2 gets.
local function icon(markers)
  return (markers.tab_icon({ panes = { { pane_id = 21 } } }))
end

return {
  {
    'a finished one in another tab: a message, and an icon until the tab is visited',
    function(t)
      local disk = { [OTHER_TAB .. '.done'] = '\xef\xbb\xbflabel=gfx\r\npane=21\r\n', [DIR .. 'history.log'] = 'x' }
      local markers, scene = load(t, disk)
      t.eq(icon(markers), nil)
      t.eq(tick(t, markers, scene), '<#98971a>✨ Finished in gfx (tab 2, pane 21)')
      t.eq(icon(markers), '✨ ')
      t.eq((markers.tab_icon({ panes = { { pane_id = 11 } } })), nil)
      t.eq(tick(t, markers, scene), nil)
      t.eq(disk[OTHER_TAB .. '.done'] ~= nil, true)

      local tabs = scene.mux_window:tabs()
      scene.window.active_tab = function()
        return tabs[2]
      end
      local focused = scene.window.is_focused
      scene.window.is_focused = function()
        return false
      end
      tick(t, markers, scene)
      t.eq(icon(markers), '✨ ', 'the window is not looked at')
      scene.window.is_focused = focused
      tick(t, markers, scene)
      t.eq({ icon(markers) == nil, disk[OTHER_TAB .. '.done'] == nil }, { true, true })
    end,
  },
  {
    'one that ended on an error: a warning, its icon wins',
    function(t)
      local disk = {
        [OTHER_TAB .. '.failed'] = 'label=gfx\nerror=rate_limit\n',
        [HERE .. '.done'] = '',
        [OTHER_WEZTERM .. '.done'] = 'label=notes\nwindow=2\ntab=3\nagent=copilot\n',
      }
      local markers, scene = load(t, disk)
      t.eq(
        tick(t, markers, scene),
        '<#fe8019>💥 Error in gfx (rate_limit, tab 2, pane 21)  ·  '
          .. '✨ Finished in claude code (tab 1, pane 11), notes (wezterm 77, window 2, tab 3, pane 4)'
      )
      t.eq({ markers.tab_icon({ panes = { { pane_id = 21 } } }) }, { '💥 ', '#fe8019' })
      t.eq({ disk[HERE .. '.done'] == nil, disk[OTHER_WEZTERM .. '.done'] ~= nil }, { true, true })
    end,
  },
  {
    'one that ended earlier is still waiting when the next one ends',
    function(t)
      local disk = { [OTHER_TAB .. '.done'] = 'label=gfx\n' }
      local markers, scene = load(t, disk)
      tick(t, markers, scene)
      disk[OTHER_WEZTERM .. '.done'] = 'label=notes\nwindow=1\n'
      t.eq(
        tick(t, markers, scene),
        '<#98971a>✨ Finished in notes (wezterm 77, pane 4)  ·  waiting: gfx (tab 2, pane 21)'
      )
    end,
  },
  {
    'after a reload the icon is there, the message is not said again; a new one is',
    function(t)
      local disk = { [OTHER_TAB .. '.done'] = 'label=gfx\n' }
      local markers, scene = load(t, disk)
      tick(t, markers, scene)
      markers, scene = load(t, disk)
      t.eq(tick(t, markers, scene), nil)
      t.eq(icon(markers), '✨ ')
      disk[OTHER_TAB .. '.done'] = nil -- the next prompt was sent
      tick(t, markers, scene)
      t.eq(icon(markers), nil)
      markers, scene = load(t, disk)
      disk[OTHER_TAB .. '.done'] = 'label=gfx\n'
      t.contains(tick(t, markers, scene), 'Finished in gfx')
    end,
  },
  {
    'what a wezterm that is gone left behind is no news; its pid may have a new owner',
    function(t)
      local markers, scene = load(t, { [DIR .. '88-0.done'] = 'label=old\n', [DIR .. '99-0.done'] = 'label=old\n' })
      t.eq(tick(t, markers, scene), nil)
      -- 0: the hook couldn't tell which wezterm it was
      markers, scene = load(t, { [DIR .. '0-21.done'] = 'label=a\n', [DIR .. '0-99.done'] = 'label=b\n' })
      t.eq(tick(t, markers, scene), '<#98971a>✨ Finished in a (tab 2, pane 21), b (wezterm 0, pane 99)')
    end,
  },
  {
    'the marker of a pane that was closed is removed',
    function(t)
      local disk = { [DIR .. '4242-99.done'] = 'label=gone\n' }
      local markers, scene = load(t, disk)
      t.eq(tick(t, markers, scene), nil)
      t.eq(disk, {})
    end,
  },
  {
    'without a tab bar: a desktop notification, only for panes of this wezterm',
    function(t)
      local markers, scene = load(t, { [HERE .. '.failed'] = 'label=gfx\nagent=copilot\n' }, 1)
      t.eq(
        tick(t, markers, scene),
        'window:toast_notification("GitHub Copilot", ":( Error in gfx (unknown, tab 1, pane 11)", nil, 3000)'
      )
      markers, scene = load(t, { [OTHER_WEZTERM .. '.done'] = 'label=notes\n' }, 1)
      t.eq(tick(t, markers, scene), nil)
      markers, scene = load(t, { [HERE .. '.done'] = 'agent=copilot\n', [HERE .. '.failed'] = '' }, 1)
      t.contains(tick(t, markers, scene), 'notification("Claude Code", ":( Error in claude code (unknown, ')
    end,
  },
  {
    'the settings: fewer words, or none at all',
    function(t)
      local disk = {
        [OTHER_TAB .. '.done'] = 'label=a-dir-with-a-long-name\n',
        [OTHER_WEZTERM .. '.done'] = 'label=notes\nwindow=2\ntab=3\n',
      }
      t.on('linux')
      local markers, scene = load(t, disk)
      t.load('core.settings').definitions.agent_short_messages.default = true
      t.eq(tick(t, markers, scene), '<#98971a>✨ a-dir-with-a-lo… (t2 p21), notes (w77 win2 t3 p4)')
      markers, scene = load(t, disk)
      t.load('core.settings').definitions.agent_markers.default = false
      t.eq(tick(t, markers, scene), nil)
      t.eq(icon(markers), nil)
    end,
  },
  {
    'the demo: a failed one, then a finished one, no file',
    function(t)
      t.shims.new_scene({ tabs = 2 })
      t.eq(t.press('LEADER|SHIFT+c'), {
        'window:set_right_status("<#fe8019>💥 Error in demo (rate_limit, tab 1, pane 11)<reset>  ")',
        'call_after(4)',
        'window:set_right_status("<#98971a>✨ Finished in demo (tab 1, pane 11)<reset>  ")',
      })
    end,
  },
}
