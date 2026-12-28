-- The vim.pack adapter (the default): nvim's own plugin manager, plugins in
-- stdpath('data')/site/pack/core/opt, revisions in the config's nvim-pack-lock.json.
--
-- Every plugin of the list is added in one vim.pack.add call, so a new PC installs them all at
-- once and the lock file knows them. The ones loaded at startup are :packadd!-ed (on the
-- runtimepath, their plugin/ files sourced by nvim's startup); a lazy one is only registered,
-- and load() :packadd-s it on first use. An optional plugin is not added at all until load().
--
-- Commands: :VimPackStatus, :VimPackCleanInactive, :VimPackLog. update() is vim.pack.update with
-- every clone pointed at the src the config names first (the command picker's VimPack* rows).
local git = require('nvconf.core.git')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')

local M = {}

local REMOTE = 'origin'
local GIT_TIMEOUT_MS = 10000
local PACK_LOG = 'nvim-pack.log'
local LOCK_FILE = 'nvim-pack-lock.json'
local AFTER_GLOB = '/after/plugin/**/*.{vim,lua}'
local YES = { y = true, yes = true }
local RULE_WIDTH = 70
local STATUS_ROW = '  %-32s  %-9s  rtp=%s  plugin=%s  lua=%s'

---@param p nvconf.Plugin
---@return vim.pack.Spec
local function pack_spec(p)
  return { src = p.src, name = p.name, version = p.version, data = { lazy = p.lazy } }
end

---@param name string
---@param bang boolean
local function packadd(name, bang)
  -- :packadd does not take a space in a dir name unescaped
  vim.cmd.packadd({ vim.fn.escape(name, ' '), bang = bang, magic = { file = false } })
end

---@param list nvconf.Plugin[]
---@param on_build fun(name: string, put_on_rtp: fun())
function M.setup(list, on_build)
  local au = require('nvconf.core.autocmd')
  -- before vim.pack.add, which may install: the build step of an installed or updated plugin
  au.autocmd('PackChanged', {
    group = au.augroup('nvconf.plugins.pack'),
    callback = function(ev)
      local data = ev.data
      if data.kind == 'install' or data.kind == 'update' then
        on_build(data.spec.name, function()
          if not data.active then
            packadd(data.spec.name, false)
          end
        end)
      end
    end,
    desc = 'Plugins: run the build step of an installed or updated plugin',
  })
  local specs = vim.tbl_map(pack_spec, list)
  local ok, err = pcall(vim.pack.add, specs, {
    load = function(plug)
      if not plug.spec.data.lazy then
        packadd(plug.spec.name, vim.v.vim_did_enter == 0)
      end
    end,
  })
  if not ok then
    log.error('vim.pack.add failed: ' .. tostring(err))
  end
end

---@param p nvconf.Plugin
function M.load(p)
  if p.optional then
    -- installs it when missing (vim.pack asks first), then :packadd-s it
    vim.pack.add({ pack_spec(p) }, { load = true })
    return
  end
  packadd(p.name, false)
  -- :packadd sources plugin/ only; nvim sources the after/ files at startup, later it is ours
  local plug = vim.pack.get({ p.name }, { info = false })[1]
  if vim.v.vim_did_enter == 1 and plug then
    for _, path in ipairs(vim.fn.glob(plug.path .. AFTER_GLOB, false, true)) do
      vim.cmd.source({ path, magic = { file = false } })
    end
  end
end

---The plugins vim.pack has on disk, without git calls.
---@return vim.pack.PlugData[]
local function on_disk()
  return vim.pack.get(nil, { info = false })
end

---Points each plugin's clone at the src the config names (the lock file's for one it doesn't
---use). vim.pack sets a clone's origin only when the lock file's src differs from the spec's, but a
---lock file synced from another PC (the dotfiles repo) can already name a new src, such as a fork,
---while this PC's clone still fetches from the old one: the update then fails for that plugin
---("Invalid symmetric difference expression") and applies nothing. The clones are asked in
---parallel.
---@param plugs? vim.pack.PlugData[] default every plugin vim.pack has on disk
---@return { name: string, from: string, to: string }[] the clones it pointed elsewhere
function M.sync_origins(plugs)
  local runs = {}
  for _, p in ipairs(plugs or on_disk()) do
    -- a dir without its own .git would answer for a repo around it
    if vim.uv.fs_stat(p.path .. '/.git') then
      local ok, proc = pcall(vim.system, git.cmd({ 'remote', 'get-url', REMOTE }, p.path), { text = true })
      if ok then
        table.insert(runs, { plug = p, proc = proc })
      end
    end
  end
  local moved = {}
  for _, run in ipairs(runs) do
    local res = run.proc:wait(GIT_TIMEOUT_MS)
    local name, from, to = run.plug.spec.name, vim.trim(res.stdout or ''), run.plug.spec.src
    if res.code == 0 and from ~= to then
      if git.run(run.plug.path, { 'remote', 'set-url', REMOTE, to }).ok then
        table.insert(moved, { name = name, from = from, to = to })
        log.info(('vim.pack: %s fetches from %s now (was %s)'):format(name, to, from))
      else
        log.warn(('vim.pack: could not point %s at %s'):format(name, to))
      end
    end
  end
  return moved
end

---vim.pack.update of every plugin, each clone pointed at its src first (sync_origins).
---@param opts? vim.pack.keyset.update
function M.update(opts)
  M.sync_origins()
  vim.pack.update(nil, opts)
end

---@param path string
---@return string
local function norm(path)
  return ((path or ''):gsub('\\', '/'):gsub('/$', ''))
end

local function status()
  local manager = require('nvconf.plugins.manager')
  local state = {}
  for _, s in ipairs(manager.list()) do
    state[s.name] = s
  end
  local rtp = {}
  for _, p in ipairs(vim.api.nvim_list_runtime_paths()) do
    rtp[norm(p)] = true
  end
  local lines, missing = {}, {}
  local installed = on_disk()
  table.insert(lines, ('vim.pack manages %d plugins (lock file: %s)'):format(#installed, paths.join(paths.config_dir(), LOCK_FILE)))
  table.insert(lines, string.rep('-', RULE_WIDTH))
  for _, p in ipairs(installed) do
    local s = state[p.spec.name]
    local how = not s and 'not used' or s.optional and 'optional' or s.lazy and (s.loaded and 'lazy, in' or 'lazy') or 'startup'
    local on_rtp = rtp[norm(p.path)] == true
    table.insert(lines, STATUS_ROW:format(p.spec.name, how, on_rtp and 'Y' or 'N', vim.fn.isdirectory(p.path .. '/plugin') == 1 and 'Y' or '-', vim.fn.isdirectory(p.path .. '/lua') == 1 and 'Y' or '-'))
    if s and not s.lazy and not on_rtp then
      table.insert(missing, p.spec.name)
    end
  end
  if #missing > 0 then
    table.insert(lines, string.rep('-', RULE_WIDTH))
    table.insert(lines, 'Loaded at startup but not on the runtimepath: ' .. table.concat(missing, ', '))
  end
  log.echo(lines)
end

local function clean_inactive()
  local manager = require('nvconf.plugins.manager')
  local unused = {}
  for _, p in ipairs(on_disk()) do
    if not p.active and not manager.known(p.spec.name) then
      table.insert(unused, p.spec.name)
    end
  end
  if #unused == 0 then
    log.info('vim.pack: no plugin on disk is unused (lazy, optional and gated-off ones are kept)')
    return
  end
  local answer = vim.fn.input('Delete the plugins the config does not use: ' .. table.concat(unused, ', ') .. '? [y/N] ')
  if not YES[vim.trim(answer):lower()] then
    log.info('\nvim.pack: nothing deleted')
    return
  end
  vim.pack.del(unused)
end

local function open_log()
  local path = vim.fs.joinpath(vim.fn.stdpath('log'), PACK_LOG)
  if vim.fn.filereadable(path) == 0 then
    log.warn('vim.pack: no log at ' .. path)
    return
  end
  paths.open(path)
end

function M.commands()
  local command = require('nvconf.core.command').command
  command('VimPackStatus', status, { desc = 'List the plugins vim.pack has: startup / lazy / optional, on the runtimepath' })
  command('VimPackCleanInactive', clean_inactive, { desc = 'Delete plugins on disk the config does not list (asks first)' })
  command('VimPackLog', open_log, { desc = 'Open the log of the plugin updates vim.pack applied' })
end

return M
