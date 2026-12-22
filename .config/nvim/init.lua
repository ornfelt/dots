-- Entry point: nvim 0.12+ (vim.pack), the module cache, the leaders, then the config.
-- Everything else lives under lua/nvconf/ (README in my_notes' scripts/vim/nvim_mds).
if vim.pack == nil then
  vim.api.nvim_echo({ { 'This config needs nvim 0.12 or newer (vim.pack); this is ' .. tostring(vim.version()), 'ErrorMsg' } }, true, {})
  return
end

require('nvconf.core.module_cache').enable()

-- before any map or plugin: <leader> and <localleader> are both space
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

require('nvconf').setup()
