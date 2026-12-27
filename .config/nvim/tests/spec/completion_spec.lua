-- The completion keys under the configured engine (CompletionEngine), typed in insert mode: the
-- menu opens on <C-Space> with the buffer's words, <Tab> inserts the first item, <CR> accepts it,
-- <C-e> closes the menu and keeps the typed text. Run it for nvim's own completion with a settings
-- file that says `CompletionEngine: builtin` (tests/run.ps1 -Settings <file>), for blink.cmp under a
-- throwaway NVIM_APPNAME copy whose settings say `CompletionEngine: blink` (tests/run.sh -a <name>).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')

local ENGINE = settings.get('CompletionEngine')
local BUILTIN = ENGINE == settings.COMPLETION_ENGINES.BUILTIN
local STEP_MS = 400
local MENU_TIMEOUT_MS = 3000
local WORDS = 'alphabet alphanumeric'
vim.o.showmode = false -- no -- INSERT -- in the output

---@return boolean
local function menu_visible()
  if ENGINE == settings.COMPLETION_ENGINES.BLINK then
    return require('blink.cmp').is_menu_visible()
  elseif BUILTIN then
    return vim.fn.pumvisible() == 1
  end
  return require('cmp').visible()
end

---The menu's items in its order (the engines sort equal matches differently).
---@return string[]
local function items()
  local out = {}
  if ENGINE == settings.COMPLETION_ENGINES.BLINK then
    for _, it in ipairs(require('blink.cmp').get_items() or {}) do
      table.insert(out, it.label)
    end
  elseif BUILTIN then
    for _, it in ipairs(vim.fn.complete_info({ 'items' }).items) do
      table.insert(out, it.word)
    end
  else
    for _, e in ipairs(require('cmp').get_entries() or {}) do
      table.insert(out, e:get_word())
    end
  end
  return out
end

---@param list string[]
---@return string[]
local function sorted(list)
  local copy = vim.list_extend({}, list)
  table.sort(copy)
  return copy
end

