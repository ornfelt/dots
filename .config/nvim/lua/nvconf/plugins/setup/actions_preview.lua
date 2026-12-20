-- actions-preview.nvim: the LSP code actions with a preview of each one's change. Loaded on the
-- first <leader>ca.
local F = require('nvconf.core.flags')

local M = {}

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map('<leader>ca', function()
    require('actions-preview').code_actions()
  end, { mode = F.mode.NX, desc = 'LSP code actions with a preview of the change (the selection: its range)' })
end

return M
