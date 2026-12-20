-- Tab keys and quick files: a new tab, a tab by number, the last tab, the next tab merged into
-- this one, the alternate file; the config, the shell profile, the vim notes, the test file and
-- the terminal's scratch text file each in a new tab.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local TAB_KEYS = 9 -- <M-1> .. <M-9>; <M-0> is the last tab
local MSG_NO_NEXT_TAB = 'No next tab to merge.'
local MSG_UNSET = 'Not set: $%s'
-- the files the quick keys open; a {name} is resolved by core.paths ({local_dir} has a per-OS
-- default: $HOME/Documents/local, C:/local)
local FILES = {
  vim_notes = '{my_notes_path}/vimtutor.txt',
  test = '{local_dir}/testing_files/test1.txt',
  zshrc = '{home_dir}/.zshrc',
  ps_profile = '{ps_profile_path}/Microsoft.PowerShell_profile.ps1',
}
-- the terminal's scratch text file, $HOME/<prefix>_text.txt: by $TERM_PROGRAM (lower case); a
-- terminal not listed gets wez's
local TEXT_FILE = '{home_dir}/%s_text.txt'
local TEXT_PREFIXES = {
  { '^wezterm$', 'wez' },
  { 'xterm', 'wez' },
  { '^tmux$', 'wez' },
  { '^alacritty$', 'alac' },
  { '^st', 'st' },
}
local DEFAULT_TEXT_PREFIX = 'wez'

---Opens a file in a new tab; a {name} in it resolved first. An unset variable says so.
---@param file string
function M.open_in_tab(file)
  local path, missing = paths.resolve(file, { braces = true, missing = 'fail' })
  if not path then
    require('nvconf.core.log').warn(MSG_UNSET:format(missing))
    return
  end
  paths.open(path, paths.OPEN.TAB)
end

---The prefix of the terminal's scratch text file (wez, alac, st).
---@param term_program? string default the running terminal
---@return string
function M.text_prefix(term_program)
  term_program = term_program or platform.term_program
  for _, p in ipairs(TEXT_PREFIXES) do
    if term_program:match(p[1]) then
      return p[2]
    end
  end
  return DEFAULT_TEXT_PREFIX
end

---<leader>tm: the next tab's window moves into a vertical split here; that tab closes.
function M.merge_next_tab()
  local current = vim.fn.tabpagenr()
  if current == vim.fn.tabpagenr('$') then
    require('nvconf.core.log').info(MSG_NO_NEXT_TAB)
    return
  end
  local next_tab = vim.api.nvim_list_tabpages()[current + 1]
  local buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(next_tab))
  vim.cmd.vsplit()
  vim.cmd.buffer(buf)
  vim.cmd.tabclose(current + 1)
end

function M.setup()
  keymap.map('<M-t>', '<Cmd>tabedit<CR>', { desc = 'A new tab' })
  for n = 1, TAB_KEYS do
    keymap.map('<M-' .. n .. '>', n .. 'gt', { desc = 'Go to tab ' .. n })
  end
  keymap.map('<M-0>', '<Cmd>tablast<CR>', { desc = 'Go to the last tab' })
  -- the builtin last-tab jump (g<Tab>), so it follows tabs that closed meanwhile (I40)
  keymap.map('<leader>tl', '<Cmd>tabnext #<CR>', { mode = F.mode.NX, desc = 'Go to the tab used last' })
  keymap.map('<leader>tm', M.merge_next_tab, { desc = "Merge the next tab's window into this tab (a vertical split)" })
  keymap.map('<leader>o', '<C-^>', { desc = 'Edit the alternate file' })

  keymap.map('<M-m>', function()
    paths.open(paths.join(vim.fn.stdpath('config') --[[@as string]], 'init.lua'), paths.OPEN.TAB)
  end, { desc = "The nvim config's init.lua in a new tab" })
  keymap.map('<M-,>', function()
    M.open_in_tab(platform.is_windows and FILES.ps_profile or FILES.zshrc)
  end, { desc = 'The shell profile in a new tab (~/.zshrc; Windows: the PowerShell profile)' })
  keymap.map('<M-.>', function()
    M.open_in_tab(FILES.vim_notes)
  end, { desc = 'The vim notes ({my_notes_path}/vimtutor.txt) in a new tab' })
  keymap.map('<M-;>', function()
    M.open_in_tab(TEXT_FILE:format(M.text_prefix()))
  end, { desc = "The terminal's scratch text file (~/wez_text.txt, alac_, st_) in a new tab" })
  -- the start of every <leader>t* map (B90): it waits 'timeoutlen'; kept until R24 is answered
  keymap.map('<leader>t', function()
    M.open_in_tab(FILES.test)
  end, { prefix = true, desc = 'The test file ({local_dir}/testing_files/test1.txt) in a new tab' })
end

return M
