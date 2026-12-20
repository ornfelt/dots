-- The colorscheme: gruvbox (gruvbox-community), dark. A missing gruvbox leaves nvim's default
-- scheme and a warning instead of stopping the config (B4).
local M = {}

local NAME = 'gruvbox'

function M.setup()
  local ok, err = pcall(vim.cmd.colorscheme, NAME)
  if not ok then
    require('nvconf.core.log').warn(('colorscheme %s not loaded: %s'):format(NAME, tostring(err)))
  end
end

return M
