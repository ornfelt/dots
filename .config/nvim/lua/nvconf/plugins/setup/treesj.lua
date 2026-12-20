-- treesj: splits and joins blocks (arguments, tables, ...) by syntax node. Loaded on the first
-- press of one of its maps; its own default maps (<space>m/j/s) are off.
local M = {}

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map('<leader>tsm', function()
    require('treesj').toggle()
  end, { silent = false, desc = 'Treesj: Toggle split/join' })
  plugin.map('<leader>tsj', function()
    require('treesj').join()
  end, { silent = false, desc = 'Treesj: Join' })
  plugin.map('<leader>tss', function()
    require('treesj').split()
  end, { silent = false, desc = 'Treesj: Split' })
end

function M.setup()
  require('treesj').setup({ use_default_keymaps = false })
end

return M
