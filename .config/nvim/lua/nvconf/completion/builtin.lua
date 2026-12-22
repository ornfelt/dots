-- The adapter of nvconf.completion for nvim's own completion (CompletionEngine = builtin), no
-- plugin: 'autocomplete' opens the menu while typing, from the words of the buffers and, once a
-- server is attached, its items first (vim.lsp.completion: documentation beside the menu, snippets
-- through vim.snippet). `:`, `/` and `?` show their own menu while typing (wildtrigger()).
--
-- Against nvim-cmp: no paths while typing in insert mode (<C-x><C-f> completes one), and no icons.
local M = {}

local WORD_SOURCES = '.,w,b' -- this buffer, the other windows' buffers, the other loaded ones
-- 'o' is the omni function, which nvim's LSP client sets; without a server a filetype's own one
-- (python3complete, ...) would run at every key, so it is only added with a server attached
local LSP_SOURCES = 'o,' .. WORD_SOURCES
local MENU_OPTIONS = { 'popup', 'fuzzy' } -- on top of nvconf.completion's 'completeopt'
-- the command line's menu selects nothing by itself: <CR> runs what is typed
local WILDMODE = 'noselect:lastused,full'
local CMDLINE_TYPES = { ':', '/', '?' }
local PROMPT = 'prompt'
local NOTHING_SELECTED = -1
local DOCS_SCROLL_LINES = 4
local SCROLL_DOWN, SCROLL_UP = '\5', '\25' -- <C-e>, <C-y>
local GROUP = 'nvconf.completion.builtin'
-- the buffer variable of a buffer that has the keys: :bdelete drops it together with the maps
local KEYS_SET = 'nvconf_completion_keys'

---@return boolean
local function menu_open()
  return vim.fn.pumvisible() == 1
end

---What a key does with the menu closed: the map it already has (nvim's snippet jumps on <Tab>, the
---config's line end on <C-e>), else the key itself.
---@param key string
---@return fun(): string
local function without_menu(key)
  local own = vim.fn.maparg(key, 'i', false, true)
  if own.callback and own.expr == 1 then
    return own.callback
  end
  return function()
    return own.rhs or key
  end
end

---Scrolls the documentation beside the menu, when there is one.
---@param scroll string
---@param fallback fun(): string
---@return fun()
local function scroll_docs(scroll, fallback)
  return function()
    local win = menu_open() and vim.fn.complete_info({ 'preview_winid' }).preview_winid
    if win and vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_call(win, function()
        vim.cmd('normal! ' .. DOCS_SCROLL_LINES .. scroll)
      end)
    else
      vim.api.nvim_feedkeys(vim.keycode(fallback()), 'n', false)
    end
  end
end

---An expr map's function: in_menu's keys while the menu is open.
---@param in_menu string|fun(): string
---@param fallback fun(): string
---@return fun(): string
local function while_open(in_menu, fallback)
  return function()
    if not menu_open() then
      return fallback()
    end
    return type(in_menu) == 'function' and in_menu() or in_menu --[[@as string]]
  end
end

---<CR>: the selected item, the first one when none is.
---@return string
local function confirm()
  local selected = vim.fn.complete_info({ 'selected' }).selected
  return selected == NOTHING_SELECTED and '<C-n><C-y>' or '<C-y>'
end

---@type table<nvconf.CompletionAction, fun(fallback: fun(): string): (fun(): string?), boolean> the
---map's function for a fallback, and whether it is an expr map
local ACTIONS = {
  scroll_docs_up = function(fallback)
    return scroll_docs(SCROLL_UP, fallback), false
  end,
  scroll_docs_down = function(fallback)
    return scroll_docs(SCROLL_DOWN, fallback), false
  end,
  complete = function()
    return while_open('<Ignore>', function()
      return '<C-n>' -- with 'noselect' it only opens the menu
    end), true
  end,
  abort = function(fallback)
    return while_open('<C-e>', fallback), true
  end,
  confirm = function(fallback)
    return while_open(confirm, fallback), true
  end,
  select_next = function(fallback)
    return while_open('<C-n>', fallback), true
  end,
  select_prev = function(fallback)
    return while_open('<C-p>', fallback), true
  end,
}

---Sets the keys in a buffer, over the maps they fall back to.
---@param buf integer
---@param keys nvconf.CompletionKey[]
local function map_keys(buf, keys)
  if vim.b[buf][KEYS_SET] then
    return
  end
  vim.b[buf][KEYS_SET] = true
  local keymap = require('nvconf.core.keymap')
  for _, k in ipairs(keys) do
    local rhs, expr = ACTIONS[k[2]](without_menu(k[1]))
    keymap.set_declared(k[1], rhs, { mode = k.mode, desc = k.desc, expr = expr, buffer = buf })
  end
end

---A menu item's place among the server's: its sortText, else its label; nil for a buffer's word.
---@param item table
---@return string?
local function server_order(item)
  local lsp_item = vim.tbl_get(item, 'user_data', 'nvim', 'lsp', 'completion_item')
  return lsp_item and (lsp_item.sortText or lsp_item.label)
end

---The server's items in its order, then the words (nvim puts the words first).
---@param a table
---@param b table
---@return boolean
local function server_first(a, b)
  local x, y = server_order(a), server_order(b)
  if x and y and x ~= y then
    return x < y
  elseif (x == nil) ~= (y == nil) then
    return x ~= nil
  end
  return a.word < b.word
end

---@param keys nvconf.CompletionKey[]
local function setup_autocmds(keys)
  local au = require('nvconf.core.autocmd')
  local group = au.augroup(GROUP)
  au.autocmd('LspAttach', {
    group = group,
    callback = function(ev)
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if client and client:supports_method('textDocument/completion', ev.buf) then
        vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true, cmp = server_first })
        vim.bo[ev.buf].complete = LSP_SOURCES
      end
    end,
    desc = "Completion: the server's items in the menu",
  })
  au.autocmd('InsertEnter', {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].buftype == PROMPT then
        vim.bo[ev.buf].autocomplete = false
      else
        map_keys(ev.buf, keys)
      end
    end,
    desc = 'Completion: the menu keys in the buffer; no menu in a prompt (a picker)',
  })
  au.autocmd('CmdlineChanged', {
    group = group,
    pattern = CMDLINE_TYPES,
    callback = function()
      vim.fn.wildtrigger()
    end,
    desc = "Completion: the command line's and a search's menu while typing",
  })
end

---@param keys nvconf.CompletionKey[]
function M.setup(keys)
  vim.opt.completeopt:append(MENU_OPTIONS)
  vim.o.complete = WORD_SOURCES
  vim.o.autocomplete = true
  vim.o.wildmode = WILDMODE
  setup_autocmds(keys)
end

---@return table
function M.capabilities()
  return vim.lsp.protocol.make_client_capabilities()
end

return M
