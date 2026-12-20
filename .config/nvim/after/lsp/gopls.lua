-- gopls: extra analyses, inlay hints, staticcheck, gofumpt formatting and semantic tokens. Build
-- tags come from GOFLAGS (the environment or `go env -w GOFLAGS=-tags=...`), which gopls's own go
-- calls read (I21: no `go env` run at every start). nvim-lspconfig's lsp/gopls.lua finds the root
-- (go.work, go.mod, .git).
---@type vim.lsp.Config
return {
  filetypes = { 'go', 'gomod', 'gosum' },
  settings = {
    gopls = {
      analyses = {
        unusedparams = true,
        inferTypeArgs = true,
      },
      hints = {
        assignVariableTypes = true,
        compositeLiteralFields = true,
        compositeLiteralTypes = true,
        constantValues = true,
        functionTypeParameters = true,
        parameterNames = true,
        rangeVariableTypes = true,
      },
      staticcheck = true,
      gofumpt = true,
      semanticTokens = true,
    },
  },
}
