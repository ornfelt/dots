-- The tabline: one label per tab, "1:name" the way tmux names its windows, the same tabline nvcs
-- draws (its UI/Renderer.cs DrawTabLine).
--   - name: the file name of the tab's current window, not its path; a directory's name for an
--     oil buffer ("oil:///home/me/src/" -> "src")
--   - cut to 12 cells, keeping the end behind a "…" ("…ng_file.txt")
--   - " [+]" behind it when that buffer is modified
--   - the "1:" only with the ShowTabIndex setting (vim.g.tabline_show_index, which nvcs reads)
-- Names keep their 12 cells however many tabs there are (nvim's own tabline squeezes them into
-- equal shares); when the tabs do not fit, the row starts late enough to keep the current tab on
-- screen, where nvim's stops at the edge.
local M = {}

local MAX_TITLE = 12
local ELLIPSIS = '…'
local MODIFIED = ' [+]'
local NO_NAME, QUICKFIX = require('nvconf.core.constants').NO_NAME, '[Quickfix List]'
local HL_SEL, HL_TAB, HL_FILL = '%#TabLineSel#', '%#TabLine#', '%#TabLineFill#'
local EXPR = "%!v:lua.require'nvconf.ui.tabline'.render()"

---@param s string
---@return integer
local function cells(s)
  return vim.fn.strdisplaywidth(s)
end

---The end of name that fits in room cells, a "…" standing in for the rest.
---@param name string
---@param room integer
---@return string
function M.keep_end(name, room)
  if cells(name) <= room then
    return name
  end
  if room <= 1 then
    return room == 1 and ELLIPSIS or ''
  end
  local start = vim.fn.strchars(name)
  local used = cells(ELLIPSIS)
  while start > 0 do
    local w = cells(vim.fn.strcharpart(name, start - 1, 1))
    if used + w > room then
      break
    end
    used = used + w
    start = start - 1
  end
  return ELLIPSIS .. vim.fn.strcharpart(name, start)
end

---A buffer's title: its file or dir name, cut to MAX_TITLE cells.
---@param buf integer
---@return string
function M.title(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' then
    return vim.bo[buf].buftype == 'quickfix' and QUICKFIX or NO_NAME
  end
  local trimmed = name:gsub('[/\\]+$', '')
  return M.keep_end(trimmed:match('[^/\\]+$') or name, MAX_TITLE)
end

---The 'tabline' text.
---@return string
function M.render()
  local show_index = vim.g.tabline_show_index == true or vim.g.tabline_show_index == 1
  local n, cur, width = vim.fn.tabpagenr('$'), vim.fn.tabpagenr(), vim.o.columns
  local labels, span = {}, 0
  for i = 1, n do
    local buf = vim.fn.tabpagebuflist(i)[vim.fn.tabpagewinnr(i)]
    labels[i] = (show_index and (' ' .. i .. ':') or ' ') .. M.title(buf) .. (vim.bo[buf].modified and MODIFIED or '') .. ' '
    if i <= cur then
      span = span + cells(labels[i])
    end
  end
  local first = 1
  while first < cur and span > width do
    span = span - cells(labels[first])
    first = first + 1
  end
  -- only what fits is handed over, the last label cut at the edge, so nvim never truncates the
  -- line itself (it would cut from the start)
  local parts, col = {}, 0
  for i = first, n do
    if col >= width then
      break
    end
    local label = labels[i]
    if col + cells(label) > width then
      label = vim.fn.strcharpart(label, 0, width - col)
    end
    col = col + cells(label)
    table.insert(parts, '%' .. i .. 'T' .. (i == cur and HL_SEL or HL_TAB) .. label:gsub('%%', '%%%%'))
  end
  return table.concat(parts) .. HL_FILL .. '%T'
end

function M.setup()
  vim.o.tabline = EXPR
end

return M
