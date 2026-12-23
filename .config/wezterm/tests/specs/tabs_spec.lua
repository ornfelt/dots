local RENAME_TAB, RENAME_WORKSPACE = 'LEADER|ALT+,', 'LEADER|ALT+-'

return {
  {
    'names: Esc changes nothing, an empty one only a tab',
    function(t)
      t.shims.new_scene({})
      t.eq(t.press(RENAME_TAB), {})
      t.eq(t.press(RENAME_TAB, 'notes'), { 'tab:set_title("notes")' })
      t.eq(t.press(RENAME_TAB, ''), { 'tab:set_title("")' })
      t.eq(t.press(RENAME_WORKSPACE), {})
      t.eq(t.press(RENAME_WORKSPACE, 'coding'), { 'mux.rename_workspace("default", "coding")' })
      t.eq(t.press(RENAME_WORKSPACE, ''), {})
    end,
  },
  {
    "CTRL+Tab: tmux's windows only when there is one tab",
    function(t)
      local tmux = { name = 'tmux: client' }
      t.shims.new_scene({ process = tmux })
      t.eq(t.press('CTRL+Tab'), { 'run(["tmux", "next-window"])' })
      t.shims.new_scene({ process = tmux, tabs = 2 })
      t.eq(t.press('CTRL|SHIFT+Tab'), { 'window:perform_action({ActivateTabRelative=-1})' })
    end,
  },
}
