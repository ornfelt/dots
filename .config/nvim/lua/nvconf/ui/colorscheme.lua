-- The colorscheme: gruvbox (gruvbox-community), dark. A missing gruvbox leaves nvim's default
-- scheme and a warning instead of stopping the config (B4).
local M = {}

local NAME = 'gruvbox'

---@param name? string the scheme (default gruvbox)
function M.setup(name)
  name = name or NAME
  local ok, err = pcall(vim.cmd.colorscheme, name)
  if not ok then
    require('nvconf.core.log').warn(('colorscheme %s not loaded: %s'):format(name, tostring(err)))
  end
end

return M
