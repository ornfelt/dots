-- In JavaScript / TypeScript buffers, typing the `t` that completes `await` inside a function that
-- is not async yet makes it async: `async ` goes in front of the function (`async function f`,
-- `async () =>`), or of a method's name after its modifiers (`static async foo()`, B125). The `t`
-- itself is typed first in line, so macros and :normal stay in order (B124).
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local TRIGGER = 't'
local TYPED = 'awai' -- the text before the cursor when the trigger completes `await`
local ASYNC = 'async'
local FILETYPES = { 'javascript', 'typescript' }
local FUNCTIONS = {
  arrow_function = true,
  function_declaration = true,
  ['function'] = true, -- the old name of function_expression in tree-sitter-javascript
  function_expression = true,
  generator_function = true,
  generator_function_declaration = true,
  method_definition = true,
}
local GENERATOR_STAR = '*'

---@param node TSNode
---@return boolean
local function is_async(node)
  for child in node:iter_children() do
    if child:type() == ASYNC then
      return true
    end
  end
  return false
end

---Where `async ` goes: a method's name (or its generator `*`), else the function's start.
---@param node TSNode
---@return integer row, integer col
local function insert_at(node)
  if node:type() == 'method_definition' then
    local name = node:field('name')[1]
    if name then
      local prev = name:prev_sibling()
      local at = (prev and prev:type() == GENERATOR_STAR) and prev or name
      local row, col = at:start()
      return row, col
    end
  end
  local row, col = node:start()
  return row, col
end

---Makes the function around the cursor async when the text before the cursor is TYPED; called
---before the trigger key is inserted.
function M.add_async()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local col = cursor[2]
  local line = vim.api.nvim_get_current_line()
  if col < #TYPED or line:sub(col - #TYPED + 1, col) ~= TYPED then
    return
  end
  -- the node of the typed text itself: at the end of a line the cursor is past every node
  local ts = require('nvconf.treesitter')
  local fn = ts.ancestor(ts.node_at({ cursor[1] - 1, col - 1 }), FUNCTIONS)
  if not fn or is_async(fn) then
    return
  end
  local row, at = insert_at(fn)
  vim.api.nvim_buf_set_text(0, row, at, row, at, { ASYNC .. ' ' })
end

local function on_trigger()
  M.add_async()
  -- typed ahead of any pending input, not behind it (B124)
  vim.api.nvim_feedkeys(TRIGGER, 'ni', false)
end

function M.setup()
  keymap.buffer_set('ts_async', {
    { TRIGGER, on_trigger, mode = F.mode.I, desc = 'Type t; completing `await` makes the function around it async' },
  }, { filetypes = FILETYPES })
end

return M
