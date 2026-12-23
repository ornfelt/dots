-- :NvimInfo (nvconf.features.nvim_info): which nvim an exe is, and what the command prints.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local info = require('nvconf.features.nvim_info')
local paths = require('nvconf.core.paths')

t.describe('nvim info', function()
  t.it('tells the fork, rim and an installed nvim apart by the dir of the exe', function()
    local root = paths.code_root()
    t.eq(info.FORK, info.variant(root .. '/dev/c/neovim/build/bin/nvim'))
    t.eq(info.RIM, info.variant(root .. '/dev/rs/rim/target/dist/release/bin/nvim'))
    t.eq(info.INSTALLED, info.variant('/usr/local/bin/nvim'))
    t.eq(info.INSTALLED, info.variant(root .. '/dev/c/neovim_other/bin/nvim'))
  end)
  t.it('finds the fork where the Windows script installs it', function()
    t.with_env({ LOCALAPPDATA = 'C:\\Users\\me\\AppData\\Local' }, function()
      t.eq(info.FORK, info.variant('C:\\Users\\me\\AppData\\Local\\nvim-fork\\bin\\nvim.exe'))
      t.eq(info.INSTALLED, info.variant('C:\\Program Files\\Neovim\\bin\\nvim.exe'))
    end)
  end)
  t.it(':NvimInfo prints the variant, version, exe and runtime of this nvim', function()
    local out = vim.api.nvim_exec2('NvimInfo', { output = true }).output
    local want = ('Running: %s\nVersion: %s\nExe:     %s\nRuntime: %s'):format(
      info.variant(vim.v.progpath),
      info.version(),
      vim.v.progpath,
      vim.env.VIMRUNTIME
    )
    t.eq(want, out)
    t.truthy(info.version():find('^NVIM v%d+%.%d+%.%d+'), info.version())
  end)
end)
