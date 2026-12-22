-- nvconf.features.py_exec: <leader>h's half-written command line (B97) and <M-c> with a stand-in
-- python (tests/fixtures/fakebin) on scratch files under a scratch $code_root_dir.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')
local py = require('nvconf.features.py_exec')

local WAIT_MS = 5000

---The command line <leader>h leaves (cancelled at once by the feed) and its cursor.
---@param keys string
---@return string line, integer pos 1-based byte
local function cmdline_after(keys)
  local line, pos
  local id = vim.api.nvim_create_autocmd('CmdlineLeave', {
    callback = function()
      line, pos = vim.fn.getcmdline(), vim.fn.getcmdpos()
    end,
  })
  t.feed(keys)
  vim.api.nvim_del_autocmd(id)
  return line, pos
end

---Opens a scratch file (written) holding lines.
---@param dir string
---@param name string
---@param lines string[]
local function open(dir, name, lines)
  local f = vim.fs.joinpath(dir, name)
  t.write(f, lines)
  vim.cmd('edit! ' .. vim.fn.fnameescape(f))
  return f
end

local function close_splits()
  vim.cmd('silent! only!')
end

t.describe('<leader>h', function()
  t.it('types :!python <scripts>/ <file> <line>, the cursor after scripts/', function()
    local root = t.tmpdir('code')
    t.with_env({ code_root_dir = root }, function()
      local f = open(t.tmpdir('h1'), 'job.py', { 'a', 'b', 'c' })
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
      local line, pos = cmdline_after('<leader>h')
      local head = '!python ' .. root .. '/dev/py/my_py/scripts/'
      t.eq(head .. ' ' .. t.shell_path(f) .. ' 2', line)
      t.eq(#head + 1, pos)
    end)
  end)
  t.it('puts the cursor there for a path with å ä ö too (B97), a space quoted', function()
    local root = t.tmpdir('code')
    t.with_env({ code_root_dir = root }, function()
      local f = open(t.tmpdir('h2 åäö'), 'räksmörgås.py', { 'x' })
      local line, pos = cmdline_after('<leader>h')
      local head = '!python ' .. root .. '/dev/py/my_py/scripts/'
      t.eq(head .. ' ' .. t.shell_path(f) .. ' 1', line)
      t.eq(#head + 1, pos)
    end)
  end)
  t.it("from visual mode: :'<,'>!python <scripts>/ (filter the lines)", function()
    local root = t.tmpdir('code')
    t.with_env({ code_root_dir = root }, function()
      open(t.tmpdir('h3'), 'v.py', { 'a', 'b', 'c' })
      local line = cmdline_after('Vj<leader>h')
      t.eq("'<,'>!python " .. root .. '/dev/py/my_py/scripts/', line)
    end)
  end)
  t.it('is set in normal and visual mode, not select mode (R20); :RunPythonCommand exists', function()
    t.eq({ true, true, false }, { vim.fn.maparg('<leader>h', 'n') ~= '', vim.fn.maparg('<leader>h', 'x') ~= '', vim.fn.maparg('<leader>h', 's') ~= '' })
    t.eq(2, vim.fn.exists(':RunPythonCommand'))
  end)
end)

t.describe('script_for', function()
  t.it('PythonExecCommand, or gpt_model_based for a --model: first line', function()
    t.buf({ 'plain' })
    t.eq(settings.get('PythonExecCommand'), py.script_for(0))
    t.buf({ '  -- MODEL: claude' })
    t.eq('gpt_model_based', py.script_for(0))
    t.buf({ 'model: x' })
    t.eq(settings.get('PythonExecCommand'), py.script_for(0), 'no dashes: a plain find, not a pattern')
  end)
end)

local FAKE_ENV = t.fake_env()
if not FAKE_ENV then
  t.skip('<M-c>', 'the stand-in python is a bash script, and there is no bash')
  return
end

---Runs fn with the stand-in python first on PATH and a scratch $code_root_dir; returns its log.
---@param fn fun(root: string)
---@return string[]
local function with_python(fn)
  local root = t.tmpdir('code')
  local log = vim.fs.joinpath(root, 'python.log')
  t.with_env(vim.tbl_extend('force', FAKE_ENV, { code_root_dir = root, FAKE_LOG = log }), function()
    fn(root)
  end)
  return vim.tbl_map(t.slashes, t.read(log))
end

---Waits for <M-c>'s output split.
---@return integer? buf
local function output_buf(win_count)
  vim.wait(WAIT_MS, function()
    return #vim.api.nvim_tabpage_list_wins(0) > win_count
  end)
  return vim.bo.buftype == 'nofile' and vim.api.nvim_get_current_buf() or nil
end

t.describe('<M-c>', function()
  t.it('saves, runs the script on the file and the line without waiting, output split below (I43)', function()
    local f, buf, height
    local log = with_python(function(root)
      local before = settings.get('PythonExecCommand')
      settings.set('PythonExecCommand', 'read_file', { quiet = true })
      close_splits()
      f = open(t.tmpdir('c1'), 'ask.txt', { 'q1', 'q2' })
      vim.api.nvim_buf_set_lines(0, 1, 2, false, { 'q2 edited' })
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
      t.feed('<M-c>')
      t.eq(1, #vim.api.nvim_tabpage_list_wins(0), 'no split yet: nvim did not wait')
      buf = output_buf(1)
      height = vim.api.nvim_win_get_height(0)
      settings.set('PythonExecCommand', before, { quiet = true })
      t.eq({ 'q1', 'q2 edited' }, t.read(f), 'saved first')
      t.eq(('[%s/dev/py/my_py/scripts/read_file.py][%s][2]'):format(root, f), t.slashes(t.read(vim.fs.joinpath(root, 'python.log'))[1]))
    end)
    t.truthy(buf, 'a nofile output split')
    t.eq({ 'ran read_file.py', f, '2' }, vim.tbl_map(t.slashes, vim.api.nvim_buf_get_lines(buf, 0, -1, false)))
    t.eq('wipe', vim.bo[buf].bufhidden)
    t.eq(20, height)
    t.eq(1, #log)
    close_splits()
  end)
  t.it('from visual mode: the first and last selected lines, either direction; a model line picks gpt_model_based', function()
    local f
    local log = with_python(function()
      close_splits()
      f = open(t.tmpdir('c2'), 'm.txt', { '--model: gpt-5', 'a', 'b', 'c' })
      t.feed('4GVkk<M-c>')
      output_buf(1)
      close_splits()
    end)
    t.truthy(log[1]:match('/gpt_model_based%.py%]%[' .. vim.pesc(f) .. '%]%[2%]%[4%]$'), log[1])
  end)
  t.it('from insert mode it runs too, and the output is not left in insert mode', function()
    with_python(function()
      close_splits()
      open(t.tmpdir('c3'), 'i.txt', { 'x' })
      vim.api.nvim_feedkeys(vim.keycode('A<M-c>'), 'mx', false)
      local buf = output_buf(1)
      t.truthy(buf)
      t.eq('n', vim.fn.mode())
      close_splits()
    end)
  end)
  t.it('a buffer that cannot be saved: E32 reported, nothing run', function()
    local seen
    local log = with_python(function()
      t.buf({ 'no name' })
      seen = t.notifications(function()
        t.feed('<M-c>')
      end)
    end)
    t.eq({}, log)
    t.truthy(seen[1] and seen[1][1]:match('^E32'), seen[1] and seen[1][1])
  end)
end)
