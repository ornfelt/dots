-- GitHub Copilot CLI.
local wezterm = require('wezterm')

---@type wezconf.Agent
local M = {
  name = 'copilot',
  title = 'GitHub Copilot',
  label = 'copilot',
  processes = { 'copilot', 'copilot.exe' },
}

-- An SGR mouse report: button, column, row (from 1)
local WHEEL_REPORT = '\x1b[<%d;%d;%dM'
local WHEEL_UP, WHEEL_DOWN = 64, 65

--- Its keys can't be configured, but its full screen timeline follows the mouse wheel: one turn is
--- about 3 lines. Outside the full screen (copilot -p prints to the terminal) wezterm scrolls.
function M.scroll(window, pane, direction)
  if not pane:is_alt_screen_active() then
    window:perform_action(wezterm.action.ScrollByLine(direction), pane)
    return
  end
  -- Somewhere over the timeline: the middle column, a third down
  local size = pane:get_dimensions()
  local column, row = math.max(1, size.cols // 2), math.max(1, size.viewport_rows // 3)
  pane:send_text(WHEEL_REPORT:format(direction > 0 and WHEEL_DOWN or WHEEL_UP, column, row))
end

return M
