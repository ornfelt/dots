-- :FindCustomTypes: the type declarations of the buffer (classes, structs, enums, interfaces,
-- records, typedefs, ...) and every use of each, with what the use is (parameter, base type, new
-- expression, ...), in a [CustomTypes] split; run again, the split is reused (B35). With ! the
-- same goes to the quickfix list instead.
local M = {}

local REPORT_NAME = '[CustomTypes]'
local QF_TITLE = 'FindCustomTypes'
local RULE = ('-'):rep(70)
local DECLARATION = 'DECLARATION'
local IDENTIFIERS = { identifier = true, type_identifier = true }

-- per treesitter language: declaration node type -> the field that holds its name
local DECLARATIONS = {
  c_sharp = {
    enum_declaration = 'name',
    struct_declaration = 'name',
    class_declaration = 'name',
    interface_declaration = 'name',
    delegate_declaration = 'name',
    record_declaration = 'name',
  },
  java = { class_declaration = 'name', interface_declaration = 'name', enum_declaration = 'name', record_declaration = 'name' },
  -- C / C++: typedefs and `using` aliases too; struct / enum / class / union only with a body,
  -- else `struct Foo *p` counted as a declaration (B34)
  cpp = {
    class_specifier = 'name',
    struct_specifier = 'name',
    enum_specifier = 'name',
    union_specifier = 'name',
    type_definition = 'declarator',
    alias_declaration = 'name',
  },
  c = { struct_specifier = 'name', enum_specifier = 'name', union_specifier = 'name', type_definition = 'declarator' },
  rust = { struct_item = 'name', enum_item = 'name', type_item = 'name', trait_item = 'name', union_item = 'name' },
  go = { type_spec = 'name' },
  python = { class_definition = 'name' },
  typescript = {
    class_declaration = 'name',
    abstract_class_declaration = 'name',
    interface_declaration = 'name',
    type_alias_declaration = 'name',
    enum_declaration = 'name',
  },
  javascript = { class_declaration = 'name' },
  tsx = {
    class_declaration = 'name',
    abstract_class_declaration = 'name',
    interface_declaration = 'name',
    type_alias_declaration = 'name',
    enum_declaration = 'name',
  },
  lua = {}, -- no type declarations
}

-- C / C++ specifiers: a declaration only with a body
local SPECIFIERS = { class_specifier = true, struct_specifier = true, enum_specifier = true, union_specifier = true }

-- what a use is, by its parent node's type (else the type with spaces)
local CONTEXTS = {
  parameter = 'parameter',
  variable_declarator = 'variable',
  local_variable_type = 'local var type',
  base_list = 'base type',
  attribute = 'attribute',
  object_creation_expression = 'new expression',
  cast_expression = 'cast',
  type_of_expression = 'typeof',
  is_expression = 'is-check',
  is_pattern_expression = 'is-check',
  as_expression = 'as-cast',
  argument = 'argument',
  member_access_expression = 'member access',
  invocation_expression = 'invocation',
  field_declaration = 'field/property type',
  property_declaration = 'field/property type',
  method_declaration = 'return type',
  function_declaration = 'return type',
  array_type = 'array element type',
  nullable_type = 'nullable type',
}

-- the parts of a declaration node type left out of its kind: class_declaration -> class,
-- type_definition (a typedef) -> type
local KIND_SUFFIXES = { '_declaration', '_specifier', '_item', '_definition' }

---@param node TSNode
---@return boolean
local function has_body(node)
  return node:field('body')[1] ~= nil
end

---The node naming a declaration: the field's node, or for a typedef's declarator (`*Ptr`,
---`(*cb)(int)`) the type identifier inside it.
---@param node TSNode
---@param field string
---@return TSNode?
local function name_node(node, field)
  local n = node:field(field)[1]
  while n and not IDENTIFIERS[n:type()] do
    local inner
    for child in n:iter_children() do
      if child:named() and (IDENTIFIERS[child:type()] or child:type():find('declarator')) then
        inner = child
        break
      end
    end
    n = inner
  end
  return n
end

---@param t string
---@return string
local function kind_of(t)
  for _, suffix in ipairs(KIND_SUFFIXES) do
    t = t:gsub(suffix .. '$', '')
  end
  return t
end

---@param node TSNode
---@param fn fun(node: TSNode)
local function walk(node, fn)
  fn(node)
  for child in node:iter_children() do
    walk(child, fn)
  end
end

---@param decls table<string, string>
---@param node TSNode
---@return boolean
local function is_declaration(decls, node)
  local t = node:type()
  return decls[t] ~= nil and (not SPECIFIERS[t] or has_body(node))
end

---@class nvconf.TypeDecl
---@field name string
---@field kind string
---@field row integer 0-based
---@field col integer

