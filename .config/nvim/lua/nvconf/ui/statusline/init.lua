-- The statusline: the config's own (custom.lua) or lualine (lualine.lua), by the
-- UseCustomStatusline setting (read at startup). lualine falls back to the custom one when it is
-- not installed. Both show the same pieces (parts.lua). <leader>b hides and shows it.
local M = {}

local SETTING = 'UseCustomStatusline'
local HIDDEN = 0
-- what <leader>b shows when nothing was hidden before (a statusline in every window)
local SHOWN = 2

local shown_before = SHOWN

---<leader>b: hides the statusline ('laststatus' 0), or shows it again as it was ('laststatus' 2 or
---3). It follows the option (N34: a flag of its own went the wrong way after a :set laststatus).
function M.toggle()
  if vim.o.laststatus ~= HIDDEN then
    shown_before = vim.o.laststatus
    vim.o.laststatus = HIDDEN
  else
    vim.o.laststatus = shown_before
  end
end

function M.setup()
  require('nvconf.core.keymap').map('<leader>b', M.toggle, { category = 'Statusline', desc = 'Hide / show the statusline (laststatus 0 / as before)' })
  if not require('nvconf.settings').get(SETTING) then
    if require('nvconf.ui.statusline.lualine').setup() then
      return
    end
    require('nvconf.core.log').warn('lualine is not installed: the custom statusline is used')
  end
  require('nvconf.ui.statusline.custom').setup()
end

return M
