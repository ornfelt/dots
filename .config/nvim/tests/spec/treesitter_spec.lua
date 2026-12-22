-- Treesitter: highlighting start (nvconf.treesitter), the text objects (the plugin's af / if / ac /
-- ic / aS, the config's iF / aF / iC / aC), :SkeletonCopy, :FindCustomTypes, the async helper
-- for JS / TS (nvconf.features.ts_async), the #if group highlight
-- (nvconf.features.preproc_match) and the stale-queries check of the nvim-treesitter adapter.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local ts = require('nvconf.treesitter')
local skeleton = require('nvconf.treesitter.skeleton')

local dir = t.tmpdir('treesitter')

local function close_all()
  vim.cmd('silent! tabonly!')
  vim.cmd('silent! only!')
  vim.cmd('silent! %bwipeout!')
end

---Opens a file with lines (written fresh) and parses it.
---@param name string
---@param lines string[]
local function open(name, lines)
  close_all()
  local path = dir .. '/' .. name
  t.write(path, lines)
  vim.cmd('edit ' .. vim.fn.fnameescape(path))
  vim.treesitter.get_parser(0):parse(true)
  return path
end

---Runs keys with :normal (maps on) from a cursor position; returns the yanked text and its type.
---@param keys string
---@param pos integer[] { line, col }
---@return string, string
local function yank(keys, pos)
  vim.fn.setreg('"', '')
  vim.api.nvim_win_set_cursor(0, pos)
  vim.cmd('normal ' .. keys)
  return vim.fn.getreg('"'), vim.fn.getregtype('"')
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

---Runs an Ex command, its notifications kept out of the output.
---@param cmd string
local function quiet(cmd)
  t.notifications(function()
    vim.cmd(cmd)
  end)
end

local PY_CLASS = { 'class Foo:', '    def bar(self):', '        return 1', '', '    def baz(self, x):', '        # the sum', '        y = x + 1', '        return y' }
local C_FILE = {
  '#include <stdio.h>',
  '',
  'struct Foo { int a; };',
  '',
  'typedef struct Bar { int b; } Bar;',
  '',
  'int one(void) { return 1; }',
  '',
  'int two(struct Foo *p)',
  '{',
  '    int x = p->a;',
  '    return x;',
  '}',
  '',
  'void use(struct Foo *p) { (void)p; }',
  'int empty(void)',
  '{',
  '}',
}
local JS_FILE = {
  'const f = () => {',
  '  const a = 1;',
  '  const b = 2;',
  '  return a + b;',
  '};',
  '',
  '// a callback',
  'items.forEach(function (x) {',
  '  console.log(x);',
  '  console.log(x);',
  '  console.log(x);',
  '});',
  '',
  'function* gen() {',
  '  yield 1;',
  '  yield 2;',
  '  yield 3;',
  '}',
  'const short = () => { return 1; };',
}

t.describe('nvconf.treesitter', function()
  t.it('starts highlighting on FileType; markdown keeps its regex syntax too', function()
    open('a.c', C_FILE)
    t.truthy(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()], 'c highlighted')
    open('a.md', { '# Title', '', 'Text.' })
    t.truthy(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()], 'markdown highlighted')
    t.eq('markdown', vim.bo.syntax)
  end)
  t.it('skips a buffer over MAX_LINES lines', function()
    local max = ts.MAX_LINES
    ts.MAX_LINES = 5
    open('big.c', C_FILE)
    ts.MAX_LINES = max
    t.eq(nil, vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()])
  end)
  t.it('lang() maps filetypes to parser languages', function()
    close_all()
    for ft, lang in pairs({ cs = 'c_sharp', typescriptreact = 'tsx', javascriptreact = 'javascript', sh = 'bash' }) do
      vim.bo.filetype = ft
      t.eq(lang, ts.lang(), ft)
    end
  end)
  t.it('ancestor() climbs to the first node of a type', function()
    open('b.c', C_FILE)
    local node = ts.node_at({ 10, 8 })
    t.eq('function_definition', ts.ancestor(node, { function_definition = true }):type())
    t.eq(nil, ts.ancestor(node, { class_specifier = true }))
  end)
