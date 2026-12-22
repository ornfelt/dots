-- nvconf.features.snippets (vim.snippet bodies per language: B116-B120, N43) and
-- nvconf.features.hellow (the templates under $code_root_dir, read without :read: N42).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local snippets = require('nvconf.features.snippets')
local hellow = require('nvconf.features.hellow')
local paths = require('nvconf.core.paths')

local SEARCH = 'before'

t.no_servers()

---A scratch buffer of a filetype, one empty line, the search register set.
---@param ft string
---@param lines? string[]
local function buf(ft, lines)
  t.buf(lines or { '' })
  vim.bo.filetype = ft
  vim.fn.setreg('/', SEARCH)
end

---Types keys in a buffer of ft and returns its lines. A list is typed one string at a time, as a
---user's keys come after the snippet selected a placeholder (vim.snippet queues the selection
---behind the keys already typed).
---@param ft string
---@param keys string|string[]
---@param lines? string[]
---@return string[]
local function typed(ft, keys, lines)
  buf(ft, lines)
  for _, k in ipairs(type(keys) == 'table' and keys or { keys }) do
    t.feed(k)
  end
  vim.snippet.stop()
  return t.lines()
end

t.describe('the snippets', function()
  t.it('every trigger of every group expands in each of its filetypes, the search register kept (B118)', function()
    for _, g in ipairs(snippets.GROUPS) do
      for _, ft in ipairs(g.filetypes) do
        for trigger in pairs(g.snippets) do
          local lines = typed(ft, 'i' .. trigger .. '<Tab><Esc>')
          local text = table.concat(lines, '\n')
          t.truthy(text ~= '' and not text:find(trigger .. '\t', 1, true), ft .. ' ' .. trigger .. ': ' .. text)
          t.eq(SEARCH, vim.fn.getreg('/'), ft .. ' ' .. trigger)
        end
      end
    end
  end)
  t.it('c souti: the typed name replaces the variable, Tab then goes to the end', function()
    t.eq({ 'printf("x: %d\\n", count);Z' }, typed('c', { 'isouti<Tab>', 'count<Tab>Z<Esc>' }))
  end)
  t.it('sout: the cursor between the quotes', function()
    t.eq({ 'std::cout << "hi" << std::endl;' }, typed('cpp', 'isout<Tab>hi<Esc>'))
    t.eq({ 'print("hi")' }, typed('python', 'isout<Tab>hi<Esc>'))
  end)
  t.it('html: the text goes between the tags, also above other tags (B116)', function()
    t.eq({ '<p>top</p>', '<b>BOLD</b> ', '<div>end</div>' }, typed('html', '2Gi<b<Tab>BOLD<Esc>', { '<p>top</p>', '', '<div>end</div>' }))
    t.eq({ '<em>it</em> ' }, typed('html', 'i<i<Tab>it<Esc>'))
  end)
  t.it('sh souti: the name after the $ (B117)', function()
    t.eq({ 'echo "x: $myvar";' }, typed('sh', { 'isouti<Tab>', 'myvar<Esc>' }))
  end)
  t.it('js soutb tests the variable (B119), soutf rounds it (N43)', function()
    t.eq({ 'console.log(`x: ${flag ? "true" : "false"}`);' }, typed('javascript', { 'isoutb<Tab>', 'flag<Esc>' }))
    t.eq({ 'console.log(`x: ${num.toFixed(2)}`);' }, typed('typescript', { 'isoutf<Tab>', 'num<Esc>' }))
  end)
  t.it('rust soutp prints the address (B119)', function()
    t.eq({ 'println!("x: {:p}", &ptr);' }, typed('rust', { 'isoutp<Tab>', 'ptr<Esc>' }))
  end)
  t.it('jsx and tsx buffers have the js snippets (B120)', function()
    t.eq({ 'console.log("hi");' }, typed('javascriptreact', 'isout<Tab>hi<Esc>'))
    t.eq({ 'console.log("hi");' }, typed('typescriptreact', 'isout<Tab>hi<Esc>'))
  end)
  t.it('php and ps1 keep the $ of the variable', function()
    t.eq({ 'echo "x: $n\\n";' }, typed('php', { 'isouti<Tab>', 'n<Esc>' }))
    t.eq({ 'Write-Host "x: $n" -ForegroundColor Blue' }, typed('ps1', { 'isouti<Tab>', 'n<Esc>' }))
  end)
  t.it('a loop: the bound first, Tab into the indented body', function()
    t.eq({ 'for i = 1, 9, 1 do', '  body', 'end' }, typed('lua', { 'ifor<Tab>', '9<Tab>body<Esc>' }))
    t.eq({ 'for i in range(5):' }, typed('python', 'ifor<Tab>5<Esc>'))
  end)
  t.it("line, oline and date in text buffers", function()
    t.eq({ string.rep('-', 82), 'x' }, typed('text', 'iline<Tab>x<Esc>'))
    t.eq({ string.rep('*', 42), '' }, typed('markdown', 'ioline<Tab><Esc>'))
    t.eq({ '<-- ' .. vim.fn.strftime('%Y-%m-%d %a') .. ' -->' }, typed('text', 'idate<Tab><Esc>'))
  end)
  t.it('a filetype without snippets keeps the word', function()
    t.eq('sout', vim.trim(typed('conf', 'isout<Tab><Esc>')[1]))
  end)
  t.it('the snippets follow a changed filetype, each buffer its own', function()
    buf('text')
    vim.bo.filetype = 'cs'
    t.feed('isout<Tab>a<Esc>')
    t.eq({ 'Console.WriteLine("a");' }, t.lines())
    t.truthy(vim.fn.maparg('sout<Tab>', 'i', false, true).buffer == 1)
    t.buf({ '' })
    t.eq('', vim.fn.maparg('sout<Tab>', 'i'))
  end)
end)

t.describe('hellow', function()
  t.it("hellow<Tab> puts the template below the line, normal mode, the cursor on its first line; the alternate file stays (N42)", function()
    local template = hellow.template('lua')
    if not (template and paths.is_file(template)) then
      t.skip('hellow lua', 'no template at ' .. tostring(template))
      return
    end
    local dir = t.tmpdir('hellow')
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/first.txt'))
    vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/h.lua'))
    t.feed('ihellow<Tab>')
    local want = vim.list_extend({ '' }, t.read(template))
    t.eq(want, t.lines())
    t.eq({ 2, 0 }, vim.api.nvim_win_get_cursor(0))
    t.eq('n', vim.fn.mode())
    t.eq(dir .. '/first.txt', t.slashes(vim.fn.expand('#:p')))
  end)
  t.it('every filetype with a template has its file', function()
    local missing = {}
    for ft in pairs(hellow.TEMPLATES) do
      if not paths.is_file(hellow.template(ft)) then
        table.insert(missing, ft)
      end
    end
    if paths.is_dir(vim.fs.dirname(hellow.template('lua'))) then
      t.eq({}, missing)
    else
      t.skip('templates', 'no hellow dir here')
    end
  end)
  t.it('a missing template says so; a filetype without one keeps the word', function()
    t.with_env({ code_root_dir = t.tmpdir('no templates') }, function()
      buf('go')
      local msgs = t.notifications(function()
        t.feed('ihellow<Tab>')
      end)
      t.eq(1, #msgs)
      t.truthy(msgs[1][1]:find('hellow: no template', 1, true))
    end)
    t.eq('hellow', vim.trim(typed('conf', 'ihellow<Tab><Esc>')[1]))
  end)
end)
