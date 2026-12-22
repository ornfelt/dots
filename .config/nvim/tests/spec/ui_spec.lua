local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local parts = require('nvconf.ui.statusline.parts')
local custom = require('nvconf.ui.statusline.custom')
local tabline = require('nvconf.ui.tabline')

local START_TIMEOUT_MS = 60000
local CUSTOM_EXPR = "%{%v:lua.require'nvconf.ui.statusline.custom'.render()%}"

---The custom statusline as drawn in a window.
---@param win integer
---@return string
local function drawn(win)
  return vim.api.nvim_eval_statusline(CUSTOM_EXPR, { winid = win, maxwidth = 200 }).str
end

---Waits until cond holds (async git runs).
---@param cond fun(): boolean
local function wait(cond)
  t.truthy(vim.wait(5000, cond, 20), 'timed out')
end

t.describe('custom statusline', function()
  local dir = t.tmpdir('statusline')
  local a, b = dir .. '/alpha.txt', dir .. '/50%y beta.md'
  t.write(a, { 'one two three' })
  t.write(b, { 'four five' })
  vim.cmd('tabonly | only')
  vim.cmd.edit(vim.fn.fnameescape(a))
  local win_a = vim.api.nvim_get_current_win()
  vim.cmd.vsplit(vim.fn.fnameescape(b))
  local win_b = vim.api.nvim_get_current_win()

  t.it('draws each window with its own file (B13)', function()
    t.truthy(drawn(win_a):find('alpha.txt', 1, true), drawn(win_a))
    t.truthy(drawn(win_b):find('50%y beta.md', 1, true), drawn(win_b))
  end)
  t.it("keeps a % in a file name as is (N6)", function()
    t.truthy(not drawn(win_b):find('[markdown]', 1, true), drawn(win_b))
  end)
  t.it('shows the mode in the current window only', function()
    t.truthy(drawn(win_b):match('^ NORMAL | '), drawn(win_b))
    t.truthy(not drawn(win_a):find('NORMAL', 1, true), drawn(win_a))
  end)
  t.it('shows [+] for the modified buffer only', function()
    vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(win_b), 0, 0, false, { 'x' })
    t.truthy(drawn(win_b):find('[+]', 1, true), drawn(win_b))
    t.truthy(not drawn(win_a):find('[+]', 1, true), drawn(win_a))
  end)
  t.it('counts the words of a markdown buffer, not of others', function()
    -- counted again at most every 2 s while it changes: 2 or 3 words here
    t.truthy(drawn(win_b):match(' [23] | %d+/%d+ | '), drawn(win_b))
    t.truthy(drawn(win_a):match(' 3 | %d+/%d+ | '), 'text counts too: ' .. drawn(win_a))
    vim.cmd.split(vim.fn.fnameescape(vim.env.NVCONF_TEST_ROOT .. '/fixtures/sample.lua'))
    t.truthy(not drawn(vim.api.nvim_get_current_win()):match(' %d+ | %d+/%d+ | '), 'no count for lua')
    vim.cmd.close()
  end)
  t.it('shows each buffer its own git branch, in the background (B14, I8)', function()
    local repo = t.tmpdir('statusline_repo')
    vim.system({ 'git', 'init', '-q', '-b', 'zz-branch', repo }):wait()
    local file = repo .. '/in_repo.txt'
    t.write(file, { 'x' })
    parts.watch({ branch = true, on_update = function() end })
    vim.cmd.edit(vim.fn.fnameescape(file))
    local win_r = vim.api.nvim_get_current_win()
    wait(function()
      return drawn(win_r):find('zz-branch', 1, true) ~= nil
    end)
    t.truthy(not drawn(win_a):find('zz-branch', 1, true), 'the file outside keeps none: ' .. drawn(win_a))
  end)
  t.it('is the custom one only with UseCustomStatusline', function()
    local settings = require('nvconf.settings')
    local expected = settings.get('UseCustomStatusline') and CUSTOM_EXPR or nil
    if expected then
      t.eq(expected, vim.o.statusline)
    else
      t.truthy(vim.o.statusline ~= CUSTOM_EXPR, 'lualine draws it')
    end
    t.truthy(custom.render ~= nil)
  end)
end)

