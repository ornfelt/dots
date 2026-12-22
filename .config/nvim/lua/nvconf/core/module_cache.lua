-- nvim's module cache (vim.loader: compiled lua modules in stdpath('cache')/luac, ~26 ms less per
-- start), used by one starting nvim at a time.
--
-- nvim writes a cache file in two steps and without a lock, so an nvim that starts at the same
-- moment reads half of it: require() then gives `true` instead of the module, or "malformed
-- bytecode", and the config stops loading (N55). That needs several first starts after a change at
-- once, which is what wezterm's pool of nvim servers does. A lock file decides who uses the cache;
-- the others start without it.
local M = {}

local LOCK_FILE = 'luac.lock'
local LOCK_MODE = 420 -- 0644
-- the startup and the work deferred after it (constants.AFTER_STARTUP_MS) load their modules in
-- this time; later ones are loaded by the user's keys, one nvim at a time
local HOLD_MS = 3000
-- an older lock was left by an nvim that crashed
local STALE_S = 10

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

---Turns the cache on for this nvim when no other one is starting with it. Returns whether it did.
---@return boolean
function M.enable()
  local lock = M.lock_path()
  vim.fn.mkdir(vim.fs.dirname(lock), 'p')
  if not M.acquire(lock) then
    return false
  end
  vim.loader.enable()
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
