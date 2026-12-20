-- Window keys: move to the next window in a direction (a split opens when there is none), resize,
-- zoom one window. Which keys depends on the terminal: wezterm keeps Alt+h/j/k/l for its own
-- panes, so there the moves are on <C-w>h/j/k/l and the resizes on Alt+Ctrl; tmux gets both sets.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

-- the split that opens toward each direction when there is no window there
local SPLITS = {
  h = 'leftabove vsplit',
  l = 'rightbelow vsplit',
  j = 'belowright split',
  k = 'aboveleft split',
}
local DIRECTION_NAMES = { h = 'left', j = 'down', k = 'up', l = 'right' }
local DIRECTIONS = { 'h', 'j', 'k', 'l' }
local RESIZE_STEP = 2
-- the resize keys after the modifier: u / i the height, o / y the width
local RESIZES = {
  { 'u', 'resize +', 'Make the window taller' },
  { 'i', 'resize -', 'Make the window shorter' },
  { 'o', 'vertical resize +', 'Make the window wider' },
  { 'y', 'vertical resize -', 'Make the window narrower' },
}

---Moves to the window in direction (h / j / k / l); opens a split there when there is none. Does
---nothing in the command-line window, which cannot be left that way.
---@param direction string
function M.move_or_split(direction)
  if vim.fn.getcmdwintype() ~= '' then
    return
  end
  local win = vim.api.nvim_get_current_win()
  vim.cmd.wincmd(direction)
  if vim.api.nvim_get_current_win() == win then
    vim.cmd(SPLITS[direction])
  end
end

---<leader>z: the window as big as the tab allows, or the windows equal again.
function M.toggle_zoom()
  if vim.w.zoomed then
    vim.cmd.wincmd('=')
    vim.w.zoomed = nil
  else
    vim.cmd.wincmd('_')
    vim.cmd.wincmd('|')
    vim.w.zoomed = true
  end
end

---Maps the moves and the resizes for some terminals: move(d) gives a move key, resize(k) a resize key.
---@param move fun(d: string): string
---@param resize fun(k: string): string
---@param term integer flags.term
---@param overrides boolean the move keys replace nvim's own (<C-w>h, ...)
local function map_moves(move, resize, term, overrides)
  for _, d in ipairs(DIRECTIONS) do
    keymap.map(move(d), function()
      M.move_or_split(d)
    end, { term = term, overrides = overrides, desc = ('Go to the window %s (a split when there is none)'):format(DIRECTION_NAMES[d]) })
  end
  for _, r in ipairs(RESIZES) do
    keymap.map(resize(r[1]), ('<Cmd>%s%d<CR>'):format(r[2], RESIZE_STEP), { term = term, desc = r[3] })
  end
end

function M.setup()
  map_moves(function(d)
    return '<C-w>' .. d
  end, function(k)
    return '<M-c-' .. k .. '>'
  end, F.term.MUX, true)
  map_moves(function(d)
    return '<M-' .. d .. '>'
  end, function(k)
    return '<M-' .. k .. '>'
  end, F.term.NOT_WEZTERM, false)

  keymap.map('<leader>z', M.toggle_zoom, { desc = 'Zoom the window, or make the windows equal again' })
  -- the terminal's own tab keys (wezterm, tmux): nvim ignores them
  keymap.map('<C-Tab>', '<Nop>', { overrides = true, desc = "Nothing (the terminal's next-tab key)" })
  keymap.map('<C-S-Tab>', '<Nop>', { overrides = true, desc = "Nothing (the terminal's previous-tab key)" })
end

return M
