-- Loads the config in order: the load log, the settings, the shared core's commands, then the
-- areas. Areas not revamped yet are the old modules, required as before; each moves here as it
-- is rewritten (the ledger's queue in my_notes' scripts/vim/nvim_mds/STATUS.md).
local M = {}

-- the old modules still loaded as they are, in the old order; the custom statusline only when
-- its setting is on
local LEGACY = {
  { 'pack_plugins' },
  { 'options' },
  { 'custom_statusline', setting = 'UseCustomStatusline' },
  { 'lsp' },
  { 'keybindings' },
  { 'autocmds' },
}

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
  local settings = require('nvconf.settings')
  settings.setup()
  log.setup_autocmds()
  require('nvconf.core.registry').setup()
  for _, mod in ipairs(LEGACY) do
    if not mod.setting or settings.get(mod.setting) then
      require_logged(mod[1])
    end
  end
end

return M
