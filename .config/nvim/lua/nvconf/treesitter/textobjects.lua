-- The config's own treesitter text objects, on nvim's built-in treesitter (no plugin), in visual
-- and operator-pending mode, always linewise (R6: they were the normal-mode maps vif / vaf / vic /
-- vac, which made every `v` wait):
--   iF / aF   the function under the cursor: its body (without the brace lines, with the
--             comments before the body) or all of it
--   iC / aC   the class / struct / interface / ... under the cursor: its body (braces included)
--             or all of it
-- The query text objects (af, if, ac, ic, aS) come from nvim-treesitter-textobjects
-- (nvconf.plugins.setup.textobjects); growing the selection by syntax node is nvim's own `an` /
-- `in` (R5 dropped <leader>tso / <leader>tsi).
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local ts = require('nvconf.treesitter')

local M = {}

local function set(list)
  local s = {}
  for _, v in ipairs(list) do
    s[v] = true
  end
  return s
end

-- function-like node types of the languages the config has parsers for
local FUNCTIONS = set({
  'function', -- generic
  'function_definition', -- c, cpp, python, lua (anonymous)
  'function_declaration', -- c, cpp, go, js, ts, lua
  'function_expression', -- js, ts
  'generator_function_declaration', -- js, ts
  'method_declaration', -- c#, java, go
  'method_definition', -- js, ts
  'constructor_declaration', -- c#, java (N23)
  'local_function_statement', -- c# (N23)
  'function_item', -- rust
  'arrow_function', -- js, ts
  'class_method', -- ruby
})

-- filetypes whose function bodies are { ... }: the selected body leaves out the brace lines (B30)
local BRACE_FILETYPES = set({
  'c',
  'cpp',
  'cs',
  'go',
  'java',
  'javascript',
  'javascriptreact',
  'rust',
  'typescript',
  'typescriptreact',
})

---@param node TSNode
---@return TSNode?
local function body_field(node)
  return node:field('body')[1]
end

---A Go type declaration's type: struct { ... } or interface { ... } (B31).
---@param node TSNode
---@return TSNode?
local function go_type_body(node)
  for child in node:iter_children() do
    if child:type() == 'type_spec' then
      return child:field('type')[1]
    end
  end
end

-- class-like node types per treesitter language, each with the function that finds its body (B31)
local CLASSES = {
  cpp = { class_specifier = body_field, struct_specifier = body_field, union_specifier = body_field },
  c_sharp = {
    class_declaration = body_field,
    struct_declaration = body_field,
    interface_declaration = body_field,
    record_declaration = body_field,
    enum_declaration = body_field,
  },
  java = {
    class_declaration = body_field,
    interface_declaration = body_field,
    enum_declaration = body_field,
    record_declaration = body_field,
  },
  python = { class_definition = body_field },
  go = { type_declaration = go_type_body },
  rust = { struct_item = body_field, enum_item = body_field, trait_item = body_field, impl_item = body_field },
}

local function info(msg)
  require('nvconf.core.log').info(msg)
end

---Selects rows first..last (0-based) linewise; from normal, visual or operator-pending mode (the
---operator then works on the selection).
---@param first integer
---@param last integer
function M.select_lines(first, last)
  local mode = vim.api.nvim_get_mode().mode
  if mode:find('^[vV\22]') then
    vim.cmd('normal! \27')
  end
  -- {n}G jumps without a count trick: V0j selected two lines for a one-line range (B29)
  vim.cmd(('normal! %dGV%dG'):format(first + 1, last + 1))
end

---The function's rows (0-based): all of it, or its body without the brace lines of brace
---languages and with the comments between the signature and the body.
---@param inner boolean
---@return integer? first, integer? last
function M.function_rows(inner)
  local node = ts.ancestor(ts.node_at(), FUNCTIONS)
  if not node then
    info('No function node found.')
    return
  end
  if not inner then
    local first, _, last = node:range()
    return first, last
  end
  local body = body_field(node)
  if not body then
    info('No function body found.')
    return
  end
  local first, _, last = body:range()
  if BRACE_FILETYPES[vim.bo.filetype] then
    local line = vim.api.nvim_buf_get_lines(0, first, first + 1, false)[1] or ''
    if vim.trim(line):sub(-1) == '{' then
      first, last = first + 1, last - 1
    end
  end
  for child in node:iter_children() do
    local row = child:range()
    if child:type():find('comment') and row < first then
      first = row
      break
    end
  end
  if last < first then
    info('The function body is empty.')
    return
  end
  return first, last
end

---The class's rows (0-based): all of it, or its body (braces included).
---@param inner boolean
---@return integer? first, integer? last
function M.class_rows(inner)
  local lang = ts.lang()
  local kinds = lang and CLASSES[lang]
  if not kinds then
    require('nvconf.core.log').warn('iC/aC: unsupported filetype: ' .. vim.bo.filetype)
    return
  end
  local node = ts.ancestor(ts.node_at(), kinds)
  if not node then
    info('No class-like node found under the cursor.')
    return
  end
  local target = node
  if inner then
    target = kinds[node:type()](node)
    if not target then
      info('Class node has no body to select.')
      return
    end
  end
  local first, _, last = target:range()
  return first, last
end

---@param rows fun(inner: boolean): integer?, integer?
---@param inner boolean
---@return fun()
local function selector(rows, inner)
  return function()
    local first, last = rows(inner)
    if first then
      M.select_lines(first, last)
    end
  end
end

function M.setup()
  keymap.map_list({
    { 'iF', selector(M.function_rows, true), desc = 'Text object: the function body, linewise (no brace lines)' },
    { 'aF', selector(M.function_rows, false), desc = 'Text object: the whole function, linewise' },
    { 'iC', selector(M.class_rows, true), desc = 'Text object: the class body, linewise (braces included)' },
    { 'aC', selector(M.class_rows, false), desc = 'Text object: the whole class, linewise' },
  }, { mode = F.mode.XO })
end

return M
