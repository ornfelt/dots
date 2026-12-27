-- The nvim-cmp adapter of nvconf.completion: the insert-mode menu (LSP and path items first,
-- words of the buffer after them), `/` searches completed from the buffer's words, `:` from paths
-- and commands. Snippets from the servers expand through nvim's own vim.snippet.
local M = {}

-- item sources in groups: a later group shows only when the earlier ones have nothing
local SOURCES = { { { name = 'nvim_lsp' }, { name = 'path' } }, { { name = 'buffer' } } }
local SEARCH_SOURCES = { { name = 'buffer' } }
local CMDLINE_SOURCES = { { { name = 'path' } }, { { name = 'cmdline' } } }
local DOCS_SCROLL_LINES = 4
-- the root dir as cmp-path has it, and the same dir written so that '/<name>' can follow it
local ROOT, ROOT_BEFORE_NAME = '/', '/.'

---@param cmp table the cmp module
---@return table<nvconf.CompletionAction, function|table>
local function actions(cmp)
  return {
    scroll_docs_up = cmp.mapping.scroll_docs(-DOCS_SCROLL_LINES),
    scroll_docs_down = cmp.mapping.scroll_docs(DOCS_SCROLL_LINES),
    complete = cmp.mapping.complete(),
    abort = cmp.mapping.abort(),
    confirm = cmp.mapping.confirm({ select = true }),
    select_next = function(fallback)
      if cmp.visible() then
        cmp.select_next_item()
      else
        fallback()
      end
    end,
    select_prev = function(fallback)
      if cmp.visible() then
        cmp.select_prev_item()
      else
        fallback()
      end
    end,
  }
end

---Keeps cmp-path off the network on Windows. It lists a dir by <dir>/<name>, so for the root (a '/'
---typed after a quote, a space, `:e `) it asks for //<name>: to Windows a server of that name, which
---it looks up for seconds per name while nvim waits. My fork of cmp-path does not; this is for a PC
---whose clone is still hrsh7th's (vim.pack leaves it so when the lock file already names the fork).
local function keep_root_local()
  local source = require('cmp_path')
  local dirname = source._dirname
  source._dirname = function(...)
    local dir = dirname(...)
    return dir == ROOT and ROOT_BEFORE_NAME or dir
  end
end

---@param keys nvconf.CompletionKey[]
function M.setup(keys)
  local cmp = require('cmp')
  if require('nvconf.core.platform').is_windows then
    keep_root_local()
  end
  local flags = require('nvconf.core.flags')
  local act = actions(cmp)
  local mapping = {}
  for _, k in ipairs(keys) do
    mapping[k[1]] = cmp.mapping(act[k[2]], flags.to_modes(k.mode))
  end
  cmp.setup({
    snippet = {
      expand = function(args)
        vim.snippet.expand(args.body)
      end,
    },
    mapping = cmp.mapping.preset.insert(mapping),
    sources = cmp.config.sources(unpack(SOURCES)),
  })
  cmp.setup.cmdline('/', { mapping = cmp.mapping.preset.cmdline(), sources = SEARCH_SOURCES })
  cmp.setup.cmdline(':', { mapping = cmp.mapping.preset.cmdline(), sources = cmp.config.sources(unpack(CMDLINE_SOURCES)) })
end

---@return table
function M.capabilities()
  return require('cmp_nvim_lsp').default_capabilities(vim.lsp.protocol.make_client_capabilities())
end

return M
