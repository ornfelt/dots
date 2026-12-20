-- :SkeletonCopy: the buffer as an outline for a prompt or a port, every function body longer than
-- SHORT_BODY_LINES lines replaced by '...', copied to the + register. Comment-only lines go too,
-- unless :SkeletonCopy! keeps them; `:SkeletonCopy json` (or meta / metadata) puts a JSON header
-- first that maps each replaced body to its line in the skeleton.
--
-- skeletonize() works on any lines (no buffer needed), for scripts too:
--   nvim --headless -c "lua local s = require('nvconf.treesitter.skeleton')
--     print(table.concat(s.skeletonize(vim.fn.readfile('x.cs'), 'c_sharp').lines, '\n'))" +qa
local M = {}

local SHORT_BODY_LINES = 3
local PLACEHOLDER = '...'
local META_HEADER = '--- SKELETON METADATA ---'
local SKELETON_HEADER = '--- SKELETON ---'
local CAPTURE = 'func'
local REGISTER = '+'

-- the function-like nodes whose bodies are replaced, per treesitter language
local JS_FUNCTIONS = [[
  (function_declaration) @func
  (function_expression) @func
  (generator_function_declaration) @func
  (generator_function) @func
  (method_definition) @func
  (arrow_function) @func
]] -- function_expression and the generators: callbacks kept their bodies (B33)
M.queries = {
  c = '(function_definition) @func',
  cpp = '(function_definition) @func',
  c_sharp = [[
    (method_declaration) @func
    (constructor_declaration) @func
    (destructor_declaration) @func
    (operator_declaration) @func
    (conversion_operator_declaration) @func
    (local_function_statement) @func
    (property_declaration) @func
    (indexer_declaration) @func
  ]],
  python = '(function_definition) @func',
  go = '(method_declaration) @func (function_declaration) @func',
  rust = '(function_item) @func',
  lua = '(function_declaration) @func (function_definition) @func',
  java = '(method_declaration) @func (constructor_declaration) @func',
  javascript = JS_FUNCTIONS,
  typescript = JS_FUNCTIONS,
  tsx = JS_FUNCTIONS,
}

-- the comment nodes of each language (default COMMENT)
local COMMENT = '(comment) @c'
local COMMENTS = {
  rust = '[(line_comment) (block_comment)] @c',
  java = '[(line_comment) (block_comment)] @c',
}

---The languages :SkeletonCopy handles, sorted.
---@return string[]
function M.languages()
  local list = vim.tbl_keys(M.queries)
  table.sort(list)
  return list
end

---A function node's body: its body field, else a block child, else a C# `=> expr` clause.
---@param node TSNode
---@return TSNode?
function M.body(node)
  local body = node:field('body')[1]
  if body then
    return body
  end
  for _, kind in ipairs({ 'block', 'arrow_expression_clause' }) do
    for child in node:iter_children() do
      if child:named() and child:type() == kind then
        return child
      end
    end
  end
end

---@class nvconf.SkeletonRange
---@field sr integer start row, 0-based
---@field sc integer start column, 0-based
---@field er integer end row
---@field ec integer end column, exclusive

---@param a nvconf.SkeletonRange
---@param b nvconf.SkeletonRange
---@return boolean
local function contains(a, b)
  local starts = a.sr < b.sr or (a.sr == b.sr and a.sc <= b.sc)
  local ends = a.er > b.er or (a.er == b.er and a.ec >= b.ec)
  return starts and ends
end

---Splits the ranges into the outer ones and those inside another, both sorted by position.
---@param ranges nvconf.SkeletonRange[]
---@return nvconf.SkeletonRange[] outer, nvconf.SkeletonRange[] nested
local function separate(ranges)
  table.sort(ranges, function(a, b)
    if a.sr ~= b.sr then
      return a.sr < b.sr
    end
    if a.sc ~= b.sc then
      return a.sc < b.sc
    end
    return a.er > b.er or (a.er == b.er and a.ec > b.ec)
  end)
  local outer, nested = {}, {}
  for _, r in ipairs(ranges) do
    local inside = false
    for _, o in ipairs(outer) do
      inside = inside or contains(o, r)
    end
    table.insert(inside and nested or outer, r)
  end
  return outer, nested
