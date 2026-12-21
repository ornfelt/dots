-- The plugin manager interface: reads the spec list (nvconf.plugins.specs), works out which
-- plugins load at startup and which on first use, and hands the list to the adapter the
-- PluginManager setting picks (nvconf.plugins.manager.pack for vim.pack, .lazy for lazy.nvim).
-- The adapters only install plugins and put them on the runtimepath; the lazy triggers, the
-- setups and their order live here, so both managers behave the same.
--
--   local manager = require('nvconf.plugins.manager')
--   manager.setup()          -- init: install, runtimepath, each config's init (maps, commands)
--   manager.run_setups()     -- after the colorscheme: the setups of the plugins loaded at startup
--   manager.load('treesj')   -- a lazy plugin now (its deps first, then its setup)
--   manager.available('gp.nvim') -- in the spec list on this PC (gate on, optional too): load() can take it
--   manager.list()           -- every plugin with its state (:VimPackStatus)
local settings = require('nvconf.settings')

local M = {}

local SETTING = 'PluginManager'
local ADAPTERS = {
  [settings.PLUGIN_MANAGERS.PACK] = 'nvconf.plugins.manager.pack',
  [settings.PLUGIN_MANAGERS.LAZY] = 'nvconf.plugins.manager.lazy',
}
local CALLER_LEVEL = 3 -- registry.caller() -> keymap.map() -> the init map wrapper -> the config module
local STUB_DESC = 'Loads %s, then runs the command'
local CMD_PATTERN_GROUP = 'nvconf.plugins.cmd_pattern'
local CMD_PATTERN_DESC = 'Loads %s when one of its commands is run before it is loaded'

---@class nvconf.PluginSpec
---@field src string
---@field name? string
---@field version? string|vim.VersionRange
---@field deps? string[]
---@field main? string
---@field opts? table
---@field config? string
---@field lazy? boolean
---@field cmd? string[]
---@field cmd_pattern? string[]
---@field optional? boolean
---@field build? string|fun()
---@field when? nvconf.Gate

---@class nvconf.Plugin
---@field name string
---@field src string
---@field version? string|vim.VersionRange
---@field spec? nvconf.PluginSpec nil for a plugin only listed as a dependency
---@field deps string[] names
---@field lazy boolean loaded on first use
---@field optional boolean not installed until first use
---@field loaded boolean on the runtimepath
---@field set_up boolean its setup ran

---@class nvconf.PluginAdapter
---@field setup fun(list: nvconf.Plugin[], on_build: fun(name: string, put_on_rtp: fun())) install, runtimepath for the eager ones
---@field load fun(p: nvconf.Plugin) put a plugin on the runtimepath now (installs an optional one)
---@field commands? fun() the manager's own commands

---@type table<string, nvconf.Plugin>
local plugins = {}
---@type string[] names, dependencies before their dependents
local install_order = {}
---@type string[] names of the specs, in list order (the setup order)
local spec_order = {}
---@type table<string, boolean> names of specs whose gate is off on this PC
local gated_off = {}
local adapter ---@type nvconf.PluginAdapter

---The dir name a plugin gets from its url.
---@param src string
---@return string
function M.name_of(src)
  return (src:gsub('%.git$', ''):gsub('/+$', ''):match('[^/]+$'))
end

---@param src string
---@param spec? nvconf.PluginSpec
---@return nvconf.Plugin
local function add(src, spec)
  local name = spec and spec.name or M.name_of(src)
  local p = plugins[name]
  if not p then
    p = { name = name, src = src, deps = {}, lazy = true, optional = false, loaded = false, set_up = false }
    plugins[name] = p
  end
  if spec then
    p.spec, p.src, p.version = spec, spec.src, spec.version
    p.optional = spec.optional == true
    p.lazy = p.optional or spec.lazy == true or spec.cmd ~= nil or spec.cmd_pattern ~= nil
  end
  return p
end

---@param name string
local function place(name)
  if not vim.tbl_contains(install_order, name) then
    table.insert(install_order, name)
  end
end

