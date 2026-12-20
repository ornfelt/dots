-- jdtls (Java): nvim-lspconfig's lsp/jdtls.lua supplies the command, the workspace under
-- stdpath('cache') and the root markers; only the exit differs here.
--
-- nvim quits right after sending "shutdown", so jdtls never got the "exit" that ends it and kept
-- running after nvim (N22). Waiting for it lets it end cleanly (about a second); one still busy
-- after the wait is stopped.
local EXIT_WAIT_MS = 3000

---@type vim.lsp.Config
return {
  exit_timeout = EXIT_WAIT_MS,
}
