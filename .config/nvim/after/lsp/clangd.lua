-- clangd: indexes the whole project in the background, formats in LLVM style where the project
-- has no .clang-format; the root is the nearest .clangd, compile_commands.json or .git.
-- nvim-lspconfig's lsp/clangd.lua supplies the rest (its switch-header command, ...).
---@type vim.lsp.Config
return {
  cmd = { 'clangd', '--background-index', '--fallback-style=llvm' },
  filetypes = { 'c', 'cpp', 'objc', 'objcpp', 'cuda' },
  root_markers = { '.clangd', 'compile_commands.json', '.git' },
}
