-- The only place user commands are created (nvim_create_user_command and its buffer twin).
--
--   local command = require('nvconf.core.command').command
--   command('DiffTab', diff_tab, { desc = 'Diff this file with another open one' })
--   command('SqlMiniSwitch', switch, { nargs = 1, complete = { '1', '2', '3' }, desc = '...' })
--   command('Fmt', format, { buffer = ev.buf, desc = '...' })           -- buffer-local
--
-- Every command is registered (core.registry), also when its gate (os / when, as for maps) is
-- off on this PC.
local flags = require('nvconf.core.flags')
local registry = require('nvconf.core.registry')

local M = {}

-- the options nvim_create_user_command takes, copied through as given
local PASS_THROUGH = { 'nargs', 'range', 'count', 'bang', 'bar', 'register', 'complete', 'addr', 'keepscript', 'preview', 'force' }
local CALLER_LEVEL = 2 -- registry.caller() -> command() -> the defining call

---@class nvconf.CommandOpts
---@field desc string
---@field buffer? integer|boolean buffer-local (true / 0: the current buffer)
---@field os? integer flags.os gate
---@field when? nvconf.Gate created only when this holds (settings.holds)
---@field category? string
---@field hidden? boolean registered but left out of the export (a lazy-load stub)
---@field nargs? string|integer
---@field range? boolean|string|integer
---@field count? boolean|integer
---@field bang? boolean
---@field bar? boolean
---@field register? boolean
---@field complete? string|function|string[] a list: its entries that start with what is typed, any case
---@field addr? string
---@field keepscript? boolean
---@field preview? function
---@field force? boolean

---@type table<string, boolean>
local registered = {}

---Creates a user command. Returns whether it was created (false: its gate is off).
---@param name string
---@param fn string|fun(args: vim.api.keyset.create_user_command.command_args)
---@param opts nvconf.CommandOpts
---@return boolean
function M.command(name, fn, opts)
  assert(type(opts) == 'table' and opts.desc, 'command: desc is required for ' .. name)
  local file, line = registry.caller(CALLER_LEVEL)
  local buffer = opts.buffer
  local id = ('%s:%d:%s'):format(file, line, name)
  if not registered[id] then
    registered[id] = true
    registry.define({ kind = 'command', key = name, scope = buffer and 'buffer' or 'global', file = file, line = line }, opts)
  end
  if not (flags.os_allows(opts.os) and require('nvconf.settings').holds(opts.when)) then
    return false
  end
  local copts = { desc = opts.desc }
  for _, k in ipairs(PASS_THROUGH) do
    copts[k] = opts[k]
  end
  local list = opts.complete
  if type(list) == 'table' then
    -- nvim shows a function's answer as it is: filtering it is the function's job (N51)
    copts.complete = function(lead)
      return M.matching(list, lead)
    end
  end
  if buffer then
    vim.api.nvim_buf_create_user_command(buffer == true and 0 or buffer --[[@as integer]], name, fn, copts)
  else
    vim.api.nvim_create_user_command(name, fn, copts)
  end
  return true
end

---The candidates that start with what is typed so far, any case: a `complete` function's answer.
---@param candidates string[]
---@param lead string
---@return string[]
function M.matching(candidates, lead)
  return vim.tbl_filter(function(c)
    return vim.startswith(c:lower(), lead:lower())
  end, candidates)
end

---Deletes a user command (buffer-local with buffer).
---@param name string
---@param buffer? integer
function M.delete(name, buffer)
  if buffer then
    pcall(vim.api.nvim_buf_del_user_command, buffer, name)
  else
    pcall(vim.api.nvim_del_user_command, name)
  end
end

return M
