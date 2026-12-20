-- The blink.cmp adapter of nvconf.completion (CompletionEngine = blink): the same keys as the
-- nvim-cmp one on top of blink's default preset, items from LSP, paths, snippets
-- (friendly-snippets) and the buffer, documentation shown with the selected item. blink's own
-- <Up> / <Down> stay as its preset has them: up selects the item above (B131: the old spec had
-- them swapped). No item is selected when the menu opens, as with nvim-cmp's 'noselect', so <Tab>
-- picks the first one under both engines.
local M = {}

local SOURCES = { 'lsp', 'path', 'snippets', 'buffer' }
-- the prebuilt Rust fuzzy matcher, the Lua one (with a warning) when it cannot be downloaded
local FUZZY = 'prefer_rust_with_warning'
local NERD_FONT = 'mono'
local FALLBACK = 'fallback'

-- each action as blink's command list; FALLBACK runs the key's own meaning when the menu is closed
local ACTIONS = {
  scroll_docs_up = { 'scroll_documentation_up', FALLBACK },
  scroll_docs_down = { 'scroll_documentation_down', FALLBACK },
  complete = { 'show', 'show_documentation', 'hide_documentation' },
  abort = { 'hide', FALLBACK },
  confirm = { 'select_and_accept', FALLBACK }, -- the first item when none is selected, as nvim-cmp's
  select_next = { 'select_next', FALLBACK },
  select_prev = { 'select_prev', FALLBACK },
}

---@param keys nvconf.CompletionKey[]
function M.setup(keys)
  local keymap = { preset = 'default' }
  for _, k in ipairs(keys) do
    keymap[k[1]] = ACTIONS[k[2]]
  end
  require('blink.cmp').setup({
    keymap = keymap,
    appearance = { nerd_font_variant = NERD_FONT },
    completion = {
      list = { selection = { preselect = false } },
      documentation = { auto_show = true },
    },
    sources = { default = SOURCES },
    fuzzy = { implementation = FUZZY },
  })
end

---@return table
function M.capabilities()
  return require('blink.cmp').get_lsp_capabilities(vim.lsp.protocol.make_client_capabilities())
end

return M