end)

t.describe('text objects (nvim-treesitter-textobjects)', function()
  t.it('af / if / ac / ic / aS are mapped in visual and operator-pending mode', function()
    for _, key in ipairs({ 'af', 'if', 'ac', 'ic', 'aS' }) do
      for _, mode in ipairs({ 'x', 'o' }) do
        t.truthy(vim.fn.maparg(key, mode, false, true).desc, key .. ' ' .. mode)
      end
      t.eq('', vim.fn.maparg(key, 's'), key .. ' not in select mode')
    end
  end)
  t.it('yac takes the class linewise, not a column block (B27)', function()
    open('c.py', PY_CLASS)
    local text, kind = yank('yac', { 3, 8 })
    t.eq('V', kind)
    t.eq(table.concat(PY_CLASS, '\n') .. '\n', text)
  end)
  t.it('daf deletes the function with the blank line after it, not the next def line (N25)', function()
    open('d.py', PY_CLASS)
    vim.api.nvim_win_set_cursor(0, { 3, 8 })
    vim.cmd('normal daf')
    t.eq({ 'class Foo:', '    def baz(self, x):', '        # the sum', '        y = x + 1', '        return y' }, lines())
  end)
  t.it('yaf on the last function takes the blank line before it; af works from visual mode', function()
    open('d2.py', PY_CLASS)
    local text = yank('yaf', { 7, 8 })
    t.eq('\n    def baz(self, x):\n        # the sum\n        y = x + 1\n        return y\n', text)
    t.eq('    def bar(self):\n        return 1\n\n', (yank('Vafy', { 2, 6 })))
  end)
  t.it('as is nvim\'s "a sentence" again: das in markdown deletes a sentence (B28, R22)', function()
    for _, mode in ipairs({ 'x', 'o' }) do
      t.eq('', vim.fn.maparg('as', mode), 'as ' .. mode)
    end
    open('s.md', { 'One sentence here. Two words.' })
    vim.api.nvim_win_set_cursor(0, { 1, 2 })
    vim.cmd('normal das')
    t.eq({ 'Two words.' }, lines())
  end)
  t.it('yaS takes the local scope (a C block)', function()
    open('s.c', C_FILE)
    local text = yank('yaS', { 11, 4 })
    t.truthy(text:find('^{') and text:find('return x;'), text)
  end)
  t.it('dif keeps the signature and the braces (charwise body)', function()
    open('d3.c', C_FILE)
    vim.api.nvim_win_set_cursor(0, { 11, 4 })
    vim.cmd('normal dif')
    t.eq({ 'int two(struct Foo *p)', '{', '', '}' }, vim.list_slice(lines(), 9, 12))
  end)
end)

