-- :NvimInfo (nvconf.features.nvim_info): which nvim an exe is, and what the command prints.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local git = require('nvconf.core.git')
local info = require('nvconf.features.nvim_info')
local paths = require('nvconf.core.paths')

local BRANCH = 'master'
local FORK_DIR, RIM_DIR = 'dev/c/neovim', 'dev/rs/rim'

---@param dir string
---@param ... string
---@return string? the first line of the output
local function run(dir, ...)
  local res = git.run(dir, { '-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'commit.gpgsign=false', ... })
  assert(res.ok, res.stderr)
  return res.lines[1]
end

---@param dir string
---@return string the new commit's full hash
local function commit(dir)
  run(dir, 'commit', '-q', '--allow-empty', '-m', 'x')
  return assert(run(dir, 'rev-parse', 'HEAD'))
end

---@param dir string
---@param branch string
---@return string dir
local function init(dir, branch)
  vim.fn.mkdir(dir, 'p')
  run(dir, 'init', '-q', '-b', branch)
  return dir
end

---The version of a build of this commit of the fork.
---@param hash string
---@return string
local function dev_build(hash)
  return 'NVIM v0.14.0-dev-12+g' .. hash:sub(1, 10)
end

t.describe('nvim info', function()
  t.it('tells the fork, rim and an installed nvim apart by the dir of the exe', function()
    local root = paths.code_root()
    t.eq(info.FORK, info.variant(root .. '/dev/c/neovim/build/bin/nvim'))
    t.eq(info.RIM, info.variant(root .. '/dev/rs/rim/target/dist/release/bin/nvim'))
    t.eq(info.INSTALLED, info.variant('/usr/local/bin/nvim'))
    t.eq(info.INSTALLED, info.variant(root .. '/dev/c/neovim_other/bin/nvim'))
  end)
  t.it('finds the fork where the Windows script installs it', function()
    t.with_env({ LOCALAPPDATA = 'C:\\Users\\me\\AppData\\Local' }, function()
      t.eq(info.FORK, info.variant('C:\\Users\\me\\AppData\\Local\\nvim-fork\\bin\\nvim.exe'))
      t.eq(info.INSTALLED, info.variant('C:\\Program Files\\Neovim\\bin\\nvim.exe'))
    end)
  end)
  t.it(':NvimInfo prints the variant, version, exe and runtime of this nvim, for the fork and rim also Sync', function()
    local out = vim.api.nvim_exec2('NvimInfo', { output = true }).output
    local variant = info.variant(vim.v.progpath)
    local sync = info.sync(variant, info.version())
    t.eq(variant == info.INSTALLED, sync == nil)
    local want = ('Running: %s\nVersion: %s\n%sExe:     %s\nRuntime: %s'):format(
      variant,
      info.version(),
      sync and ('Sync:    %s\n'):format(sync) or '',
      vim.v.progpath,
      vim.env.VIMRUNTIME
    )
    t.eq(want, out)
    t.truthy(info.version():find('^NVIM v%d+%.%d+%.%d+'), info.version())
  end)
end)

t.describe('nvim info, sync', function()
  local root = t.tmpdir('nvim info code')
  local fork = init(paths.join(root, FORK_DIR), BRANCH)
  local commits = { commit(fork), commit(fork), commit(fork), commit(fork) }

  ---@param ref string a remote-tracking branch of the fork's clone
  ---@param hash string
  local function set(ref, hash)
    run(fork, 'update-ref', 'refs/remotes/' .. ref, hash)
  end

  ---@param variant string
  ---@param version string
  ---@return string?
  local function sync(variant, version)
    local text
    t.with_env({ code_root_dir = root }, function()
      text = info.sync(variant, version)
    end)
    return text
  end

  ---The newest commit as the row shows it.
  ---@param ref string
  ---@return string
  local function newest(ref)
    return ('(%s)'):format(run(fork, 'log', '-1', '--format=%h, %cs', ref))
  end

  set('upstream/master', commits[4])
  set('origin/master', commits[4])

  t.it('an installed nvim has none', function()
    t.eq(nil, sync(info.INSTALLED, dev_build(commits[1])))
  end)
  t.it('the fork: in sync, or how far behind upstream', function()
    t.eq('in sync with upstream ' .. newest('upstream/master'), sync(info.FORK, dev_build(commits[4])))
    set('origin/master', commits[3])
    t.eq('1 commit behind upstream ' .. newest('upstream/master'), sync(info.FORK, dev_build(commits[3])))
    set('origin/master', commits[1])
    t.eq('3 commits behind upstream ' .. newest('upstream/master'), sync(info.FORK, dev_build(commits[1])))
  end)
  t.it('the fork: its master is told apart from the running build when they differ', function()
    local at = newest('upstream/master')
    set('origin/master', commits[4])
    t.eq(
      ("3 commits behind upstream %s; my fork's master is in sync with it: pull and rebuild"):format(at),
      sync(info.FORK, dev_build(commits[1]))
    )
    set('origin/master', commits[3])
    t.eq(
      ("3 commits behind upstream %s; my fork's master is 1 commit behind it: pull and rebuild"):format(at),
      sync(info.FORK, dev_build(commits[1]))
    )
    t.eq(
      ("in sync with upstream %s; my fork's master is 1 commit behind it"):format(at),
      sync(info.FORK, dev_build(commits[4])),
      'built from commits that are not pushed yet'
    )
  end)
  t.it('rim: against the fork, by the commit it is ported from', function()
    set('origin/master', commits[3])
    local at = newest('origin/master')
    t.eq('in sync with my fork ' .. at, sync(info.RIM, dev_build(commits[3])), 'no clone of rim needed')
    local rim = init(paths.join(root, RIM_DIR), 'main')
    vim.fn.writefile({ commits[2] }, paths.join(rim, 'upstream_info.txt'))
    run(rim, 'add', '.')
    run(rim, 'update-ref', 'refs/remotes/origin/main', commit(rim))
    t.eq('1 commit behind my fork ' .. at, sync(info.RIM, dev_build(commits[2])))
    t.eq(
      ("2 commits behind my fork %s; rim's main is 1 commit behind it: pull and rebuild"):format(at),
      sync(info.RIM, dev_build(commits[1]))
    )
  end)
  t.it("says why when it can't tell", function()
    t.eq('unknown: no commit in the version', sync(info.FORK, 'NVIM v0.14.0'))
    local text = sync(info.FORK, dev_build(('f'):rep(40)))
    t.truthy(text and text:find('^unknown: fatal: .*ffff'), text)
    t.with_env({ code_root_dir = t.tmpdir('nvim info empty') }, function()
      text = info.sync(info.FORK, dev_build(commits[1]))
      t.truthy(text and text:find('^unknown: fatal: '), text)
    end)
  end)
  t.it('fetches the branches it looks at, or gives the error', function()
    local upstream, origin = init(paths.join(root, 'upstream'), BRANCH), init(paths.join(root, 'origin'), BRANCH)
    local new = commit(upstream)
    commit(origin)
    run(fork, 'remote', 'add', 'upstream', upstream)
    run(fork, 'remote', 'add', 'origin', origin)
    t.with_env({ code_root_dir = root }, function()
      t.eq(nil, info.fetch(info.INSTALLED))
      t.eq(nil, info.fetch(info.FORK))
      t.eq(new, run(fork, 'rev-parse', 'upstream/master'))
      t.eq(run(origin, 'rev-parse', 'HEAD'), run(fork, 'rev-parse', 'origin/master'))
      t.eq(BRANCH, run(fork, 'branch', '--show-current'))
      t.eq(commits[4], run(fork, 'rev-parse', 'HEAD'), 'the checkout stays')
      run(fork, 'remote', 'set-url', 'upstream', paths.join(root, 'gone'))
      local err = info.fetch(info.FORK)
      t.truthy(err and err:find('^fatal: '), err)
    end)
  end)
end)
