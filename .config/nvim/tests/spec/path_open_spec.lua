-- gf / gF (nvconf.features.paths, the old keybindings/path_operations.lua's open_file_with_env)
-- on paths myconfig.normalize_path used to break (B133)
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')

local ENV_VAR = 'NVCONF_GF_DIR'

---Puts `text` in a scratch buffer, runs gf on it and returns the name of the buffer it opened.
local function gf(text)
  vim.cmd('enew!')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { text })
  vim.api.nvim_win_set_cursor(0, { 1, 2 })
  local tabs = vim.fn.tabpagenr('$')
  require('nvconf.features.paths').open_under_cursor()
  local opened = vim.fn.tabpagenr('$') > tabs and vim.api.nvim_buf_get_name(0) or nil
  if opened then vim.cmd('tabclose') end
  return opened
end

t.describe('gf on odd paths', function()
  local dir = t.tmpdir('gf')
  local hash_file = dir .. '/#tmp/x#1+2%.txt'
  t.write(hash_file, { 'x' })
  t.write(dir .. '/plain.txt', { 'x' })
  vim.env[ENV_VAR] = dir

  t.it('opens a path with a #-led dir and #, +, % in the name (B133)', function()
    t.eq(hash_file, gf(hash_file))
  end)
  t.it('opens it through $VAR and {VAR}', function()
    t.eq(hash_file, gf('$' .. ENV_VAR .. '/#tmp/x#1+2%.txt'))
    t.eq(dir .. '/plain.txt', gf('{' .. ENV_VAR .. '}/plain.txt'))
  end)
  t.it('refuses a missing path without opening a tab', function()
    t.eq(nil, gf(dir .. '/missing.txt'))
  end)
end)
