-- Loads the config in order: the load log, the settings, the shared core's commands, the plugins
-- (installed and on the runtimepath), the options and the colorscheme, the plugin setups, the
-- tabline and statusline, completion and the language servers, then the areas. Areas not
-- revamped yet are the old modules, required as before; each moves here as it is rewritten (the
-- ledger's queue in my_notes' scripts/vim/nvim_mds/STATUS.md).
local M = {}

-- the revamped areas: each module's setup() sets its maps, commands and autocmds
local FEATURES = {
  'nvconf.features.files',
  'nvconf.features.file_list',
  'nvconf.features.git_files',
  'nvconf.features.make',
  'nvconf.features.go_tests',
  'nvconf.grep',
  'nvconf.keymaps.qf',
  'nvconf.keymaps.replace',
  'nvconf.features.commandpicker',
  'nvconf.features.showbinds',
  'nvconf.features.restore_tab',
  'nvconf.features.remote_ui',
  'nvconf.treesitter',
  'nvconf.features.ts_async',
  'nvconf.features.preproc_match',
  'nvconf.keymaps.editing',
  'nvconf.keymaps.search',
  'nvconf.keymaps.windows',
  'nvconf.keymaps.terminal',
  'nvconf.keymaps.nav',
  'nvconf.features.paths',
  'nvconf.features.mux',
  'nvconf.features.filetree',
  'nvconf.features.git_tab',
  'nvconf.features.diff',
  'nvconf.features.session',
  'nvconf.features.formatting',
  'nvconf.features.case',
  'nvconf.features.utility',
  'nvconf.features.file_info',
  'nvconf.ai',
  'nvconf.features.compile',
  'nvconf.features.py_exec',
  'nvconf.autocmds',
  'nvconf.features.latex',
  'nvconf.features.hellow',
  'nvconf.features.snippets',
  'nvconf.features.sql',
}
-- the old modules still loaded, each with its setup()
local LEGACY = {
  'autocmds.md_sync',
}

---Requires a module (and runs its setup() with setup); a failure is logged and the rest load.
---@param name string
---@param setup? boolean
local function require_logged(name, setup)
  local ok, err = xpcall(function()
    local mod = require(name)
    if setup then
      mod.setup()
    end
  end, debug.traceback)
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

  for _, name in ipairs(FEATURES) do
    require_logged(name, true)
  end
  for _, name in ipairs(LEGACY) do
    require_logged(name, true)
  end
end

return M
