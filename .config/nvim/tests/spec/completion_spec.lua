-- The completion keys under the configured engine (CompletionEngine), typed in insert mode: the
-- menu opens on <C-Space> with the buffer's words, <Tab> inserts the first item, <CR> accepts it,
-- <C-e> closes the menu and keeps the typed text. Run it for blink.cmp under a throwaway
-- NVIM_APPNAME copy whose settings say `CompletionEngine: blink` (tests/run.sh -a <name>).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')

local ENGINE = settings.get('CompletionEngine')
local STEP_MS = 400
local MENU_TIMEOUT_MS = 3000
local WORDS = 'alphabet alphanumeric'
vim.o.showmode = false -- no -- INSERT -- in the output

---@return boolean
local function menu_visible()
  if ENGINE == settings.COMPLETION_ENGINES.BLINK then
    return require('blink.cmp').is_menu_visible()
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
---<Esc>. Returns the notes.
---@param typed string
---@param keys string[]
---@return { line: string, menu: boolean, items: string[] }[]
local function session(typed, keys)
  vim.cmd.enew({ bang = true })
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { WORDS, '' })
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  local notes = {}
  for i, key in ipairs(keys) do
    vim.defer_fn(function()
      vim.api.nvim_feedkeys(vim.keycode(key), 'm', false)
      vim.defer_fn(function()
        vim.wait(MENU_TIMEOUT_MS, function()
          return key ~= '<C-Space>' or menu_visible()
        end, 50)
        notes[i] = { line = vim.api.nvim_get_current_line(), menu = menu_visible(), items = items() }
      end, STEP_MS / 2)
    end, i * STEP_MS)
  end
  vim.defer_fn(function()
    vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'n', false)
  end, (#keys + 1) * STEP_MS + MENU_TIMEOUT_MS)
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
