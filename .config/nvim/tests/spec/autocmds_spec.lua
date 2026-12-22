-- nvconf.autocmds (comment leaders, indent, build dirs, the yank flash, line numbers, DOS line
-- endings) and nvconf.features.latex (pdflatex on save: a stand-in from tests/fixtures/fakebin on
-- Unix, the real one where it is installed).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local autocmds = require('nvconf.autocmds')
local latex = require('nvconf.features.latex')

-- a server's own message would count as one of pdflatex's: lua-language-server now and then
-- crashes when several start at the same moment (3.19.1, "Duplicate channel")
t.no_servers()

local FAKEBIN = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'fakebin')
local FAKE_ENV = t.fake_env()
local WAIT_MS = 10000
local YANK_NS = vim.hl.hl_op and 'nvim.hl.events' or 'nvim.hlyank' -- nvim 0.13, 0.12

---Opens a scratch file (written) holding text as it is (bytes).
---@param dir string
---@param name string
---@param text string
---@return string path
local function open_raw(dir, name, text)
  local path = vim.fs.joinpath(dir, name)
  local f = assert(io.open(path, 'wb'))
  f:write(text)
  f:close()
  vim.cmd('edit! ' .. vim.fn.fnameescape(path))
  return path
end

---@param path string
---@return string
local function bytes(path)
  local f = assert(io.open(path, 'rb'))
  local s = f:read('*a')
  f:close()
  return s
end

t.describe('comment leaders', function()
  t.it("c, r and o are out of 'formatoptions' in a lua and a c buffer", function()
    local dir = t.tmpdir('fo')
    for _, name in ipairs({ 'a.lua', 'a.c' }) do
      open_raw(dir, name, '')
      for _, flag in ipairs({ 'c', 'r', 'o' }) do
        t.eq(nil, vim.bo.formatoptions:find(flag, 1, true), name .. ' ' .. flag)
      end
    end
  end)
  t.it('o under a comment opens a plain line', function()
    open_raw(t.tmpdir('fo2'), 'b.lua', '-- a comment\n')
    t.feed('oxyz<Esc>')
    t.eq({ '-- a comment', 'xyz' }, t.lines())
  end)
end)

t.describe('indent', function()
  t.it('every filetype of the list indents by 2 spaces', function()
    for _, ft in ipairs(autocmds.INDENT_FILETYPES) do
      t.buf({ '' })
      vim.bo.filetype = ft
      t.eq({ 2, 2, 2, true }, { vim.bo.shiftwidth, vim.bo.tabstop, vim.bo.softtabstop, vim.bo.expandtab }, ft)
    end
  end)
  t.it('a c buffer keeps its own indent', function()
    t.buf({ '' })
    vim.bo.filetype = 'c'
    t.truthy(vim.bo.shiftwidth ~= autocmds.INDENT_WIDTH, 'shiftwidth ' .. vim.bo.shiftwidth)
  end)
end)

t.describe("'wildignore'", function()
  t.it('a rust, cs, c or cpp buffer adds its build dirs once; a text file none', function()
    local saved = vim.o.wildignore
    vim.o.wildignore = ''
    local dir = t.tmpdir('wild')
    open_raw(dir, 'a.txt', '')
    t.eq('', vim.o.wildignore)
    open_raw(dir, 'a.rs', '')
    t.eq('*/target/*', vim.o.wildignore)
    open_raw(dir, 'a.cs', '')
    open_raw(dir, 'b.cs', '')
    t.eq('*/target/*,*/bin/*,*/obj/*', vim.o.wildignore)
    open_raw(dir, 'a.c', '')
    open_raw(dir, 'a.cpp', '')
    t.eq('*/target/*,*/bin/*,*/obj/*,*/build/*', vim.o.wildignore)
    vim.o.wildignore = saved
  end)
end)

t.describe('the yank flash', function()
  t.it('yy highlights the yanked line (vim.hl, B12)', function()
    t.buf({ 'one', 'two' })
    t.feed('yy')
    local ns = vim.api.nvim_create_namespace(YANK_NS)
    local marks = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})
    t.eq(1, #marks)
  end)
end)

t.describe('line numbers', function()
  t.it('a file shown in a window without them gets them', function()
    local dir = t.tmpdir('num')
    open_raw(dir, 'a.txt', 'x\n')
    vim.wo.number = false
    open_raw(dir, 'b.md', 'y\n')
    t.eq(true, vim.wo.number)
  end)
  t.it('a terminal shown again keeps them off (B113)', function()
    vim.cmd('enew')
    vim.cmd('terminal')
    local term = vim.api.nvim_get_current_buf()
    t.eq(false, vim.wo.number)
    vim.cmd('enew')
    vim.cmd('buffer ' .. term)
    t.eq(false, vim.wo.number)
    vim.cmd('enew')
    vim.api.nvim_buf_delete(term, { force = true })
  end)
end)

