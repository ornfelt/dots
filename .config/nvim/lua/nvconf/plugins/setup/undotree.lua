-- undotree (jiaoshijie/undotree): the undo history as a tree. Loaded on the first <leader>u.
local M = {}

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map('<leader>u', function()
    require('undotree').toggle()
  end, { silent = false, desc = 'Undotree: toggle' })
end

function M.setup()
  require('undotree').setup()
end

return M
