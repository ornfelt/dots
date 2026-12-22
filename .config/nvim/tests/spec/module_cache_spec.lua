-- nvconf.core.module_cache: the lock, and several nvims starting at once on an empty cache (N55).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local cache = require('nvconf.core.module_cache')

local STARTS = 5 -- wezterm's pool prefill
local QUIT_AFTER_MS = 500
local START_TIMEOUT_MS = 60000
local LONG_AGO_S = 60

t.describe('module cache lock', function()
  t.it('is held by one nvim, and free again once released', function()
    local lock = t.tmpdir('module_cache') .. '/l.lock'
    t.eq(true, cache.acquire(lock))
    t.eq(false, cache.acquire(lock))
    vim.uv.fs_unlink(lock)
    t.eq(true, cache.acquire(lock))
  end)
  t.it('is taken over from an nvim that crashed', function()
    local lock = t.tmpdir('module_cache') .. '/l.lock'
    cache.acquire(lock)
    local old = os.time() - LONG_AGO_S
    vim.uv.fs_utime(lock, old, old)
    t.eq(true, cache.acquire(lock))
  end)
  t.it('is not taken in a dir that cannot be written', function()
    t.eq(false, cache.acquire('/nonexistent/dir/l.lock'))
  end)
end)

t.describe('module cache file that does not load (N60)', function()
  local dir = t.tmpdir('module_cache_broken')
  local source = dir .. '/lua/spec_broken.lua'
  t.write(source, { "return 'from the source'" })
  t.write(dir .. '/lua/spec_syntax.lua', { 'return return' })
  vim.opt.runtimepath:append(dir)

  ---Cuts the cache file's code in half; its header (the source's size and date) still matches.
  local function break_it(file)
    local f = assert(io.open(file, 'rb'))
    local data = f:read('*a')
    f:close()
    local code = assert(data:find('\27LJ', 1, true), 'LuaJIT code in ' .. file)
    f = assert(io.open(file, 'wb'))
    f:write(data:sub(1, math.floor((code + #data) / 2)))
    f:close()
  end

  t.it('the module comes from its source, the file is deleted and written again', function()
    local file = cache.cache_file(source)
    t.eq('from the source', require('spec_broken'))
    t.truthy(vim.uv.fs_stat(file), 'cached as ' .. file)
    break_it(file)
    package.loaded.spec_broken = nil
    t.eq('from the source', require('spec_broken'))
    t.eq(nil, vim.uv.fs_stat(file), 'the broken file is gone')
    package.loaded.spec_broken = nil
    t.eq('from the source', require('spec_broken'))
    t.truthy(vim.uv.fs_stat(file), 'written again')
  end)
  t.it('an error in the source is still reported as one', function()
    local ok, err = pcall(require, 'spec_syntax')
    t.eq(false, ok)
    t.truthy(tostring(err):find('spec_syntax.lua:1:', 1, true), err)
  end)
end)

t.describe('module cache', function()
  t.it('is on in an nvim that starts alone', function()
    t.eq(true, vim.loader.enabled)
  end)
  t.it('keeps several nvims starting at once on an empty cache working (N55)', function()
    local dir = t.tmpdir('module_cache_starts')
    local procs = {}
    for i = 1, STARTS do
      procs[i] = vim.system({ vim.v.progpath, '--headless', '-c', ('lua vim.defer_fn(function() vim.cmd("qa!") end, %d)'):format(QUIT_AFTER_MS) }, {
        env = { XDG_CACHE_HOME = dir .. '/cache', XDG_STATE_HOME = dir .. '/state' .. i, NVIM_KEYMAP_EXPORT = dir .. '/export' .. i, NVIM_LOAD_LOG = dir .. '/log' .. i },
        text = true,
      })
    end
    for i, p in ipairs(procs) do
      local res = p:wait(START_TIMEOUT_MS)
      t.eq('0:', res.code .. ':' .. res.stdout .. res.stderr, 'start ' .. i)
    end
    t.eq(nil, vim.uv.fs_stat(dir .. '/cache/' .. vim.env.NVIM_APPNAME .. '/luac.lock'), 'the lock is released')
  end)
end)
