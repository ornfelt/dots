--- The agent found for a process, its parents being these: { [pid] = info }
local function found(t, process, parents)
  for pid, info in pairs(parents or {}) do
    t.shims.parents[pid] = info
  end
  local agent = t.load('agents').in_pane(t.shims.new_scene({ process = process }).pane)
  return agent and agent.name
end

return {
  {
    'found as the process, below it and above it',
    function(t)
      t.eq(found(t, { name = 'claude' }), 'claude')
      t.eq(found(t, { name = 'Copilot.exe' }), 'copilot')
      t.eq(
        found(t, { name = 'ccs.sh', children = { { name = 'node', children = { { name = 'claude' } } } } }),
        'claude'
      )
      t.eq(
        found(t, { name = 'pyright', ppid = 51 }, {
          [51] = { name = 'node.exe', ppid = 52 },
          [52] = { name = 'claude.exe', ppid = 1 },
        }),
        'claude'
      )
      t.eq(found(t, { name = 'zsh' }), nil)
    end,
  },
  {
    'the terminal is where the search ends, and a loop ends too',
    function(t)
      t.eq(
        found(t, { name = 'zsh', ppid = 61 }, {
          [61] = { name = 'wecterm-gui.exe', ppid = 62 },
          [62] = { name = 'claude', ppid = 1 },
        }),
        nil
      )
      t.eq(found(t, { name = 'zsh', ppid = 71 }, { [71] = { name = 'sh', ppid = 71 } }), nil)
    end,
  },
  {
    'copilot outside its full screen: wezterm scrolls',
    function(t)
      t.shims.new_scene({ process = { name = 'copilot' } })
      t.eq(t.press('ALT|SHIFT+k'), { 'window:perform_action({ScrollByLine=-1})' })
    end,
  },
}
