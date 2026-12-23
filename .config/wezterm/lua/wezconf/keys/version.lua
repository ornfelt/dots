-- Shows which build runs and the commit it was made from. The fork and WecTerm are run from their
-- checkout, so for them it also says whether that has moved on since.
--
-- All three put <commit date>-<commit time>-<commit> into wezterm.version.
local wezterm = require('wezterm')
local map = require('wezconf.core.map')
local message = require('wezconf.status.message')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

local TITLE = 'WezTerm Version'
local TIMEOUT_MS = 8000 -- it takes a while to read
local LABELS = {
  [platform.build.INSTALLED] = 'WezTerm',
  [platform.build.FORK] = 'WezTerm fork',
  [platform.build.WECTERM] = 'WecTerm',
}

--- How the running build compares with its checkout.
---@param commit string # abbreviated
---@return string text, boolean current
local function compare_with_checkout(commit)
  local bin_dir = wezterm.executable_dir
  local head = process.git(bin_dir, 'rev-parse', 'HEAD')
  if not head then
    return 'no git checkout at ' .. bin_dir, false
  end
  local branch = process.git(bin_dir, 'rev-parse', '--abbrev-ref', 'HEAD') or '?'
  local head_text = ('%s (%s)'):format(head:sub(1, #commit), branch)
  if head:sub(1, #commit) == commit then
    return 'up to date with ' .. head_text, true
  end

  -- "<only in the build>\t<only in HEAD>"
  local counts = process.git(bin_dir, 'rev-list', '--left-right', '--count', commit .. '...HEAD') or ''
  local ahead, behind = counts:match('^(%d+)%s+(%d+)$')
  if not ahead then
    return 'commit not in the repo, HEAD is ' .. head_text, false
  end
  local parts = {}
  if behind ~= '0' then
    parts[#parts + 1] = behind .. ' behind'
  end
  if ahead ~= '0' then
    parts[#parts + 1] = ahead .. ' ahead of'
  end
  return ('%s HEAD %s'):format(table.concat(parts, ', '), head_text), false
end

---@param window table
local function show(window)
  local label = LABELS[platform.running]
  local stamp, commit = wezterm.version:match('^(.*)%-(%x+)$')
  local text, kind = ('%s %s'):format(label, wezterm.version), message.kinds.WARNING
  if not commit then
    text = text .. ' (no commit in the version)'
  else
    text = ('%s %s @ %s'):format(label, stamp, commit)
    local current = true
    if platform.running ~= platform.build.INSTALLED then
      local comparison
      comparison, current = compare_with_checkout(commit)
      text = text .. ', ' .. comparison
    end
    kind = current and message.kinds.SUCCESS or kind
  end
  message.notify(window, TITLE, text, kind, { timeout_ms = TIMEOUT_MS })
end

function M.setup()
  map.key('V', map.mods.LEADER, show, { desc = 'Show which build runs, its commit, and whether it is up to date' })
end

return M
