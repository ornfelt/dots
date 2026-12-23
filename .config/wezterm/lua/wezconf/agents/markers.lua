-- Marks the tabs whose coding agent has finished, until they are visited, and says so.
--
-- The agents' hooks (~/.claude/hooks/wezterm-claude-status.*, ~/.copilot/hooks/wezterm-copilot-status.*)
-- write a file when a response ends and remove it when the next prompt is sent:
--
--   ~/.wezterm/claude-status/<instance>-<pane>.done      it finished
--   ~/.wezterm/claude-status/<instance>-<pane>.failed    it ended on an API error
--
-- with "key=value" lines: label, window, tab, error, agent (none: Claude Code). The instance is the
-- pid of the wezterm window, as every wezterm numbers its panes from 0; '0' when the hook can't tell.
-- Every wezterm reads all the markers and says what finished; only the one that has the pane shows
-- the icon and removes the file.
--
-- Files, because a hook has no way to reach its pane's terminal: no /dev/tty on Windows, and
-- "wezterm cli" can't set a user variable in every build.
local wezterm = require('wezterm')
local agents = require('wezconf.agents')
local constants = require('wezconf.core.constants')
local files = require('wezconf.core.files')
local messages = require('wezconf.agents.messages')
local paths = require('wezconf.core.paths')
local settings = require('wezconf.core.settings')
local text = require('wezconf.core.text')

local M = {}

local DIR = paths.state('claude-status')
local FAILED_BY_KIND = { done = false, failed = true }
local UNKNOWN_INSTANCE = '0'
local UNKNOWN_ERROR = 'unknown'
-- Only a glyph that isn't an emoji takes this color
local FAILED_COLOR = constants.colors.orange_bright
local DEMO = { label = 'demo', error = 'rate_limit' }

---@class wezconf.Marker
---@field name string # the file's
---@field path string
---@field failed boolean
---@field instance string
---@field pane_id integer
---@field mine boolean # its pane is in this wezterm
---@field label string? # the session's dir
---@field error string?
---@field window string? # its number, as the hook saw it
---@field tab string?
---@field agent string?

local own_instance = tostring(wezterm.procinfo.pid())
local markers = {} ---@type table<string, wezconf.Marker> # by file name

-- The markers seen by the last scan, as text: this survives a reload, `markers` doesn't, and what was
-- there before the reload is no news
local KNOWN = 'known_agent_markers'
local known = {} ---@type table<string, boolean>
for name in (wezterm.GLOBAL[KNOWN] or ''):gmatch('%S+') do
  known[name] = true
end

---@param path string
---@return table<string, string>
local function read_fields(path)
  local fields = {}
  for line in text.without_mark(files.read(path) or ''):gmatch('[^\r\n]+') do
    local key, value = text.trim(line):match('^([%w_]+)=(.+)$')
    if key then
      fields[key] = value
    end
  end
  return fields
end

--- Whether the wezterm of a marker still runs; yes when the hook couldn't tell which one it is. A marker
--- outlives its wezterm, and the pid gets a new owner.
---@param instance string
---@return boolean
local function is_running(instance)
  if instance == UNKNOWN_INSTANCE then
    return true
  end
  local info = wezterm.procinfo.get_info_for_pid(tonumber(instance))
  return info ~= nil and agents.is_terminal(info.name)
end

---@param name string
---@param path string
---@param instance string
---@param pane_id integer
---@param failed boolean
---@return wezconf.Marker
local function read_marker(name, path, instance, pane_id, failed)
  local fields = read_fields(path)
  local mine = instance == own_instance
  if instance == UNKNOWN_INSTANCE then
    mine = messages.mux_pane(pane_id) ~= nil
  end
  return {
    name = name,
    path = path,
    failed = failed,
    instance = instance,
    pane_id = pane_id,
    mine = mine,
    label = fields.label,
    error = failed and (fields.error or UNKNOWN_ERROR) or nil,
    window = fields.window,
    tab = fields.tab,
    agent = fields.agent,
  }
