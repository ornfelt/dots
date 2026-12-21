-- Messages and the load log.
--
-- Messages: info / warn / error go through vim.notify (scheduled when called from a fast event);
-- debug() prints only while the DebugPrint setting is on.
--
-- The load log records which lua files of the config ran, as the old per-file dbg_log line did,
-- from one place: a package searcher sees every module the config requires, a SourcePost
-- handler every file nvim sources from the config dir (after/ftplugin, ...), and the LSP
-- module reports the lsp/*.lua files it reads. Nothing is written while starting: the lines are kept in
-- memory and written once after startup (and again on exit if more files ran), one line per
-- file, the newest kept, in the old format ("YYYY-MM-DD HH:MM:SS  /path/file.lua") so
-- nvim_lua_usage_report.py still reads it. Off with the LoadLog setting.
local constants = require('nvconf.core.constants')

local M = {}

local TITLE = constants.NAMESPACE
local LEVELS = constants.LOG_LEVELS
local TIME_FORMAT = '%Y-%m-%d %H:%M:%S'
local LINE_FORMAT = '%s  %s'
local PATH_IN_LINE = '%s%s(.+)$' -- a line is "<date> <time>  <path>"
local LOG_SETTING = 'LoadLog'
local DEBUG_SETTING = 'DebugPrint'

---@type table<string, integer> path -> os.time() of its load, this session
local loaded = {}
local dirty = false
local config_dir ---@type string? normalized, with a trailing slash
local fold = vim.fn.has('win32') == 1 and string.lower or function(s)
  return s
end

---@param msg string
---@param level integer
local function notify(msg, level)
  if vim.in_fast_event() then
    vim.schedule(function()
      vim.notify(msg, level, { title = TITLE })
    end)
  else
    vim.notify(msg, level, { title = TITLE })
  end
end

---@param msg string
function M.info(msg)
  notify(msg, LEVELS.INFO)
end

---@param msg string
function M.warn(msg)
  notify(msg, LEVELS.WARN)
end

---@param msg string
function M.error(msg)
  notify(msg, LEVELS.ERROR)
end

---An error raised by vim.cmd / a vim function as vim shows it: from its E<n>: on ("Vim:E486: ..."
----> "E486: ..."), without the Lua prefix; any other error as it is.
---@param err any
---@return string
function M.vim_message(err)
  local text = tostring(err)
  return text:match('E%d+:.*') or text
end

---Prints msg only while the DebugPrint setting is on.
---@param msg string|fun():string a function is called only when printing (costly messages)
function M.debug(msg)
  if require('nvconf.settings').get(DEBUG_SETTING) then
    print(type(msg) == 'function' and msg() or msg)
  end
end

---@param path string
---@return string
local function normalize(path)
  return (vim.trim(path):gsub('^@', ''):gsub('\\', '/'):gsub('/+', '/'))
end

---@return string
local function config_prefix()
  if not config_dir then
    config_dir = normalize(vim.fn.stdpath('config')) .. '/'
  end
  return config_dir
end

---Records that a file of the config ran. Files outside the config dir are ignored.
---@param path string
function M.loaded(path)
  path = normalize(path)
  local prefix = config_prefix()
  if fold(path:sub(1, #prefix)) == fold(prefix) and not loaded[path] then
    loaded[path] = os.time()
    dirty = true
  end
end

---The load log's path: $NVIM_LOAD_LOG, else stdpath('cache')/lua_file_usage.log.
---@return string
function M.log_path()
  local env = vim.env[constants.ENV.LOAD_LOG]
  if env and env ~= '' then
    return env
  end
  return vim.fs.joinpath(vim.fn.stdpath('cache'), constants.LOAD_LOG_FILE)
end

---The lines of this session merged into the existing log, one per path, the newest kept.
---@param path string
---@return string[]
local function merged_lines(path)
  local lines, index = {}, {}
  local f = io.open(path, 'r')
  if f then
    for line in f:lines() do
      local p = line:match(PATH_IN_LINE)
      if p and not index[p] then
        table.insert(lines, line)
        index[p] = #lines
      end
    end
    f:close()
  end
  for p, t in vim.spairs(loaded) do
    local line = LINE_FORMAT:format(os.date(TIME_FORMAT, t), p)
    if index[p] then
      lines[index[p]] = line
    else
      table.insert(lines, line)
      index[p] = #lines
    end
  end
  return lines
end

---Writes the load log if a file ran since the last write and the LoadLog setting is on: a
---temp file renamed over the log, so a reader never sees half a file.
function M.flush()
  if not dirty or not require('nvconf.settings').get(LOG_SETTING) then
    return
  end
  local path = M.log_path()
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  local tmp = ('%s.%d.tmp'):format(path, vim.uv.os_getpid())
  local f, err = io.open(tmp, 'w')
  if not f then
    M.error('load log: cannot write ' .. tmp .. ': ' .. tostring(err))
    return
  end
  f:write(table.concat(merged_lines(path), '\n') .. '\n')
  f:close()
  local ok, rerr = vim.uv.fs_rename(tmp, path)
  if not ok then
    os.remove(tmp)
    M.error('load log: cannot replace ' .. path .. ': ' .. tostring(rerr))
    return
  end
  dirty = false
end

---Starts recording; init.lua and the modules already running are passed in.
---@param already string[] paths of the files that ran before the searcher was installed
function M.start(already)
  for _, p in ipairs(already) do
    M.loaded(p)
  end
  local lua_dir = config_prefix() .. 'lua/'
  local tops = {}
  for name in vim.fs.dir(lua_dir) do
    tops[(name:gsub('%.lua$', ''))] = true
  end
  -- notes the file of a module of the config's lua dir; only names whose first part is in
  -- that dir cost a stat
  local function note_module(modname)
    if not tops[modname:match('^[^.]+')] then
      return
    end
    local base = lua_dir .. modname:gsub('%.', '/')
    for _, candidate in ipairs({ base .. '.lua', base .. '/init.lua' }) do
      if vim.uv.fs_stat(candidate) then
        M.loaded(candidate)
        return
      end
    end
  end
  -- the modules required before this ran (this one and what it requires)
  for modname in pairs(package.loaded) do
    note_module(modname)
  end
  -- first searcher: notes the module, returns nothing so the real searchers load it
  table.insert(package.loaders, 1, function(modname)
    note_module(modname)
  end)
end

---Called by init once the autocmd core is up: the SourcePost hook and the writes.
function M.setup_autocmds()
  local au = require('nvconf.core.autocmd')
  local group = au.augroup('nvconf.load_log')
  au.autocmd('SourcePost', {
    group = group,
    callback = function(ev)
      M.loaded(ev.match)
    end,
    desc = 'Load log: note a config file nvim sourced',
  })
  au.autocmd('VimEnter', {
    group = group,
    once = true,
    callback = function()
      vim.defer_fn(M.flush, constants.AFTER_STARTUP_MS)
    end,
    desc = 'Load log: write it after startup',
  })
  au.autocmd('VimLeavePre', {
    group = group,
    callback = M.flush,
    desc = 'Load log: write the files that ran since startup',
  })
end

return M
