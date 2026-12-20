-- lua-language-server, as the client "luals" (nvim-lspconfig calls it lua_ls: this config is all
-- of it). It knows nvim's runtime ($VIMRUNTIME as a library, the vim global) and never indexes
-- the home dir.
--
-- $HOME is never a workspace root: a dotfile directly in the home dir (~/.wezterm.lua) has no
-- root marker above it, so the marker walk would end at the home dir, and the server would
-- index the whole profile (AppData, Downloads, scoop, ...), hit Lua.workspace.maxPreload and
-- never reach the few files the dotfile requires (`require 'claude'` finds nothing). Such files
-- are rooted at the small sidecar dir they require from instead: wezterm puts ~/.wezterm and
-- ~/.config/wezterm on package.path, so `require 'claude'` finds ~/.wezterm/claude.lua. Modules
-- with no file behind them (`require 'wezterm'`, served by the wezterm binary) resolve through
-- LuaCATS stubs when one of the stub dirs exists; nothing is created here.
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local ROOT_MARKERS = { '.luarc.json', '.luarc.jsonc', '.stylua.toml', 'stylua.toml', '.git' }
local HOME_SIDECARS = platform.is_windows and { '.wezterm' } or { '.config/wezterm' }
local STUB_LIBRARIES = { '.wezterm/types', '.config/wezterm/types', '.local/share/wezterm-types' }
local IGNORE_DIRS = {
  'build', 'node_modules', 'third_party', '.git', 'AppData', 'Application Data', 'scoop', '.vim',
  'Downloads', 'OneDrive', '.cargo', '.rustup', '.nuget', '.cache', '.local/share',
}

local home = paths.strip_slash(paths.roots().home)

-- any case: on Windows a buffer may be c:/users/me/... while USERPROFILE says C:\Users\me
---@param a string
---@param b string
---@return boolean
local function same(a, b)
  return a ~= '' and a:lower() == b:lower()
end

---@param path string
---@param dir string
---@return boolean
local function under(path, dir)
  return dir ~= '' and (path:lower() .. '/'):sub(1, #dir + 1) == (dir:lower() .. '/')
end

local sidecars = {}
for _, rel in ipairs(HOME_SIDECARS) do
  local dir = paths.join(home, rel)
  if paths.is_dir(dir) then
    table.insert(sidecars, dir)
  end
end

---@param fname string normalized, absolute
---@return string
local function workspace_root(fname)
  local dir = paths.strip_slash(vim.fs.dirname(fname))
  -- inside a sidecar: stay there, never widen out to the home dir
  for _, side in ipairs(sidecars) do
    if under(dir, side) then
      return side
    end
  end
  local root = vim.fs.root(fname, ROOT_MARKERS)
  if root then
    root = paths.strip_slash(paths.normalize(root) --[[@as string]])
    if not same(root, home) then
      return root
    end
  end
  if same(dir, home) then
    -- an absent sidecar is still right: an empty workspace works like single-file mode, which is
    -- what a stray ~/foo.lua wants
    return sidecars[1] or paths.join(home, HOME_SIDECARS[1])
  end
  return dir -- single file: its own dir
end

local library = {}
if paths.env('VIMRUNTIME') then
  table.insert(library, paths.env('VIMRUNTIME'))
end
for _, rel in ipairs(STUB_LIBRARIES) do
  local dir = paths.join(home, rel)
  if paths.is_dir(dir) then
    table.insert(library, dir)
  end
end

---@type vim.lsp.Config
return {
  cmd = { 'lua-language-server' },
  filetypes = { 'lua' },
  root_markers = ROOT_MARKERS,
  root_dir = function(bufnr, on_dir)
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name == '' then
      return -- no file: no client
    end
    local fname = paths.normalize(name) --[[@as string]]
    if not paths.is_absolute(fname) then
      fname = paths.join(paths.cwd(), fname)
    end
    on_dir(workspace_root(fname))
  end,
  settings = {
    Lua = {
      diagnostics = { globals = { 'vim', 'use' } },
      workspace = {
        checkThirdParty = false,
        library = library,
        ignoreDir = IGNORE_DIRS,
      },
      telemetry = { enable = false },
    },
  },
}
