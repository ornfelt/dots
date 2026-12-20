-- Loads the config in order: the load log, the settings, the shared core's commands, the plugins
-- (installed and on the runtimepath), the options and the colorscheme, the plugin setups, the
-- tabline and statusline, completion and the language servers, then the areas. Areas not
-- revamped yet are the old modules, required as before; each moves here as it is rewritten (the
-- ledger's queue in my_notes' scripts/vim/nvim_mds/STATUS.md).
local M = {}

-- the old modules still loaded as they are, in the old order
local LEGACY = { 'keybindings', 'autocmds' }

---@param name string
local function require_logged(name)
  local ok, err = xpcall(require, debug.traceback, name)
  if not ok then
    require('nvconf.core.log').error(('loading %s failed: %s'):format(name, err))
  end
end

function M.setup()
  local log = require('nvconf.core.log')
  log.start({ vim.env.MYVIMRC or '', debug.getinfo(1, 'S').source })
  require('nvconf.settings').setup()
  log.setup_autocmds()
  require('nvconf.core.registry').setup()

  local plugins = require('nvconf.plugins.manager')
  plugins.setup()
  require('nvconf.options').setup()
  require('nvconf.ui.colorscheme').setup()
  -- after the colorscheme, so the highlights a plugin defines stay
  plugins.run_setups()
  require('nvconf.ui.tabline').setup()
  require('nvconf.ui.statusline').setup()
  require('nvconf.completion').setup()
  require('nvconf.lsp').setup()

  for _, name in ipairs(LEGACY) do
    require_logged(name)
  end
end

return M
