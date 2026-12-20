-- yaml-language-server: Kubernetes schema for *.k8s.yaml files, validation, formatting,
-- completion and hover. nvim-lspconfig's lsp/yamlls.lua supplies the command (a project's own
-- node_modules server first); the filetypes are only yaml, as nvim never sets lspconfig's
-- compound ones (yaml.docker-compose, yaml.gitlab, yaml.helm-values: :checkhealth vim.lsp warned).
local K8S_SCHEMA = 'https://raw.githubusercontent.com/instrumenta/kubernetes-json-schema/master/v1.18.0-standalone-strict/all.json'

---@type vim.lsp.Config
return {
  filetypes = { 'yaml' },
  settings = {
    yaml = {
      schemas = { [K8S_SCHEMA] = '/*.k8s.yaml' },
      validate = true,
      format = { enable = true },
      completion = true,
      hover = true,
    },
  },
}
