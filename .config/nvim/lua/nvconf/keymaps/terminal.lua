-- :terminal keys: a terminal in a new split, and in terminal mode Alt+h/j/k/l to the next window,
-- Alt+q to close it, Esc back to normal mode.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local platform = require('nvconf.core.platform')

local M = {}

-- the shell a new terminal runs: Windows PowerShell there, else 'shell'
local WINDOWS_SHELL = 'powershell'
local LEAVE = [[<C-\><C-n>]]
local DIRECTION_NAMES = { h = 'left', j = 'down', k = 'up', l = 'right' }
local DIRECTIONS = { 'h', 'j', 'k', 'l' }

---Opens a terminal in a new split (split: 'vsplit' or 'split').
---@param split string
function M.open(split)
  vim.cmd(split)
  vim.cmd.terminal(platform.is_windows and WINDOWS_SHELL or nil)
end

function M.setup()
  keymap.map('<M-Enter>', function()
    M.open('vsplit')
  end, { desc = 'A terminal in a vertical split' })
  keymap.map('<M-<>', function()
    M.open('split')
  end, { desc = 'A terminal in a horizontal split' })

  for _, d in ipairs(DIRECTIONS) do
    keymap.map('<M-' .. d .. '>', LEAVE .. '<C-w>' .. d, { mode = F.mode.T, desc = 'Leave the terminal for the window ' .. DIRECTION_NAMES[d] })
  end
  keymap.map('<M-q>', LEAVE .. '<Cmd>quit<CR>', { mode = F.mode.T, desc = 'Close the terminal window' })
  -- the program in the terminal never gets Esc (B134, R27): kept until that is answered
  keymap.map('<Esc>', LEAVE, { mode = F.mode.T, desc = 'Leave terminal mode (normal mode in the terminal)' })
end

return M
