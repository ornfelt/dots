-- nvim's module cache (vim.loader: compiled lua modules in stdpath('cache')/luac, ~26 ms less per
-- start), used by one starting nvim at a time.
--
-- nvim writes a cache file in two steps and without a lock, so an nvim that starts at the same
-- moment reads half of it: require() then gives `true` instead of the module, or "malformed
-- bytecode", and the config stops loading (N55). That needs several first starts after a change at
-- once, which is what wezterm's pool of nvim servers does. A lock file decides who uses the cache;
-- the others start without it.
--
-- A cache file such a race left broken for good (or one another config wrote) stays in use as long as
-- its source does not change: nvim checks only the source's size and date, so the module failed to
-- load on every start (N60). A module that does not load from the cache is therefore compiled from
-- its source, and its cache file deleted, so the next start writes a new one.
--
-- Fast start: my nvim fork ({code_root_dir}/dev/c/neovim, branch fast-start) can also keep all the
-- compiled modules in one file (vim.loader.bundle(): luac/start.bundle), so a start opens one file
-- instead of ~300 (opening files is slow on Windows). It writes its cache files in one step, so it
-- needs no lock. NVIM_FAST_START=0 (off, false, no) turns it off; any other nvim has no
-- vim.loader.bundle and works as described above.
local M = {}

-- read by the PowerShell profile and wezterm's nvim_server.lua too
local FAST_START_ENV = 'NVIM_FAST_START'
local OFF = { ['0'] = true, off = true, ['false'] = true, no = true }

local LOCK_FILE = 'luac.lock'
local LOCK_MODE = 420 -- 0644
-- the startup and the work deferred after it (constants.AFTER_STARTUP_MS) load their modules in
-- this time; later ones are loaded by the user's keys, one nvim at a time
local HOLD_MS = 3000
-- an older lock was left by an nvim that crashed
local STALE_S = 10
-- how vim.loader names a module's cache file: the source's path, encoded, .lua -> .luac
local CACHE_NAME_ENCODING = 'rfc2396'
local CACHE_SUFFIX = 'c'

---@return string
function M.lock_path()
  return vim.fs.joinpath(vim.fn.stdpath('cache'), LOCK_FILE)
end

---Takes the lock; false when another nvim holds it (or the cache dir cannot be written).
---@param lock string
---@return boolean
function M.acquire(lock)
  local st = vim.uv.fs_stat(lock)
  if st and os.time() - st.mtime.sec > STALE_S then
    vim.uv.fs_unlink(lock)
  end
  local fd = vim.uv.fs_open(lock, 'wx', LOCK_MODE)
  if not fd then
    return false
  end
  vim.uv.fs_close(fd)
  return true
end

---The cache file vim.loader keeps for a lua source file.
---@param source string
---@return string
function M.cache_file(source)
  local path = vim.fs.normalize(source, { expand_env = false })
  local encode = vim.uri and vim.uri.encode or vim.uri_encode -- nvim 0.13, 0.12
  return vim.fs.joinpath(vim.loader.path, encode(path, CACHE_NAME_ENCODING) .. CACHE_SUFFIX)
end

---Turns vim.loader on, with a fallback for cache files that do not load: require() gets its modules
---through the global loadfile, which the loader leaves open to wrapping.
function M.enable_loader()
  local compile = loadfile
  vim.loader.enable()
  local cached = loadfile
  _G.loadfile = function(filename, mode, env)
    local chunk, err = cached(filename, mode, env)
    if chunk or not filename then
      return chunk, err
    end
    vim.uv.fs_unlink(M.cache_file(filename))
    return compile(filename, mode, env) -- a real error in the source comes back from here
  end
end

---Whether this nvim can keep the modules in one file and may.
---@return boolean
function M.fast_start()
  return vim.loader.bundle ~= nil and not OFF[vim.trim(vim.env[FAST_START_ENV] or ''):lower()]
end

---Turns the cache on for this nvim when no other one is starting with it. Returns whether it did.
---@return boolean
function M.enable()
  if M.fast_start() then
    vim.loader.bundle()
    M.enable_loader()
    return true
  end
  local lock = M.lock_path()
  -- another nvim may be creating the same dir (E739): acquire() says whether it is there (N64)
  pcall(vim.fn.mkdir, vim.fs.dirname(lock), 'p')
  if not M.acquire(lock) then
    return false
  end
  M.enable_loader()
  local held = true
  local function release()
    if held then
      held = false
      vim.uv.fs_unlink(lock)
    end
  end
  vim.defer_fn(release, HOLD_MS)
  local au = require('nvconf.core.autocmd')
  au.autocmd('VimLeavePre', { group = au.augroup('nvconf.module_cache'), callback = release, desc = 'Module cache: let the next starting nvim use it' })
  return true
end

return M
