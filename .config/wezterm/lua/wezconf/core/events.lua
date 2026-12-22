-- The only place event handlers are added and events are sent. A handler that fails is logged once
-- and doesn't take wezterm's other handlers down with it.
local wezterm = require('wezterm')
local log = require('wezconf.core.log')
local registry = require('wezconf.core.registry')

local M = {}

--- fn with its errors logged (each once) instead of raised; it returns nil then.
---@param name string # for the log
---@param fn function
---@return function
function M.guard(name, fn)
  ---@param ok boolean
  local function finish(ok, ...)
    if ok then
      return ...
    end
    log.error_once(name .. ': ' .. tostring((...)))
  end
  return function(...)
    return finish(pcall(fn, ...))
  end
end

--- Adds a handler for an event.
---@param event string
---@param fn function
---@param desc string
function M.on(event, fn, desc)
  registry.add({ kind = 'event', name = event, desc = desc }, 2)
  wezterm.on(event, M.guard(event, fn))
end

--- Sends an event to its handlers.
---@param event string
---@param ... any
function M.emit(event, ...)
  wezterm.emit(event, ...)
end

return M
