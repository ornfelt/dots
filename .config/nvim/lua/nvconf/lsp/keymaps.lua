-- The maps a buffer gets when a language server attaches to it. They are declared at load (so
-- the export and the conflict check list them on every PC) and set in the buffer by the
-- LspAttach autocmd. nvim's own LSP maps (K, grn, gra, grr, gri, grt, gO, <C-s>) stay as well.
local keymap = require('nvconf.core.keymap')

local M = {}

M.SET = 'lsp'

function M.setup()
  local buf = vim.lsp.buf
  keymap.buffer_set(M.SET, {
    { '<M-r>', buf.references, desc = 'LSP: list the references to the symbol under the cursor' },
    { '<M-d>', buf.definition, desc = 'LSP: go to the definition' },
    { '<M-D>', buf.implementation, desc = 'LSP: go to the implementation(s)' },
    { '<leader>la', buf.code_action, desc = 'LSP: code actions at the cursor' },
    { '<leader>lr', buf.rename, desc = 'LSP: rename the symbol everywhere' },
    { '<leader>lh', buf.signature_help, desc = 'LSP: signature help of the call' },
    { '<leader>lo', buf.hover, desc = 'LSP: hover documentation (twice: into the window)' },
    { '<leader>ld', buf.type_definition, desc = 'LSP: go to the type definition' },
    { '<leader>lc', buf.declaration, desc = 'LSP: go to the declaration' },
  })
  local au = require('nvconf.core.autocmd')
  au.autocmd('LspAttach', {
    group = au.augroup('nvconf.lsp.keymaps'),
    callback = function(ev)
      keymap.apply(M.SET, ev.buf)
    end,
    desc = 'LSP: set the LSP maps in the buffer',
  })
end

return M
