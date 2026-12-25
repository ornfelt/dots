-- Which nvim the servers run: my nvim fork ({code_root_dir}/dev/c/neovim) or the installed one. The
-- shells' vim functions (.zshrc, the PowerShell profile) pick theirs by the same variables and paths:
-- change them together.
local files = require('wezconf.core.files')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')

local M = {}

local NVIM = 'nvim'
local WINDOWS_FORK = 'nvim-fork/bin/nvim.exe' -- in %LOCALAPPDATA%, where run-custom-nvim.ps1 installs it
local LINUX_FORK = 'dev/c/neovim/build/bin/nvim' -- in the code root, what run-custom-nvim.sh builds
-- For the nvimswitch wrapper, the `nvim` on PATH there: it gives the fork its own runtime
local USE_FORK_BUILD = 'NVIM_VARIANT=fork'

---@return string? # where the fork is, if it is there
local function fork_exe()
  if platform.is_linux then
    return paths.join(paths.env('code_root_dir') or paths.home(), LINUX_FORK)
  end
  local dir = paths.env('LOCALAPPDATA')
  return dir and paths.join(dir, WINDOWS_FORK)
end

local uses_fork = nil ---@type boolean?

--- Whether it is the fork: asked for, and there.
---@return boolean
function M.uses_fork()
  if uses_fork == nil then
    local exe = settings.get('nvim_use_fork') and fork_exe()
    uses_fork = exe and files.exists(exe) or false
  end
  return uses_fork
end

--- How a command that runs it begins.
---@return string[]
function M.command()
  if not M.uses_fork() then
    return { NVIM }
  end
  return platform.is_linux and { 'env', USE_FORK_BUILD, NVIM } or { fork_exe() }
end

return M
