-- Three ways to start a :substitute with part of it typed already, each leaving the command line
-- open to finish: the word under the cursor in the whole file, a substitution over the selected
-- lines, and the selected text in the whole file.
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local ESC = vim.keycode('<Esc>')
local VISUAL_MODES = { v = true, V = true, ['\22'] = true }
-- the separator the two visual maps' :s commands use
local SEP = ','

---Leaves visual mode, then types cmd on the command line, as it is: a <CR> in the text is not
---read as Enter, and a multibyte character's bytes are not read as special keys. Put before
---keys already typed ahead, so they go to the command line after it.
---@param cmd string
local function type_command(cmd)
  vim.api.nvim_feedkeys(ESC .. cmd, 'ni', true)
end

---`:<first>,<last>s,` for the selected lines: type pattern,replacement,flags.
function M.substitute_in_lines()
  local first, last = vim.fn.line('v'), vim.fn.line('.')
  if first > last then
    first, last = last, first
  end
  type_command((':%d,%ds%s'):format(first, last, SEP))
end

---The pattern for text as it is: very nomagic (\V), so only \ and the separator are escaped (B98:
---regex characters acted and a , ended the pattern); line breaks become \n.
---@param text string
---@return string
function M.literal_pattern(text)
  return '\\V' .. vim.fn.escape(text, '\\' .. SEP):gsub('\n', '\\n')
end

---`:%s,<selection>,` for the selected text, trimmed: type the replacement (and ,flags).
function M.replace_selection()
  local mode = vim.fn.mode()
  if not VISUAL_MODES[mode] then
    require('nvconf.core.log').warn('Replacing the selection works in visual mode only')
    return
  end
  -- read off the buffer: yanking would overwrite a register
  local text = table.concat(vim.fn.getregion(vim.fn.getpos('v'), vim.fn.getpos('.'), { type = mode }), '\n')
  type_command((':%%s%s%s%s'):format(SEP, M.literal_pattern(vim.trim(text)), SEP))
end

function M.setup()
  -- the command line stays visible to finish: not silent
  keymap.map('<leader>r', [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]], { silent = false, desc = 'Replace the word under the cursor in the file (:%s/\\<word\\>/word/gI)' })
  keymap.map('<leader>R', M.substitute_in_lines, { mode = flags.mode.X, desc = 'Substitute in the selected lines (:<first>,<last>s,)' })
  keymap.map('<leader>r', M.replace_selection, { mode = flags.mode.X, desc = 'Replace the selected text in the file (:%s,\\V<text>,)' })
end

return M
