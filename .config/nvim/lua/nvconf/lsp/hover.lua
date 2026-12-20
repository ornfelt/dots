-- Hover on hold: while it is on, the hover window opens by itself when the cursor rests
-- ('updatetime') in a buffer with a language server that has hover. Off at every start.
local M = {}

local HOVER = 'textDocument/hover'
local MSG_ON, MSG_OFF = 'Hover enabled', 'Hover disabled'

local enabled = false

---@return boolean
function M.enabled()
  return enabled
end

---Turns hover on hold on or off (no argument: flips it).
---@param on? boolean
function M.toggle(on)
  if on == nil then
    on = not enabled
  end
  enabled = on
  require('nvconf.core.log').info(enabled and MSG_ON or MSG_OFF)
end

function M.setup()
  require('nvconf.core.keymap').map('<leader>lt', M.toggle, { desc = 'LSP: toggle hover on hold (the hover window opens when the cursor rests)' })
  local au = require('nvconf.core.autocmd')
  au.autocmd('CursorHold', {
    group = au.augroup('nvconf.lsp.hover'),
    callback = function(ev)
      -- B42: any buffer with a hover server, not a list of parser names; N9: quiet where the
      -- server has nothing to show (the message would come at every rest)
      if enabled and #vim.lsp.get_clients({ bufnr = ev.buf, method = HOVER }) > 0 then
        vim.lsp.buf.hover({ silent = true })
      end
    end,
    desc = 'LSP: hover on hold (when on): show the hover window',
  })
end

return M
