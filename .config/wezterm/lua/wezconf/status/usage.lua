-- The Claude Code subscription's usage on the status line, as the awesome bar shows it
-- (~/.config/awesome/claude_usage, the "bare" style):
--
--   * 5h 6% · 7d 92% · F 99% ⚑
--
-- the 5 hour window, the 7 day window, each model's weekly limit by its first letter, and a flag while
-- a session waits for an answer. Red from 90 % on; '!429', '!auth', '!net' in grey without any numbers.
--
-- The numbers come from the background worker, which asks for them every 5 minutes and after each
-- finished response, but only while the request file is fresh. This module keeps it fresh while the
-- usage is on, so when it is off, or no wezterm is open, nothing is fetched.
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local settings = require('wezconf.core.settings')
local worker = require('wezconf.worker')

local M = {}

local TITLE = 'Claude usage'

-- Shared with wez_bg_tasks.py: CLAUDE_USAGE_TOGGLE_FILE, CLAUDE_USAGE_REQUEST_FILE
local TOGGLE_FILE = paths.state('claude-usage.toggle')
local REQUEST_FILE = paths.state('claude-usage.request')
local REQUEST_EVERY_SECONDS = 10 -- it counts as fresh for 60 (CLAUDE_USAGE_REQUEST_MAX_AGE_SECONDS)
local TOGGLE_WORDS = { on = true, off = false }

-- Never on a Windows PC whose name contains one of these, whatever the toggle says: also in
-- wez_bg_tasks.py, CLAUDE_USAGE_DISABLED_HOSTNAME_PARTS
local BLOCKED_COMPUTERS = { 'devpc' }