t.describe('iF / aF / iC / aC (R6)', function()
  t.it('are text objects in visual and operator-pending mode only; vif / vaf / vic / vac are gone', function()
    for _, key in ipairs({ 'iF', 'aF', 'iC', 'aC' }) do
      for _, mode in ipairs({ 'x', 'o' }) do
        t.truthy(vim.fn.maparg(key, mode, false, true).callback, key .. ' ' .. mode)
      end
      t.eq('', vim.fn.maparg(key, 'n'), key .. ' n')
      t.eq('', vim.fn.maparg(key, 's'), key .. ' s')
    end
    for _, key in ipairs({ 'vif', 'vaf', 'vic', 'vac' }) do
      t.eq('', vim.fn.maparg(key, 'n'), key)
    end
  end)
  t.it('yaF / vaFy on a one-line function take one line (B29)', function()
    open('e.c', C_FILE)
    local text, kind = yank('yaF', { 7, 4 })
    t.eq('int one(void) { return 1; }\n', text)
    t.eq('V', kind)
    t.eq('int one(void) { return 1; }\n', (yank('vaFy', { 7, 4 })))
  end)
  t.it('iF in C leaves out the brace lines (B30); diF deletes them', function()
    open('f.c', C_FILE)
    t.eq('    int x = p->a;\n    return x;\n', (yank('yiF', { 11, 4 })))
    t.eq('    int x = p->a;\n    return x;\n', (yank('viFy', { 11, 4 })))
    vim.api.nvim_win_set_cursor(0, { 11, 4 })
    vim.cmd('normal diF')
    t.eq({ 'int two(struct Foo *p)', '{', '}' }, vim.list_slice(lines(), 9, 11))
  end)
  t.it('iF on an empty body selects nothing and says so', function()
    open('g.c', C_FILE)
    local notes = t.notifications(function()
      t.eq('', (yank('yiF', { 17, 0 })))
    end)
    t.truthy(notes[1] and notes[1][1]:find('empty'), vim.inspect(notes))
  end)
  t.it('iF in Python takes the comment before the body', function()
    open('h.py', PY_CLASS)
    t.eq('        # the sum\n        y = x + 1\n        return y\n', (yank('yiF', { 7, 8 })))
  end)
  t.it('aF inside a C# constructor selects it (N23)', function()
    open('i.cs', { 'public class Box', '{', '    public Box(int size)', '    {', '        this.size = size;', '    }', '}' })
    t.eq('    public Box(int size)\n    {\n        this.size = size;\n    }\n', (yank('yaF', { 5, 8 })))
  end)
  t.it('iC / aC on a Go struct (B31)', function()
    open('j.go', { 'package main', '', 'type Point struct {', '\tX int', '\tY int', '}', '' })
    t.eq('type Point struct {\n\tX int\n\tY int\n}\n', (yank('yaC', { 4, 1 })))
    t.eq('type Point struct {\n\tX int\n\tY int\n}\n', (yank('viCy', { 4, 1 })))
  end)
  t.it('iC on a C# struct and aC on a Java interface (B31)', function()
    open('k.cs', { 'struct P', '{', '    int x;', '}' })
    t.eq('{\n    int x;\n}\n', (yank('yiC', { 3, 4 })))
    open('L.java', { 'interface Shape', '{', '    double area();', '}' })
    t.eq('interface Shape\n{\n    double area();\n}\n', (yank('vaCy', { 3, 4 })))
  end)
  t.it('iC in Lua says the filetype is not supported (B31)', function()
    open('m.lua', { 'local t = {}', 'return t' })
    local notes = t.notifications(function()
      yank('viC', { 1, 0 })
    end)
    t.truthy(notes[1] and notes[1][1]:find('unsupported filetype: lua'), vim.inspect(notes))
  end)
  t.it('<leader>tso / <leader>tsi are gone; nvim\'s an / in grow and shrink the node (R5)', function()
    for _, mode in ipairs({ 'n', 'x', 'o' }) do
      t.eq('', vim.fn.maparg('<leader>tso', mode), 'tso ' .. mode)
      t.eq('', vim.fn.maparg('<leader>tsi', mode), 'tsi ' .. mode)
    end
    open('n.c', C_FILE)
    vim.api.nvim_win_set_cursor(0, { 11, 12 })
    vim.cmd('normal vanany')
    t.eq('x = p->a', vim.fn.getreg('"'), 'p, then p->a, then x = p->a')
    vim.api.nvim_win_set_cursor(0, { 11, 12 })
    vim.cmd('normal vananiny')
    t.eq('p->a', vim.fn.getreg('"'), 'and back one level')
  end)
end)

