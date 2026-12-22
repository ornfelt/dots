-- The system clipboard ('+' register), read and written in one place.
--
--   local clipboard = require('nvconf.core.clipboard')
--   clipboard.copy(path)                -- and says "Copied to clipboard: <path>"
--   clipboard.set(text)                 -- without a message
--   local text = clipboard.get()        -- nil, with a warning, when it is empty
local M = {}

local REGISTER = '+'
local MSG_COPIED = 'Copied to clipboard: %s'
local MSG_EMPTY = 'Clipboard is empty!'

---@param text string
function M.set(text)
  vim.fn.setreg(REGISTER, text)
end

---Copies text and says so.
---@param text string
function M.copy(text)
  M.set(text)
  require('nvconf.core.log').info(MSG_COPIED:format(text))
end

---The clipboard's text; nil, with a warning, when it is empty.
---@param opts? { trim?: boolean } trim: without the blanks around it (only blanks: empty)
---@return string?
function M.get(opts)
  local text = vim.fn.getreg(REGISTER)
  if opts and opts.trim then
    text = vim.trim(text)
  end
  if text == '' then
    require('nvconf.core.log').warn(MSG_EMPTY)
    return nil
  end
  return text
end

return M
