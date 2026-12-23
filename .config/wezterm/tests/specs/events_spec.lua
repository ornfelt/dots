return {
  {
    'a handler that fails is logged once and the others still run',
    function(t)
      local events = t.load('core.events')
      local ran = 0
      events.on('tick', function()
        error('broken')
      end, 'Fails')
      events.on('tick', function()
        ran = ran + 1
      end, 'Counts')
      events.emit('tick')
      events.emit('tick')
      t.eq(ran, 2)
      local calls = t.shims.take()
      t.eq(#calls, 1)
      t.contains(calls[1], 'log_error("wezconf: tick: ')
      t.contains(calls[1], 'broken')
    end,
  },
  {
    'a guarded function gets its arguments and gives back every result',
    function(t)
      local guarded = t.load('core.events').guard('x', function(a, b)
        return b, nil, a
      end)
      t.eq(select('#', guarded(1, 2)), 3)
      t.eq({ (guarded(1, 2)) }, { 2 })
    end,
  },
  {
    'handlers are registered with their place',
    function(t)
      t.load('status').setup()
      local entries = t.load('core.registry').list('event')
      t.eq(#entries, 2)
      t.eq({ entries[2].name, entries[2].file }, { 'format-tab-title', 'lua/wezconf/status/title.lua' })
      t.eq({ entries[1].name, entries[1].file, entries[1].category }, {
        'update-right-status',
        'lua/wezconf/status/init.lua',
        'Status',
      })
      t.eq(entries[1].line > 0, true)
    end,
  },
}
