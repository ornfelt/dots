-- Terminal multiplexer keys: a wezterm pane split off at the dir of the path under the cursor,
-- that dir saved for the user's new-wezterm-tab script, and tmux-sessionizer in a new tmux window.
-- The programs run with list-form arguments (core.platform), so nothing reaches nvim's screen.
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

-- https://wezfurlong.org/wezterm/cli/cli/split-pane.html
local WEZTERM_SPLIT = { 'wezterm', 'cli', 'split-pane', '--right', '--percent', '50', '--cwd' }
local TMUX_SESSIONIZER = { 'tmux', 'neww', 'tmux-sessionizer' }
-- read by the user's wezterm scripts: the dir a new wezterm tab starts in
local NEW_DIR_FILE = '{home_dir}/new_wez_dir.txt'
local MSG_SAVED = 'Resolved path saved to: %s'

---@param cmd string[]
local function run(cmd)
  platform.run_async(cmd, nil, function(res)
    if not res.ok then
      require('nvconf.core.log').error(('%s: %s'):format(table.concat(cmd, ' '), vim.trim(res.stderr)))
    end
  end)
end

---The dir of the path under the cursor (nvconf.features.paths.dir_of), or nil after a message.
---@return string?
local function cursor_dir()
  local dir, err = require('nvconf.features.paths').dir_of(vim.fn.expand('<cWORD>'))
  if not dir then
    require('nvconf.core.log').error(err --[[@as string]])
  end
  return dir
end

---<leader>dw: a wezterm pane to the right, started in the dir of the path under the cursor
---(B91: os.execute printed wezterm's output over nvim's screen).
function M.split_wezterm()
  local dir = cursor_dir()
  if dir then
    local cmd = vim.list_extend(vim.list_slice(WEZTERM_SPLIT), { dir })
    require('nvconf.core.log').debug('wezterm: ' .. table.concat(cmd, ' '))
    run(cmd)
  end
end

---<C-w>d: the dir of the path under the cursor into ~/new_wez_dir.txt.
function M.save_dir()
  local dir = cursor_dir()
  if not dir then
    return
  end
  local file = paths.resolve(NEW_DIR_FILE, { braces = true }) --[[@as string]]
  local ok, err = paths.write_lines(file, { dir })
  if not ok then
    require('nvconf.core.log').error(('cannot write %s: %s'):format(file, tostring(err)))
    return
  end
  require('nvconf.core.log').info(MSG_SAVED:format(file))
end

function M.setup()
  keymap.map('<leader>dw', M.split_wezterm, { desc = 'A wezterm pane to the right, in the dir of the path under the cursor' })
  keymap.map('<C-w>d', M.save_dir, { overrides = true, desc = 'Save the dir of the path under the cursor to ~/new_wez_dir.txt' })
  -- the start of the treesj keys <leader>tsm / tsj / tss (B37): kept until R25 is answered
  keymap.map('<leader>ts', function()
    run(TMUX_SESSIONIZER)
  end, { prefix = true, desc = 'tmux-sessionizer in a new tmux window' })
end

return M