---Marks a plugin and its dependencies as loaded at startup.
---@param p nvconf.Plugin
local function make_eager(p)
  p.lazy = false
  for _, d in ipairs(p.deps) do
    if plugins[d].lazy then
      make_eager(plugins[d])
    end
  end
end

---Builds the plugin table from the specs whose gate holds.
---@param list nvconf.PluginSpec[]
function M.resolve(list)
  plugins, install_order, spec_order, gated_off = {}, {}, {}, {}
  for _, spec in ipairs(list) do
    if settings.holds(spec.when) then
      local deps = {}
      for _, src in ipairs(spec.deps or {}) do
        local d = add(src)
        place(d.name)
        table.insert(deps, d.name)
      end
      local p = add(spec.src, spec)
      p.deps = deps
      place(p.name)
      table.insert(spec_order, p.name)
    else
      gated_off[spec.name or M.name_of(spec.src)] = true
    end
  end
  -- a plugin listed only as a dependency loads with its first dependent; an eager plugin's
  -- dependencies load at startup
  for _, name in ipairs(install_order) do
    local p = plugins[name]
    if p.spec and not p.lazy then
      make_eager(p)
    end
  end
end

---Runs a plugin's setup: main.setup(opts), then its config module's setup().
---@param p nvconf.Plugin
local function run_setup(p)
  if p.set_up or not p.spec then
    return
  end
  p.set_up = true
  local spec = p.spec --[[@as nvconf.PluginSpec]]
  local ok, err = xpcall(function()
    if spec.main then
      require(spec.main).setup(spec.opts)
    end
    if spec.config then
      local mod = require(spec.config)
      if mod.setup then
        mod.setup()
      end
    end
  end, debug.traceback)
  if not ok then
    require('nvconf.core.log').error(('plugin setup failed for %s: %s'):format(p.name, err))
  end
end

---Loads a plugin now: its dependencies, the plugin, its setup. Does nothing when it is loaded.
---@param name string
---@return boolean loaded
function M.load(name)
  local p = plugins[name]
  if not p then
    require('nvconf.core.log').error('plugin not in the spec list (or gated off): ' .. name)
    return false
  end
  if not p.loaded then
    for _, d in ipairs(p.deps) do
      M.load(d)
    end
    adapter.load(p)
    p.loaded = true
  end
  run_setup(p)
  return true
end

---The plugin context a config module's init() gets.
---@param p nvconf.Plugin
---@return { name: string, load: fun(), map: fun(lhs: string, rhs: string|function, opts: nvconf.MapOpts) }
local function context(p)
  local keymap = require('nvconf.core.keymap')
  return {
    name = p.name,
    load = function()
      M.load(p.name)
    end,
    -- keymap.map; a lazy plugin's function rhs loads the plugin first (a string rhs should run
    -- one of its cmd triggers)
    map = function(lhs, rhs, opts)
      if p.lazy and type(rhs) == 'function' then
        local fn = rhs
        rhs = function(...)
          M.load(p.name)
          return fn(...)
        end
      end
      opts._level = CALLER_LEVEL
      local set = keymap.map(lhs, rhs, opts) -- not a tail call: the level counts this frame
      return set
    end,
  }
end

