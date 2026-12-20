-- gitgraph.nvim: the commit graph of every branch in a new tab. Loaded on the first <leader>gl.
local M = {}

-- the graph's options: every branch, the newest commits first
local DRAW_OPTIONS = { all = true, max_count = 5000 }

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map('<leader>gl', function()
    vim.cmd.tabnew()
    require('gitgraph').draw({}, DRAW_OPTIONS)
  end, { desc = 'GitGraph: the commit graph of every branch in a new tab' })
end

return M
