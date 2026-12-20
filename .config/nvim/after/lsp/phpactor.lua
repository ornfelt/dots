-- phpactor: the program nvconf.lsp.servers found (on Windows inside WSL's arch distribution when
-- wsl is there); nvim-lspconfig's lsp/phpactor.lua supplies the rest (a composer.json or .git
-- root is required).
local found = require('nvconf.lsp').found('phpactor') or { 'phpactor' }

---@type vim.lsp.Config
return {
  cmd = vim.list_extend(vim.list_slice(found), { 'language-server' }),
}