---@class nvconf.TypeUse
---@field row integer
---@field col integer
---@field context string

---The declarations (first one per name) and every use of their names.
---@param buf integer
---@param lang string
---@param root TSNode
---@return table<string, nvconf.TypeDecl>, table<string, nvconf.TypeUse[]>
function M.collect(buf, lang, root)
  local decls = DECLARATIONS[lang] or {}
  local declarations = {}
  walk(root, function(node)
    if is_declaration(decls, node) then
      local n = name_node(node, decls[node:type()])
      local name = n and vim.treesitter.get_node_text(n, buf)
      if name and name ~= '' and not declarations[name] then
        local row, col = n:range()
        declarations[name] = { name = name, kind = kind_of(node:type()), row = row, col = col }
      end
    end
  end)
  local uses = {}
  for name in pairs(declarations) do
    uses[name] = {}
  end
  walk(root, function(node)
    if IDENTIFIERS[node:type()] then
      local name = vim.treesitter.get_node_text(node, buf)
      if uses[name] then
        local row, col = node:range()
        local parent = node:parent()
        local context
        if not parent then
          context = 'unknown'
        elseif is_declaration(decls, parent) or parent:type() == 'type_definition' then
          context = DECLARATION
        else
          context = CONTEXTS[parent:type()] or (parent:type():gsub('_', ' '))
        end
        table.insert(uses[name], { row = row, col = col, context = context })
      end
    end
  end)
  return declarations, uses
end

---@param opts { quickfix?: boolean }
function M.run(opts)
  local log = require('nvconf.core.log')
  local ts = require('nvconf.treesitter')
  local buf = vim.api.nvim_get_current_buf()
  local lang = ts.lang(buf)
  if not (lang and DECLARATIONS[lang]) then
    log.warn(("FindCustomTypes: unsupported filetype '%s'"):format(vim.bo[buf].filetype))
    return
  end
  local root = ts.root(buf, lang)
  if not root then
    log.error(("FindCustomTypes: could not get parser for '%s'"):format(lang))
    return
  end
  local declarations, uses = M.collect(buf, lang, root)
  if vim.tbl_isempty(declarations) then
    log.info('FindCustomTypes: no custom type declarations found.')
    return
  end

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local fname = vim.api.nvim_buf_get_name(buf)
  local out, qf = {}, {}
  local function text_at(row)
    return vim.trim(lines[row + 1] or '')
  end

  local decl_list = vim.tbl_values(declarations)
  table.sort(decl_list, function(a, b)
    return a.row < b.row
  end)
  vim.list_extend(out, { '', 'File: ' .. (fname ~= '' and fname or require('nvconf.core.constants').NO_NAME), '' })
  vim.list_extend(out, { ('>> Custom Type Declarations (%d)'):format(#decl_list), RULE })
  for _, d in ipairs(decl_list) do
    table.insert(out, ('  %-38s [%s]  line %d, col %d'):format(d.name, d.kind, d.row + 1, d.col + 1))
    table.insert(out, '    ' .. text_at(d.row))
    table.insert(qf, { bufnr = buf, lnum = d.row + 1, col = d.col + 1, text = ('[DECL:%s] %s'):format(d.kind, d.name) })
  end

  local names = vim.tbl_keys(uses)
  table.sort(names)
  local total = 0
  for _, name in ipairs(names) do
    total = total + #uses[name]
  end
  vim.list_extend(out, { '', ('>> Usages by Type (%d total)'):format(total), RULE })
  for _, name in ipairs(names) do
    local group = uses[name]
    table.sort(group, function(a, b)
      return a.row < b.row
    end)
    table.insert(out, '')
    table.insert(out, ('  %s  (%d occurrence%s)'):format(name, #group, #group ~= 1 and 's' or ''))
    for _, u in ipairs(group) do
      local tag = u.context == DECLARATION and '[declaration]' or ('[' .. u.context .. ']')
      table.insert(out, ('    %5d: col %-4d  %-24s  %s'):format(u.row + 1, u.col + 1, tag, text_at(u.row)))
      table.insert(qf, { bufnr = buf, lnum = u.row + 1, col = u.col + 1, text = ('[%s] %s — %s'):format(name, u.context, text_at(u.row)) })
    end
  end
  table.insert(out, '')

  if opts.quickfix then
    vim.fn.setqflist({}, 'r', { title = QF_TITLE, items = qf })
    vim.cmd('copen')
    log.info(('FindCustomTypes: %d entries in quickfix'):format(#qf))
  else
    local buffers = require('nvconf.core.buffers')
    local report = buffers.scratch(REPORT_NAME, out, { open = buffers.OPEN.VSPLIT, filetype = 'text' })
    vim.fn.win_gotoid(vim.fn.win_findbuf(report)[1]) -- a reused report is shown already: go there
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
  end
end

return M
