-- treewalker.nvim: moves and swaps by syntax node. Loaded by its first :Treewalker (the maps run
-- that command), with its default options (highlight the node for 250 ms).
local F = require('nvconf.core.flags')

local M = {}

-- direction, the map's key: <leader>tw{h,j,k,l} move (normal and visual, not select mode: R20),
-- <leader>tw{H,J,K,L} swap
local MOVES = { { 'Up', 'k' }, { 'Down', 'j' }, { 'Left', 'h' }, { 'Right', 'l' } }
local PREFIX = '<leader>tw'

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  for _, m in ipairs(MOVES) do
    local dir, key = m[1], m[2]
    plugin.map(PREFIX .. key, '<cmd>Treewalker ' .. dir .. '<cr>', { mode = F.mode.NX, desc = 'Treewalker: move ' .. dir:lower() })
  end
  for _, m in ipairs(MOVES) do
    local dir, key = m[1], m[2]
    plugin.map(PREFIX .. key:upper(), '<cmd>Treewalker Swap' .. dir .. '<cr>', { desc = 'Treewalker: swap ' .. dir:lower() })
  end
end

return M
