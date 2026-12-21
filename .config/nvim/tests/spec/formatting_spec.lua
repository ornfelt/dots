-- nvconf.features.formatting and nvconf.features.case: the keys fed as typed, the buffer checked
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')

---Starts a new undo step: the buffer set up by t.buf is not undone with the change after it.
local function undo_break()
  vim.cmd('let &undolevels = &undolevels')
end

---Runs fn and returns what it printed.
---@param fn fun()
---@return string
local function printed(fn)
  local out = {}
  local orig = _G.print
  _G.print = function(...)
    table.insert(out, table.concat(vim.tbl_map(tostring, { ... }), ' '))
  end
  local ok, err = pcall(fn)
  _G.print = orig
  assert(ok, err)
  return table.concat(out, '\n')
end

---@param msgs { [1]: string, [2]: integer }[]
---@return string[]
local function texts(msgs)
  return vim.tbl_map(function(m)
    return m[1]
  end, msgs)
end

t.describe('<leader>w clean-ups', function()
  t.it('<leader>wr removes trailing whitespace, the view and the last search kept (B86)', function()
    t.buf({ 'a  ', 'b', 'c\t ' }, { 2, 0 })
    vim.fn.setreg('/', 'keepme')
    t.feed('<leader>wr')
    t.eq({ 'a', 'b', 'c' }, t.lines())
    t.eq({ 2, 0 }, vim.api.nvim_win_get_cursor(0))
    t.eq('keepme', vim.fn.getreg('/'))
  end)
  t.it('nothing to remove is reported as E486, without a traceback, the buffer unchanged', function()
    t.buf({ 'clean' })
    local msgs = t.notifications(function()
      t.feed('<leader>wr')
    end)
    t.eq({ { 'E486: Pattern not found: \\s\\+$', vim.log.levels.ERROR } }, msgs)
    t.eq({ 'clean' }, t.lines())
  end)
  t.it('<leader>wu removes zero-width spaces', function()
    t.buf({ 'a\226\128\139b' })
    t.feed('<leader>wu')
    t.eq({ 'ab' }, t.lines())
  end)
  t.it('<leader>wb removes control characters but keeps Tabs (B84)', function()
    t.buf({ 'x\ry', 'a\tb', 'c\0d', '\te\27\t\7f' })
    t.feed('<leader>wb')
    t.eq({ 'xy', 'a\tb', 'cd', '\te\tf' }, t.lines())
  end)
  t.it('<leader>wb on Tabs alone is nothing to remove (E486)', function()
    t.buf({ 'a\tb' })
    local msgs = t.notifications(function()
      t.feed('<leader>wb')
    end)
    t.truthy(msgs[1] and msgs[1][1]:find('E486', 1, true), vim.inspect(msgs))
    t.eq({ 'a\tb' }, t.lines())
  end)
  t.it('<leader>ws searches for trailing whitespace (n walks on)', function()
    t.buf({ 'a', 'b  ', 'c', 'd ' })
    t.feed('<leader>ws')
    t.eq('\\s\\+$', vim.fn.getreg('/'))
    t.eq(2, vim.fn.line('.'))
    t.feed('n')
    t.eq(4, vim.fn.line('.'))
  end)
end)

t.describe('typography', function()
  t.it('<leader>wa writes typographic characters in ASCII, keeps the cursor, one undo step', function()
    t.buf({ 'x', 'a → b ← c “q” ’s‘ … – — ≈ ·' }, { 2, 3 })
    undo_break()
    t.feed('<leader>wa')
    t.eq({ 'x', 'a -> b <- c "q" \'s\' ... - - ~ *' }, t.lines())
    t.eq({ 2, 3 }, vim.api.nvim_win_get_cursor(0))
    t.feed('u')
    t.eq({ 'x', 'a → b ← c “q” ’s‘ … – — ≈ ·' }, t.lines())
  end)
  t.it('reports the characters to replace (B88), the kinds and counts with DebugPrint, the search kept', function()
    vim.fn.setreg('/', 'keepme')
    t.buf({ 'a → b → c “q”' })
    local msgs = texts(t.notifications(function()
      t.feed('<leader>wa')
    end))
    t.eq({ 'Total characters expected to be replaced: 4' }, msgs)
    t.eq('keepme', vim.fn.getreg('/'))
    settings.set('DebugPrint', true, { quiet = true })
    t.buf({ 'a → b → c' })
    local text = printed(function()
      t.notifications(function()
        t.feed('<leader>wa')
      end)
    end)
    settings.set('DebugPrint', false, { quiet = true })
    t.truthy(text:find("'→' -> 2 occurrence(s)", 1, true), text)
    t.truthy(text:find('Kinds of character found: 1', 1, true), text)
  end)
  t.it('<leader>wm writes the math characters, counts them, says when there are none (B88)', function()
    t.buf({ 'x² + y³ = ⁿ√z²' })
    t.eq({ 'Total characters expected to be replaced: 5' }, texts(t.notifications(function()
      t.feed('<leader>wm')
    end)))
    t.eq({ 'x^2 + y^3 = ^nsqrtz^2' }, t.lines())
    t.buf({ 'plain – text' })
    t.eq({ 'No math characters found' }, texts(t.notifications(function()
      t.feed('<leader>wm')
    end)))
    t.eq({ 'plain – text' }, t.lines())
  end)
  t.it('<leader>wq straightens quotes only, silently', function()
    t.buf({ '’a‘ “b” …' })
    t.eq({}, t.notifications(function()
      t.feed('<leader>wq')
    end))
    t.eq({ "'a' \"b\" …" }, t.lines())
  end)
end)

