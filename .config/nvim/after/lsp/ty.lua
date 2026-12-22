-- ty (Astral's Python type checker) as the Python server: diagnostics for the whole workspace, not
-- only the open files, as the pyright config has them. nvim-lspconfig's lsp/ty.lua finds the root
-- (ty.toml, pyproject.toml, ..., .git). ruff beside it lints and formats.
---@type vim.lsp.Config
return {
  settings = {
    ty = { diagnosticMode = 'workspace' }, -- or 'openFilesOnly'
  },
}
