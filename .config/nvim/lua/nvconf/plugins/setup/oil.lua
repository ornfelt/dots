-- oil.nvim: the file tree (the old filetree.lua set it up a second time with these options, I11).
-- The keys below are oil's own, set by oil in its buffers; they are declared for the keymap export.
-- The maps that open oil live with the file tree feature.
local keymap = require('nvconf.core.keymap')

local M = {}

local FILETYPE = 'oil'

function M.setup()
  require('oil').setup({
    keymaps = {
      [keymap.declare('<C-s>', { filetype = FILETYPE, overrides = true, desc = 'Oil: open the entry in a vertical split' })] = {
        'actions.select',
        opts = { vertical = true, close = true },
        desc = 'Open the entry in a vertical split',
      },
      [keymap.declare('<C-h>', { filetype = FILETYPE, overrides = true, desc = 'Oil: open the entry in a horizontal split' })] = {
        'actions.select',
        opts = { horizontal = true, close = true },
        desc = 'Open the entry in a horizontal split',
      },
      [keymap.declare('<C-t>', { filetype = FILETYPE, overrides = true, desc = 'Oil: open the entry in a new tab' })] = {
        'actions.select',
        opts = { tab = true, close = true },
        desc = 'Open the entry in new tab',
      },
    },
    view_options = { show_hidden = true },
    -- ask before every edit, also simple ones (:help oil.skip_confirm_for_simple_edits)
    skip_confirm_for_simple_edits = false,
    -- selecting a new / moved / renamed entry asks to save the changes first
    prompt_save_on_select_new_entry = true,
  })
end

return M
