-- sqls: the database connections from the sqls config file (nvconf.lsp.sqls); the SQL feature
-- switches between them by index. The root is the nearest .git (nvim-lspconfig's is config.yml).
---@type vim.lsp.Config
return {
  root_markers = { '.git' },
  settings = {
    sqls = {
      connections = require('nvconf.lsp.sqls').connections(),
    },
  },
}
