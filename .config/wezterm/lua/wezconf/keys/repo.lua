-- Opens the pane's git repo on GitHub, at the branch and the dir the pane is in.
local browsers = require('wezconf.adapters.browsers')
local log = require('wezconf.core.log')
local map = require('wezconf.core.map')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')
local process = require('wezconf.core.process')
local text = require('wezconf.core.text')
local tmux = require('wezconf.adapters.tmux')

local M = {}

local TITLE = 'WezTerm Notification'
local MAX_ERROR_WIDTH = 60 -- columns: the status line has no room for all of a git error

--- The web address of a git remote; nil for one that has none (a path on disk).
---   git@github.com:user/repo.git, ssh://git@github.com/user/repo -> https://github.com/user/repo
--- A user or token in the address (https://token@github.com/...) is left out: the link ends up in
--- the browser's history.
---@param remote string
---@return string?
function M.web_url(remote)
  local url = remote:gsub('^ssh://', 'https://'):gsub('^[^/@]+@([^:/]+):', 'https://%1/')
  url = url:gsub('^(https?://)[^/@]*@', '%1'):gsub('%.git$', '')
  return url:match('^https?://') and url or nil
end

--- The branch checked out in a dir, or the commit when there is none.
---@param dir string
---@return string? name, string? err
local function checked_out(dir)
  local branch, err = process.git(dir, 'rev-parse', '--abbrev-ref', 'HEAD')
  if branch == 'HEAD' then
    return process.git(dir, 'rev-parse', 'HEAD')
  end
  return branch, err
end

---@param window table
---@param pane table
local function open_repo(window, pane)
  ---@param what string
  ---@param detail string?
  local function fail(what, detail)
    local reason = text.shorten(text.first_line(detail or ''), MAX_ERROR_WIDTH)
    message.notify(window, TITLE, what .. reason, message.kinds.FAILURE)
  end

  local dir = tmux.runs_in(pane) and tmux.cwd() or paths.from_uri(pane:get_current_working_dir())
  if not dir then
    fail('Failed to determine current working directory.')
    return
  end
  local remote, remote_err = process.git(dir, 'remote', 'get-url', 'origin')
  if not remote then
    fail('No git remote: ', remote_err ~= '' and remote_err or dir)
    return
  end
  local base = M.web_url(remote)
  if not base then
    fail('Not a web address: ', remote)
    return
  end
  local branch, branch_err = checked_out(dir)
  if not branch then
    fail('No git branch: ', branch_err ~= '' and branch_err or dir)
    return
  end

  local place = base:match('[^/]+$')
  local url = base .. '/tree/' .. text.url_path(branch)
  local subdir = process.git(dir, 'rev-parse', '--show-prefix') -- nil at the top: git prints nothing
  if subdir then
    subdir = paths.strip_slash(subdir)
    place = place .. '/' .. subdir
    url = url .. '/' .. text.url_path(subdir)
  end
  local browser = browsers.open(url)
  log.debug('opened %s in %s', url, browser)
  message.notify(window, TITLE, ('Opening %s @ %s'):format(place, branch), message.kinds.SUCCESS)
end

function M.setup()
  map.key('g', map.mods.LEADER, open_repo, { desc = 'Open the git repo on GitHub, at this branch and dir' })
end

return M
