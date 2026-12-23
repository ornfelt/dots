local DIR = '/repo'

--- git.lua's segments() as text, git answering outputs[dir]; asked lists the dirs git was run in.
local function setup(t, outputs)
  local asked = {}
  t.load('core.process').git = function(dir)
    asked[#asked + 1] = dir
    local output = outputs[dir]
    return type(output) == 'function' and output() or output
  end
  local git = t.load('status.git')
  local scene = t.shims.new_scene({ panes = 2 })
  return function(dir, pane)
    return t.look(git.segments({ window = scene.window, pane = pane or scene.pane, dir = dir }))
  end,
    asked,
    scene
end

return {
  {
    'the branch and the color of its state',
    function(t)
      local cases = {
        ['## main'] = '<#98971a>main',
        ['## main...origin/main'] = '<#98971a>main',
        ['## main...origin/main [gone]'] = '<#98971a>main',
        ['## main...origin/main [ahead 1]'] = '<#458588>main',
        ['## main...origin/main [behind 2]'] = '<#cc241d>main',
        ['## main...origin/main [ahead 1, behind 2]'] = '<#b16286>main',
        ['## main...origin/main [behind 2]\n M file\n?? new'] = '<#fabd2f>main',
        ['## v1.2/fix-behind...origin/ahead'] = '<#98971a>v1.2/fix-behind',
        ['## No commits yet on main'] = '<#98971a>main',
        ['## No commits yet on main...origin/main [gone]\n?? new'] = '<#fabd2f>main',
        ['## HEAD (no branch)'] = '<#98971a>HEAD',
      }
      for output, look in pairs(cases) do
        t.reset()
        t.eq(setup(t, { [DIR] = output })(DIR), look, output)
      end
    end,
  },
  {
    "outside a repo it is this PC's name, without a dir nothing; on Windows a space follows",
    function(t)
      local segments, asked = setup(t, {})
      t.eq(segments(DIR), 'host')
      t.eq(segments(nil), '')
      t.eq(segments(''), 'host')
      t.eq(asked, { DIR })
      t.on('windows')
      segments = setup(t, { [DIR] = '## main' })
      t.eq(segments(DIR), '<#98971a>main ')
      t.eq(segments('/x'), 'host ')
    end,
  },
  {
    'an answer is used for 5 seconds, unless another pane became the active one',
    function(t)
      local segments, asked, scene = setup(t, { [DIR] = '## main' })
      local other_pane = scene.window:active_tab():panes()[2]
      segments(DIR)
      t.shims.now = t.shims.now + 4
      segments(DIR)
      t.eq(#asked, 1)
      segments(DIR, other_pane)
      t.eq(#asked, 2, 'another pane')
      segments(DIR, other_pane)
      t.eq(#asked, 2, 'the same again')
      t.shims.now = t.shims.now + 5
      segments(DIR, other_pane)
      t.eq(#asked, 3, 'too old')
    end,
  },
  {
    'one git at a time: the ticks while it works show the last answer',
    function(t)
      local segments, meanwhile
      local outputs = { [DIR] = '## main' }
      local asked
      segments, asked = setup(t, outputs)
      segments(DIR)
      t.shims.now = t.shims.now + 60
      outputs[DIR] = function()
        meanwhile = segments(DIR)
        return '## other'
      end
      t.eq(segments(DIR), '<#98971a>other')
      t.eq(meanwhile, '<#98971a>main')
      t.eq(#asked, 2)
    end,
  },
}
