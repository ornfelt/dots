-- Treesitter, nvim's built-in side: highlighting started per buffer (none for huge buffers), the
-- node helpers the config's treesitter features share, and their commands (:SkeletonCopy,
-- :FindCustomTypes) and maps (nvconf.treesitter.textobjects). Installing and updating the parsers
-- is the plugin's part: nvconf.plugins.setup.treesitter (nvim-treesitter `main`) installs PARSERS;
-- nvconf.plugins.setup.textobjects adds the query text objects (af, if, ...).
local au = require('nvconf.core.autocmd')
local command = require('nvconf.core.command')

local M = {}

-- the parsers every PC gets (nvconf.plugins.setup.treesitter installs the missing ones)
M.PARSERS = {
  'bash',
  'c',
  'c_sharp',
  'cpp',
  'css',
  'go',
  'graphql',
  'html',
  'java',
  'javascript',
  'jsdoc',
  'json',
  'lua',
  'markdown',
  'markdown_inline',
  'php',
  'python',
  'query',
  'regex',
  'rust',
  'scss',
  'sql',
  'tsx',
  'typescript',
  'vim',
  'vimdoc',
  'vue',
  'yaml',
}

-- buffers with more lines get no treesitter (regex syntax only)
M.MAX_LINES = 100000
-- filetypes whose regex syntax runs next to treesitter, as nvim-treesitter master's
-- additional_vim_regex_highlighting did
local REGEX_SYNTAX = { markdown = true }
local GROUP = 'nvconf.treesitter'
local META_ARGS = { 'json', 'meta', 'metadata' }

---Whether a buffer is too big for treesitter.
---@param buf integer
---@return boolean
function M.too_big(buf)
  return vim.api.nvim_buf_line_count(buf) > M.MAX_LINES
end

---The treesitter language of a buffer's filetype (cs -> c_sharp, typescriptreact -> tsx, ...).
---@param buf? integer default the current buffer
---@return string?
function M.lang(buf)
  return vim.treesitter.language.get_lang(vim.bo[buf or 0].filetype)
end

---The buffer's syntax tree root for lang, parsed now; nil when there is no parser for it.
---@param buf integer
---@param lang? string default the buffer's language
---@return TSNode?
function M.root(buf, lang)
  local parser = vim.treesitter.get_parser(buf, lang, { error = false })
  if not parser then
    return nil
  end
  return parser:parse()[1]:root()
end

---The named node at a 0-based position (default the cursor), the tree parsed first; looks into
---injected languages (JS in an HTML script tag).
---@param pos? integer[] { row, col }, 0-based
---@return TSNode?
function M.node_at(pos)
  local buf = vim.api.nvim_get_current_buf()
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    return nil
  end
  parser:parse(true)
  if not pos then
    local cursor = vim.api.nvim_win_get_cursor(0)
    pos = { cursor[1] - 1, cursor[2] }
  end
  return vim.treesitter.get_node({ bufnr = buf, pos = pos, ignore_injections = false })
end

---The first of node and its ancestors whose type is in types (I50).
---@param node TSNode?
---@param types table<string, any> node type -> anything truthy
---@return TSNode?
function M.ancestor(node, types)
  while node and not types[node:type()] do
    node = node:parent()
  end
  return node
end

---Starts treesitter highlighting in a buffer (nothing without a parser or for a huge buffer).
---@param buf integer
function M.start(buf)
  if M.too_big(buf) then
    return
  end
  pcall(vim.treesitter.start, buf)
  local ft = vim.bo[buf].filetype
  if REGEX_SYNTAX[ft] then
    vim.bo[buf].syntax = ft
  end
end

function M.setup()
  au.autocmd('FileType', {
    group = au.augroup(GROUP),
    callback = function(ev)
      M.start(ev.buf)
    end,
    desc = 'Treesitter: start highlighting (not in buffers over MAX_LINES lines)',
  })

  command.command('SkeletonCopy', function(args)
    require('nvconf.treesitter.skeleton').copy({ keep_comments = args.bang, meta = vim.tbl_contains(META_ARGS, args.args:lower()) })
  end, {
    bang = true,
    nargs = '?',
    complete = function()
      return META_ARGS
    end,
    desc = "Copy the buffer with long function bodies replaced by '...'; ! keeps comments, json / meta / metadata adds a JSON header",
  })
  command.command('FindCustomTypes', function(args)
    require('nvconf.treesitter.custom_types').run({ quickfix = args.bang })
  end, { bang = true, desc = 'List the type declarations of the buffer and every use of them; ! fills the quickfix list' })

  require('nvconf.treesitter.textobjects').setup()
end

return M
