-- ruff beside ty: lint warnings and their fixes (<leader>la), formatting (<leader>=). Its hover, which
-- only explains `# noqa` codes, is off: the hover window is ty's. nvim-lspconfig's lsp/ruff.lua finds
-- the root (pyproject.toml, ruff.toml, .ruff.toml, .git); the rules come from those files.
---@type vim.lsp.Config
return {
  on_attach = function(client)
    client.server_capabilities.hoverProvider = false
  end,
}