t.describe('DOS line endings (B111, R33)', function()
  t.it('an LF .txt / .sql stays unix and is written back with LF', function()
    local dir = t.tmpdir('lf')
    for _, name in ipairs({ 'note.txt', 'q.sql' }) do
      local path = open_raw(dir, name, 'a\nb\n')
      t.eq('unix', vim.bo.fileformat, name)
      vim.cmd('silent write')
      t.eq('a\nb\n', bytes(path), name)
    end
  end)
  t.it('a CRLF .txt stays dos and is written back with CRLF', function()
    local path = open_raw(t.tmpdir('crlf'), 'c.txt', 'a\r\nb\r\n')
    t.eq('dos', vim.bo.fileformat)
    vim.cmd('silent write')
    t.eq('a\r\nb\r\n', bytes(path))
  end)
  t.it('a .txt / .sql with mixed endings is read as dos: no ^M, written back with CRLF', function()
    local dir = t.tmpdir('mixed')
    for _, name in ipairs({ 'm.txt', 'm.sql' }) do
      local path = open_raw(dir, name, 'a\nb\r\nc\n')
      t.eq({ 'a', 'b', 'c' }, t.lines(), name)
      t.eq('dos', vim.bo.fileformat, name)
      vim.cmd('silent write')
      t.eq('a\r\nb\r\nc\r\n', bytes(path), name)
    end
  end)
  t.it('an .md with mixed endings is left alone', function()
    open_raw(t.tmpdir('mixedmd'), 'm.md', 'a\nb\r\n')
    t.eq('unix', vim.bo.fileformat)
  end)
end)

---Waits until no build is running (the stand-in logs a line per run).
---@param log string
---@param runs integer
local function wait_runs(log, runs)
  t.truthy(vim.wait(WAIT_MS, function()
    return vim.fn.filereadable(log) == 1 and #t.read(log) >= runs
  end), runs .. ' pdflatex runs')
  vim.wait(WAIT_MS, function()
    return not latex.is_building()
  end)
end

t.describe('pdflatex on save', function()
  if FAKE_ENV then
    t.it('runs nonstop in the file\'s dir; a failure says so with the error (B112)', function()
      local dir = t.tmpdir('tex 1')
      local log = vim.fs.joinpath(dir, 'fake.log')
      t.with_env({ PATH = FAKE_ENV.PATH, NVCONF_BASH = FAKE_ENV.NVCONF_BASH, FAKE_PDFLATEX_LOG = log, FAKE_EXIT = '1' }, function()
        open_raw(dir, 'paper.tex', 'x\n')
        local msgs = t.notifications(function()
          vim.cmd('silent write')
          wait_runs(log, 1)
        end)
        t.eq({ '[-interaction=nonstopmode][-halt-on-error][-file-line-error][paper.tex] ' .. dir }, t.read(log))
        t.eq(1, #msgs, vim.inspect(msgs))
        t.eq('pdflatex paper.tex: exit 1: ./paper.tex:3: Undefined control sequence.', msgs[1][1])
      end)
    end)
    t.it('a save during a build builds once more after it; a success says nothing', function()
      local dir = t.tmpdir('tex2')
      local log = vim.fs.joinpath(dir, 'fake.log')
      t.with_env({ PATH = FAKE_ENV.PATH, NVCONF_BASH = FAKE_ENV.NVCONF_BASH, FAKE_PDFLATEX_LOG = log, FAKE_SLEEP = '0.5' }, function()
        open_raw(dir, 'q.tex', 'x\n')
        local msgs = t.notifications(function()
          vim.cmd('silent write')
          vim.cmd('silent write')
          vim.cmd('silent write')
          wait_runs(log, 2)
          vim.wait(800)
        end)
        t.eq(2, #t.read(log))
        t.eq({}, msgs)
      end)
    end)
  end
  if vim.fn.executable(latex.PROGRAM) == 1 then
    t.it('the real pdflatex: a broken file fails at once and leaves no process; a good one builds the PDF', function()
      local dir = t.tmpdir('real tex')
      open_raw(dir, 'broken.tex', '\\documentclass{article}\n\\begin{document}\n\\undefinedcommand\n\\end{document}\n')
      local function running()
        return vim.trim(vim.system({ 'pgrep', '-f', 'pdflatex.*broken.tex' }, { text = true }):wait().stdout) ~= ''
      end
      local msgs = t.notifications(function()
        vim.cmd('silent write')
        t.truthy(vim.wait(WAIT_MS * 3, function()
          return vim.fn.filereadable(vim.fs.joinpath(dir, 'broken.log')) == 1 and not running()
        end, 200), 'pdflatex ended')
        vim.wait(500)
      end)
      t.truthy(#msgs == 1 and msgs[1][1]:find('Undefined control sequence', 1, true), vim.inspect(msgs))
      t.eq(false, running())
      open_raw(dir, 'good.tex', table.concat(t.read(vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'sample.tex')), '\n') .. '\n')
      vim.cmd('silent write')
      t.truthy(vim.wait(WAIT_MS * 3, function()
        return vim.fn.filereadable(vim.fs.joinpath(dir, 'good.pdf')) == 1
      end), 'good.pdf')
    end)
  else
    t.skip('the real pdflatex', 'pdflatex is not installed')
  end
end)
