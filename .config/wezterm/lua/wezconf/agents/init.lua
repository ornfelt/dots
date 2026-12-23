-- The coding agents that may run in a pane, each a module here with what is special about it:
-- names, its processes, how it scrolls. A new agent is a new module in AGENTS. markers.lua and
-- messages.lua show which ones have finished.
local wezterm = require('wezterm')

local M = {}

---@class wezconf.Agent
---@field name string # also in the markers its hooks write
---@field title string # of a desktop notification
---@field label string # for a session without a name
---@field processes string[] # lower case; on Windows with .exe
---@field scroll fun(window: table, pane: table, direction: integer) # 1: down, -1: up

local AGENTS = { 'claude', 'copilot' }
local DEFAULT_AGENT = 'claude'

-- On Windows the foreground process is the youngest one in the pane, often a child of the agent (an
-- MCP server, a tool's shell), so its parents are searched too, up to the terminal
local MAX_PARENTS = 8
local TERMINALS = { 'wezterm-gui', 'wecterm-gui' }

local by_name = {} ---@type table<string, wezconf.Agent>
local by_process = {} ---@type table<string, wezconf.Agent>
for _, module in ipairs(AGENTS) do
  local agent = require('wezconf.agents.' .. module) ---@type wezconf.Agent
  by_name[agent.name] = agent
  for _, name in ipairs(agent.processes) do
    by_process[name] = agent
  end
end

--- The agent among a process and the ones below it: a wrapper script or a node loader may be on top.
---@param info table?
---@return wezconf.Agent?
local function find_below(info)
  if not info then
    return nil
  end
  local agent = by_process[(info.name or ''):lower()]
  if agent then
    return agent
  end
  for _, child in pairs(info.children or {}) do
    agent = find_below(child)
    if agent then
      return agent
    end
  end
end

--- An agent by its name; the default one without a name or with one that isn't known.
---@param name string?
---@return wezconf.Agent
function M.named(name)
  return by_name[name or DEFAULT_AGENT] or by_name[DEFAULT_AGENT]
end

--- Whether a process name is a wezterm window's (any build).
---@param name string
---@return boolean
function M.is_terminal(name)
  for _, terminal in ipairs(TERMINALS) do
    if name:lower():find(terminal, 1, true) then
      return true
    end
  end
  return false
end

--- The agent that runs in a pane, nil without one.
---@param pane table
---@return wezconf.Agent?
function M.in_pane(pane)
  local info = pane:get_foreground_process_info()
  local agent = find_below(info)
  for _ = 1, MAX_PARENTS do
    if agent or not info or (info.ppid or 0) == 0 then
      break
    end
    info = wezterm.procinfo.get_info_for_pid(info.ppid)
    local name = (info and info.name or ''):lower()
    if M.is_terminal(name) then
      break
    end
    agent = by_process[name]
  end
  return agent
end

return M
