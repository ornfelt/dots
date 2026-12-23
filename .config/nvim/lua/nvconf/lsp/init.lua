-- The language servers, on nvim's own LSP client: vim.lsp.config / vim.lsp.enable. Each row of
-- nvconf.lsp.servers is checked at startup (OS, setting, program) and its server enabled or
-- disabled; a server starts when a buffer of one of its filetypes opens. Every client gets the
-- completion engine's capabilities and .git as a root marker unless its config says otherwise.
--
-- The check's outcome is in :LspServers and in stdpath('log')/lsp_servers.txt (written after
-- startup when it changed). The maps of an attached buffer are nvconf.lsp.keymaps, hover on hold
-- nvconf.lsp.hover.
--
--   local lsp = require('nvconf.lsp')
--   lsp.setup()                -- nvconf.init, after the completion setup
--   lsp.found('roslyn')        -- what a server's program check found (its after/lsp file uses it)
--   lsp.status()               -- every row's state, as :LspServers shows it
local flags = require('nvconf.core.flags')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local servers = require('nvconf.lsp.servers')
local settings = require('nvconf.settings')

local M = {}

local LOG_FILE = 'lsp_servers.txt'
local DEFAULT_ROOT_MARKERS = { '.git' }
local AFTER_LSP = 'after/lsp/%s.lua'
local KEEP_DISABLED_GROUP = 'nvconf.lsp.keep_disabled'
-- the filetype of the files SqlMiniLsp serves while sql buffers have sqls (UseCustomLspForSql off)
local CUSTOM_SQL_SETTING = 'UseCustomLspForSql'
local CUSTOM_SQL_FILETYPE = 'csql'
local STATE = { READY = 'READY', MISSING = 'MISSING', SKIPPED = 'SKIPPED', INVALID = 'INVALID' }
local LINE_FORMAT = '%-8s %-16s %s'

---@class nvconf.ServerStatus
---@field state string one of STATE
---@field detail string the program found, or why not
---@field found any what the exe check found (a path, a cmd prefix, a table)
---@field file string? the config's after/lsp file, when it has one

---@type table<string, nvconf.ServerStatus>
local status = {}

