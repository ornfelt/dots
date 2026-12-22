-- nvim-treesitter (`main` branch): installs the parsers and queries nvconf.treesitter.PARSERS
-- names (asynchronously; the ones already there are skipped) and keeps them current: its build
-- step (`:TSUpdate`, in specs.lua) runs after vim.pack installs or updates the plugin, and after
-- startup check() reinstalls what an older plugin copy left behind (B36):
--   - a queries link that points to another copy of the plugin (the old lazy.nvim one, or the
--     other plugin manager's after a PluginManager switch) or nowhere;
--   - parsers older than the plugin's parser table (nvim-treesitter's own update(), which does
--     nothing when all are current);
-- and deletes the parsers a Windows update could not (N74).
-- The highlighting itself is nvim's (nvconf.treesitter). NVIM_TS_CHECK=0 turns the check off
-- (the tests do: they share the real parser dir).
local constants = require('nvconf.core.constants')

local M = {}

local CHECK_OFF = '0'
local QUERIES = 'queries'
local PARSERS = 'parser'
-- nvim-treesitter replaces a parser by renaming it to `<lang>.so<number>` and deleting that. On
-- Windows the delete fails while another nvim has the parser loaded, and the file it leaves
-- counts as a language named `<lang>.so<digit>`.
local REPLACED = '%.so%d'
local LINK = 'link'

---The installed languages whose queries link does not lead to this copy of the plugin.
---@return string[]
function M.stale_queries()
  local config = require('nvim-treesitter.config')
  local install = require('nvim-treesitter.install')
  local dir = config.get_install_dir(QUERIES)
  local stale = {}
  for name, type in vim.fs.dir(dir) do
    if type == LINK then
      local own = vim.uv.fs_realpath(install.get_package_path('runtime', QUERIES, name))
      local target = vim.uv.fs_realpath(vim.fs.joinpath(dir, name))
      if own and target ~= own then
        table.insert(stale, name)
      end
    end
  end
  table.sort(stale)
  return stale
end

---Deletes the replaced parsers no nvim has loaded any more; one still in use stays.
function M.remove_replaced()
  local dir = require('nvim-treesitter.config').get_install_dir(PARSERS)
  for name in vim.fs.dir(dir) do
    if name:find(REPLACED) then
      vim.uv.fs_unlink(vim.fs.joinpath(dir, name))
    end
  end
end

---The installed languages, without the replaced parsers still in use.
---@return string[]
function M.installed()
  return vim.tbl_filter(function(lang)
    return not lang:find(REPLACED)
  end, require('nvim-treesitter.config').get_installed())
end

---Deletes what earlier updates left, reinstalls the languages with stale queries, then updates
---the outdated parsers. The last two run asynchronously; nvim-treesitter reports each language it
---installs.
function M.check()
  local ts = require('nvim-treesitter')
  M.remove_replaced()
  local stale = M.stale_queries()
  if #stale > 0 then
    require('nvconf.core.log').info('treesitter: reinstalling ' .. #stale .. ' languages whose queries were another plugin copy\'s: ' .. table.concat(stale, ', '))
    ts.install(stale, { force = true }):await(function()
      ts.update(M.installed())
    end)
  else
    ts.update(M.installed())
  end
end

function M.setup()
  require('nvim-treesitter').install(require('nvconf.treesitter').PARSERS)
  if vim.env[constants.ENV.TS_CHECK] ~= CHECK_OFF then
    vim.defer_fn(M.check, constants.AFTER_STARTUP_MS)
  end
end

return M
