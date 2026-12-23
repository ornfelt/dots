local NEW_DIR_FILE = '/new_wez_dir.txt'
local ASK_NVIM = {
  'window:perform_action({SendKey={key="w", mods="CTRL"}})',
  'window:perform_action({SendKey={key="d"}})',
}

--- The split key with a home dir of its own; nvim(path) runs while it waits.
local function split(t, nvim)
  local home = os.tmpname()
  os.remove(home)
  -- Lua has no mkdir: the home dir is /tmp, the file's name its own
  local dir, name = home:match('^(.*)/([^/]+)$')
  t.on('linux', { HOME = dir })
  t.load('core.paths').in_home = function(file)
    return dir .. '/' .. name .. file
  end
  local path = dir .. '/' .. name .. NEW_DIR_FILE:sub(2)
  t.load('core.files').write(path, '/old dir\n')
  local waits = 0
  t.shims.on_sleep = function()
    waits = waits + 1
    nvim(path, waits)
  end
  t.shims.new_scene({ tabs = 2 })
  local calls = t.press('LEADER+d')
  os.remove(path)
  return calls, waits
end

return {
  {
    'the split key takes the dir nvim saves, also when that takes a while',
    function(t)
      local files = t.load('core.files')
      local calls, waits = split(t, function(path, count)
        if count == 3 then
          files.write(path, '/new') -- half written
        elseif count == 4 then
          files.write(path, '/new dir\n')
        end
      end)
      t.eq(waits, 4)
      t.eq({ calls[1], calls[2] }, ASK_NVIM)
      t.eq(
        calls[#calls],
        'window:perform_action({SplitPane={command={cwd="/new dir"}, direction="Right", size={Percent=50}}})'
      )
    end,
  },
  {
    'without an answer it says so, and never opens the dir of last time',
    function(t)
      local calls = split(t, function() end)
      t.contains(calls[#calls], '✗ nvim saved no dir to ')
      t.eq(table.concat(calls):find('old dir', 1, true), nil)
    end,
  },
  {
    'a zoomed pane has no neighbours: the key is for nvim',
    function(t)
      t.shims.new_scene({ panes = 2 })
      t.eq(t.press('ALT+h'), { 'window:perform_action({ActivatePaneDirection="Right"})' })
      t.eq(t.press('ALT+y'), { 'window:perform_action({AdjustPaneSize=["Left", 1]})' })
      t.shims.new_scene({ panes = 2, zoomed = true })
      t.eq(t.press('ALT+l'), { ASK_NVIM[1], 'window:perform_action({SendKey={key="l"}})' })
      t.eq(t.press('ALT+y'), { 'window:perform_action({SendKey={key="y", mods="ALT|CTRL"}})' })
    end,
  },
}