---@param s nvconf.ServerDef
---@return any found, string detail
local function find(s)
  local exe = s.exe
  if type(exe) == 'function' then
    local found, why = exe()
    if not found then
      return nil, why or 'not found'
    end
    return found, type(found) == 'table' and (found[#found] or found.script or '') or tostring(found)
  end
  local candidates = type(exe) == 'table' and exe or { exe }
  for _, c in ipairs(candidates) do
    local path = vim.fn.exepath(paths.resolve(c) --[[@as string]])
    if path ~= '' then
      return path, path
    end
  end
  return nil, table.concat(candidates, ', ') .. ' not found'
end

---@param s nvconf.ServerDef
---@return string? why the row's gates keep it off on this PC
local function gated_off(s)
  if not flags.os_allows(s.os) then
    return 'not on this OS'
  end
  if not settings.holds(s.when) then
    local w = s.when
    return type(w) == 'table' and ('%s is not %s'):format(w.setting, vim.inspect(w.value)) or s.why_off or 'its gate is off'
  end
  return nil
end

---What a server's program check found: a path, a cmd prefix or a table (nil: not found). Runs the
---check when setup() has not (an after/lsp file read on its own).
---@param name string
---@return any
function M.found(name)
  if not status[name] then
    local s = servers.get(name)
    if not s then
      return nil
    end
    return (find(s))
  end
  return status[name].found
end

---Files under these path parts get no client of the server: its own root_dir (an rtp file's or
---the markers) is wrapped.
---@param name string
---@param parts string[]
local function skip_paths(name, parts)
  local cfg = vim.lsp.config[name] or {}
  local base = cfg.root_dir
  local markers = cfg.root_markers
  vim.lsp.config(name, {
    root_dir = function(bufnr, on_dir)
      local file = paths.normalize(vim.api.nvim_buf_get_name(bufnr)):lower()
      for _, part in ipairs(parts) do
        if file:find(part:lower(), 1, true) then
          return
        end
      end
      if type(base) == 'function' then
        return base(bufnr, on_dir)
      elseif type(base) == 'string' then
        return on_dir(base)
      end
      on_dir(markers and vim.fs.root(bufnr, markers) or nil)
    end,
  })
end

---A found path in place of the default cmd's first word (a program found off PATH).
---@param name string
---@param path string
local function replace_program(name, path)
  local cfg = vim.lsp.config[name] or {}
  local cmd = cfg.cmd
  if type(cmd) == 'table' and cmd[1] and cmd[1] ~= path and vim.fn.exepath(cmd[1]) ~= path then
    local new = vim.list_slice(cmd)
    new[1] = path
    vim.lsp.config(name, { cmd = new })
  end
end

local EXIT = 'exit' -- the LSP notification that ends a server

---Takes over how a server ends: every server on Windows, elsewhere those with `exits_with_error`.
---A server that was asked to end is reported as a clean exit, whatever its exit code: TypeScript 7's
---tsc answers the shutdown and then ends with 1 (N75), and a process stopped by force has an error
---code too (1 on Windows, 143 elsewhere), which nvim warned about as if the server had crashed (N70,
---N77). An exit while nvim quits is not reported at all: its messages (roslyn.nvim's "Roslyn server
---stopped") only ended up in the terminal nvim was started from.
---On Windows a forced stop (nvim quits before the server is ready, or its exit_timeout is over) also
---ends the processes the program started: most servers there are started by a launcher (a scoop shim,
---npm's or dotnet's .cmd), and killing that one leaves the server running (N66, N71).
---@param name string
function M.manage_stop(name)
  local base = (vim.lsp.config[name] or {}).cmd
  vim.lsp.config(name, {
    cmd = function(dispatchers, config)
      local own = vim.uv.os_getpid()
      local before = vim.api.nvim_get_proc_children(own)
      local asked = false -- by force, or with `exit` after the server has answered `shutdown`
      local on_exit = dispatchers.on_exit
      dispatchers = vim.tbl_extend('force', dispatchers, {
        on_exit = function(code, signal)
          if vim.v.exiting == vim.NIL then
            on_exit(asked and 0 or code, signal)
          end
        end,
      })
      local rpc
      if type(base) == 'function' then
        rpc = base(dispatchers, config)
      else
        rpc = vim.lsp.rpc.start(base, dispatchers, { cwd = config.cmd_cwd, env = config.cmd_env, detached = config.detached })
      end
      -- the client does not tell its process: it is the one just added
      local pid = vim.iter(vim.api.nvim_get_proc_children(own)):find(function(p)
        return not vim.tbl_contains(before, p)
      end)
      local notify = rpc.notify
      rpc.notify = function(method, params)
        asked = asked or method == EXIT
        return notify(method, params)
      end
      local terminate = rpc.terminate
      rpc.terminate = function()
        if not rpc.is_closing() then
          asked = true
          if pid and platform.is_windows then
            platform.kill_tree(pid)
          end
        end
        terminate()
      end
      return rpc
    end,
  })
end

---Checks a row without changing anything: its gates, then its program.
---@param s nvconf.ServerDef
---@return nvconf.ServerStatus
function M.check(s)
  local file = paths.join(paths.config_dir(), AFTER_LSP:format(s.name))
  local st = { file = paths.is_file(file) and file or nil } ---@type nvconf.ServerStatus
  local why = gated_off(s)
  if why then
    st.state, st.detail = STATE.SKIPPED, why
  else
    local found, detail = find(s)
    st.found, st.detail = found, detail
    st.state = found and STATE.READY or STATE.MISSING
  end
  return st
end

---Disables a server again when its plugin's plugin/ file has enabled it: nvim sources that file
---after the config (N61).
---@param s nvconf.ServerDef
function M.keep_disabled(s)
  local au = require('nvconf.core.autocmd')
  au.autocmd('SourcePost', {
    group = au.augroup(KEEP_DISABLED_GROUP, { clear = false }),
    pattern = '*/' .. s.enabled_by,
    callback = function()
      vim.lsp.enable(s.name, false)
    end,
    desc = ('LSP: keep %s off, its program is missing (N61)'):format(s.name),
  })
end

---Checks one row and enables or disables its server.
---@param s nvconf.ServerDef
local function register(s)
  local st = M.check(s)
  status[s.name] = st
  if st.state ~= STATE.READY then
    vim.lsp.enable(s.name, false) -- a plugin may have enabled it (roslyn.nvim)
    if s.enabled_by then
      M.keep_disabled(s)
    end
    return
  end
  local ok, err = pcall(function()
    if type(s.exe) == 'table' then
      replace_program(s.name, st.found)
    end
    if s.skip_paths then
      skip_paths(s.name, s.skip_paths)
    end
    if platform.is_windows or s.exits_with_error then
      M.manage_stop(s.name)
    end
    vim.lsp.enable(s.name)
  end)
  if not ok then
    st.state, st.detail = STATE.INVALID, tostring(err)
    pcall(vim.lsp.enable, s.name, false)
    log.error(('LSP %s: %s'):format(s.name, err))
  elseif st.file then
    log.loaded(st.file) -- vim.lsp.enable read it
  end
end

---Every row's outcome, in the table's order (nothing before setup()).
---@return { name: string, state: string, detail: string }[]
function M.servers()
  local list = {}
  for _, s in ipairs(servers.list) do
    local st = status[s.name]
    if st then
      table.insert(list, { name = s.name, state = st.state, detail = st.detail or '' })
    end
  end
  return list
end

---The check's outcome, one line per server, then the enabled ones.
---@return string[]
function M.status()
  local lines, enabled = {}, {}
  for _, s in ipairs(M.servers()) do
    table.insert(lines, LINE_FORMAT:format(s.state, s.name, s.detail))
    if s.state == STATE.READY then
      table.insert(enabled, s.name)
    end
  end
  table.insert(lines, 'ENABLED: ' .. (#enabled > 0 and table.concat(enabled, ', ') or '(none)'))
  return lines
end

---The status file: stdpath('log')/lsp_servers.txt (B44: no longer in the home dir).
---@return string
function M.log_path()
  return paths.join(vim.fn.stdpath('log'), LOG_FILE)
end

---Writes the status file when its content changed.
local function write_log()
  local _, err = paths.write_changed(M.log_path(), M.status())
  if err then
    log.error('LSP: cannot write ' .. M.log_path() .. ': ' .. err)
  end
end

-- vim.lsp.get_clients' filter field that adds the clients still starting (nvim 0.12 calls it
-- internal; an nvim without it lists only the initialized ones, which its own exit handler stops)
local UNINITIALIZED_FILTER = '_uninitialized'

---Stops the clients whose server has not answered initialize yet, at once. nvim's exit handler
---stops only initialized clients, so a server still starting when nvim quits (pwsh for a .ps1,
---jdtls for a .java file opened a moment before) kept running for good (N50). Returns how many.
---@return integer
function M.stop_starting()
  local n = 0
  for _, client in ipairs(vim.lsp.get_clients({ [UNINITIALIZED_FILTER] = true })) do
    if not client.initialized then
      client:stop(true)
      n = n + 1
    end
  end
  return n
end

---The defaults, the servers, the attach maps, hover on hold, :LspServers.
function M.setup()
  if not settings.get(CUSTOM_SQL_SETTING) then
    vim.filetype.add({ extension = { [CUSTOM_SQL_FILETYPE] = CUSTOM_SQL_FILETYPE } })
  end
  vim.lsp.config('*', {
    capabilities = require('nvconf.completion').capabilities(),
    root_markers = DEFAULT_ROOT_MARKERS,
  })
  status = {}
  for _, s in ipairs(servers.list) do
    register(s)
  end
  require('nvconf.lsp.keymaps').setup()
  require('nvconf.lsp.hover').setup()

  local au = require('nvconf.core.autocmd')
  local group = au.augroup('nvconf.lsp')
  au.after_startup(write_log, { group = group, desc = 'LSP: write the server check to lsp_servers.txt after startup' })
  au.autocmd('VimLeavePre', {
    group = group,
    callback = function()
      M.stop_starting()
      -- nvim puts a start off with vim.schedule and still runs it while it closes, after every exit
      -- handler: such a server kept running (N71)
      vim.lsp.start = function() end ---@diagnostic disable-line: duplicate-set-field
    end,
    desc = "LSP: stop the servers still starting, which nvim's exit handler leaves running (N50), and start no more",
  })
  require('nvconf.core.command').command('LspServers', function()
    log.echo(vim.list_extend({ 'LSP servers (' .. M.log_path() .. ')' }, M.status()))
  end, { desc = "List every language server of the config: enabled, missing (why) or off on this PC" })
end

M.STATE = STATE

return M
