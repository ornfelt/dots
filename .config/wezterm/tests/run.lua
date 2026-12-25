-- Runs the specs inside a real wezterm process, as its config file; run.sh / run.ps1 start it:
--   WEZCONF_TEST_OUT=<file> wezterm --config-file tests/run.lua show-keys
-- A spec file returns a list of { name, function(t) }, t being helper.lua. Results, one a line:
-- "ok <file>: <name>" or "FAIL <file>: <name>: <error>", then "done".
--
-- Environment:
--   WEZCONF_TEST_OUT    the file to write
--   WEZCONF_TEST_ONLY   run only the specs whose "<file>: <name>" contains this text
--   WEZCONF_TEST_SHARD  2/6: run only every 6th spec, from the 2nd on. All six at the same time are
--                       the whole suite, faster: each spec loads the modules anew, slow on Windows
local wezterm = require('wezterm')

local out_path = assert(os.getenv('WEZCONF_TEST_OUT'), 'WEZCONF_TEST_OUT is not set')
local only = os.getenv('WEZCONF_TEST_ONLY') or ''
local shard, shards = (os.getenv('WEZCONF_TEST_SHARD') or '1/1'):match('^(%d+)/(%d+)$')
package.path = wezterm.config_dir .. '/?.lua;' .. package.path

local SPECS = {
  'platform',
  'text',
  'paths',
  'settings',
  'files',
  'process',
  'events',
  'map',
  'export',
  'message',
  'adapters',
  'agents',
  'markers',
  'worker',
  'layout',
  'sessions',
  'nvim',
  'startup',
  'usage',
  'git',
  'title',
  'status',
  'panes',
  'tabs',
  'search',
  'scrollback',
  'repo',
  'tools',
  'config',
}

local lines = {}
local function run_all()
  local helper = require('helper') -- replaces os.getenv
  local count = 0
  for _, file in ipairs(SPECS) do
    for _, spec in ipairs(require('specs.' .. file .. '_spec')) do
      local name = file .. ': ' .. spec[1]
      count = count + 1
      if name:find(only, 1, true) and count % shards == shard % shards then
        helper.reset()
        local ok, err = pcall(spec[2], helper)
        lines[#lines + 1] = ok and 'ok ' .. name or ('FAIL %s: %s'):format(name, err)
      end
    end
  end
end

-- show-keys hides an error of its config file, so it goes into the results
local ok, err = pcall(run_all)
if not ok then
  lines[#lines + 1] = 'FAIL the runner: ' .. tostring(err)
end
lines[#lines + 1] = 'done'

local file = assert(io.open(out_path, 'w'))
file:write(table.concat(lines, '\n'), '\n')
file:close()
return {}
