-- Finding files: the project's files, all files under the cwd, under the file system root, under
-- the user's code and notes dirs, and the open tab pages. Each opens in the picker of
-- SelectedFilePicker (nvconf.picker).
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local picker = require('nvconf.picker')

local M = {}

local FS_ROOT = platform.is_windows and 'C:/' or '/'
local SEARCH_TITLE = 'Search in %s'
local NO_NAME = require('nvconf.core.constants').NO_NAME
local CURRENT_TAB = '*'
local TAB_LINE = '%s %d: (%s)' -- "* 3: (a.lua | b.lua)"
local TAB_NUMBER = '^[* ] (%d+):'
local NAME_SEPARATOR = ' | '

-- the dirs <leader>a / s / A / f search: a root of core.paths and a subdir; hidden files too in
-- the notes (telescope; fzf-lua and fzf list them by their own defaults)
local ROOT_FINDERS = {
  { '<leader>a', root = 'code_root_dir', sub = 'code', desc = 'Find files under {code_root_dir}/code' },
  { '<leader>s', root = 'code_root_dir', sub = 'dev', desc = 'Find files under {code_root_dir}/dev' },
  { '<leader>A', root = 'code_root_dir', desc = 'Find files under {code_root_dir}' },
  { '<leader>f', root = 'my_notes_path', hidden = true, desc = 'Find files under {my_notes_path}, hidden ones too' },
}

---The tracked files of the cwd's git repo (from its root, not only below the cwd), or all files
---under the cwd outside a repo.
function M.project_files()
  local cwd = paths.cwd()
  local root = paths.git_root(cwd)
  picker.files({ cwd = root or cwd, git = root ~= nil })
end

---All files under the cwd, whichever picker (B89: telescope listed the buffer's dir).
function M.cwd_files()
  picker.files({ cwd = paths.cwd() })
end

---All files under / (C:/ on Windows).
function M.root_files()
  picker.files({ cwd = FS_ROOT, title = SEARCH_TITLE:format(FS_ROOT) })
end

---All files under a root dir of core.paths (its subdir sub); the home dir when the root's
---variable is unset.
---@param root string a core.paths root name: code_root_dir, my_notes_path, ...
---@param sub? string
---@param hidden? boolean
function M.files_under(root, sub, hidden)
  local base = paths.roots()[root] or paths.roots().home
  local dir = sub and paths.join(base, sub) or base
  picker.files({ cwd = dir, hidden = hidden, title = SEARCH_TITLE:format(dir) })
end

---One line per tab page: '*' marks the current one, then the files its windows show (floating
---windows left out).
---@return string[]
function M.tab_lines()
  local lines = {}
  local current = vim.api.nvim_get_current_tabpage()
  for i, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local names, seen = {}, {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if not seen[buf] and vim.api.nvim_win_get_config(win).relative == '' then
        seen[buf] = true
        local name = vim.api.nvim_buf_get_name(buf)
        table.insert(names, name ~= '' and paths.normalize(vim.fn.fnamemodify(name, ':.')) or NO_NAME)
      end
    end
    table.insert(lines, TAB_LINE:format(tab == current and CURRENT_TAB or ' ', i, table.concat(names, NAME_SEPARATOR)))
  end
  return lines
end

---Picks a tab page and goes to it.
function M.tabs()
  picker.pick(M.tab_lines(), {
    title = 'Tabs',
    on_choice = function(items)
      local n = tonumber(items[1].text:match(TAB_NUMBER))
      if n then
        vim.cmd.tabnext(n)
      end
    end,
  })
end

function M.setup()
  keymap.map('<M-a>', M.project_files, { desc = "Find files: the git repo's tracked files (the cwd's files outside one)" })
  keymap.map('<M-A>', M.cwd_files, { desc = 'Find files: all files under the cwd' })
  keymap.map('<M-C-a>', M.root_files, { desc = 'Find files: all files under / (C:/ on Windows)' })
  for _, f in ipairs(ROOT_FINDERS) do
    keymap.map(f[1], function()
      M.files_under(f.root, f.sub, f.hidden)
    end, { desc = f.desc })
  end
  keymap.map('<M-s>', M.tabs, { desc = 'Pick a tab page and go to it' })
end

return M
