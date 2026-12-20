-- The LSP document symbols of a file in a picker: Enter jumps to one. Telescope's <C-s> opens it
-- for the selected entry's file (nvconf.plugins.setup.telescope).
--
-- A file no window has shown yet gets its language server a moment after it is loaded, so the
-- request waits for the server to attach (up to WAIT_MS). Both answers the protocol allows are
-- read: nested DocumentSymbol (Parent.child names) and flat SymbolInformation (B23), and the
-- symbols of every attached server go into one list.
local M = {}

local METHOD = 'textDocument/documentSymbol'
local WAIT_MS = 5000
local NAME_WIDTH = 50 -- the column the symbol kind starts at
local KIND_HL = 'NvconfSymbolKind'
local KIND_COLOR = '#61AFEF'
local OTHER_KIND = 'Other'
local TITLE = 'Document Symbols: %s'
local GROUP = 'nvconf.picker.symbols'

---@class nvconf.Symbol
---@field name string Parent.child
---@field kind string
---@field line integer 1-based
---@field col integer 0-based byte column

---Flattens a documentSymbol answer: DocumentSymbol[] (children) or SymbolInformation[].
---@param list table[]
---@param parent? string
---@param out? nvconf.Symbol[]
---@return nvconf.Symbol[]
function M.flatten(list, parent, out)
  out = out or {}
  for _, s in ipairs(list) do
    local container = parent or s.containerName
    local name = (container and container ~= '') and (container .. '.' .. s.name) or s.name
    local range = s.selectionRange or s.range or (s.location and s.location.range)
    if range then
      table.insert(out, {
        name = name,
        kind = vim.lsp.protocol.SymbolKind[s.kind] or OTHER_KIND,
        line = range.start.line + 1,
        col = range.start.character,
      })
    end
    if s.children then
      M.flatten(s.children, name, out)
    end
  end
  return out
end

---@param path string
---@param symbols nvconf.Symbol[]
local function show(path, symbols)
  local paths = require('nvconf.core.paths')
  vim.api.nvim_set_hl(0, KIND_HL, { fg = KIND_COLOR, default = true })
  local items = {}
  for _, s in ipairs(symbols) do
    local text = ('%-' .. NAME_WIDTH .. 's %s'):format(s.name, s.kind)
    table.insert(items, {
      text = text,
      value = s,
      path = path,
      lnum = s.line,
      col = s.col + 1,
      hl = { { { #s.name + 1, #text }, KIND_HL } },
    })
  end
  require('nvconf.picker').pick(items, {
    title = TITLE:format(vim.fs.basename(path)),
    preview = true,
    on_choice = function(chosen)
      local s = chosen[1].value
      paths.open(path)
      vim.api.nvim_win_set_cursor(0, { s.line, s.col })
    end,
  })
end

---@param buf integer
---@param path string
local function request(buf, path)
  local log = require('nvconf.core.log')
  local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
  vim.lsp.buf_request_all(buf, METHOD, params, function(results)
    local symbols = {}
    for _, res in pairs(results) do
      if res.err then
        log.warn('document symbols: ' .. (res.err.message or vim.inspect(res.err)))
      elseif type(res.result) == 'table' then
        M.flatten(res.result, nil, symbols)
      end
    end
    if #symbols == 0 then
      log.info('No symbols found in ' .. vim.fs.basename(path))
      return
    end
    show(path, symbols)
  end)
end

---Opens the symbol picker of a file (loaded in a hidden buffer when no window shows it).
---@param path string
function M.open(path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  local function ready()
    return #vim.lsp.get_clients({ bufnr = buf, method = METHOD }) > 0
  end
  if ready() then
    return request(buf, path)
  end
  local au = require('nvconf.core.autocmd')
  local id
  id = au.autocmd('LspAttach', {
    group = au.augroup(GROUP, { clear = false }),
    buffer = buf,
    callback = function()
      if id and ready() then
        au.delete(id)
        id = nil
        request(buf, path)
      end
    end,
    desc = 'Document symbols: wait for the server of a file just loaded',
  })
  vim.defer_fn(function()
    if id then
      au.delete(id)
      id = nil
      require('nvconf.core.log').warn('No language server with document symbols attached to ' .. vim.fs.basename(path))
    end
  end, WAIT_MS)
end

return M
