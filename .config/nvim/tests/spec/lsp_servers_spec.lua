-- Every language server of nvconf.lsp.servers that is enabled on this PC, on its project under
-- tests/fixtures/lsp/: the client attaches, hover at the symbol's last use shows something, and
-- go to definition lands on the symbol's first line. A server that is not enabled here (not
-- installed, off by a setting or the OS) is reported as skipped.
--
--   tests/run.sh lsp_servers                          -- all of them
--   NVCONF_LSP_SERVERS=gopls,clangd tests/run.sh lsp_servers
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local servers = require('nvconf.lsp.servers')
local lsp = require('nvconf.lsp')

local FIXTURES = vim.env.NVCONF_TEST_ROOT .. '/fixtures/lsp'
local DEFAULT_TIMEOUT_MS = 30000
local POLL_MS = 200
local REQUEST_MS = 5000
local ONLY = vim.env.NVCONF_LSP_SERVERS

---@param name string
---@return boolean
local function wanted(name)
  return not ONLY or vim.tbl_contains(vim.split(ONLY, ',', { trimempty = true }), name)
end

---The file of a check the server takes (its filetypes may depend on a setting).
---@param s nvconf.ServerDef
---@return string?
local function check_file(s)
  local files = type(s.check.file) == 'table' and s.check.file or { s.check.file }
  local fts = (vim.lsp.config[s.name] or {}).filetypes or {}
  for _, f in ipairs(files) do
    local path = vim.fs.joinpath(FIXTURES, s.check.dir, f)
    if vim.tbl_contains(fts, vim.filetype.match({ filename = path }) or '') then
      return path
    end
  end
  return nil
end

---The 0-based lines of the symbol's first and last use, and the column of the last.
---@param buf integer
---@param symbol string
---@return integer def, integer use, integer col
local function positions(buf, symbol)
  local def, use, col
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local c = line:find(symbol, 1, true)
    if c then
      def = def or (i - 1)
      use, col = i - 1, c - 1
    end
  end
  return def, use, col
end

---Sends a request until the result passes ok or the time is up.
---@return any result
local function request_until(client, buf, method, params, timeout, ok)
  local result
  vim.wait(timeout, function()
    local res = client:request_sync(method, params, REQUEST_MS, buf)
    result = res and res.result
    return ok(result)
  end, POLL_MS)
  return result
end

---@param r any a definition result
---@return { uri: string, line: integer }[]
local function locations(r)
  if type(r) ~= 'table' then
    return {}
  end
  if r.uri or r.targetUri then
    r = { r }
  end
  local out = {}
  for _, l in ipairs(r) do
    local range = l.targetSelectionRange or l.range
    table.insert(out, { uri = l.targetUri or l.uri, line = range and range.start.line })
  end
  return out
end

---@param r any a hover result
---@return boolean
local function has_hover(r)
  if type(r) ~= 'table' or r.contents == nil then
    return false
  end
  local c = r.contents
  if type(c) == 'string' then
    return c ~= ''
  end
  if c.value then
    return c.value ~= ''
  end
  return #c > 0
end

---@param s nvconf.ServerDef
local function check(s)
  local timeout = s.check.timeout_ms or DEFAULT_TIMEOUT_MS
  local path = check_file(s)
  if not path then
    t.skip(s.name, 'no check file of its filetypes')
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
  local buf = vim.api.nvim_get_current_buf()
  local client
  t.it('attaches to ' .. vim.fs.basename(path), function()
    vim.wait(timeout, function()
      client = vim.lsp.get_clients({ bufnr = buf, name = s.name })[1]
      return client ~= nil and client.initialized
    end, POLL_MS)
    t.truthy(client and client.initialized, s.name .. ' attached')
  end)
  if client and s.check.symbol then
    local def, use, col = positions(buf, s.check.symbol)
    local params = {
      textDocument = vim.lsp.util.make_text_document_params(buf),
      position = { line = use, character = col },
    }
    t.it('hover at ' .. s.check.symbol, function()
      local r = request_until(client, buf, 'textDocument/hover', params, timeout, has_hover)
      t.truthy(has_hover(r), 'hover result ' .. vim.inspect(r))
    end)
    t.it('go to definition of ' .. s.check.symbol, function()
      local r = request_until(client, buf, 'textDocument/definition', params, timeout, function(res)
        return #locations(res) > 0
      end)
      local found = false
      for _, l in ipairs(locations(r)) do
        if vim.uri_to_fname(l.uri) == vim.uv.fs_realpath(path) or vim.uri_to_fname(l.uri) == path then
          found = found or l.line == def
        end
      end
      t.truthy(found, ('definition on line %d of %s: %s'):format(def + 1, path, vim.inspect(r)))
    end)
  end
  if client then
    client:stop(true)
  end
  vim.cmd('silent! bwipeout! ' .. buf)
end

t.describe('lsp servers', function()
  local states = {}
  for _, line in ipairs(lsp.status()) do
    local state, name = line:match('^(%S+)%s+(%S+)')
    states[name or ''] = state
  end
  for _, s in ipairs(servers.list) do
    if s.check and wanted(s.name) then
      t.describe(s.name, function()
        if states[s.name] ~= lsp.STATE.READY then
          t.skip('check', (states[s.name] or 'unknown') .. ' here (:LspServers says why)')
        else
          check(s)
        end
      end)
    end
  end
end)
