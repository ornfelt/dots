-- Every plugin of the config, in one list any plugin manager adapter reads (vim.pack by default,
-- lazy.nvim with the PluginManager setting). Declaration order is the order their setups run in,
-- after the colorscheme. nvconf.plugins.manager reads this; nothing else does.
--
-- Fields of a spec (nvconf.plugins.manager's nvconf.PluginSpec):
--   src       the git url
--   name      the plugin's dir name (default: the url's last part)
--   version   a branch, tag or commit, or a vim.version.range
--   deps      urls of plugins put on the runtimepath first
--   main/opts on load: require(main).setup(opts)
--   config    an nvconf.plugins.setup module: init(plugin) at startup (maps, commands), setup()
--             on load
--   lazy      load on first use: a map from config's init, a cmd
--   cmd       commands that load the plugin (a stub loads it and runs the command again)
--   cmd_pattern  patterns of the plugin's commands (Gp*): running one loads it (implies lazy)
--   optional  not installed at startup at all; its cmd installs and loads it (implies lazy)
--   build     run after an install or update: ':TSUpdate' or a function
--   when      added only when this holds: { setting = 'Key', value = v } or a function
local M = {}

local GITHUB = 'https://github.com/'

---@param repo string owner/name
---@return string
local function gh(repo)
  return GITHUB .. repo
end

local DEVICONS = gh('nvim-tree/nvim-web-devicons')
local PLENARY = gh('nvim-lua/plenary.nvim')
local TREESITTER = gh('nvim-treesitter/nvim-treesitter')
local TELESCOPE = gh('nvim-telescope/telescope.nvim')
local TROUBLE = gh('folke/trouble.nvim')
local DIFFVIEW = gh('dlyongemallo/diffview.nvim')
local TREESITTER_BRANCH = 'main'
local ENGINES = require('nvconf.settings').COMPLETION_ENGINES
local WITH_CMP = { setting = 'CompletionEngine', value = ENGINES.CMP }
local WITH_BLINK = { setting = 'CompletionEngine', value = ENGINES.BLINK }

-- nvim's bundled plugins the config does without, as lazy.nvim's performance.rtp.disabled_plugins
-- did: each guard variable stops its plugin file (oil replaces netrw)
M.disabled_builtins = {
  'loaded_gzip',
  'loaded_tarPlugin',
  'loaded_2html_plugin', -- tohtml.lua
  'loaded_tutor_mode_plugin', -- tutor.vim
  'loaded_zipPlugin',
  'loaded_netrw',
  'loaded_netrwPlugin',
}

---@type nvconf.PluginSpec[]
M.list = {
  -- General
  { src = gh('gruvbox-community/gruvbox') },
  { src = gh('nvim-lualine/lualine.nvim'), deps = { DEVICONS }, when = { setting = 'UseCustomStatusline', value = false } },
  { src = gh('junegunn/fzf') },
  { src = gh('ibhagwan/fzf-lua') },
  -- only lazy plugins need it: its own test commands load it
  { src = PLENARY, cmd = { 'PlenaryBustedFile', 'PlenaryBustedDirectory' } },
  { src = TELESCOPE, deps = { PLENARY }, cmd = { 'Telescope' }, config = 'nvconf.plugins.setup.telescope' },
  { src = gh('stevearc/oil.nvim'), deps = { DEVICONS }, config = 'nvconf.plugins.setup.oil' },

  -- LSP and completion (nvconf.lsp, nvconf.completion: set up after the plugin setups)
  { src = gh('neovim/nvim-lspconfig') },
  { src = gh('hrsh7th/nvim-cmp'), when = WITH_CMP },
  { src = gh('hrsh7th/cmp-buffer'), when = WITH_CMP },
  { src = gh('hrsh7th/cmp-cmdline'), when = WITH_CMP },
  { src = gh('hrsh7th/cmp-nvim-lsp'), when = WITH_CMP },
  -- my fork: hrsh7th's freezes nvim on Windows when it lists the root (until my pull request there is in)
  { src = gh('ornfelt/cmp-path'), when = WITH_CMP },
  -- 1.x: the releases its prebuilt fuzzy matcher is downloaded for
  { src = gh('saghen/blink.cmp'), version = vim.version.range('1'), deps = { gh('rafamadriz/friendly-snippets') }, when = WITH_BLINK },
  { src = gh('nanotee/sqls.nvim') },
  -- its plugin/roslyn.lua enables the roslyn server for cs buffers; setup() only takes options
  { src = gh('seblyng/roslyn.nvim'), main = 'roslyn', opts = {} },

  -- Treesitter (highlighting and the config's treesitter features: nvconf.treesitter)
  { src = TREESITTER, version = TREESITTER_BRANCH, build = ':TSUpdate', config = 'nvconf.plugins.setup.treesitter' },
  { src = gh('nvim-treesitter/nvim-treesitter-textobjects'), version = TREESITTER_BRANCH, deps = { TREESITTER }, config = 'nvconf.plugins.setup.textobjects' },
  { src = gh('aaronik/treewalker.nvim'), cmd = { 'Treewalker' }, config = 'nvconf.plugins.setup.treewalker' },
  { src = gh('Wansmer/treesj'), deps = { TREESITTER }, cmd = { 'TSJToggle', 'TSJSplit', 'TSJJoin' }, config = 'nvconf.plugins.setup.treesj' },

  -- Nice to have
  { src = gh('catgoose/nvim-colorizer.lua'), main = 'colorizer', opts = {} },
  { src = DIFFVIEW },
  { src = gh('ornfelt/gitgraph.nvim'), deps = { DIFFVIEW }, main = 'gitgraph', opts = {}, lazy = true, config = 'nvconf.plugins.setup.gitgraph' },
  { src = TROUBLE, main = 'trouble', opts = {} },
  { src = gh('aznhe21/actions-preview.nvim'), main = 'actions-preview', opts = {}, lazy = true, config = 'nvconf.plugins.setup.actions_preview' },
  { src = gh('ornfelt/Comment.nvim'), config = 'nvconf.plugins.setup.comment' },
  { src = gh('jiaoshijie/undotree'), deps = { PLENARY }, lazy = true, config = 'nvconf.plugins.setup.undotree' },
  -- off until their command is run: installed and loaded then
  { src = gh('NStefan002/screenkey.nvim'), optional = true, cmd = { 'Screenkey' }, config = 'nvconf.plugins.setup.screenkey' },
  { src = gh('sphamba/smear-cursor.nvim'), optional = true, cmd = { 'SmearCursorToggle' }, config = 'nvconf.plugins.setup.smear_cursor' },

  -- AI (nvconf.ai): loaded by the first AI key or command that needs one, so AiMode's plugin only
  { src = gh('ornfelt/ChatGPT.nvim'), deps = { gh('MunifTanjim/nui.nvim'), TROUBLE, PLENARY, TELESCOPE }, cmd_pattern = { 'ChatGPT*' }, config = 'nvconf.ai.chatgpt' },
  { src = gh('ornfelt/gp.nvim'), cmd_pattern = { 'Gp*' }, config = 'nvconf.ai.gp' },
  -- its commands: :Model, :M, :Mchat, :MCadd, ...
  { src = gh('gsuuon/model.nvim'), cmd_pattern = { 'M', 'M[a-zC]*' }, config = 'nvconf.ai.model' },
}

return M
