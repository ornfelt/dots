-- pyright: basic type checking over the whole workspace (not only the open files), auto-import
-- items in completion. nvim-lspconfig's lsp/pyright.lua finds the root (pyproject.toml,
-- setup.py, requirements.txt, ..., .git).
---@type vim.lsp.Config
return {
  settings = {
    python = {
      analysis = {
        typeCheckingMode = 'basic', -- or 'off' / 'standard' / 'strict'
        autoImportCompletions = true,
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        diagnosticMode = 'workspace',
      },
    },
  },
}
