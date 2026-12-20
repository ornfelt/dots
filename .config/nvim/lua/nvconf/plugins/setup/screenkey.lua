-- screenkey.nvim (optional): shows the keys typed in a small window at the bottom right, for
-- recordings. Not installed until the first :Screenkey or <leader>tk, which installs and loads
-- it (vim.pack asks first), then toggles it.
local M = {}

local WIDTH, HEIGHT = 30, 1

-- screenkey works out its row / col once, when its config module first loads, while the UI may
-- still be 80x24: pin the window to the real bottom right each time
local function pin_to_bottom_right()
  local win_opts = require('screenkey.config').options.win_opts
  win_opts.row = vim.o.lines - vim.o.cmdheight - 1
  win_opts.col = vim.o.columns - 1
end

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map('<leader>tk', function()
    pin_to_bottom_right()
    vim.cmd('Screenkey toggle')
  end, { silent = false, desc = 'Screenkey: Toggle' })
end

function M.setup()
  require('screenkey').setup({ win_opts = { width = WIDTH, height = HEIGHT } })
end

return M
