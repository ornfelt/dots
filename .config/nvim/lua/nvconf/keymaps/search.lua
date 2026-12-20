-- Search keys: the clipboard's text, the text inside the selection, and a few fixed patterns (the
-- user's *** bookmark lines, runs of empty lines, markdown code fences).
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local CLIPBOARD = '+'
local MSG_EMPTY = 'Clipboard is empty!'
-- very nomagic: only \ means something in the pattern
local LITERAL = [[\V]]

---A search pattern that matches text literally, line breaks included.
---@param text string
---@return string
function M.literal_pattern(text)
  return LITERAL .. vim.fn.escape(text, [[\/]]):gsub('\r?\n', [[\n]])
end

---Searches forward for pattern as / would: the search register and history set (highlighted when
---'hlsearch' is on), the cursor on the next match. A pattern with no match says so instead of
---raising.
---@param pattern string
function M.search(pattern)
  vim.fn.setreg('/', pattern)
  vim.fn.histadd('/', pattern)
  vim.v.searchforward = 1
  local ok, err = pcall(vim.cmd.normal, { 'n', bang = true })
  if not ok then
    require('nvconf.core.log').warn(tostring(err):match('E%d+:.*') or tostring(err))
  end
end

---<leader>/: the clipboard's text, found literally (B52: it ran as `:/<text>`, so a regex character
---changed the match and the lines after the first ran as Ex commands).
function M.search_clipboard()
  local text = vim.fn.getreg(CLIPBOARD)
  if text == '' then
    require('nvconf.core.log').warn(MSG_EMPTY)
    return
  end
  M.search(M.literal_pattern(text))
end

---<leader>%: starts a search typed inside the selection (/\%V). Visual mode is left first: '/'
---typed in it would be a motion, and \%V would follow the shrinking live selection.
function M.search_in_selection()
  keymap.exit_visual()
  local start_line = vim.fn.line("'<")
  local col = math.max(0, math.min(vim.fn.col("'<"), #vim.fn.getline(start_line)) - 1)
  -- just before the selection, so a match at its first character is found too
  if col > 0 then
    col = col - 1
  end
  vim.api.nvim_win_set_cursor(0, { start_line, col })
  vim.api.nvim_feedkeys([[/\%V]], 'n', false)
end

function M.setup()
  keymap.map_list({
    { '<leader>/', M.search_clipboard, desc = 'Search for the clipboard text (literally, also several lines)' },
    { '<leader>%', M.search_in_selection, mode = F.mode.X, desc = 'Search inside the selection (/\\%V, type the pattern)' },
    { '<leader>*', [[:/^\*\*\*$<CR>]], desc = 'Go to the next *** bookmark line' },
    { '<leader>(', [[:/\v(^\s*$\n){2,}<CR>]], desc = 'Go to the next run of two or more empty lines' },
    { '<leader>)', '/```<CR>', desc = 'Search for the next markdown code fence (```)' },
  })
end

return M
