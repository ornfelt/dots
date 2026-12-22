-- "Close a tab, reopen it": <M-q> closes the window like :q, and when that is the only window of a
-- tab (other tabs left) it remembers the tab's file and cursor first, so <M-T> reopens it where it
-- was, at its old position. One level: a second close replaces the record.
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')

local M = {}

-- buffers that cannot be written: nothing to save first, :q does not stop for them
local UNWRITABLE = { nofile = true, nowrite = true, terminal = true, prompt = true }
local NO_NAME = require('nvconf.core.constants').NO_NAME
local MSG_UNSAVED = 'There are unsaved changes in: %s. Save first or use :q! manually.'
local MSG_NOTHING = 'No closed tab to restore.'

---@class nvconf.ClosedTab
---@field index integer the tab's number when it was closed
---@field buffers { name: string, position: integer[] }[]

---@type nvconf.ClosedTab?
local last_closed

---The first buffer :q would stop for (modified and writable), hidden ones included.
---@return integer?
local function modified_buffer()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and not UNWRITABLE[vim.bo[buf].buftype] and vim.bo[buf].modified then
      return buf
    end
  end
  return nil
end

---The record a close leaves (exposed for the tests).
---@return nvconf.ClosedTab?
function M.last_closed()
  return last_closed
end

---Closes the window; a tab of one window (others left) is remembered first. In the last window of
---the last tab with a modified buffer it warns instead of failing like :q.
function M.close()
  local tabs = vim.fn.tabpagenr('$')
  local windows = vim.api.nvim_tabpage_list_wins(0)
  local buf = modified_buffer()
  if buf and tabs <= 1 and #windows == 1 then
    local name = vim.api.nvim_buf_get_name(buf)
    require('nvconf.core.log').warn(MSG_UNSAVED:format(name ~= '' and name or NO_NAME))
    return
  end
  if tabs <= 1 or #windows > 1 then
    vim.cmd.quit()
    return
  end
  local list = {}
  for _, win in ipairs(windows) do
    local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
    -- a [No Name] buffer has nothing to reopen
    if name ~= '' then
      table.insert(list, { name = name, position = vim.api.nvim_win_get_cursor(win) })
    end
  end
  -- a tab with nothing to reopen leaves the earlier record alone
  if #list > 0 then
    last_closed = { index = vim.fn.tabpagenr(), buffers = list }
  end
  vim.cmd.tabclose()
end

---Reopens the last closed tab at its old position (capped at the tabs there are now), the cursor
---where it was (the line capped at the file's length), then forgets it.
function M.restore()
  if not last_closed or #last_closed.buffers == 0 then
    require('nvconf.core.log').info(MSG_NOTHING)
    return
  end
  -- [N]tabnew opens after tab N, 0tabnew before the first
  local after = math.min(last_closed.index - 1, vim.fn.tabpagenr('$'))
  vim.cmd(after .. 'tabnew')
  for _, b in ipairs(last_closed.buffers) do
    paths.open(b.name)
    local line = math.min(b.position[1], vim.api.nvim_buf_line_count(0))
    vim.api.nvim_win_set_cursor(0, { line, b.position[2] })
  end
  last_closed = nil
end

function M.setup()
  keymap.map('<M-q>', M.close, { desc = 'Close the window; a one-window tab is remembered for <M-T>' })
  keymap.map('<M-T>', M.restore, { desc = 'Reopen the tab <M-q> closed last, at its old position and cursor' })
end

return M
