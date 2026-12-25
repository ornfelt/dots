-- :NvimInfo says which nvim this is: my fork, rim (its Rust port) or an installed one, with the
-- version, the exe and the runtime dir. All three are called nvim and read this config, and rim
-- reports a normal Neovim version, so the exe's path is what tells them apart. For the server side
-- (remote UI, headless) there is :NvimServerInfo.
--
-- For the fork and rim it also says whether the running build is behind what it follows: the fork
-- follows neovim's master, rim the fork's. Both versions name a commit of the fork (rim's the one it
-- is ported from), so everything is counted in the fork's clone. That goes by what git fetched last;
-- :NvimInfo! fetches first.
local command = require('nvconf.core.command')
local git = require('nvconf.core.git')
local paths = require('nvconf.core.paths')

local M = {}

M.FORK = 'my fork (ornfelt/neovim)'
M.RIM = 'rim (the Rust port of my fork)'
M.INSTALLED = 'installed nvim'

-- The clones, in the code root
local FORK_DIR = 'dev/c/neovim'
local RIM_DIR = 'dev/rs/rim'

local UPSTREAM_MASTER = 'upstream/master'
local FORK_MASTER = 'origin/master'
local RIM_MAIN = 'origin/main'
local RIM_PORTED_FROM = 'upstream_info.txt' -- in rim's repo: the fork's commit it is ported from

local FETCH_TIMEOUT_MS = 20000
local NO_PROMPT = { GIT_TERMINAL_PROMPT = '0' } -- a fetch that wants a login fails instead of waiting

---@param dir string FORK_DIR or RIM_DIR
---@return string
function M.clone(dir)
  return paths.join(paths.code_root(), dir)
end

---Which nvim an exe is, by the dir it is in.
---@param exe string
---@return string M.FORK, M.RIM or M.INSTALLED
function M.variant(exe)
  local builds = {
    { M.FORK, M.clone(FORK_DIR) },
    { M.RIM, M.clone(RIM_DIR) },
  }
  -- where run-custom-nvim.ps1 installs the fork
  local local_appdata = paths.env('LOCALAPPDATA')
  if local_appdata then
    table.insert(builds, { M.FORK, paths.join(local_appdata, 'nvim-fork') })
  end
  for _, build in ipairs(builds) do
    if paths.under(exe, build[2]) then
      return build[1]
    end
  end
  return M.INSTALLED
end

---The first line of :version: vim.version() leaves out the commit count of a dev build.
---@return string
function M.version()
  return vim.api.nvim_exec2('version', { output = true }).output:match('NVIM [^\n]+')
end

---What a variant is compared with.
---@class nvconf.NvimSource
---@field base string the branch it follows, in the fork's clone
---@field base_name string
---@field repo_name string the variant's own repo
---@field pushed fun(): string? the fork's commit that repo is at
---@field branches string[][] the clone and branch of all that is looked at

---@type table<string, nvconf.NvimSource>
local SOURCES = {
  [M.FORK] = {
    base = UPSTREAM_MASTER,
    base_name = 'upstream',
    repo_name = "my fork's master",
    pushed = function()
      return FORK_MASTER
    end,
    branches = { { FORK_DIR, UPSTREAM_MASTER }, { FORK_DIR, FORK_MASTER } },
  },
  [M.RIM] = {
    base = FORK_MASTER,
    base_name = 'my fork',
    repo_name = "rim's main",
    pushed = function()
      return git.run(M.clone(RIM_DIR), { 'show', RIM_MAIN .. ':' .. RIM_PORTED_FROM }).lines[1]
    end,
    branches = { { FORK_DIR, FORK_MASTER }, { RIM_DIR, RIM_MAIN } },
  },
}

---@param res nvconf.RunResult of a git command that failed
---@return string
local function git_error(res)
  return res.stderr:match('[^\r\n]+') or ('git ended with code ' .. res.code)
end

---How many commits of a branch a commit of the fork's clone lacks.
---@param commit string
---@param base string
---@return integer? count nil when git can't tell
---@return string? err
local function count_behind(commit, base)
  local res = git.run(M.clone(FORK_DIR), { 'rev-list', '--count', commit .. '..' .. base, '--' })
  if not res.ok then
    return nil, git_error(res)
  end
  return tonumber(res.lines[1])
end

---@param behind integer
---@param base_name string
---@return string
local function describe(behind, base_name)
  if behind == 0 then
    return 'in sync with ' .. base_name
  end
  return ('%d commit%s behind %s'):format(behind, behind == 1 and '' or 's', base_name)
end

---Fetches the branches sync() looks at; no local branch or file changes.
---@param variant string
---@return string? err the first one of git's
function M.fetch(variant)
  local source = SOURCES[variant]
  for _, branch in ipairs(source and source.branches or {}) do
    local remote, name = branch[2]:match('^([^/]+)/(.+)$')
    local args = { 'fetch', '--quiet', '--no-tags', remote, name }
    local res = git.run(M.clone(branch[1]), args, { env = NO_PROMPT, timeout = FETCH_TIMEOUT_MS })
    if not res.ok then
      return git_error(res)
    end
  end
end

---Whether a build is behind what it follows, with the newest commit git has of that; and its repo,
---when a pull and a new build would change the answer.
---@param variant string
---@param version string
---@return string? # nil for an installed nvim, which follows nothing here
function M.sync(variant, version)
  local source = SOURCES[variant]
  if not source then
    return nil
  end
  local commit = version:match('%+g(%x+)')
  if not commit then
    return 'unknown: no commit in the version'
  end
  local build, err = count_behind(commit, source.base)
  if not build then
    return 'unknown: ' .. err
  end
  local newest = git.run(M.clone(FORK_DIR), { 'log', '-1', '--format=%h, %cs', source.base }).lines[1]
  local text = ('%s (%s)'):format(describe(build, source.base_name), newest)
  local pushed = source.pushed()
  local repo = pushed and count_behind(pushed, source.base)
  if repo and repo ~= build then
    text = ('%s; %s is %s'):format(text, source.repo_name, describe(repo, 'it'))
    if repo < build then
      text = text .. ': pull and rebuild'
    end
  end
  return text
end

function M.setup()
  command.command('NvimInfo', function(args)
    local variant, version = M.variant(vim.v.progpath), M.version()
    local err = args.bang and M.fetch(variant)
    local sync = M.sync(variant, version)
    print('Running: ' .. variant)
    print('Version: ' .. version)
    if sync then
      print('Sync:    ' .. sync .. (err and ('; not fetched: ' .. err) or ''))
    end
    print('Exe:     ' .. vim.v.progpath)
    print('Runtime: ' .. vim.env.VIMRUNTIME)
  end, {
    bang = true,
    desc = 'Print which nvim this is (my fork, rim or an installed one), its version, exe and runtime dir, and if '
      .. 'my fork is behind upstream or rim behind my fork (!: fetch first)',
  })
end

return M