---Types `typed` after `A` on a new line below WORDS, then each key of `keys` one step apart (a
---timer each, as insert mode waits for input), noting the line and the menu after each, then
---<Esc> once all are noted. Returns the notes.
---@param typed string
---@param keys string[]
---@param here? boolean in the current buffer (one with a server) instead of a new one
---@return { line: string, menu: boolean, items: string[] }[]
local function session(typed, keys, here)
  if not here then
    vim.cmd.enew({ bang = true })
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { WORDS, '' })
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  local notes = {}
  local left = false
  local function leave()
    if not left then
      left = true
      vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'n', false)
    end
  end
  for i, key in ipairs(keys) do
    vim.defer_fn(function()
      vim.api.nvim_feedkeys(vim.keycode(key), 'm', false)
      vim.defer_fn(function()
        vim.wait(MENU_TIMEOUT_MS, function()
          return key ~= '<C-Space>' or menu_visible()
        end, 50)
        notes[i] = { line = vim.api.nvim_get_current_line(), menu = menu_visible(), items = items() }
        if vim.tbl_count(notes) == #keys then
          leave()
        end
      end, STEP_MS / 2)
    end, i * STEP_MS)
  end
  vim.defer_fn(leave, (#keys + 1) * STEP_MS + MENU_TIMEOUT_MS) -- should a key's note fail
  vim.api.nvim_feedkeys('A' .. typed, 'nx!', false)
  return notes
end

t.describe('completion (' .. ENGINE .. ')', function()
  t.it('<C-Space> opens the menu with the buffer words, <Tab> inserts the first, <CR> accepts', function()
    local notes = session('alp', { '<C-Space>', '<Tab>', '<CR>' })
    local first = notes[1].items[1]
    t.eq({ 'alphabet', 'alphanumeric' }, sorted(notes[1].items))
    t.truthy(notes[1].menu, 'menu open')
    t.eq(first, notes[2].line) -- nothing preselected: the first <Tab> takes the first item
    t.eq(first, notes[3].line)
    t.eq(false, notes[3].menu)
  end)
  t.it('<CR> with the menu open and nothing selected accepts the first item', function()
    local notes = session('alp', { '<C-Space>', '<CR>' })
    t.eq(notes[1].items[1], notes[2].line)
    t.eq({ WORDS, notes[1].items[1] }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)
  t.it('<S-Tab> goes back up the list', function()
    local notes = session('alp', { '<C-Space>', '<Tab>', '<Tab>', '<S-Tab>' })
    t.eq(notes[1].items[2], notes[3].line)
    t.eq(notes[1].items[1], notes[4].line)
  end)
  t.it('<C-e> closes the menu and keeps the typed text', function()
    local notes = session('alp', { '<C-Space>', '<C-e>' })
    t.eq(false, notes[2].menu)
    t.eq('alp', notes[2].line)
  end)
  t.it('<CR> with the menu closed breaks the line', function()
    -- the space ends the word, so neither engine shows its menu (both open it while typing)
    local notes = session('alp ', { '<CR>' })
    t.eq(false, notes[1].menu)
    t.eq({ WORDS, 'alp ', '' }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)
end)

if ENGINE == settings.COMPLETION_ENGINES.CMP then
  t.describe('completion (cmp) of paths', function()
    local NAME = "a '/' alone lists the root and looks up no //<name> (a server's name on Windows)"
    if not require('nvconf.core.platform').is_windows then
      t.skip(NAME, 'Windows only')
      return
    end
    t.it(NAME, function()
      local line = 'x = "/'
      local fs_stat = vim.uv.fs_stat
      local servers, items = {}, {}
      -- looking a server up takes seconds per name: noted, not done
      vim.uv.fs_stat = function(path, ...)
        if path:find('^[/\\][/\\]') then
          table.insert(servers, path)
          return nil
        end
        return fs_stat(path, ...)
      end
      local ok, err = pcall(function()
        local params = { option = {}, offset = #line + 1, context = { bufnr = 0, cursor_before_line = line } }
        require('cmp_path').new():complete(params, function(found)
          items = found or {}
        end)
      end)
      vim.uv.fs_stat = fs_stat
      t.truthy(ok, tostring(err))
      t.eq({}, servers)
      local labels = vim.tbl_map(function(item)
        return item.label
      end, items)
      t.truthy(vim.tbl_contains(labels, 'Windows/'), vim.inspect(labels))
    end)
  end)
end

if not BUILTIN then
  return
end

t.describe('completion (builtin) with a server', function()
  t.it("the server's items come with the buffer's words, a snippet expands on <CR>", function()
    vim.cmd.enew({ bang = true })
    local client = t.fake_lsp(vim.api.nvim_get_current_buf(), { completionProvider = { triggerCharacters = { '.' } } }, {
      ['textDocument/completion'] = function()
        return { { label = 'alpine', insertText = 'alpine($1)', insertTextFormat = 2, documentation = 'from the server' } }
      end,
    }, nil, true)
    t.truthy(vim.bo.complete:find('o,', 1, true), vim.bo.complete)
    local notes = session('alp', { '<C-Space>', '<C-e>' }, true)
    t.truthy(vim.tbl_contains(notes[1].items, 'alphabet'), vim.inspect(notes[1].items))
    t.truthy(notes[1].items[1]:find('^alpine'), vim.inspect(notes[1].items)) -- the server's first
    notes = session('alpi', { '<C-Space>', '<CR>' }, true)
    t.eq('alpine()', notes[2].line)
    client:stop(true)
  end)
  t.it('with the menu closed <C-e> is the config\'s own: the end of the line', function()
    vim.cmd.enew({ bang = true })
    t.feed('ione two<Esc>0i')
    t.feed('i<C-e>!<Esc>')
    t.eq('one two!', vim.api.nvim_get_current_line())
  end)
  t.it('a buffer opened again after :bdelete has the keys again', function()
    local file = t.tmpdir('completion') .. '/words.txt'
    t.write(file, { 'one' })
    for _ = 1, 2 do
      vim.cmd.edit(vim.fn.fnameescape(file))
      vim.api.nvim_exec_autocmds('InsertEnter', { buffer = 0 })
      t.eq(1, vim.fn.maparg('<CR>', 'i', false, true).buffer)
      local buf = vim.api.nvim_get_current_buf()
      vim.cmd.enew({ bang = true })
      vim.cmd.bdelete(buf)
    end
  end)
  t.it('no menu while typing in a prompt', function()
    vim.cmd.enew({ bang = true })
    vim.bo.buftype = 'prompt'
    vim.api.nvim_exec_autocmds('InsertEnter', { buffer = 0 })
    t.eq(false, vim.bo.autocomplete)
    vim.cmd.bwipeout({ bang = true })
  end)
end)