-- What is shown, in order: five_hour, seven_day, scoped (every model's limit), scoped:<Model> (one)
local WINDOWS = { 'five_hour', 'seven_day', 'scoped' }
local HIDDEN_AT_ZERO = { fable = true } -- models left out while they are at 0 %, lower case

-- Level with the text, and with so little margin of its own that the space before it looks as wide as the
-- one after the text. So would '●'. With '✻', which Claude Code spins, that space looks wider
local ICON = '* '
local WINDOW_SEPARATOR = ' · '
local ATTENTION_FLAG = ' ⚑'
local SPEND_TEXT = ' +%s' -- ' €' would be a mark without the amount
local WAITING = '…' -- the worker has no answer yet
local NO_NUMBER = '--'
local SEPARATOR = '  '

local ORANGE = '#C86D50' -- Claude's, a little darker than on the awesome bar
local RED = '#C8442E'
local GREY = '#9C9A93'
-- The first level the highest percentage reaches gives the color
local LEVELS = {
  { from = 90, color = RED },
  { from = 0, color = ORANGE },
}

local ERRORS = {
  unauthorized = '!auth',
  no_credentials = '!cred',
  rate_limited = '!429',
  network = '!net',
  parse = '!parse',
}
local OTHER_ERROR = '!err'

-- ---------------------------------------------------------------------------
-- On and off
-- ---------------------------------------------------------------------------

local toggled = nil ---@type boolean? # what the toggle file says, nil without one
local toggle_read_at = 0 -- read once a second: each window ticks that often
local requested_at = 0

---@return boolean
local function is_blocked()
  local name = platform.computer_name:lower()
  for _, part in ipairs(BLOCKED_COMPUTERS) do
    if name:find(part, 1, true) then
      return true
    end
  end
  return false
end

--- Whether the usage is on: as last toggled, in any wezterm, else as the setting says.
---@return boolean
local function is_on()
  if is_blocked() then
    return false
  end
  local now = os.time()
  if now ~= toggle_read_at then
    local word = (files.read(TOGGLE_FILE) or ''):gsub('%s', ''):lower()
    toggled, toggle_read_at = TOGGLE_WORDS[word], now
  end
  if toggled == nil then
    return settings.get('claude_usage')
  end
  return toggled
end

--- Tells the worker that somebody wants to see the usage.
local function request()
  requested_at = os.time()
  local ok, err = files.write(REQUEST_FILE, tostring(requested_at))
  if not ok then
    log.error_once(('cannot write %s: %s'):format(REQUEST_FILE, err))
  end
end

--- Turns it on or off, for good and in every wezterm.
---@param window table
function M.toggle(window)
  local kinds = message.kinds
  if is_blocked() then
    local text = ('Claude usage is off on this host (%s)'):format(platform.computer_name)
    message.notify(window, TITLE, text, kinds.WARNING)
    return
  end
  local on = not is_on()
  if not files.write(TOGGLE_FILE, on and 'on' or 'off') then
    message.notify(window, TITLE, 'Cannot write ' .. TOGGLE_FILE, kinds.FAILURE)
    return
  end
  toggled, toggle_read_at = on, os.time()

  if not on then
    os.remove(REQUEST_FILE) -- the worker stops at once, not in a minute
    message.notify(window, TITLE, 'Claude usage off', kinds.SUCCESS)
  elseif not worker.enabled() then
    local text = ('Claude usage on, but the worker is off (%s)'):format(worker.switch())
    message.notify(window, TITLE, text, kinds.WARNING)
  else
    request()
    message.notify(window, TITLE, 'Claude usage on', kinds.SUCCESS)
  end
end

--- Keeps the request fresh while the usage is on. For every status tick.
function M.poll()
  if worker.enabled() and is_on() and os.time() - requested_at >= REQUEST_EVERY_SECONDS then
    request()
  end
end

-- ---------------------------------------------------------------------------
-- The text
-- ---------------------------------------------------------------------------

---@class wezconf.UsageWindow
---@field percent number
---@field name string? # a model's

---@param window any
---@return boolean
local function has_number(window)
  return type(window) == 'table' and type(window.percent) == 'number'
end

---@param window any
---@return string
local function percent(window)
  return has_number(window) and ('%d%%'):format(math.floor(window.percent + 0.5)) or NO_NUMBER
end

---@param usage table
---@return wezconf.UsageWindow[]
local function models(usage)
  return type(usage.scoped) == 'table' and usage.scoped or {}
end

--- The highest percentage of all, nil when there is none.
---@param usage table
---@return number?
local function highest(usage)
  local all = { table.unpack(models(usage)) }
  table.insert(all, usage.five_hour)
  table.insert(all, usage.seven_day)
  local best = nil
  for _, window in ipairs(all) do
    if has_number(window) then
      best = math.max(best or 0, window.percent)
    end
  end
  return best
end

---@param usage table
---@param only string? # one model's name
---@return string[]
local function model_parts(usage, only)
  local parts = {}
  for _, window in ipairs(models(usage)) do
    local name = tostring(window.name)
    local hidden = HIDDEN_AT_ZERO[name:lower()] and percent(window) == '0%'
    if not hidden and (not only or name == only) then
      parts[#parts + 1] = (name:match('^' .. utf8.charpattern) or name) .. ' ' .. percent(window)
    end
  end
  return parts
end

---@param usage table
---@return string
local function windows_text(usage)
  local parts = {}
  for _, key in ipairs(WINDOWS) do
    if key == 'five_hour' then
      if has_number(usage.five_hour) then -- some subscriptions have none any more
        parts[#parts + 1] = '5h ' .. percent(usage.five_hour)
      end
    elseif key == 'seven_day' then
      parts[#parts + 1] = '7d ' .. percent(usage.seven_day)
    else
      for _, part in ipairs(model_parts(usage, key:match('^scoped:(.+)$'))) do
        parts[#parts + 1] = part
      end
    end
  end
  return #parts > 0 and table.concat(parts, WINDOW_SEPARATOR) or NO_NUMBER
end

--- What was spent beyond the subscription: '30.19€', or the part of the limit; nil without any.
---@param spend any
---@return string?
local function spend_text(spend)
  if type(spend) ~= 'table' or not spend.enabled then
    return nil
  end
  local used = tonumber(spend.used) or 0
  if used > 0 then
    if spend.currency == 'USD' then
      return ('$%.2f'):format(used)
    end
    return ('%.2f%s'):format(used, spend.currency == 'EUR' and '€' or spend.currency or '')
  end
  local part = tonumber(spend.percent) or 0
  return part > 0 and percent({ percent = part }) or nil
end

--- The text and its color for what the worker knows.
---@param usage table
---@return string text, string color
local function describe(usage)
  local top = highest(usage)
  if not top then
    if type(usage.error) == 'table' then
      return ERRORS[usage.error.code] or OTHER_ERROR, GREY
    end
    return usage.fetched_at == nil and WAITING or NO_NUMBER, ORANGE
  end
  local text = windows_text(usage)
  local spent = settings.get('claude_usage_spend') and spend_text(usage.spend)
  if spent then
    text = text .. SPEND_TEXT:format(spent)
  end
  if settings.get('claude_usage_attention') and (tonumber(usage.attention) or 0) > 0 then
    text = text .. ATTENTION_FLAG
  end
  for _, level in ipairs(LEVELS) do
    if top >= level.from then
      return text, level.color
    end
  end
  return text, ORANGE
end

---@return table[] # format items; none while it is off or the worker doesn't answer
function M.segments()
  local state = worker.enabled() and is_on() and worker.state()
  if not state then
    return {}
  end
  local usage = state.claude_usage
  local text, color = WAITING, ORANGE -- just turned on: the worker hasn't seen the request yet
  if type(usage) == 'table' and usage.enabled then
    text, color = describe(usage)
  end
  return {
    { Foreground = { Color = color } },
    { Text = ICON .. text },
    'ResetAttributes',
    { Text = SEPARATOR },
  }
end

return M