end

--- Brings `markers` up to date with the dir.
---@return wezconf.Marker[] # the new ones that are worth a message
local function scan()
  local fresh, present, changed = {}, {}, false
  local ok, found = pcall(wezterm.glob, DIR .. '/*')
  for _, path in ipairs(ok and found or {}) do
    local name = paths.basename(path)
    local instance, pane_id, kind = name:match('^(%d+)%-(%d+)%.(%a+)$')
    local failed = FAILED_BY_KIND[kind]
    if failed ~= nil then
      present[name] = true
      if not markers[name] then
        changed = true
        local marker = read_marker(name, path, instance, tonumber(pane_id) --[[@as integer]], failed)
        if marker.mine and not messages.mux_pane(marker.pane_id) then
          os.remove(path) -- the pane was closed before it was visited
          present[name] = nil
        else
          markers[name] = marker
          if not known[name] and (marker.mine or is_running(instance)) then
            fresh[#fresh + 1] = marker
          end
        end
      end
    end
  end
  known = {}

  -- Removed by a hook, or by the wezterm that has the pane
  for name in pairs(markers) do
    if not present[name] then
      markers[name] = nil
      changed = true
    end
  end
  if changed then
    local names = {}
    for name in pairs(markers) do
      names[#names + 1] = name
    end
    wezterm.GLOBAL[KNOWN] = table.concat(names, ' ')
  end
  return fresh
end

--- Says which sessions have just ended, together with the ones here that still wait for a visit:
--- there is one message at a time, so a second one would replace the first.
---@param fresh wezconf.Marker[]
---@param window table
local function announce(fresh, window)
  local is_fresh, waiting = {}, {}
  for _, marker in ipairs(fresh) do
    is_fresh[marker.name] = true
  end
  for name, marker in pairs(markers) do
    if marker.mine and not is_fresh[name] then
      waiting[#waiting + 1] = marker
    end
  end
  messages.announce(fresh, waiting, window)
end

--- Removes the markers of the tab the user looks at.
---@param window table
local function clear_visited(window)
  local visited = {}
  for _, pane in ipairs(window:active_tab():panes()) do
    visited[pane:pane_id()] = true
  end
  for _, marker in pairs(markers) do
    if marker.mine and visited[marker.pane_id] then
      os.remove(marker.path)
      markers[marker.name] = nil
    end
  end
end

--- Looks for new markers, on every status tick.
---@param window table
function M.poll(window)
  if not settings.get('agent_markers') then
    return
  end
  local fresh = scan()
  if #fresh > 0 then
    announce(fresh, window)
  end
  if next(markers) and window:is_focused() then
    clear_visited(window)
  end
end

--- The icon for a tab's title, nil without a marker in the tab; a failed session wins.
---@param tab table # wezterm's TabInformation
---@return string? icon, string? color
function M.tab_icon(tab)
  if not next(markers) then
    return nil
  end
  local in_tab, finished = {}, false
  for _, pane in ipairs(tab.panes or {}) do
    in_tab[pane.pane_id] = true
  end
  for _, marker in pairs(markers) do
    if marker.mine and in_tab[marker.pane_id] then
      if marker.failed then
        return messages.icons.FAILED, FAILED_COLOR
      end
      finished = true
    end
  end
  return finished and messages.icons.DONE or nil
end

--- Shows what the messages look like: one of a failed session, then one of a finished one. No marker
--- is written and no tab gets an icon.
---@param window table
---@param pane table
function M.demo(window, pane)
  local function show(failed)
    announce({
      {
        name = 'demo',
        path = '',
        failed = failed,
        label = DEMO.label,
        error = failed and DEMO.error or nil,
        instance = own_instance,
        pane_id = pane:pane_id(),
        mine = true,
      },
    }, window)
  end
  show(true)
  wezterm.time.call_after(messages.TIMEOUT_MS / 1000, function()
    show(false)
  end)
end

return M