t.describe(':SkeletonCopy', function()
  t.it('keeps the text after a body and replaces callbacks and generators (B32, B33)', function()
    open('o.js', JS_FILE)
    quiet('SkeletonCopy')
    t.eq(table.concat({
      'const f = () => ...;',
      '',
      'items.forEach(function (x) ...);',
      '',
      'function* gen() ...',
      'const short = () => { return 1; };',
    }, '\n'), vim.fn.getreg('+'))
  end)
  t.it('! keeps the comments', function()
    open('p.js', JS_FILE)
    quiet('SkeletonCopy!')
    t.truthy(vim.fn.getreg('+'):find('// a callback', 1, true))
  end)
  t.it('drops comment lines by the syntax tree: code starting with * stays, block comments go (N24)', function()
    open('q.js', { 'const total = first', '  * second;', '/*', ' * header', ' */', 'let x;' })
    quiet('SkeletonCopy')
    t.eq('const total = first\n  * second;\nlet x;', vim.fn.getreg('+'))
    open('r.c', { '/*', ' * The header.', ' */', 'int x; // kept: code', '// gone' })
    quiet('SkeletonCopy')
    t.eq('int x; // kept: code', vim.fn.getreg('+'))
  end)
  t.it('json adds the metadata header with each body\'s skeleton line', function()
    local path = open('s.js', JS_FILE)
    quiet('SkeletonCopy json')
    local text = vim.fn.getreg('+')
    local header, json, body = text:match('^(.-)\n(%b{})\n%-%-%- SKELETON %-%-%-\n(.*)$')
    t.eq('--- SKELETON METADATA ---', header)
    local meta = vim.json.decode(json)
    t.eq(require('nvconf.core.paths').normalize(path), meta.file)
    t.eq('javascript', meta.language)
    t.eq(#JS_FILE, meta.original_line_count)
    t.eq(6, meta.skeleton_line_count)
    t.eq(true, meta.comments_removed)
    t.eq({ 1, 3, 5 }, vim.tbl_map(function(r)
      return r.skeleton_line
    end, meta.replacements))
    t.eq(6, #vim.split(body, '\n'))
  end)
  t.it('skeletonize(): every body by default, nested ones null in the meta', function()
    local result = skeleton.skeletonize({ 'function a() {', '  function b() {', '    x();', '  }', '}', 'function c() { y(); }' }, 'javascript', { include_meta = true })
    t.eq({ 'function a() ...', 'function c() ...' }, result.lines)
    t.eq(nil, result.meta.file)
    t.eq({ 1, vim.NIL, 2 }, vim.tbl_map(function(r)
      return r.skeleton_line
    end, result.meta.replacements))
    t.truthy(skeleton.format_combined_text(result):find('"file": null', 1, true))
  end)
  t.it('two bodies on one line both get their skeleton line', function()
    local result = skeleton.skeletonize({ 'run(function () {', '  a();', '}, function () {', '  b();', '});' }, 'javascript', { include_meta = true })
    t.eq({ 'run(function () ..., function () ...);' }, result.lines)
    t.eq({ 1, 1 }, vim.tbl_map(function(r)
      return r.skeleton_line
    end, result.meta.replacements))
  end)
  t.it('C# expression bodies and React filetypes (I15)', function()
    t.eq({ 'class A {', '  int X() ...;', '}' }, skeleton.skeletonize({ 'class A {', '  int X() => 1;', '}' }, 'c_sharp').lines)
    open('t.tsx', { 'export function App() {', '  const a = 1;', '  const b = 2;', '  return <div>{a + b}</div>;', '}' })
    t.eq('typescriptreact', vim.bo.filetype)
    quiet('SkeletonCopy')
    t.eq('export function App() ...', vim.fn.getreg('+'))
  end)
  t.it('an unsupported filetype gets a warning', function()
    open('u.md', { '# x' })
    local notes = t.notifications(function()
      vim.cmd('SkeletonCopy')
    end)
    t.truthy(notes[1] and notes[1][1]:find('SkeletonCopy handles'), vim.inspect(notes))
  end)
end)

t.describe(':FindCustomTypes', function()
  t.it('C: a struct is declared where its body is, typedefs count (B34)', function()
    open('v.c', C_FILE)
    quiet('FindCustomTypes!')
    local list = vim.fn.getqflist({ title = 1, items = 1 })
    t.eq('FindCustomTypes', list.title)
    local decls = {}
    for _, it in ipairs(list.items) do
      if it.text:find('^%[DECL') then
        table.insert(decls, it.lnum .. ' ' .. it.text)
      end
    end
    t.eq({ '3 [DECL:struct] Foo', '5 [DECL:type] Bar' }, decls)
    vim.cmd('cclose')
  end)
  t.it('C++ using aliases', function()
    open('w.cpp', { 'using Id = int;', 'Id next(Id id) { return id + 1; }' })
    local decls, uses = require('nvconf.treesitter.custom_types').collect(0, 'cpp', ts.root(0))
    t.eq('alias', decls.Id.kind)
    t.eq(3, #uses.Id, 'the alias and the return and parameter types')
  end)
  t.it('a second run reuses the report split (B35)', function()
    open('x.c', C_FILE)
    vim.cmd('FindCustomTypes')
    local report = vim.api.nvim_get_current_buf()
    t.eq('[CustomTypes]', vim.fn.fnamemodify(vim.api.nvim_buf_get_name(report), ':t'))
    t.truthy(vim.tbl_contains(vim.api.nvim_buf_get_lines(report, 0, -1, false), '>> Custom Type Declarations (2)'))
    vim.cmd('wincmd p')
    local wins = #vim.api.nvim_list_wins()
    vim.cmd('FindCustomTypes')
    t.eq(wins, #vim.api.nvim_list_wins())
    t.eq(report, vim.api.nvim_get_current_buf())
  end)
end)

t.describe('async helper (JS / TS)', function()
  local function type_await(pos, keys)
    vim.api.nvim_win_set_cursor(0, pos)
    vim.api.nvim_feedkeys(vim.keycode(keys or 'A await<Esc>'), 'mtx', false)
  end
  local CLASS = { 'class K {', '  static foo() {', '    x;', '  }', '  static async bar() {', '    y;', '  }', '  *gen() {', '    z;', '  }', '}' }
  t.it('a t typed by a macro or :normal stays in order (B124)', function()
    open('y.js', CLASS)
    vim.cmd('normal! G')
    vim.api.nvim_feedkeys(vim.keycode('olet x<Esc>'), 'mtx', false)
    t.eq('let x', vim.api.nvim_get_current_line())
  end)
  t.it('async goes after the modifiers, never twice (B125)', function()
    open('z.js', CLASS)
    type_await({ 3, 4 })
    t.eq('  static async foo() {', lines()[2])
    t.eq('    x; await', lines()[3])
    type_await({ 6, 4 })
    t.eq('  static async bar() {', lines()[5])
    type_await({ 9, 4 })
    t.eq('  async *gen() {', lines()[8])
  end)
  t.it('a one-line arrow function and a function expression (B125)', function()
    open('aa.ts', { 'const g = () => 1', 'const h = function () { return 1; }' })
    type_await({ 1, 0 }, 'A + awai<Esc>')
    t.eq('const g = () => 1 + awai', lines()[1], 'no t typed: nothing')
    type_await({ 1, 0 }, 'At<Esc>')
    t.eq('const g = async () => 1 + await', lines()[1])
    type_await({ 2, 24 }, 'iawait <Esc>')
    t.eq('const h = async function () { await return 1; }', lines()[2])
  end)
  t.it('outside a function a t is just a t', function()
    open('bb.js', { 'let a = 1;' })
    type_await({ 1, 0 })
    t.eq('let a = 1; await', lines()[1])
  end)
end)

t.describe('preproc match', function()
  local PRE = { '#ifdef FOO', 'int a;', '#else', 'int b;', '#endif' }
  local function match_count(win)
    return #vim.tbl_filter(function(m)
      return m.group == 'PreprocParen'
    end, vim.fn.getmatches(win))
  end
  t.it('highlights the group in the current window only, nothing left behind (B126)', function()
    open('cc.c', PRE)
    local first = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.api.nvim_exec_autocmds('CursorMoved', {})
    t.eq(1, match_count(first))
    vim.cmd('vsplit')
    local second = vim.api.nvim_get_current_win()
    t.eq(0, match_count(first), 'the window left')
    t.eq(1, match_count(second), 'the same buffer, the current window')
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    vim.api.nvim_exec_autocmds('CursorMoved', {})
    t.eq(0, match_count(second), 'off a directive')
  end)
  t.it('the toggle and the jumps', function()
    local pm = require('nvconf.features.preproc_match')
    open('dd.c', PRE)
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    t.notifications(pm.toggle)
    vim.api.nvim_exec_autocmds('CursorMoved', {})
    t.eq(0, match_count(0), 'off')
    t.notifications(pm.toggle)
    t.eq(1, match_count(0), 'on again')
    pm.jump(1)
    t.eq(3, vim.api.nvim_win_get_cursor(0)[1])
    pm.jump(-1)
    t.eq(1, vim.api.nvim_win_get_cursor(0)[1])
    pm.jump(-1)
    t.eq(5, vim.api.nvim_win_get_cursor(0)[1], 'cycles')
    t.truthy(vim.fn.maparg('<leader>#', 'n', false, true).callback)
  end)
end)

t.describe('nvim-treesitter adapter', function()
  t.it('stale_queries() finds links to another plugin copy or nowhere (B36)', function()
    local config = require('nvim-treesitter.config')
    local install = require('nvim-treesitter.install')
    local real = config.get_install_dir('')
    local fake = t.tmpdir('ts_install')
    local queries = fake .. '/queries'
    vim.fn.mkdir(queries, 'p')
    vim.fn.mkdir(fake .. '/old_copy/c', 'p')
    -- as nvim-treesitter links them: junctions on Windows, which need no privilege
    local as_dir = { dir = true, junction = true }
    assert(vim.uv.fs_symlink(fake .. '/old_copy/c', queries .. '/c', as_dir))
    assert(vim.uv.fs_symlink(install.get_package_path('runtime', 'queries', 'cpp'), queries .. '/cpp', as_dir))
    assert(vim.uv.fs_symlink(fake .. '/gone', queries .. '/lua', as_dir))
    config.setup({ install_dir = fake })
    local ok, stale = pcall(require('nvconf.plugins.setup.treesitter').stale_queries)
    config.setup({ install_dir = real })
    t.truthy(ok, stale)
    t.eq({ 'c', 'lua' }, stale)
  end)
  -- N74: a parser another nvim had loaded while it was updated
  local REPLACED = 'vim.so7.875357562859e+14'
  local function with_parsers(files, fn)
    local config = require('nvim-treesitter.config')
    local real = config.get_install_dir('')
    local fake = t.tmpdir('ts_replaced')
    vim.fn.mkdir(fake .. '/queries', 'p')
    vim.fn.mkdir(fake .. '/parser', 'p')
    for name, from in pairs(files) do
      if from == '' then
        t.write(fake .. '/parser/' .. name, { '' })
      else
        assert(vim.uv.fs_copyfile(from, fake .. '/parser/' .. name))
      end
    end
    config.setup({ install_dir = fake })
    local ok, err = pcall(fn, fake .. '/parser/')
    config.setup({ install_dir = real })
    t.truthy(ok, err)
  end
  t.it('check() deletes the parsers an update left and updates only real languages (N74)', function()
    local adapter = require('nvconf.plugins.setup.treesitter')
    local ts_plugin = require('nvim-treesitter')
    with_parsers({ ['vim.so'] = '', ['c.so'] = '', [REPLACED] = '' }, function(dir)
      local update, asked = ts_plugin.update, nil
      ts_plugin.update = function(langs)
        asked = langs
      end
      local ok, err = pcall(adapter.check)
      ts_plugin.update = update
      t.truthy(ok, err)
      table.sort(asked)
      t.eq({ 'c', 'vim' }, asked)
      t.eq(nil, vim.uv.fs_stat(dir .. REPLACED))
      t.truthy(vim.uv.fs_stat(dir .. 'vim.so'))
    end)
  end)
  if vim.fn.has('win32') == 1 then
    t.it('a replaced parser still loaded stays and is no language; once free it goes (N74)', function()
      local adapter = require('nvconf.plugins.setup.treesitter')
      local parser = vim.api.nvim_get_runtime_file('parser/vim.dll', false)[1]
      with_parsers({ ['vim.so'] = '', [REPLACED] = parser }, function(dir)
        local lib = require('ffi').load(t.native(dir .. REPLACED))
        adapter.remove_replaced()
        t.truthy(lib and vim.uv.fs_stat(dir .. REPLACED), 'in use')
        t.eq({ 'vim' }, adapter.installed())
        lib = nil
        collectgarbage()
        collectgarbage()
        adapter.remove_replaced()
        t.eq(nil, vim.uv.fs_stat(dir .. REPLACED), 'free')
      end)
    end)
  end
  t.it('the check is off in the tests', function()
    t.eq('0', vim.env.NVIM_TS_CHECK)
  end)
end)

close_all()
