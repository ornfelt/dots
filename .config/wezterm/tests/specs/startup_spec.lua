return {
  {
    'Windows: the first window is maximized and runs what `wezterm start` was given',
    function(t)
      t.on('windows', { WEZ_BG_TASKS = '1', my_notes_path = '/notes' })
      t.disk({ ['/notes/scripts/bg/wez_bg_tasks.py'] = '' })
      t.load('').build()
      t.shims.new_scene({})
      t.shims.take()
      t.shims.emit('gui-startup')
      t.eq(t.shims.take(), {
        'background(["pythonw.exe", "/notes/scripts/bg/wez_bg_tasks.py"])',
        'mux.spawn_window({workspace="coding"})',
        'window:maximize()',
      })
      t.shims.emit('gui-startup', { args = { 'top' }, cwd = 'C:/x', domain = 'DefaultDomain' })
      t.eq(
        t.shims.take()[1],
        'mux.spawn_window({args=["top"], cwd="C:/x", domain="DefaultDomain", workspace="coding"})'
      )
    end,
  },
  {
    'Linux: wezterm opens its own',
    function(t)
      t.load('').build()
      t.eq(t.shims.handlers['gui-startup'], nil)
    end,
  },
}
