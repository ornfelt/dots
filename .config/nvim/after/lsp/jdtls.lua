-- jdtls (Java): nvim-lspconfig's lsp/jdtls.lua supplies the command, the workspace under
-- stdpath('cache') and the root markers; its Java and the exit differ here.
--
-- jdtls needs Java 25 or newer. A JDK unpacked in ~/Downloads/lsp (jdk-25...) runs it when there is
-- one, so the PC's own JAVA_HOME can stay on the version its projects build with.
--
-- nvim quits right after sending "shutdown", so jdtls never got the "exit" that ends it and kept
-- running after nvim (N22). Waiting for it lets it end cleanly (about a second); one still busy
-- after the wait is stopped.
local EXIT_WAIT_MS = 3000

local jdk = require('nvconf.lsp.servers').find_jdk()

---@type vim.lsp.Config
return {
  exit_timeout = EXIT_WAIT_MS,
  cmd_env = jdk and { JAVA_HOME = jdk } or nil,
}