---A stub command that loads the plugin, then runs the command again (now the plugin's own).
---@param p nvconf.Plugin
---@param name string
local function stub_command(p, name)
  local command = require('nvconf.core.command')
  command.command(name, function(args)
    command.delete(name)
    M.load(p.name)
    local range = ''
    if args.range == 1 then
      range = tostring(args.line1)
    elseif args.range == 2 then
      range = args.line1 .. ',' .. args.line2
    end
    vim.cmd(range .. name .. (args.bang and '!' or '') .. (args.args ~= '' and (' ' .. args.args) or ''))
  end, {
    nargs = '*',
    bang = true,
    range = true,
    complete = function(_, line)
      M.load(p.name)
      return vim.fn.getcompletion(line, 'cmdline')
    end,
    hidden = true,
    desc = STUB_DESC:format(p.name),
  })
end

---Loads a lazy plugin when a command matching one of its patterns is run while it is not loaded
---yet (CmdUndefined: vim looks the command up again afterwards, so it runs as typed; completing
---its name works once the plugin is loaded). For plugins with many commands (gp.nvim's Gp*).
---@param p nvconf.Plugin
local function cmd_pattern_autocmd(p)
  local au = require('nvconf.core.autocmd')
  au.autocmd('CmdUndefined', {
    group = au.augroup(CMD_PATTERN_GROUP, { clear = false }),
    pattern = p.spec.cmd_pattern,
    callback = function()
      M.load(p.name)
      -- gone once the plugin is in (a load that failed leaves it for the next command)
      return p.loaded
    end,
    desc = CMD_PATTERN_DESC:format(p.name),
  })
end

---Runs a plugin's build step after its install or update, put on the runtimepath first by the
---adapter's put_on_rtp (its setup still runs at its usual time: an install happens while the
---plugins are added).
---@param name string
---@param put_on_rtp fun()
local function build(name, put_on_rtp)
  local p = plugins[name]
  local spec = p and p.spec
  if not (spec and spec.build) then
    return
  end
  put_on_rtp()
  p.loaded = true
  if type(spec.build) == 'function' then
    spec.build()
  else
    vim.cmd((spec.build --[[@as string]]):gsub('^:', ''))
  end
end

---The adapter's module name for the PluginManager setting.
---@return string
function M.adapter_module()
  return ADAPTERS[settings.get(SETTING)] or ADAPTERS[settings.PLUGIN_MANAGERS.PACK]
end

---Startup: the disabled builtins, the specs, the adapter (install, runtimepath), then each
---config module's init and the stub commands of the lazy plugins.
---@param specs? { list: nvconf.PluginSpec[], disabled_builtins?: string[] } default nvconf.plugins.specs
---@param with_adapter? nvconf.PluginAdapter default the PluginManager setting's (tests pass a fake)
function M.setup(specs, with_adapter)
  specs = specs or require('nvconf.plugins.specs')
  for _, guard in ipairs(specs.disabled_builtins or {}) do
    vim.g[guard] = 1
  end
  M.resolve(specs.list)
  adapter = with_adapter or require(M.adapter_module())
  local list = {}
  for _, name in ipairs(install_order) do
    local p = plugins[name]
    if not p.optional then
      table.insert(list, p)
      p.loaded = not p.lazy
    end
  end
  adapter.setup(list, build)
  for _, name in ipairs(spec_order) do
    local p = plugins[name]
    if p.spec.config then
      local mod = require(p.spec.config)
      if mod.init then
        mod.init(context(p))
      end
    end
    -- a plugin another one made eager loads at startup: its own commands, no stubs
    for _, cmd in ipairs(p.lazy and p.spec.cmd or {}) do
      stub_command(p, cmd)
    end
    if p.lazy and p.spec.cmd_pattern then
      cmd_pattern_autocmd(p)
    end
  end
  if adapter.commands then
    adapter.commands()
  end
end

---Runs the setups of the plugins loaded at startup, in spec order (after the colorscheme, so
---the highlights they define stay).
function M.run_setups()
  for _, name in ipairs(spec_order) do
    local p = plugins[name]
    if p.loaded then
      run_setup(p)
    end
  end
end

---@class nvconf.PluginState
---@field name string
---@field src string
---@field lazy boolean
---@field optional boolean
---@field loaded boolean
---@field set_up boolean
---@field dependency boolean only listed as another plugin's dependency

---Every plugin of the spec list on this PC (gate on), in install order.
---@return nvconf.PluginState[]
function M.list()
  local out = {}
  for _, name in ipairs(install_order) do
    local p = plugins[name]
    table.insert(out, {
      name = p.name,
      src = p.src,
      lazy = p.lazy,
      optional = p.optional,
      loaded = p.loaded,
      set_up = p.set_up,
      dependency = p.spec == nil,
    })
  end
  return out
end

---Whether a plugin is in the spec list on this PC (its gate on), so load() can take it.
---@param name string
---@return boolean
function M.available(name)
  return plugins[name] ~= nil
end

---Whether a name belongs to the config: in the list, or a spec gated off on this PC.
---@param name string
---@return boolean
function M.known(name)
  return plugins[name] ~= nil or gated_off[name] == true
end

return M
