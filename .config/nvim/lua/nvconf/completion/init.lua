-- Insert-mode completion, one interface over the engine the CompletionEngine setting picks:
-- nvim-cmp (nvconf.completion.cmp, the default), blink.cmp (nvconf.completion.blink) or nvim's own
-- (nvconf.completion.builtin). All get the same keys (KEYS below, as abstract actions each adapter
-- maps to its engine), so a switch changes the menu's look, not how it is driven. Only the chosen engine's plugins are installed
-- and loaded (the specs' CompletionEngine gates).
--
--   local completion = require('nvconf.completion')
--   completion.setup()                 -- after the plugin setups (nvconf.init)
--   completion.capabilities()          -- what the LSP clients announce (nvconf.lsp)
local settings = require('nvconf.settings')
local F = require('nvconf.core.flags')

local M = {}

local SETTING = 'CompletionEngine'
local ADAPTERS = {
  [settings.COMPLETION_ENGINES.CMP] = 'nvconf.completion.cmp',
  [settings.COMPLETION_ENGINES.BLINK] = 'nvconf.completion.blink',
  [settings.COMPLETION_ENGINES.BUILTIN] = 'nvconf.completion.builtin',
}
-- the popup menu for 'complete' / omni completion: shown for one match too, nothing preselected
local COMPLETEOPT = 'menu,menuone,noselect'
local SET_NAME = 'completion'

---@alias nvconf.CompletionAction 'scroll_docs_up'|'scroll_docs_down'|'complete'|'abort'|'confirm'|'select_next'|'select_prev'

---@class nvconf.CompletionKey
---@field [1] string lhs
---@field [2] nvconf.CompletionAction
---@field mode integer flags.mode
---@field desc string

---The keys every engine sets while their menu can show (each falls back to the key's own meaning
---when the menu is closed).
---@type nvconf.CompletionKey[]
M.KEYS = {
  { '<C-b>', 'scroll_docs_up', mode = F.mode.I, desc = 'Completion: scroll the documentation up' },
  { '<C-f>', 'scroll_docs_down', mode = F.mode.I, desc = 'Completion: scroll the documentation down' },
  { '<C-Space>', 'complete', mode = F.mode.I, desc = 'Completion: open the menu' },
  { '<C-e>', 'abort', mode = F.mode.I, desc = 'Completion: close the menu (else the key as before)' },
  { '<CR>', 'confirm', mode = F.mode.I, desc = 'Completion: accept the selected item (the first when none)' },
  { '<Tab>', 'select_next', mode = F.mode.I + F.mode.S, desc = 'Completion: select the next item (else a Tab)' },
  { '<S-Tab>', 'select_prev', mode = F.mode.I + F.mode.S, desc = 'Completion: select the previous item' },
}

---@class nvconf.CompletionAdapter
---@field setup fun(keys: nvconf.CompletionKey[]) configure the engine (its plugin is loaded)
---@field capabilities fun(): table the client capabilities with the engine's additions

---The adapter's module name for the CompletionEngine setting.
---@return string
function M.adapter_module()
  return ADAPTERS[settings.get(SETTING)] or ADAPTERS[settings.COMPLETION_ENGINES.CMP]
end

---@return nvconf.CompletionAdapter
local function adapter()
  return require(M.adapter_module())
end

---The capabilities the LSP clients announce: nvim's own plus what the engine adds (snippets,
---resolve support, ...). nvim's alone when the engine's plugin is missing.
---@return table
function M.capabilities()
  local ok, caps = pcall(function()
    return adapter().capabilities()
  end)
  return ok and caps or vim.lsp.protocol.make_client_capabilities()
end

---Declares the keys (the export and the conflict check see them on every PC), sets
---'completeopt' and configures the engine.
function M.setup()
  local keymap = require('nvconf.core.keymap')
  for _, k in ipairs(M.KEYS) do
    -- in place of nvim's insert keys (and its snippet <Tab> / <S-Tab>) on purpose
    keymap.declare(k[1], { mode = k.mode, set = SET_NAME, desc = k.desc, overrides = true })
  end
  vim.o.completeopt = COMPLETEOPT
  local ok, err = xpcall(function()
    adapter().setup(M.KEYS)
  end, debug.traceback)
  if not ok then
    require('nvconf.core.log').error('completion setup failed (' .. M.adapter_module() .. '): ' .. err)
  end
end

return M
