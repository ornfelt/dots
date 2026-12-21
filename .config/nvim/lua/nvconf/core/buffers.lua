-- Scratch buffers for output and listings (make output, a file at a git ref, ...), made one way
-- (I53): 'nofile', wiped when hidden, no swap file, never 'modified', so :qa and :wa never trip
-- on them. A name given again reuses its buffer (new content, the same windows) instead of
-- failing with E95.
--
--   local buffers = require('nvconf.core.buffers')
--   local buf = buffers.scratch('Make Output: build', lines)           -- in a split below
--   buffers.append(buf, more)                                         -- streamed output
--   local head = buffers.scratch('HEAD:lua/x.lua', lines, { open = false, filetype = 'lua' })
local M = {}

-- how scratch() shows a new buffer: an Ex command that opens an empty window or tab
M.OPEN = { SPLIT = 'new', VSPLIT = 'vnew', TAB = 'tabnew', HERE = 'enew' }

---@type table<string, integer> the name scratch() was given -> its buffer
local named = {}

---@class nvconf.ScratchOpts
---@field open? string|false an M.OPEN command (default M.OPEN.SPLIT); false: not shown
---@field filetype? string
---@field modifiable? boolean default false: the content is only changed through set() / append()
---@field from? integer the window to open it from, while it is still there (output of a run that
---ended after the user moved on: it opens where the run was started)

---@param buf integer
---@param fn fun()
local function writable(buf, fn)
  local was = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  fn()
  vim.bo[buf].modifiable = was
  vim.bo[buf].modified = false
end

---Replaces a scratch buffer's lines.
---@param buf integer
---@param lines string[]
function M.set(buf, lines)
  writable(buf, function()
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  end)
end

---Appends lines to a scratch buffer (an empty buffer's first line is replaced) and scrolls the
---windows showing it to the end.
---@param buf integer
---@param lines string[]
function M.append(buf, lines)
  if not vim.api.nvim_buf_is_valid(buf) or #lines == 0 then
    return
  end
  writable(buf, function()
    local count = vim.api.nvim_buf_line_count(buf)
    local empty = count == 1 and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ''
    vim.api.nvim_buf_set_lines(buf, empty and 0 or count, -1, false, lines)
  end)
  local last = vim.api.nvim_buf_line_count(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.api.nvim_win_set_cursor(win, { last, 0 })
  end
end

---The scratch buffer a name was given to, while it is still there.
---@param name string
---@return integer?
function M.find(name)
  local buf = named[name]
  if buf and vim.api.nvim_buf_is_valid(buf) then
    return buf
  end
  named[name] = nil
  return nil
end

---Shows buf in a new window that an M.OPEN command opens (the empty buffer it made is dropped).
---@param buf integer
---@param open string an M.OPEN command
function M.show(buf, open)
  vim.cmd(open)
  local empty = vim.api.nvim_get_current_buf()
  vim.api.nvim_win_set_buf(0, buf)
  if empty ~= buf and vim.api.nvim_buf_is_valid(empty) and vim.api.nvim_buf_get_name(empty) == '' then
    pcall(vim.api.nvim_buf_delete, empty, { force = true })
  end
end

---Goes to a window showing buf, in any tab page; false when none does.
---@param buf integer
---@return boolean
function M.focus(buf)
  local wins = vim.fn.win_findbuf(buf)
  return #wins > 0 and vim.fn.win_gotoid(wins[1]) == 1
end

---A scratch buffer holding lines, named name (reused when it exists), shown by opts.open.
---@param name? string
---@param lines? string[]
---@param opts? nvconf.ScratchOpts
---@return integer buf
function M.scratch(name, lines, opts)
  opts = opts or {}
  local buf = name and M.find(name)
  if not buf then
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = 'wipe'
    if name then
      -- a real file of that name can hold it: then the buffer stays unnamed
      if pcall(vim.api.nvim_buf_set_name, buf, name) then
        named[name] = buf
      end
    end
  end
  if opts.filetype then
    vim.bo[buf].filetype = opts.filetype
  end
  M.set(buf, lines or {})
  vim.bo[buf].modifiable = opts.modifiable == true
  local open = opts.open == nil and M.OPEN.SPLIT or opts.open
  if open and #vim.fn.win_findbuf(buf) == 0 then
    if opts.from and vim.api.nvim_win_is_valid(opts.from) then
      vim.api.nvim_set_current_win(opts.from)
    end
    M.show(buf, open)
  end
  return buf
end

return M
