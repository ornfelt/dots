-- nvim-treesitter-textobjects: text objects from the textobjects / locals queries, in visual and
-- operator-pending mode: af / if (a function, linewise / its body), ac / ic (a class, linewise /
-- its body), aS (the local scope: the innermost block around the cursor; on aS, not as, so nvim's
-- "a sentence" stays, B28 / R22). With lookahead, outside
-- an object the next one after the cursor is taken. A linewise object takes the blank lines after
-- it (else before it), as `ap` does; a charwise one the whitespace around it. The plugin sets no
-- maps of its own.
local F = require('nvconf.core.flags')

local M = {}

local QUERY_GROUP = 'textobjects'
local LINEWISE = 'V'

-- key, capture, query group (default QUERY_GROUP), desc
local OBJECTS = {
  { 'af', '@function.outer', desc = 'Text object: a function, linewise with the blank lines around it' },
  { 'if', '@function.inner', desc = 'Text object: the function body' },
  { 'ac', '@class.outer', desc = 'Text object: a class, linewise with the blank lines around it' },
  { 'ic', '@class.inner', desc = 'Text object: the class body' },
  { 'aS', '@local.scope', group = 'locals', desc = 'Text object: the local scope around the cursor (locals query)' },
}

---@param row integer
---@return boolean
local function blank(row)
  return not vim.fn.getline(row):find('%S')
end

---Extends a linewise selection over the blank lines after it, else over those before it. The
---plugin's own whitespace option ran on into the next line's indent, so `daf` deleted the first
---line of the function below too (N25).
local function take_blank_lines()
  local first, last = vim.fn.line('v'), vim.fn.line('.')
  if first > last then
    first, last = last, first
    vim.cmd('normal! o')
  end
  local count = vim.api.nvim_buf_line_count(0)
  local to = last
  while to < count and blank(to + 1) do
    to = to + 1
  end
  if to > last then
    vim.api.nvim_win_set_cursor(0, { to, 0 })
    return
  end
  local from = first
  while from > 1 and blank(from - 1) do
    from = from - 1
  end
  if from < first then
    vim.cmd('normal! o')
    vim.api.nvim_win_set_cursor(0, { from, 0 })
    vim.cmd('normal! o')
  end
end

---Selects a capture of a query group (visual or operator-pending mode).
---@param capture string
---@param group? string default QUERY_GROUP
function M.select(capture, group)
  require('nvim-treesitter-textobjects.select').select_textobject(capture, group or QUERY_GROUP)
  if vim.api.nvim_get_mode().mode == LINEWISE then
    take_blank_lines()
  end
end

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  for _, o in ipairs(OBJECTS) do
    plugin.map(o[1], function()
      M.select(o[2], o.group)
    end, { mode = F.mode.XO, desc = o.desc })
  end
end

function M.setup()
  require('nvim-treesitter-textobjects').setup({
    select = {
      lookahead = true,
      selection_modes = {
        ['@parameter.outer'] = 'v',
        ['@function.outer'] = 'V',
        -- linewise: the README's blockwise '<c-v>' made yac / dac take a column rectangle (B27)
        ['@class.outer'] = 'V',
      },
      -- charwise objects only: linewise ones get their blank lines from take_blank_lines()
      include_surrounding_whitespace = function(opts)
        return opts.selection_mode ~= LINEWISE
      end,
    },
  })
end

return M