t.describe('statusline parts', function()
  t.it('parses diff hunks into added / modified / removed', function()
    local diff = table.concat({
      '@@ -0,0 +1,2 @@', -- 2 added
      '@@ -5 +6,0 @@', -- 1 removed
      '@@ -10,3 +11,1 @@', -- 1 modified, 2 removed
      '@@ -20 +21,4 @@', -- 1 modified, 3 added
    }, '\n')
    t.eq({ added = 5, modified = 2, removed = 3 }, parts.parse_diff(diff))
  end)
  t.it('shows the tab number and count', function()
    vim.cmd('tabnew')
    t.eq(('%d/%d'):format(vim.fn.tabpagenr(), vim.fn.tabpagenr('$')), parts.tab_info())
    vim.cmd('tabclose')
  end)
  t.it("shows 'encoding' for a buffer with no file encoding yet", function()
    vim.cmd.enew({ bang = true })
    t.eq('', vim.bo.fileencoding)
    t.eq(vim.o.encoding, parts.encoding())
  end)
  t.it('escapes % for a statusline format', function()
    t.eq('100%% a%%b', parts.escape('100% a%b'))
  end)
end)

t.describe('tabline', function()
  t.it('keeps the end of a long name behind an ellipsis', function()
    local cut = tabline.keep_end('a_very_long_file_name.txt', 12)
    t.eq(12, vim.fn.strdisplaywidth(cut), cut)
    t.eq('…le_name.txt', cut)
    t.eq('short.txt', tabline.keep_end('short.txt', 12))
  end)
  t.it("names an oil buffer by its directory", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, 'oil:///home/me/src/')
    t.eq('src', tabline.title(buf))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
  t.it('numbers the tabs with ShowTabIndex and keeps a % literal', function()
    vim.cmd('tabonly')
    vim.cmd('enew')
    vim.api.nvim_buf_set_name(0, 'pct%name.txt')
    vim.cmd('tabnew')
    vim.g.tabline_show_index = true
    local line = tabline.render()
    t.truthy(line:find(' 1:pct%%name.txt ', 1, true), line)
    t.truthy(line:find('%2T%#TabLineSel# 2:[No Name] ', 1, true), line)
    vim.g.tabline_show_index = false
    t.truthy(tabline.render():find(' pct%%name.txt ', 1, true))
    t.eq("%!v:lua.require'nvconf.ui.tabline'.render()", vim.o.tabline)
  end)
end)

t.describe('colorscheme', function()
  t.it('warns instead of stopping the config when the scheme is missing (B4)', function()
    local notify, warned = vim.notify, nil
    vim.notify = function(msg, level)
      warned = level == vim.log.levels.WARN and msg or warned
    end
    local ok, err = pcall(require('nvconf.ui.colorscheme').setup, 'zz_missing_scheme')
    vim.notify = notify
    t.truthy(ok, err)
    t.truthy(warned and warned:find('zz_missing_scheme', 1, true), 'a warning naming it: ' .. tostring(warned))
    t.eq('gruvbox', vim.g.colors_name)
  end)
end)

t.describe('options', function()
  t.it('sets the non-default editor options', function()
    t.eq(500, vim.o.timeoutlen)
    t.eq(500, vim.o.updatetime)
    t.eq(false, vim.o.wrap)
    t.eq(true, vim.o.ignorecase)
    t.eq(true, vim.o.smartcase) -- R15
    t.eq('tabpages,winsize', vim.o.sessionoptions)
    t.eq(50, vim.o.history)
    t.eq(true, vim.o.autochdir)
    t.truthy(vim.endswith(vim.o.undodir, '/.vim/undodir'), vim.o.undodir)
    t.eq(1, vim.fn.isdirectory(vim.o.undodir))
  end)
  if vim.fn.has('win32') == 1 then
    t.it("'shell' is cmd.exe also when nvim is started from Git Bash, with its $SHELL (R35)", function()
      local dir = t.tmpdir('shell')
      local print_shell = [[lua io.stdout:write(vim.o.shell .. ' ' .. vim.trim(vim.fn.system('echo hello'))) vim.cmd('qa!')]]
      local res = vim
        .system({ vim.v.progpath, '--headless', '-c', print_shell }, {
          env = { SHELL = 'C:/Git/usr/bin/bash.exe', XDG_STATE_HOME = dir .. '/state', NVIM_KEYMAP_EXPORT = dir .. '/export', NVIM_LOAD_LOG = dir .. '/log' },
          text = true,
        })
        :wait(START_TIMEOUT_MS)
      t.eq('cmd.exe hello', res.stdout .. res.stderr)
    end)
  end
end)
