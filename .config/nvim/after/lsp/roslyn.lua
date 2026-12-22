-- roslyn (C#, VB): the program nvconf.lsp.servers found (the roslyn-language-server dotnet tool,
-- else the language server's nupkg in Downloads run by dotnet, or $ROSLYN_LS_DLL), logging at
-- Trace level into stdpath('cache')/roslyn_logs. roslyn.nvim's lsp/roslyn.lua supplies the rest:
-- its root_dir picks the solution (*.sln / *.slnx) or project (*.csproj) the file belongs to (B47:
-- the old root markers matched only files named exactly ".sln"), its commands and handlers.
-- nvconf.lsp keeps files under a skeleton_stubs dir without a client.
local LOG_LEVEL = 'Trace'
local LOG_DIR = 'roslyn_logs'

local found = require('nvconf.lsp').found('roslyn')
if not found then
  return {}
end
local log_dir = vim.fs.joinpath(vim.fn.stdpath('cache'), LOG_DIR)

---@type vim.lsp.Config
return {
  cmd = vim.list_extend(vim.list_slice(found), {
    '--stdio',
    '--logLevel',
    LOG_LEVEL,
    '--extensionLogDirectory',
    log_dir,
  }),
  filetypes = { 'cs', 'vb' },
  before_init = function()
    vim.fn.mkdir(log_dir, 'p')
  end,
  -- quit while a project loads, roslyn ended but its BuildHost process kept running for good (N73):
  -- on Windows stop them all at once (nvconf.lsp ends the whole process tree there)
  exit_timeout = require('nvconf.core.platform').is_windows or nil,
}