end

---The 0-based rows that hold nothing but comments, from the syntax tree: a `*` that starts a
---line of code is no comment, a block comment's middle lines are (N24).
---@param root TSNode
---@param source string
---@param lines string[]
---@param lang string
---@return table<integer, true>
local function comment_rows(root, source, lines, lang)
  local query = vim.treesitter.query.parse(lang, COMMENTS[lang] or COMMENT)
  local rows = {}
  for _, node in query:iter_captures(root, source) do
    local sr, sc, er, ec = node:range()
    if ec == 0 and er > sr then -- a comment that ends with its newline
      er = er - 1
      ec = #lines[er + 1]
    end
    if not lines[sr + 1]:sub(1, sc):find('%S') and not lines[er + 1]:sub(ec + 1):find('%S') then
      for r = sr, er do
        rows[r] = true
      end
    end
  end
  return rows
end

---@class nvconf.SkeletonOpts
---@field remove_comments? boolean default true
---@field include_meta? boolean default false: no meta in the result
---@field skip_short? boolean default false: keep bodies of SHORT_BODY_LINES lines or fewer
---@field source_path? string the file named in the meta

---@class nvconf.SkeletonMeta
---@field file string? nil: the lines have no file (null in the JSON)
---@field language string
---@field original_line_count integer
---@field skeleton_line_count integer
---@field comments_removed boolean
---@field replacements { original_start: integer, original_end: integer, skeleton_line: integer|userdata }[] vim.NIL: nested

---The lines with the function bodies replaced. Errors for a language without a query or parser.
---@param lines string[]
---@param lang string a treesitter language (c_sharp, tsx, ...)
---@param opts? nvconf.SkeletonOpts
---@return { lines: string[], meta: nvconf.SkeletonMeta? }
function M.skeletonize(lines, lang, opts)
  opts = opts or {}
  local remove_comments = opts.remove_comments ~= false
  local qstr = M.queries[lang]
  if not qstr then
    error('no skeleton query for the treesitter language ' .. lang)
  end
  local source = table.concat(lines, '\n')
  local root = vim.treesitter.get_string_parser(source, lang):parse()[1]:root()
  local query = vim.treesitter.query.parse(lang, qstr)

  local ranges = {}
  for id, node in query:iter_captures(root, source) do
    local body = query.captures[id] == CAPTURE and M.body(node)
    if body then
      local sr, sc, er, ec = body:range()
      if not opts.skip_short or er - sr + 1 > SHORT_BODY_LINES then
        table.insert(ranges, { sr = sr, sc = sc, er = er, ec = ec })
      end
    end
  end
  local outer, nested = separate(ranges)

  -- each output line remembers its source row; a replaced body becomes one line: the text
  -- before the body, the placeholder, the text after it (`const f = () => ...;`)
  local out = {}
  for i, text in ipairs(lines) do
    out[i] = { text = text, row = i - 1 }
  end
  -- bottom-up, so the rows above a replacement keep their place
  for i = #outer, 1, -1 do
    local r = outer[i]
    local first, last = out[r.sr + 1], out[r.er + 1]
    if first and last then
      local prefix = first.text:sub(1, r.sc)
      local suffix = last.text:sub(r.ec + 1) -- from the column after the body (B32)
      -- a later body on the last line is already '...' in its text: the entry takes over its
      -- number for the meta
      local entry = { text = prefix .. PLACEHOLDER .. suffix, row = r.sr, bodies = { i } }
      vim.list_extend(entry.bodies, last.bodies or {})
      for _ = r.sr + 1, r.er + 1 do
        table.remove(out, r.sr + 1)
      end
      table.insert(out, r.sr + 1, entry)
    end
  end

  local drop = remove_comments and comment_rows(root, source, lines, lang) or {}
  local result, body_line = {}, {}
  for _, e in ipairs(out) do
    if e.bodies or not drop[e.row] then
      table.insert(result, e.text)
      for _, b in ipairs(e.bodies or {}) do
        body_line[b] = #result
      end
    end
  end

  local meta
  if opts.include_meta then
    local replacements = {}
    for i, r in ipairs(outer) do
      table.insert(replacements, { original_start = r.sr + 1, original_end = r.er + 1, skeleton_line = body_line[i] or vim.NIL })
    end
    for _, r in ipairs(nested) do
      table.insert(replacements, { original_start = r.sr + 1, original_end = r.er + 1, skeleton_line = vim.NIL })
    end
    table.sort(replacements, function(a, b)
      return a.original_start < b.original_start
    end)
    meta = {
      file = opts.source_path,
      language = lang,
      original_line_count = #lines,
      skeleton_line_count = #result,
      comments_removed = remove_comments,
      replacements = replacements,
    }
  end
  return { lines = result, meta = meta }
