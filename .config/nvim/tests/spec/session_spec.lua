-- nvconf.features.session: saving, naming, loading and removing sessions in a scratch HOME and
-- notes dir (never the user's ~/.vim/sessions)
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local session = require('nvconf.features.session')
local layout = require('nvconf.features.session.layout')
local settings = require('nvconf.settings')

local root = t.tmpdir('session')
local env = { HOME = root .. '/home', my_notes_path = root .. '/notes', USERPROFILE = false, UserDomain = false, USERDOMAIN = false, USER = 'tester' }

---A file under root/work, its path.
---@param rel string
---@return string
local function file(rel)
  local p = root .. '/work/' .. rel
  t.write(p, { rel })
  return p
end

local function reset()
  vim.cmd('silent! %bwipe!')
  vim.cmd('silent! tabonly!')
  vim.cmd('silent! only!')
end

---Opens each list of files in a tab (the first one in a vertical split stack within the tab).
---@param tabs string[][]
local function open_tabs(tabs)
  reset()
  for i, files in ipairs(tabs) do
    if i > 1 then
      vim.cmd.tabnew()
    end
    for j, f in ipairs(files) do
      vim.cmd((j == 1 and 'edit ' or 'vsplit ') .. vim.fn.fnameescape(f))
    end
  end
end

---@return string[]
local function sessions_dir()
  local dir = root .. '/home/.vim/sessions'
  return vim.fn.isdirectory(dir) == 1 and vim.fn.readdir(dir) or {}
end

local function clear_sessions()
  vim.fn.delete(root .. '/home/.vim/sessions', 'rf')
end

---Runs fn with the scratch env; returns the messages it gave.
---@param fn fun()
---@return string[]
local function run(fn)
  local msgs
  t.with_env(env, function()
    msgs = vim.tbl_map(function(m)
      return m[1]
    end, t.notifications(fn))
  end)
  return msgs
end

t.write(root .. '/notes/.vim/hard_coded_paths.txt', { 'code/ml/llama.cpp', '  ', 'dev/wow/c#/tool  ' })

t.describe('names', function()
  t.it('one layout rule for save and remove (B101)', function()
    t.eq('s_layout.vim', session.layout_name('s.vim'))
    t.eq('s_layout_x_gfx.vim', session.layout_name('s_x_gfx.vim'))
    t.eq('s_layout_2.vim', session.layout_name('s2.vim'))
  end)
  t.it('names the session after the dirs most windows show, the first seen on a tie', function()
    t.eq('shop_api', layout.session_name({ { '/a/shop/api/x.ts' }, { '/a/shop/web/y.ts', '/a/shop/api/z.ts' } }, {}))
    t.eq('engine_render', layout.session_name({ { '/a/engine/render/f.cpp' }, { '/a/engine/audio/m.cpp' } }, {}))
  end)
  t.it('a hard_coded_paths line two windows match wins, named by its last three parts', function()
    local files = { { '/h/code/ml/llama.cpp/a.c' }, { '/h/code/ml/llama.cpp/src/b.c', '/h/x/y/c.c', '/h/x/y/d.c', '/h/x/y/e.c' } }
    t.eq('code_ml_llama.cpp', layout.session_name(files, { patterns = { 'code/ml/llama.cpp' } }))
  end)
  t.it('notes in two tabs make the default session, in one tab they do not', function()
    t.eq('', layout.session_name({ { '/n/a.md' }, { '/n/sub/b.md' }, { '/w/p/q/c.c' } }, { notes = '/n' }))
    t.eq('p_q', layout.session_name({ { '/n/a.md' }, { '/w/p/q/c.c' }, { '/w/p/q/d.c' } }, { notes = '/n' }))
    t.eq('p_q', layout.session_name({ { '/nx/a.md' }, { '/nx/b.md' }, { '/w/p/q/c.c' } }, { notes = '/n' }))
  end)
  t.it('nothing to name it by gives nil', function()
    t.eq(nil, layout.session_name({ {}, {} }, {}))
  end)
end)

t.describe('<leader>m', function()
  t.it('says a session needs two tabs and writes nothing', function()
    clear_sessions()
    open_tabs({ { file('ledger/api/Invoice.cs') } })
    local msgs = run(session.save)
    t.eq({ 'Not saving: Less than required tabs are open.' }, msgs)
    t.eq({}, sessions_dir())
  end)
  t.it('writes the layout file in the old format and the session file without balt / $argadd', function()
    clear_sessions()
    local a, b, c = file('billing/api/a.cs'), file('billing/api/b.cs'), file('billing/web/c.cs')
    open_tabs({ { a, b }, { c } })
    vim.cmd('1tabnext')
    vim.cmd('edit ' .. vim.fn.fnameescape(file('billing/api/alt.cs')))
    vim.cmd('buffer #')
    vim.api.nvim_win_set_cursor(0, { 1, 2 })
    local msgs = run(session.save)
    local dir = root .. '/home/.vim/sessions'
    t.eq({ 'Session data saved to ' .. dir .. '/s_layout_billing_api.vim' }, msgs)
    local lines = t.read(dir .. '/s_layout_billing_api.vim')
    -- 'splitright': b to the right of a, and current
    t.eq({ '2', '2', a, b, '1', c, 'TAB:1', 'CUR:1:2:1:3' }, vim.list_slice(lines, 1, 8))
    t.truthy(lines[9]:match('^LAYOUT:1:2:row%(%d+x%d+,%d+x%d+%)$'), lines[9])
    t.truthy(lines[10]:match('^LAYOUT:2:1:%d+x%d+$'), lines[10])
    local sess = t.read(dir .. '/s_billing_api.vim')
    t.truthy(#sess > 0, 'session file')
    t.eq({}, vim.tbl_filter(function(l)
      return l:match('^balt ') or l:match('^%$argadd ')
    end, sess))
  end)
  t.it('leaves out windows without a file and terminal windows, also for the name (N33)', function()
    clear_sessions()
    local m = file('real/proj/main.c')
    open_tabs({ { m } })
    vim.cmd('vnew')
    vim.cmd('tabnew')
    vim.cmd.terminal()
    vim.cmd('tabnew')
    vim.cmd.terminal()
    run(session.save)
    t.eq({ '1', '1', m, 'TAB:1' }, vim.list_slice(t.read(root .. '/home/.vim/sessions/s_layout_real_proj.vim'), 1, 4))
    reset()
  end)
  t.it('a # in the name: the session file gets that name (N32)', function()
    clear_sessions()
    open_tabs({ { file('my_wow/c#/a.cs') }, { file('my_wow/c#/b.cs') } })
    local msgs = run(session.save)
    t.eq({ 's_layout_my_wow_c#.vim', 's_my_wow_c#.vim' }, sessions_dir())
    t.eq(1, #msgs)
  end)
  t.it('a hard_coded_paths.txt line names it', function()
    clear_sessions()
    open_tabs({ { file('dev/wow/c#/tool/a.cs') }, { file('dev/wow/c#/tool/src/b.cs') } })
    run(session.save)
    t.eq({ 's_layout_wow_c#_tool.vim', 's_wow_c#_tool.vim' }, sessions_dir())
  end)
  t.it('numbers a session nothing names, past the numbers taken', function()
    clear_sessions()
    open_tabs({ {}, {} })
    run(session.save)
    run(session.save)
    t.eq({ 's2.vim', 's3.vim', 's_layout_2.vim', 's_layout_3.vim' }, sessions_dir())
  end)
  t.it('does not visit the tabs and windows (B100)', function()
    clear_sessions()
    open_tabs({ { file('p/q/a.c') }, { file('p/q/b.c'), file('p/q/c.c'), file('p/q/d.c') }, { file('p/q/e.c') } })
    vim.cmd('1tabnext')
    vim.cmd('2tabnext')
    vim.cmd('1wincmd w')
    vim.cmd('2wincmd w')
    local enters = 0
    local id = vim.api.nvim_create_autocmd('BufEnter', {
      callback = function()
        enters = enters + 1
      end,
    })
    local before = { vim.fn.tabpagenr(), vim.fn.tabpagenr('#'), vim.fn.winnr(), vim.fn.winnr('#') }
    run(session.save)
    vim.api.nvim_del_autocmd(id)
    t.eq(before, { vim.fn.tabpagenr(), vim.fn.tabpagenr('#'), vim.fn.winnr(), vim.fn.winnr('#') })
    t.eq(0, enters)
    t.eq({ 'TAB:2' }, vim.tbl_filter(function(l)
      return vim.startswith(l, 'TAB:')
    end, t.read(root .. '/home/.vim/sessions/s_layout_p_q.vim')))
  end)
  t.it('<leader>m, <leader>. and :RemoveSession are set', function()
    t.truthy(vim.fn.maparg('<leader>m', 'n', false, true).desc)
    t.truthy(vim.fn.maparg('<leader>.', 'n', false, true).desc)
    t.eq(2, vim.fn.exists(':RemoveSession'))
  end)
end)

t.describe('load and remove', function()
  t.it('lists the sessions (no layout files) by name and loads the chosen one', function()
    clear_sessions()
    local a, b = file('ld/x/a.c'), file('ld/x/b.c')
    open_tabs({ { a }, { b } })
    run(session.save)
    reset()
    t.with_env(env, function()
      t.eq({ 's_ld_x.vim' }, vim.tbl_map(function(s)
        return s.name
      end, session.list()))
      settings.set('UseFilePickerForCommands', false, { quiet = true })
      local orig = vim.ui.select
      local shown
      vim.ui.select = function(items, opts, cb)
        shown = vim.tbl_map(opts.format_item, items)
        cb(items[1])
      end
      session.pick_load()
      vim.ui.select = orig
      t.eq({ 's_ld_x.vim' }, shown, 'vim.ui.select numbers the items itself')
    end)
    t.eq(2, vim.fn.tabpagenr('$'))
    t.eq(b, t.slashes(vim.fn.expand('%:p')))
  end)
  t.it('loads a session whose name has a # (N32)', function()
    clear_sessions()
    local a = file('my_wow/c#/a.cs')
    open_tabs({ { a }, { file('my_wow/c#/b.cs') } })
    run(session.save)
    reset()
    run(function()
      session.load(root .. '/home/.vim/sessions/s_my_wow_c#.vim')
    end)
    t.eq(2, vim.fn.tabpagenr('$'))
  end)
  t.it('keeps the default session', function()
    t.eq({ 'Cannot delete the default session file (s.vim).' }, run(function()
      session.remove('s.vim')
    end))
  end)
  t.it("removes a session, its layout file and the user's backups (B7, B101)", function()
    clear_sessions()
    open_tabs({ {}, {} })
    run(session.save)
    t.write(root .. '/notes/.vim/tester_s2.vim', { 'x' })
    t.write(root .. '/notes/.vim/tester_s_layout_2.vim', { 'x' })
    local msgs = run(function()
      session.remove('s2.vim')
    end)
    t.eq({}, sessions_dir())
    t.eq({ 'hard_coded_paths.txt' }, vim.fn.readdir(root .. '/notes/.vim'))
    t.truthy(msgs[1]:match('^Deleted:\n'), msgs[1])
    t.eq(5, #vim.split(msgs[1], '\n'))
  end)
  t.it('says when nothing was deleted, and when there are no sessions', function()
    clear_sessions()
    t.eq({ 'No files were deleted.' }, run(function()
      session.remove('s9.vim')
    end))
    t.eq({ 'No session files found in ' .. root .. '/home/.vim/sessions' }, run(session.pick_load))
  end)
  t.it("uses nvim's ~ when only nvim knows $HOME, not $USERPROFILE (N86: a network home drive)", function()
    -- nvim on such a PC answers $HOME itself (H:\) but leaves it out of the process environment
    local getenv = os.getenv
    os.getenv = function(name)
      if name == 'HOME' then
        return nil
      end
      return getenv(name)
    end
    local profile = root .. '/profile'
    local ok, err = pcall(t.with_env, { HOME = env.HOME, USERPROFILE = profile }, function()
      t.eq(profile, require('nvconf.core.paths').roots().home)
      t.eq(env.HOME .. '/.vim/sessions', session.dir())
    end)
    os.getenv = getenv
    assert(ok, err)
  end)
end)

reset()
