-- Every language server of nvconf.lsp.servers that is enabled on this PC, on its project under
-- tests/fixtures/lsp/: the client attaches, hover at the symbol's last use shows something, go to
-- definition lands on the symbol's first line, and the server ends when asked to (:lsp stop, :lsp
-- restart), without a warning; then a child nvim (this run's config and scratch dirs) opens the
-- same file, waits for the client and quits, and every process it had started must end soon after
-- (N22: some servers ignored the shutdown and outlived nvim). A server that is not enabled here
-- (not installed, off by a setting or the OS) is reported as skipped.
--
--   tests/run.sh lsp_servers                          -- all of them
--   NVCONF_LSP_SERVERS=gopls,clangd tests/run.sh lsp_servers
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local servers = require('nvconf.lsp.servers')
local lsp = require('nvconf.lsp')
local platform = require('nvconf.core.platform')

local FIXTURES = vim.env.NVCONF_TEST_ROOT .. '/fixtures/lsp'
local DEFAULT_TIMEOUT_MS = 30000
local POLL_MS = 200
local REQUEST_MS = 5000
-- how long a server asked to stop, and the processes a quit nvim started, may take to end
local GONE_WAIT_MS = 5000
-- the child nvim of the exit check: its start and quit, on top of the server's attach timeout
local CHILD_EXTRA_MS = 60000
-- run by the child nvim: open the file, wait for the client, write every process nvim started
-- (children's children too) to a file, quit
local CHILD_SCRIPT = [[
local name, path, out = vim.env.EXIT_SERVER, vim.env.EXIT_FILE, vim.env.EXIT_PIDS
vim.cmd.edit(vim.fn.fnameescape(path))
local ok = vim.wait(tonumber(vim.env.EXIT_TIMEOUT), function()
  local c = vim.lsp.get_clients({ bufnr = 0, name = name })[1]
  return c ~= nil and c.initialized
end, 200)
local procs = vim.list_slice(require('nvconf.core.platform').tree(vim.fn.getpid()), 2)
vim.fn.writefile({ ok and vim.json.encode(procs) or 'not attached' }, out)
vim.cmd('qa!')
]]
local ONLY = vim.env.NVCONF_LSP_SERVERS
local EXIT_WARNING = 'quit with exit code' -- nvim's words for a server that ends with an error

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

---A child nvim opens path, waits for the client and quits: the processes it started must end
---(those left are killed, so the run leaves none behind).
---@param s nvconf.ServerDef
---@param path string
---@param timeout integer
local function check_exit(s, path, timeout)
  local dir = t.tmpdir('exit ' .. s.name)
  local script, out = dir .. '/child.lua', dir .. '/pids'
  t.write(script, vim.split(CHILD_SCRIPT, '\n'))
  local env = { EXIT_SERVER = s.name, EXIT_FILE = path, EXIT_PIDS = out, EXIT_TIMEOUT = tostring(timeout) }
  local r = vim.system({ vim.v.progpath, '--headless', '-c', 'luafile ' .. vim.fn.fnameescape(script) }, { env = env, stdin = '' })
    :wait(timeout + CHILD_EXTRA_MS)
  local lines = vim.fn.filereadable(out) == 1 and vim.fn.readfile(out) or { 'no pid file: ' .. vim.inspect(r) }
  local ok, procs = pcall(vim.json.decode, lines[1]) ---@type boolean, nvconf.Process[]
  t.truthy(ok and #procs > 0, s.name .. ' in the child nvim: ' .. table.concat(lines, ' '))
  vim.wait(GONE_WAIT_MS, function()
    return not vim.iter(procs):any(platform.is_running)
  end, POLL_MS)
  local names = {}
  for _, p in ipairs(vim.tbl_filter(platform.is_running, procs)) do
    local info = vim.api.nvim_get_proc(p.pid)
    table.insert(names, ('%d %s'):format(p.pid, info and info.name or '?'))
    vim.uv.kill(p.pid, 'sigkill')
  end
  t.eq({}, names, s.name .. ' outlived nvim (exit_timeout in its after/lsp file)')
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
        -- the buffer gd would show: on Windows some servers write the drive in lower case
        if vim.uri_to_fname(l.uri) == vim.uv.fs_realpath(path) or vim.uri_to_bufnr(l.uri) == buf then
          found = found or l.line == def
        end
      end
      t.truthy(found, ('definition on line %d of %s: %s'):format(def + 1, path, vim.inspect(r)))
    end)
  end
  if client then
    -- asked first: a killed roslyn may leave its BuildHost process running
    -- (rpc.is_closing() turns true once the process has exited)
    local stopped
    local said = t.notifications(function()
      client:stop()
      stopped = vim.wait(GONE_WAIT_MS, client.rpc.is_closing, POLL_MS)
      vim.wait(POLL_MS) -- its exit is reported on the main loop
    end)
    t.it('ends when asked to (N83), without a warning (N75)', function()
      t.truthy(stopped, ('still running after %d ms (exit_timeout in its after/lsp file)'):format(GONE_WAIT_MS))
      t.eq({}, vim.tbl_filter(function(n)
        return tostring(n[1]):find(EXIT_WARNING, 1, true) ~= nil
      end, said))
    end)
    if not stopped then
      client:stop(true)
      vim.wait(GONE_WAIT_MS, client.rpc.is_closing, POLL_MS)
    end
  end
  vim.cmd('silent! bwipeout! ' .. buf)
  if client then
    t.it('leaves no process running when nvim quits', function()
      check_exit(s, path, timeout)
    end)
  end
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
