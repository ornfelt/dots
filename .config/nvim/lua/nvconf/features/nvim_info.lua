-- :NvimInfo says which nvim this is: my fork, rim (its Rust port) or an installed one, with the
-- version, the exe and the runtime dir. All three are called nvim and read this config, and rim
-- reports a normal Neovim version, so the exe's path is what tells them apart. For the server side
-- (remote UI, headless) there is :NvimServerInfo.
local command = require('nvconf.core.command')
local paths = require('nvconf.core.paths')

local M = {}

M.FORK = 'my fork (ornfelt/neovim)'
M.RIM = 'rim (the Rust port of my fork)'
M.INSTALLED = 'installed nvim'

---Which nvim an exe is, by the dir it is in.
---@param exe string
---@return string M.FORK, M.RIM or M.INSTALLED
function M.variant(exe)
  local builds = {
    { M.FORK, paths.join(paths.code_root(), 'dev/c/neovim') },
    { M.RIM, paths.join(paths.code_root(), 'dev/rs/rim') },
  }
  -- where run-custom-nvim.ps1 installs the fork
  local local_appdata = paths.env('LOCALAPPDATA')
  if local_appdata then
    table.insert(builds, { M.FORK, paths.join(local_appdata, 'nvim-fork') })
  end
  for _, build in ipairs(builds) do
    if paths.under(exe, build[2]) then
      return build[1]
    end
  end
  return M.INSTALLED
end

---The first line of :version: vim.version() leaves out the commit count of a dev build.
---@return string
function M.version()
  return vim.api.nvim_exec2('version', { output = true }).output:match('NVIM [^\n]+')
end

function M.setup()
  command.command('NvimInfo', function()
    print('Running: ' .. M.variant(vim.v.progpath))
    print('Version: ' .. M.version())
    print('Exe:     ' .. vim.v.progpath)
    print('Runtime: ' .. vim.env.VIMRUNTIME)
  end, { desc = 'Print which nvim this is (my fork, rim or an installed one), its version, exe and runtime dir' })
end

return M
