-- Names and numbers shared by several modules. A value used by one module only lives at the top
-- of that module instead.
local M = {}

M.NAMESPACE = 'nvconf'

-- Environment variables the config reads besides the user's path roots. The tests point the
-- three files at scratch so a run never touches the user's state.
M.ENV = {
  SETTINGS_STORE = 'NVIM_CONFIG_STORE', -- the settings file (default stdpath('data')/SETTINGS_FILE)
  KEYMAP_EXPORT = 'NVIM_KEYMAP_EXPORT', -- the keymap export (default stdpath('state')/KEYMAP_EXPORT_FILE)
  LOAD_LOG = 'NVIM_LOAD_LOG', -- the load log (default stdpath('cache')/LOAD_LOG_FILE)
  -- '0' turns off the parser check after startup (nvconf.plugins.setup.treesitter): the tests share
  -- the real parser dir
  TS_CHECK = 'NVIM_TS_CHECK',
}

M.SETTINGS_FILE = 'nvim_config.txt'
-- seeds the settings file on a PC that has none yet, relative to $my_notes_path
M.SETTINGS_SEED = 'scripts/files/nvim_config.txt'
M.KEYMAP_EXPORT_FILE = 'nvim_keybinds.txt'
-- the name the old dbg_log used: nvim_lua_usage_report.py reads it
M.LOAD_LOG_FILE = 'lua_file_usage.log'

-- How long after VimEnter the deferred startup work (load log, keymap export) runs.
M.AFTER_STARTUP_MS = 1500

M.LOG_LEVELS = vim.log.levels

-- git with paths printed as they are: core.quotePath quotes names with non-ASCII bytes
-- ("\303\266.txt") in ls-files / status / log output (B77, N17)
M.GIT = { 'git', '-c', 'core.quotePath=false' }

return M
