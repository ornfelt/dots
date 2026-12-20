-- Quickfix and diagnostic keys: a search and replace over every quickfix entry, moving through the
-- list, opening and closing its window; every diagnostic into the quickfix list with the cursor
-- line's entry selected, the diagnostic float, and the cursor line's diagnostics copied.
local keymap = require('nvconf.core.keymap')

local M = {}

local CLIPBOARD = '+'
local MSG_NONE = 'No diagnostics on this line.'

---Opens the quickfix window, or closes it when it is shown in this tab (not mapped: R13).
function M.toggle_quickfix()
  for _, win in ipairs(vim.fn.getwininfo()) do
    if win.quickfix == 1 and win.loclist == 0 and win.tabnr == vim.fn.tabpagenr() then
      vim.cmd.cclose()
      return
    end
  end
  vim.cmd.copen()
end

---Every buffer's diagnostics into the quickfix list (its window opens), the entry of the cursor
---line of this buffer selected when there is one.
function M.diagnostics_to_quickfix()
  local line = vim.fn.line('.')
  -- read before setqflist(): from the quickfix window the current buffer is the list itself
  local buf = vim.api.nvim_get_current_buf()
  vim.diagnostic.setqflist()
  for i, item in ipairs(vim.fn.getqflist()) do
    -- the list holds every buffer's diagnostics: the line number alone could be another file's
    if item.lnum == line and item.bufnr == buf then
      vim.cmd.cc(i)
      break
    end
  end
  vim.cmd.copen()
end

---The cursor line's diagnostic messages, one per line, into the clipboard.
function M.copy_diagnostics()
  local log = require('nvconf.core.log')
  local list = vim.diagnostic.get(0, { lnum = vim.fn.line('.') - 1 })
  if #list == 0 then
    log.info(MSG_NONE)
    return
  end
  local message = table.concat(
    vim.tbl_map(function(d)
      return d.message
    end, list),
    '\n'
  )
  vim.fn.setreg(CLIPBOARD, message)
  log.debug('Copied to clipboard:\n' .. message)
end

function M.setup()
  keymap.map_list({
    -- the command-line window, the cursor between the first two /: type the pattern, then the
    -- replacement; c asks per match, update writes each changed file
    { '<M-v>', ':cdo s///gc | update<C-f><Esc>0f/li', desc = 'Search and replace over every quickfix entry (:cdo s///gc)' },
    { '<M-n>', ':cnext<CR>', desc = 'Next quickfix entry' },
    { '<M-p>', ':cprev<CR>', desc = 'Previous quickfix entry' },
    { '<M-P>', ':clast<CR>', desc = 'Last quickfix entry' },
    { '<M-b>', ':copen<CR>', desc = 'Open the quickfix window' },
    { '<M-B>', ':cclose<CR>', desc = 'Close the quickfix window' },
    { '<leader>db', M.diagnostics_to_quickfix, desc = "Every diagnostic into the quickfix list, the cursor line's selected" },
    { '<leader>df', vim.diagnostic.open_float, desc = "The cursor line's diagnostics in a float" },
    { '<leader>dc', M.copy_diagnostics, desc = "Copy the cursor line's diagnostic messages to the clipboard" },
  })
end

return M
