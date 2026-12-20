-- General editing keys: shell-like insert moves, pasting (the clipboard, a word or selection
-- replaced without losing the register, numbered registers), the void delete, moving and joining
-- lines, indenting, and a few toggles on the function keys.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local KEYWORD = [[\k]]
local MSG_EMPTY_LINE = 'Current line is empty'
local LIST_SEPARATOR = ','

---Whether the keyword under the cursor ends the line (its last character is the line's last).
---Returns nil when the cursor is not on a keyword character ('iskeyword', as viw sees words).
---@return boolean?
function M.word_ends_line()
  local line = vim.api.nvim_get_current_line()
  local rest = line:sub(vim.fn.col('.'))
  if rest == '' or vim.fn.match(vim.fn.strcharpart(rest, 0, 1), KEYWORD) < 0 then
    return nil
  end
  return vim.fn.matchstr(rest, '^' .. KEYWORD .. '*') == rest
end

---<leader>p: the word under the cursor replaced by the unnamed register, which keeps its text
---(nvim's v_P), also at the end of a line (B54). Off a keyword character it does nothing.
function M.replace_word()
  local at_end = M.word_ends_line()
  if at_end == nil then
    return
  end
  require('nvconf.core.log').debug(function()
    return ('replace_word: col %d, word ends the line: %s'):format(vim.fn.col('.'), tostring(at_end))
  end)
  vim.api.nvim_feedkeys('viwP', 'n', false)
end

---<leader><C-j>: trailing blanks removed, a comma added unless there is one, joined with the next
---line (a list written one item per line becomes one line).
function M.comma_join()
  local trimmed = vim.api.nvim_get_current_line():gsub('%s+$', '')
  if trimmed == '' then
    require('nvconf.core.log').error(MSG_EMPTY_LINE)
    return
  end
  if trimmed:sub(-1) ~= LIST_SEPARATOR then
    trimmed = trimmed .. LIST_SEPARATOR
  end
  local row = vim.api.nvim_win_get_cursor(0)[1]
  vim.api.nvim_buf_set_lines(0, row - 1, row, false, { trimmed })
  vim.cmd.join()
end

function M.setup()
  keymap.map_list({
    -- insert mode, as in a shell
    { '<C-E>', '<Esc>A', mode = F.mode.I, overrides = true, desc = 'Move to the end of the line (as in a shell)' },
    { '<C-A>', '<Esc>I', mode = F.mode.I, overrides = true, desc = 'Move to the start of the line (as in a shell)' },
    -- a literal insert is still CTRL-Q; the text goes in as typed, not auto-indented (B57)
    { '<C-v>', '<C-r><C-o>+', mode = F.mode.I, overrides = true, desc = 'Paste the clipboard, staying in insert mode' },
    -- the primary selection, as xterm's Shift-Insert (B57: it pasted at the line start, then
    -- jumped to the line end)
    { '<S-Insert>', '<C-r><C-o>*', mode = F.mode.I, desc = 'Paste the primary selection, staying in insert mode' },
    { '<S-Insert>', '<MiddleMouse>', desc = 'Paste the primary selection at the mouse position' },
    { '<M-z>', '<Cmd>nohlsearch<CR>', desc = 'Clear the search highlight' },
  })

  keymap.map_list({
    { '<leader>p', M.replace_word, desc = 'Replace the word with the register, which keeps its text' },
    -- nvim's v_P: the selection replaced, the register kept, right at a line end and on the last
    -- line too (B54, N26)
    { '<leader>p', 'P', mode = F.mode.X, desc = 'Replace the selection with the register, which keeps its text' },
    -- the old <leader>p, kept until R7 is answered
    { '<leader>P', 'viw"_dP', desc = 'Replace the word with the register (before the cursor)' },
    { '<leader>P', '"_dP', mode = F.mode.X, desc = 'Replace the selection with the register (before the cursor)' },
    -- the start of <leader>db / df / dc / di / dw on purpose (B53: the user's choice, R19)
    { '<leader>d', '"_d', prefix = true, desc = 'Delete into the void register (an operator: <leader>dw, <leader>dd)' },
    { '<leader>d', '"_d', mode = F.mode.X, desc = 'Delete the selection into the void register' },
  })

  keymap.map_list({
    { '<leader>1', '"0p', desc = 'Put the last yank (register 0)' },
    { '<leader>2', '"1p', desc = 'Put the last delete (register 1)' },
    { '<leader>3', '<Cmd>registers<CR>', desc = 'Show the registers' },
    { '<leader>4', ':put a<CR>', desc = 'Put register a below the line' },
    { '<leader>5', '"ay$', desc = 'Yank to the line end into register a' },
    { '<leader>1', '"0p', mode = F.mode.X, desc = 'Replace the selection with the last yank (register 0)' },
    { '<leader>2', '"1p', mode = F.mode.X, desc = 'Replace the selection with the last delete (register 1)' },
    -- <Cmd>: ':' would give the command the selection as a range, which :registers refuses (B55)
    { '<leader>3', '<Cmd>registers<CR>', mode = F.mode.X, desc = 'Show the registers' },
    { '<leader>4', ':put a<CR>', mode = F.mode.X, desc = 'Put register a below the selection' },
    -- the selection itself; the old "ay$ moved the cursor to the line end after the yank (B55)
    { '<leader>5', '"ay', mode = F.mode.X, desc = 'Yank the selection into register a' },
  })

  keymap.map_list({
    { '<C-d>', '<C-d>zz', overrides = true, desc = 'Scroll half a page down, the cursor line centered' },
    { '<C-u>', '<C-u>zz', overrides = true, desc = 'Scroll half a page up, the cursor line centered' },
    { 'J', ":move '>+1<CR>gv=gv", mode = F.mode.X, overrides = true, desc = 'Move the selected lines down, reindented' },
    { 'K', ":move '<-2<CR>gv=gv", mode = F.mode.X, overrides = true, desc = 'Move the selected lines up, reindented' },
    -- ':' so a count joins that many lines (3<leader>j: :.,.+2join)
    { '<leader>j', ':join<CR>', desc = 'Join the next line (with a space)' },
    { '<leader>J', ':join!<CR>', desc = 'Join the next line without a space' },
    { '<leader><C-j>', M.comma_join, desc = 'Trim the line, add a comma, join the next line' },
    { '<leader><', ':left<CR>', mode = F.mode.NX, desc = 'Align the line(s) to the left (:left)' },
    { '<', '<gv', mode = F.mode.X, overrides = true, desc = 'Dedent, the selection kept' },
    { '>', '>gv', mode = F.mode.X, overrides = true, desc = 'Indent, the selection kept' },
    { '<C-c>', 'y', mode = F.mode.X, overrides = true, desc = 'Copy the selection (to the clipboard)' },
  })

  keymap.map_list({
    -- nvim's own Q replays the last recorded register (Ex mode is gQ): kept until R26 is answered
    { 'Q', '<Nop>', overrides = true, desc = 'Nothing (the old "no Ex mode" map)' },
    { '<F4>', '<Cmd>set cursorline!<CR>', desc = 'Toggle the cursor line highlight' },
    { '<F5>', '<Cmd>setlocal spell! spelllang=en_us<CR>', desc = 'Toggle spell checking (English)' },
    { '<F6>', '<Cmd>setlocal spell! spelllang=sv<CR>', desc = 'Toggle spell checking (Swedish)' },
  })
end

return M