t.describe('<leader>gu', function()
  t.it('capitalizes every word of the selected lines only, the search kept, its highlight off', function()
    vim.o.hlsearch = true
    t.buf({ 'hello big world', 'the RNLI boat', 'left alone' })
    vim.fn.setreg('/', 'big')
    vim.cmd('let v:hlsearch = 1')
    t.feed('Vj<leader>gu')
    t.eq({ 'Hello Big World', 'The RNLI Boat', 'left alone' }, t.lines())
    t.eq('big', vim.fn.getreg('/'))
    t.eq(0, vim.v.hlsearch)
    t.eq('n', vim.fn.mode())
  end)
  t.it('is visual only (R20)', function()
    t.eq('', vim.fn.maparg('<leader>gu', 's'))
  end)
end)

t.describe('<leader>=', function()
  t.it('formats JSON, one undo step back', function()
    if vim.fn.executable('jq') == 0 and vim.fn.executable('python3') == 0 then
      return t.skip('json', 'no jq or python3')
    end
    t.buf({ '{"a":1,"b":[1,2]}' })
    vim.bo.filetype = 'json'
    undo_break()
    t.feed('<leader>=')
    t.eq('{', t.lines()[1])
    t.truthy(#t.lines() > 3)
    t.feed('u')
    t.eq({ '{"a":1,"b":[1,2]}' }, t.lines())
  end)
  t.it('leaves invalid JSON as it is and shows the error (B87)', function()
    t.buf({ '{bad json' })
    vim.bo.filetype = 'json'
    local msgs = t.notifications(function()
      t.feed('<leader>=')
    end)
    t.eq({ '{bad json' }, t.lines())
    t.eq(vim.log.levels.ERROR, msgs[1][2])
    t.truthy(msgs[1][1]:find('failed (exit', 1, true), msgs[1][1])
  end)
  t.it('formats XML', function()
    if vim.fn.executable('xmllint') == 0 and vim.fn.executable('python3') == 0 then
      return t.skip('xml', 'no xmllint or python3')
    end
    t.buf({ '<a><b>x</b></a>' })
    vim.bo.filetype = 'xml'
    t.feed('<leader>=')
    t.truthy(vim.tbl_contains(t.lines(), '  <b>x</b>'), vim.inspect(t.lines()))
  end)
  t.it('says when the filetype has no formatter', function()
    t.buf({ 'x' })
    vim.bo.filetype = 'markdown'
    t.eq({ 'Unsupported file type!' }, texts(t.notifications(function()
      t.feed('<leader>=')
    end)))
  end)
  t.it('formats any other filetype through a language server that can (I38)', function()
    t.buf({ 'x = 1', 'y' })
    vim.bo.filetype = 'markdown'
    local buf = vim.api.nvim_get_current_buf()
    local client, asked = t.fake_lsp(buf, { documentFormattingProvider = true }, {
      ['textDocument/formatting'] = function()
        return { { range = { start = { line = 0, character = 1 }, ['end'] = { line = 0, character = 4 } }, newText = '=' } }
      end,
    })
    local msgs = t.notifications(function()
      t.feed('<leader>=')
    end)
    client:stop(true)
    t.eq({}, msgs)
    t.eq({ 'x=1', 'y' }, t.lines())
    t.truthy(vim.tbl_contains(asked, 'textDocument/formatting'), vim.inspect(asked))
  end)
  t.it('a language server that cannot format is not asked', function()
    t.buf({ 'x' })
    vim.bo.filetype = 'markdown'
    local client, asked = t.fake_lsp(vim.api.nvim_get_current_buf(), { hoverProvider = true })
    local msgs = texts(t.notifications(function()
      t.feed('<leader>=')
    end))
    client:stop(true)
    t.eq({ 'Unsupported file type!' }, msgs)
    t.truthy(not vim.tbl_contains(asked, 'textDocument/formatting'), vim.inspect(asked))
  end)
end)

t.describe('case commands', function()
  local cases = {
    { 'ToSnake', 'UseTestingMode = true', 0, 'use_testing_mode = true' },
    { 'ToKebab', 'UseTestingMode = true', 0, 'use-testing-mode = true' },
    { 'ToCamel', 'use-testing-mode = true', 0, 'useTestingMode = true' },
    { 'ToPascal', 'use_testing_mode = true', 0, 'UseTestingMode = true' },
    { 'ToSnake', 'HTTPServer = local', 0, 'http_server = local' },
    { 'ToSnake', 'DrawBB2 = false', 0, 'draw_bb2 = false' },
    { 'ToSnake', 'getX2Value = 0', 0, 'get_x2_value = 0' },
    { 'ToSnake', '    UseTestingMode = true', 0, '    use_testing_mode = true' },
    -- B85: the punctuation around the name stays
    { 'ToSnake', 'x = UseTestingMode;', 4, 'x = use_testing_mode;' },
    { 'ToKebab', 'obj.someField', 6, 'obj.some-field' },
    { 'ToSnake', 'foo(barBaz)', 5, 'foo(bar_baz)' },
    { 'ToCamel', '_private_var', 3, '_privateVar' },
  }
  for _, c in ipairs(cases) do
    t.it((':%s on %q'):format(c[1], c[2]), function()
      t.buf({ c[2] }, { 1, c[3] })
      vim.cmd(c[1])
      t.eq({ c[4] }, t.lines())
    end)
  end
  t.it('says when the name is already in that case, or there is none', function()
    t.buf({ 'use_testing_mode = true' })
    t.eq({ 'Could not convert: already in target case?' }, texts(t.notifications(function()
      vim.cmd('ToSnake')
    end)))
    t.buf({ '   ' })
    t.eq({ 'No word under cursor' }, texts(t.notifications(function()
      vim.cmd('ToSnake')
    end)))
  end)
end)
