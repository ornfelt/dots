-- The config's own statusline (UseCustomStatusline, on by default):
--   " NORMAL | main | init.lua [+]"   ...   "luals | 2/3 | utf-8 | unix | 12:5 "
-- mode, git branch, file name and [+] on the left; LSP clients, word count (text / markdown),
-- tab info, encoding, file format and line:column on the right.
--
-- It is a %{%...%} expression, evaluated in each window with that window's buffer current, so
-- every split shows its own file (B13); the mode only in the current window. The branch comes
-- from parts.branch(), run in the background per buffer (B14, I8).
local parts = require('nvconf.ui.statusline.parts')

local M = {}

local EXPR = "%{%v:lua.require'nvconf.ui.statusline.custom'.render()%}"
local SEP = ' | '
local NO_NAME = require('nvconf.core.constants').NO_NAME
local MODIFIED = '[+]'
local LINE_COL = '%l:%c'
local MODES = {
  n = 'NORMAL',
  i = 'INSERT',
  v = 'VISUAL',
  V = 'V-LINE',
  ['\22'] = 'V-BLOCK',
  c = 'COMMAND',
  R = 'REPLACE',
  t = 'TERMINAL',
}

---@return boolean
local function is_current_window()
  return vim.api.nvim_get_current_win() == tonumber(vim.g.actual_curwin)
end

---The statusline of the window being drawn.
---@return string
function M.render()
  local left = {}
  if is_current_window() then
    local mode = vim.fn.mode()
    table.insert(left, MODES[mode] or mode)
  end
  local branch = parts.branch()
  if branch ~= '' then
    table.insert(left, parts.escape(branch))
  end
  local filename = vim.fn.expand('%:t')
  table.insert(left, parts.escape(filename ~= '' and filename or NO_NAME) .. ' ' .. (vim.bo.modified and MODIFIED or ''))

  local right = {}
  for _, part in ipairs({ parts.lsp_names(), parts.words(), parts.tab_info() }) do
    if part ~= '' then
      table.insert(right, parts.escape(part))
    end
  end
  table.insert(right, parts.encoding())
  table.insert(right, vim.bo.fileformat)
  table.insert(right, LINE_COL)

  return ' ' .. table.concat(left, SEP) .. '%=' .. ' ' .. table.concat(right, SEP) .. ' '
end

function M.setup()
  parts.watch({
    branch = true,
    on_update = function()
      vim.cmd.redrawstatus({ bang = true })
    end,
  })
  vim.o.statusline = EXPR
end

return M
