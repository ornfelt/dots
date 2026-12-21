-- telescope.nvim: its one setup (B26), the keys of every telescope picker, and the maps that open
-- telescope's own pickers. The config's own lists go through nvconf.picker, which uses telescope
-- when SelectedFilePicker is telescope. Loaded on first use (a map below, :Telescope, a picker of
-- nvconf.picker), or at startup when a plugin loaded then needs it (ChatGPT.nvim).
--
-- In a picker, <Esc> closes it from insert mode in one press; normal mode is still reachable with
-- <C-\><C-n>, where the keys below work too.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local PROMPT_FT = 'TelescopePrompt'

-- telescope's builtin pickers on keys: <leader>t* searches, <leader>g* git
local BUILTIN_MAPS = {
  { '<leader>tg', 'live_grep', desc = 'Telescope: live grep (ripgrep) under the cwd' },
  { '<leader>tb', 'buffers', desc = 'Telescope: buffers' },
  { '<leader>th', 'help_tags', desc = 'Telescope: help tags' },
  { '<leader>td', 'lsp_definitions', desc = 'Telescope: LSP definitions of the symbol under the cursor' },
  { '<leader>tr', 'lsp_references', desc = 'Telescope: LSP references of the symbol under the cursor' },
  { '<leader>gs', 'git_status', desc = 'Telescope: git status (changed files, diff preview)' },
  { '<leader>gb', 'git_branches', desc = 'Telescope: git branches (Enter checks one out)' },
  { '<leader>gt', 'git_stash', desc = 'Telescope: git stash (Enter applies one)' },
  { '<leader>gc', 'git_commits', desc = 'Telescope: git commits (Enter checks one out)' },
}

---The selected entry's file as an absolute path (live_grep's entries are relative to their cwd).
---@param bufnr integer
---@return string?
local function selected_path(bufnr)
  local e = require('telescope.actions.state').get_selected_entry()
  local path = e and (e.path or e.filename)
  if not path then
    return nil
  end
  local paths = require('nvconf.core.paths')
  if not paths.is_absolute(path) then
    local cwd = e.cwd or require('telescope.actions.state').get_current_picker(bufnr).cwd or vim.fn.getcwd()
    path = paths.join(cwd, path)
  end
  return paths.normalize(path)
end

-- keys in every telescope picker: { lhs, action(prompt_bufnr), modes, desc }
local PICKER_KEYS = {
  {
    '<Esc>',
    function(bufnr)
      require('telescope.actions').close(bufnr)
    end,
    mode = F.mode.I,
    desc = 'Telescope: close the picker',
  },
  {
    '<C-b>',
    function(bufnr)
      require('trouble.sources.telescope').open(bufnr)
    end,
    mode = F.mode.NI,
    desc = 'Telescope: the results into a trouble.nvim list',
  },
  {
    '<C-s>',
    function(bufnr)
      local path = selected_path(bufnr)
      if not path then
        require('nvconf.core.log').info('No file selected')
        return
      end
      require('telescope.actions').close(bufnr)
      require('nvconf.picker').after_close(function()
        require('nvconf.picker.symbols').open(path)
      end)
    end,
    mode = F.mode.NI,
    desc = 'Telescope: the LSP document symbols of the selected file',
  },
}

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: nvconf.MapOpts) }
function M.init(plugin)
  for _, m in ipairs(BUILTIN_MAPS) do
    plugin.map(m[1], function()
      require('telescope.builtin')[m[2]]()
    end, { desc = m.desc })
  end
  -- the prompt keys go into the registry at startup, telescope or not
  for _, k in ipairs(PICKER_KEYS) do
    keymap.declare(k[1], { mode = k.mode, filetype = PROMPT_FT, prompt = true, desc = k.desc })
  end
end

function M.setup()
  local mappings = {}
  for _, k in ipairs(PICKER_KEYS) do
    for _, mode in ipairs(F.to_modes(k.mode)) do
      mappings[mode] = mappings[mode] or {}
      mappings[mode][k[1]] = k[2]
    end
  end
  require('telescope').setup({ defaults = { mappings = mappings } })
end

return M
