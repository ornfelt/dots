-- The only place autocmds and augroups are created, run and cleared.
--
--   local au = require('nvconf.core.autocmd')
--   local group = au.augroup('nvconf.md_sync')             -- cleared: sourcing a module again
--   au.autocmd('BufWritePost', {                           -- never doubles its autocmds
--     group = group, pattern = '*.md', callback = sync, desc = 'Copy the note to the viewer',
--   })
--
-- Every autocmd needs a group and a desc, and is registered (core.registry).
local constants = require('nvconf.core.constants')
local flags = require('nvconf.core.flags')
local registry = require('nvconf.core.registry')

local M = {}

local CALLER_LEVEL = 2 -- registry.caller() -> autocmd() -> the defining call
local PASS_THROUGH = { 'group', 'pattern', 'buffer', 'callback', 'command', 'once', 'nested', 'desc' }

---@class nvconf.AutocmdOpts
---@field group integer|string an augroup from augroup()
---@field desc string
---@field pattern? string|string[]
---@field buffer? integer
---@field callback? fun(ev: vim.api.keyset.create_autocmd.callback_args): boolean?
---@field command? string
---@field once? boolean
---@field nested? boolean
---@field os? integer flags.os gate
---@field category? string
---@field _level? integer internal: frames up to the defining call (a helper that creates one for its caller)

---@type table<string, boolean>
local registered = {}

---Creates (by default clears) an augroup; returns its id.
---@param name string
---@param opts? { clear?: boolean }
---@return integer
function M.augroup(name, opts)
  return vim.api.nvim_create_augroup(name, { clear = not opts or opts.clear ~= false })
end

---@param events string|string[]
---@param opts nvconf.AutocmdOpts
---@return string
local function key_of(events, opts)
  local ev = type(events) == 'table' and table.concat(events, ',') or events
  local pat = opts.buffer and '<buffer>' or opts.pattern or '*'
  if type(pat) == 'table' then
    pat = table.concat(pat, ',')
  end
  return ev .. ' ' .. pat
end

---Creates an autocmd; returns its id (nil when its OS gate is off).
---@param events string|string[]
---@param opts nvconf.AutocmdOpts
---@return integer?
function M.autocmd(events, opts)
  assert(type(opts) == 'table' and opts.group and opts.desc, 'autocmd: group and desc are required')
  local file, line = registry.caller(opts._level or CALLER_LEVEL)
  local key = key_of(events, opts)
  -- once per place and events / pattern: one line may make several (the plugin manager's
  -- CmdUndefined trigger per plugin), and the same one again (a buffer's) is one entry
  local id = ('%s:%d %s'):format(file, line, key)
  if not registered[id] then
    registered[id] = true
    registry.define({ kind = 'autocmd', key = key, scope = opts.buffer and 'buffer' or 'global', file = file, line = line }, opts)
  end
  if not flags.os_allows(opts.os) then
    return nil
  end
  local aopts = {}
  for _, k in ipairs(PASS_THROUGH) do
    aopts[k] = opts[k]
  end
  return vim.api.nvim_create_autocmd(events, aopts)
end

---Runs fn once, a moment after startup (constants.AFTER_STARTUP_MS after VimEnter): work no one
---waits for, such as writing a log or the keymap export.
---@param fn fun()
---@param opts { group: integer|string, desc: string }
function M.after_startup(fn, opts)
  M.autocmd('VimEnter', {
    group = opts.group,
    once = true,
    callback = function()
      vim.defer_fn(fn, constants.AFTER_STARTUP_MS)
    end,
    desc = opts.desc,
    _level = CALLER_LEVEL + 1,
  })
end

---Runs the autocmds of an event (nvim_exec_autocmds).
---@param events string|string[]
---@param opts? vim.api.keyset.exec_autocmds
function M.exec(events, opts)
  vim.api.nvim_exec_autocmds(events, opts or {})
end

---Clears autocmds (nvim_clear_autocmds).
---@param opts vim.api.keyset.clear_autocmds
function M.clear(opts)
  vim.api.nvim_clear_autocmds(opts)
end

---Deletes one autocmd by id.
---@param id integer
function M.delete(id)
  pcall(vim.api.nvim_del_autocmd, id)
end

return M
