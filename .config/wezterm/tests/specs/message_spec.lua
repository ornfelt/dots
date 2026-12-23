local TITLE = 'Test'
local TAIL = { { Text = 'main' } }

--- A window (its id is always 0) with this many tabs, and message.lua.
local function setup(t, tabs)
  local message = t.load('status.message')
  local window = t.shims.new_scene({ tabs = tabs }).window
  message.render(window, TAIL)
  t.shims.take()
  return message, window
end

--- What is drawn, a second passing per tick, until the line is the tail alone.
local function seconds_shown(t, message, window)
  for second = 1, 60 do
    t.shims.now = t.shims.now + 1
    message.render(window, TAIL)
    if t.shims.take()[1] == 'window:set_right_status("main")' then
      return second
    end
  end
end

return {
  {
    'a result goes in front of the line, in the color of its kind, and expires',
    function(t)
      local message, window = setup(t, 2)
      local looks = {
        success = '<#98971a>✓ Saved<reset>  main',
        failure = '<#cc241d>✗ Saved<reset>  main',
        warning = '<#fe8019>⚠ Saved<reset>  main',
      }
      for kind, look in pairs(looks) do
        message.notify(window, TITLE, 'Saved', kind)
        t.eq(t.shims.take(), { 'window:set_right_status("' .. look .. '")' })
      end
      t.eq(seconds_shown(t, message, window), 3)
    end,
  },
  {
    'the options: a time of its own, no symbol',
    function(t)
      local message, window = setup(t, 2)
      message.notify(window, TITLE, 'Hi', message.kinds.SUCCESS, { timeout_ms = 7500, prefix = false })
      t.eq(t.shims.take(), { 'window:set_right_status("<#98971a>Hi<reset>  main")' })
      t.eq(seconds_shown(t, message, window), 8)
    end,
  },
  {
    'progress stays until the result',
    function(t)
      local message, window = setup(t, 2)
      message.progress(window, 'Saving')
      t.eq(t.shims.take(), { 'window:set_right_status("<#83a598>Saving<reset>  main")' })
      t.eq(seconds_shown(t, message, window), nil)
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS)
      t.eq(seconds_shown(t, message, window), 3)
    end,
  },
  {
    'with one tab the bar is hidden: a desktop notification, no progress',
    function(t)
      local message, window = setup(t, 1)
      message.progress(window, 'Saving')
      t.eq(t.shims.take(), {})
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS)
      t.eq(t.shims.take(), { 'window:toast_notification("Test", "Saved", nil, 3000)' })
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS, { toast = false })
      t.eq(t.shims.take(), {})
    end,
  },
  {
    'the desktop notification is shorter on Windows',
    function(t)
      t.on('windows')
      local message, window = setup(t, 1)
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS)
      t.eq(t.shims.take(), { 'window:toast_notification("Test", "Saved", nil, 2000)' })
    end,
  },
  {
    'the settings: messages off, a tab bar that is never hidden',
    function(t)
      t.load('core.settings').definitions.status_messages.default = false
      local message, window = setup(t, 2)
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS)
      t.eq(t.shims.take(), { 'window:toast_notification("Test", "Saved", nil, 3000)' })
      t.reset()
      t.load('core.settings').definitions.hide_tab_bar_with_one_tab.default = false
      message, window = setup(t, 1)
      t.eq(message.visible(window), true)
    end,
  },
  {
    'a message shows in its own window only',
    function(t)
      local message, window = setup(t, 2)
      message.notify(window, TITLE, 'Saved', message.kinds.SUCCESS)
      t.shims.take()
      local other = setmetatable({
        window_id = function()
          return 1
        end,
      }, { __index = window })
      message.render(other, TAIL)
      t.eq(t.shims.take(), { 'window:set_right_status("main")' })
      message.render(window, TAIL)
      t.contains(t.shims.take()[1], 'Saved')
    end,
  },
}
