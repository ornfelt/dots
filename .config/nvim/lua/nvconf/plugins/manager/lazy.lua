-- The lazy.nvim adapter (PluginManager = lazy): lazy.nvim installs the same plugin list into
-- stdpath('data')/lazy, its lock file in stdpath('data')/lazy-lock.json (vim.pack's lock file in
-- the config is not touched). lazy.nvim itself is cloned there on first use.
--
-- lazy.nvim only installs and loads here: the plugins loaded at startup are lazy = false; the
-- others lazy = true with no trigger of lazy.nvim's own, loaded by the manager's (a map, a stub
-- command) through load(). The setups are the manager's, as with vim.pack; a build step is
-- lazy.nvim's `build`. Its UI is :Lazy.
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')

local M = {}

local REPO = 'https://github.com/folke/lazy.nvim.git'
local BRANCH = 'stable'
local ROOT_DIR = 'lazy'
local LOCK_FILE = 'lazy-lock.json'
local CLONE_TIMEOUT_MS = 120000
local COLORSCHEME = 'gruvbox' -- shown while lazy.nvim installs on a new PC

---A version for lazy.nvim: a branch / tag / commit name as its `branch`, a range as `version` in
---the one form with both ends it knows, "1.0.0 - 2.0.0" (from it on, below 2.0.0; N68: ">=1.0.0
---<2.0.0" is none of its forms, so it took the newest commit).
---@param version string|vim.VersionRange|nil
---@return table
local function version_fields(version)
  if version == nil then
    return {}
  elseif type(version) == 'string' then
    return { branch = version }
  end
  local from = tostring(version.from)
  return { version = version.to and ('%s - %s'):format(from, tostring(version.to)) or '>=' .. from }
end

---@param p nvconf.Plugin
---@return table
function M.spec(p)
  local spec = vim.tbl_extend('force', {
    url = p.src,
    name = p.name,
    lazy = p.lazy,
  }, version_fields(p.version))
  if p.spec and p.spec.build then
    spec.build = p.spec.build
  end
  return spec
end

---lazy.nvim's own dir, cloned when missing; nil when that fails.
---@return string?
local function bootstrap()
  local root = vim.fs.joinpath(vim.fn.stdpath('data'), ROOT_DIR)
  local path = vim.fs.joinpath(root, 'lazy.nvim')
  if not vim.uv.fs_stat(path) then
    local res = platform.run({ require('nvconf.core.git').PROGRAM, 'clone', '--filter=blob:none', '--branch=' .. BRANCH, REPO, path }, { timeout = CLONE_TIMEOUT_MS })
    if not res.ok then
      log.error('lazy.nvim: cloning ' .. REPO .. ' failed: ' .. res.stderr)
      return nil
    end
  end
  vim.opt.runtimepath:prepend(path)
  return root
end

---@param list nvconf.Plugin[]
---@param _ fun(name: string, put_on_rtp: fun()) unused: lazy.nvim runs the build steps itself
function M.setup(list, _)
  local root = bootstrap()
  if not root then
    return
  end
  local ok, err = pcall(function()
    require('lazy').setup(vim.tbl_map(M.spec, list), {
      root = root,
      lockfile = vim.fs.joinpath(vim.fn.stdpath('data'), LOCK_FILE),
      install = { colorscheme = { COLORSCHEME } },
      change_detection = { enabled = false },
    })
  end)
  if not ok then
    log.error('lazy.nvim setup failed: ' .. tostring(err))
  end
end

---@param p nvconf.Plugin
function M.load(p)
  require('lazy').load({ plugins = { p.name } })
end

return M