end

---The meta as pretty-printed JSON lines, in a fixed key order.
---@param meta nvconf.SkeletonMeta
---@return string[]
function M.format_meta_json_lines(meta)
  local json = {
    '{',
    ('  "file": %s,'):format(vim.json.encode(meta.file or vim.NIL)),
    ('  "language": "%s",'):format(meta.language),
    ('  "original_line_count": %d,'):format(meta.original_line_count),
    ('  "skeleton_line_count": %d,'):format(meta.skeleton_line_count),
    ('  "comments_removed": %s,'):format(tostring(meta.comments_removed)),
    '  "replacements": [',
  }
  for i, r in ipairs(meta.replacements) do
    local line = r.skeleton_line == vim.NIL and 'null' or tostring(r.skeleton_line)
    table.insert(json, ('    {"original_start": %d, "original_end": %d, "skeleton_line": %s}%s'):format(r.original_start, r.original_end, line, i < #meta.replacements and ',' or ''))
  end
  vim.list_extend(json, { '  ]', '}' })
  return json
end

---The text :SkeletonCopy copies: the meta header (when there is meta), then the skeleton.
---@param result { lines: string[], meta: nvconf.SkeletonMeta? }
---@return string
function M.format_combined_text(result)
  local parts = {}
  if result.meta then
    table.insert(parts, META_HEADER)
    vim.list_extend(parts, M.format_meta_json_lines(result.meta))
    table.insert(parts, SKELETON_HEADER)
  end
  vim.list_extend(parts, result.lines)
  return table.concat(parts, '\n')
end

---:SkeletonCopy on the current buffer: bodies of more than SHORT_BODY_LINES lines replaced.
---@param opts { keep_comments?: boolean, meta?: boolean }
function M.copy(opts)
  local log = require('nvconf.core.log')
  local lang = require('nvconf.treesitter').lang()
  if not (lang and M.queries[lang]) then
    log.warn((':SkeletonCopy handles %s (got filetype %q)'):format(table.concat(M.languages(), ', '), vim.bo.filetype))
    return
  end
  local name = vim.api.nvim_buf_get_name(0)
  local ok, result = pcall(M.skeletonize, vim.api.nvim_buf_get_lines(0, 0, -1, false), lang, {
    remove_comments = not opts.keep_comments,
    include_meta = opts.meta,
    skip_short = true,
    source_path = name ~= '' and require('nvconf.core.paths').normalize(name) or nil,
  })
  if not ok then
    log.error('SkeletonCopy failed: ' .. tostring(result))
    return
  end
  vim.fn.setreg(REGISTER, M.format_combined_text(result))
  log.info(('Buffer skeleton %s%scopied to clipboard'):format(opts.keep_comments and '' or '(no comments) ', opts.meta and '(with JSON metadata) ' or ''))
end

return M
