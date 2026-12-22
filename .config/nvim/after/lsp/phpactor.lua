-- phpactor: the program nvconf.lsp.servers found (on Windows inside WSL's arch distribution when
-- wsl is there); nvim-lspconfig's lsp/phpactor.lua supplies the rest (a composer.json or .git
-- root is required). On Linux it gets a temp dir of its own, see start().
local platform = require('nvconf.core.platform')

local found = require('nvconf.lsp').found('phpactor') or { 'phpactor' }
local cmd = vim.list_extend(vim.list_slice(found), { 'language-server' })
local TMP_DIR = 'phpactor_tmp'
local SIGNAL_NONE = 0

---This nvim's temp dir for phpactor, stdpath('cache')/phpactor_tmp/<pid>, after deleting those of
---nvims that are gone.
---@return string
local function own_tmp_dir()
  local base = vim.fs.joinpath(vim.fn.stdpath('cache'), TMP_DIR)
  for name in vim.fs.dir(base) do
    local pid = tonumber(name)
    if pid and vim.uv.kill(pid, SIGNAL_NONE) ~= 0 then
      vim.fs.rm(vim.fs.joinpath(base, name), { recursive = true, force = true })
    end
  end
  local dir = vim.fs.joinpath(base, tostring(vim.uv.os_getpid()))
  vim.fn.mkdir(dir, 'p')
  return dir
end

---Starts the server. PHP unpacks the phar into temp files (~30 MB a session, one per process
---phpactor starts) and leaves most of them behind, also when it exits normally: in /tmp, often
---memory, they would stay until the next boot (N59).
---@param dispatchers vim.lsp.rpc.Dispatchers
---@param config vim.lsp.ClientConfig
---@return vim.lsp.rpc.PublicClient
local function start(dispatchers, config)
  local env = vim.tbl_extend('force', config.cmd_env or {}, { TMPDIR = own_tmp_dir() })
  return vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.cmd_cwd, env = env, detached = config.detached })
end

---@type vim.lsp.Config
return { cmd = platform.is_windows and cmd or start }
