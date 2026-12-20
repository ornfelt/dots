-- PowerShellEditorServices (ps1): the release zip unpacked in ~/Downloads/PowerShellEditorServices
-- on both systems, started by Windows PowerShell 5.1 on Windows and PowerShell 7 (pwsh)
-- elsewhere (nvconf.lsp.servers finds both). Its log and session file go to stdpath('log');
-- nvim-lspconfig's lsp/powershell_es.lua supplies the rest (a PSScriptAnalyzerSettings.psd1 or
-- .git root).
-- A downloaded zip on Windows may need unblocking once:
--   Get-ChildItem "$env:USERPROFILE\Downloads\PowerShellEditorServices" -Recurse -File | Unblock-File
local HOST = "-HostName 'Neovim' -HostProfileId 'Neovim' -HostVersion '1.0.0'"
local LOG_LEVEL = 'Normal'
local LOG_FILE = 'powershell_es.log'
local SESSION_FILE = 'PowerShellEditorServices.json'

local found = require('nvconf.lsp').found('powershell_es')
if not found then
  return {}
end

local log_dir = vim.fn.stdpath('log')
local command = ("& '%s' %s -LogLevel '%s' -LogPath '%s' -SessionDetailsPath '%s' -BundledModulesPath '%s' -Stdio"):format(
  found.script,
  HOST,
  LOG_LEVEL,
  vim.fs.joinpath(log_dir, LOG_FILE),
  vim.fs.joinpath(log_dir, SESSION_FILE),
  found.bundle
)

---@type vim.lsp.Config
return {
  cmd = { found.shell, '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', command },
  -- the server ignores the shutdown nvim sends on exit and kept running after it (N22): stop it
  -- at once instead (it keeps no state to save)
  exit_timeout = true,
}
