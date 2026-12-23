local wezterm = require('wezterm')

local DIR = '/home/tester/.wezterm/'
local STATE, TOGGLE, REQUEST = DIR .. 'bg-status.json', DIR .. 'claude-usage.toggle', DIR .. 'claude-usage.request'
local ON = { WEZ_BG_TASKS = '1' }
local KEY = 'LEADER+c'

--- The usage as text, without the icon, for what the worker knows.
local function look(t, usage, definitions)
  t.on('linux', ON)
  t.disk({ [TOGGLE] = 'on', [STATE] = wezterm.json_encode({ updated = t.shims.now, claude_usage = usage }) })
  for name, value in pairs(definitions or {}) do
    t.load('core.settings').definitions[name].default = value
  end
  return t.look(t.load('status.usage').segments()):match('^(.*)<reset>  $')
end

--- The message LEADER+c shows.
local function toggle(t)
  t.shims.new_scene({ tabs = 2 })
  return t.press(KEY)[1]:match('"(.*)<reset>  "')
end

return {
  {
    'the text and its color',
    function(t)
      local function window(percent, name)
        return { percent = percent, name = name }
      end
      local cases = {
        {
          { five_hour = window(6), seven_day = window(89.6), scoped = { window(12, 'Fable') } },
          '<#C86D50>* 5h 6% · 7d 90% · F 12%',
        },
        { { seven_day = window(90) }, '<#C8442E>* 7d 90%' },
        { { five_hour = window(1) }, '<#C86D50>* 5h 1% · 7d --' },
        {
          { seven_day = window(1), scoped = { window(0.4, 'Fable'), window(0, 'Opus'), window(95, 'Ö') } },
          '<#C8442E>* 7d 1% · O 0% · Ö 95%',
        },
        { { seven_day = window(1), attention = 2 }, '<#C86D50>* 7d 1% ⚑' },
        { { error = { code = 'rate_limited' } }, '<#9C9A93>* !429' },
        { { error = { code = 'new' } }, '<#9C9A93>* !err' },
        { { seven_day = window(5), error = { code = 'network' } }, '<#C86D50>* 7d 5%' },
        { {}, '<#C86D50>* …' },
        { { fetched_at = 1 }, '<#C86D50>* --' },
      }
      for _, case in ipairs(cases) do
        case[1].enabled = true
        t.eq(look(t, case[1]), case[2])
      end
      t.eq(look(t, { enabled = false, seven_day = window(5) }), '<#C86D50>* …')
    end,
  },
  {
    'what was spent, and the flag, by setting',
    function(t)
      local usage = { enabled = true, seven_day = { percent = 5 }, attention = 1 }
      for _, case in ipairs({
        { { enabled = true, used = 30.19, currency = 'EUR' }, ' +30.19€' },
        { { enabled = true, used = 3, currency = 'USD' }, ' +$3.00' },
        { { enabled = true, used = 3, currency = 'SEK' }, ' +3.00SEK' },
        { { enabled = true, used = 0, percent = 12 }, ' +12%' },
        { { enabled = true, used = 0, percent = 0 }, '' },
        { { enabled = false, used = 3 }, '' },
      }) do
        usage.spend = case[1]
        t.eq(
          look(t, usage, { claude_usage_spend = true, claude_usage_attention = false }),
          '<#C86D50>* 7d 5%' .. case[2]
        )
      end
    end,
  },
  {
    'on Windows it is on, on Linux off, until the key is pressed; every wezterm and reload sees that',
    function(t)
      local state = wezterm.json_encode({ updated = t.shims.now })
      t.on('linux', ON)
      local disk = t.disk({ [STATE] = state })
      t.eq(t.load('status.usage').segments(), {})
      t.eq(toggle(t), '<#98971a>✓ Claude usage on')
      t.eq({ disk[TOGGLE], disk[REQUEST] }, { 'on', tostring(t.shims.now) })
      t.on('linux', ON)
      t.disk(disk)
      t.eq(#t.load('status.usage').segments() > 0, true)
      t.eq(toggle(t), '<#98971a>✓ Claude usage off')
      t.eq({ disk[TOGGLE], disk[REQUEST] == nil }, { 'off', true })

      t.on('windows', { WEZ_BG_TASKS = '1', HOME = '/home/tester' })
      t.disk({ [STATE] = state })
      t.eq(#t.load('status.usage').segments() > 0, true)
    end,
  },
  {
    'the request is renewed every 10 seconds while it is on',
    function(t)
      t.on('linux', ON)
      local disk = t.disk({ [TOGGLE] = 'on' })
      local usage = t.load('status.usage')
      usage.poll()
      local first = disk[REQUEST]
      t.shims.now = t.shims.now + 9
      usage.poll()
      t.eq(disk[REQUEST], first)
      t.shims.now = t.shims.now + 1
      usage.poll()
      t.eq(disk[REQUEST], tostring(t.shims.now))
      disk[TOGGLE], disk[REQUEST] = 'off', nil
      t.shims.now = t.shims.now + 10
      usage.poll()
      t.eq(disk[REQUEST], nil)
    end,
  },
  {
    'with the worker off the key says so, and nothing is asked for',
    function(t)
      local disk = t.disk({}) -- the helper turns the worker off
      t.eq(toggle(t), '<#fe8019>⚠ Claude usage on, but the worker is off (WEZ_BG_TASKS)')
      t.load('status.usage').poll()
      t.eq({ disk[TOGGLE], disk[REQUEST] == nil }, { 'on', true })
      t.eq(t.load('status.usage').segments(), {})
    end,
  },
  {
    'never on the PCs it is blocked on',
    function(t)
      t.on('windows', { WEZ_BG_TASKS = '1', HOME = '/home/tester', COMPUTERNAME = 'MyDevPC1' })
      local disk = t.disk({ [TOGGLE] = 'on', [STATE] = wezterm.json_encode({ updated = t.shims.now }) })
      t.eq(t.load('status.usage').segments(), {})
      t.eq(toggle(t), '<#fe8019>⚠ Claude usage is off on this host (MyDevPC1)')
      t.load('status.usage').poll()
      t.eq({ disk[TOGGLE], disk[REQUEST] == nil }, { 'on', true })
    end,
  },
}
