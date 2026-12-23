-- Claude Code.
local map = require('wezconf.core.map')

---@type wezconf.Agent
local M = {
  name = 'claude',
  title = 'Claude Code',
  label = 'claude code',
  processes = { 'claude', 'claude.exe' },
}

local LINES_PER_PRESS = 3

--- ~/.claude/keybindings.json binds ALT+SHIFT+j / k to scrolling, one line a press.
function M.scroll(window, pane, direction)
  for _ = 1, LINES_PER_PRESS do
    map.send(window, pane, direction > 0 and 'J' or 'K', map.mods.ALT_SHIFT)
  end
end

return M
