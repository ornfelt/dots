--- One status tick: the calls it makes.
local function tick(t)
  t.shims.emit('update-right-status', t.shims.scene.window, t.shims.scene.pane)
  return t.shims.take()
end

--- Replaces the segments of every module with its name.
local function name_segments(t)
  for _, name in ipairs({ 'note', 'usage', 'worker', 'git' }) do
    t.load('status.' .. name).segments = function(context)
      return { { Text = name .. (name == 'git' and ' in ' .. tostring(context.dir) or '') .. ',' } }
    end
  end
end

return {
  {
    'the segments in order, with what they need to know',
    function(t)
      name_segments(t)
      t.load('status').setup()
      t.shims.new_scene({ cwd = 'file://host/srv/a%20b' })
      t.eq(tick(t), { 'window:set_right_status("worker,usage,note,git in /srv/a b,")' })
      t.shims.new_scene({})
      t.eq(tick(t), { 'window:set_right_status("worker,usage,note,git in nil,")' })
    end,
  },
  {
    'one that fails is logged once and left out',
    function(t)
      name_segments(t)
      t.load('status.usage').segments = function()
        error('broken', 0)
      end
      t.load('agents.markers').poll = function()
        error('broken too', 0)
      end
      t.load('status').setup()
      t.shims.new_scene({})
      local line = 'window:set_right_status("worker,note,git in nil,")'
      t.eq(tick(t), {
        'log_error("wezconf: status agents.markers: broken too")',
        'log_error("wezconf: status usage: broken")',
        line,
      })
      t.eq(tick(t), { line })
    end,
  },
}
