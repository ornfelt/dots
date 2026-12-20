-- :MakefileTargets: the targets of the nearest Makefile (the cwd, then its parents) in a picker;
-- the chosen one runs as `make <target>` in the Makefile's dir (B19) without blocking, its
-- output streamed into a scratch split "Make Output: <target>" (B18, I13; run again, the split is
-- reused).
local buffers = require('nvconf.core.buffers')
local command = require('nvconf.core.command')
local platform = require('nvconf.core.platform')

local M = {}

local MAKEFILE = 'Makefile'
local MAKE = 'make'
local OUTPUT_NAME = 'Make Output: %s'
-- a rule line: a target of letters, digits, _ . / - (B24), then a colon that is not an
-- assignment (:=, ::=); targets starting with a dot (.PHONY, .SUFFIXES) are make's own
local TARGET = '^([%w_./-]+):'
local ASSIGNMENT = '^:?:?='
local SPECIAL = '^%.'

---The Makefile nearest to dir (dir, then its parents).
---@param dir string
---@return string?
function M.find_makefile(dir)
  return vim.fs.find(MAKEFILE, { path = dir, upward = true, type = 'file', limit = 1 })[1]
end

---The rule targets of a Makefile, in file order, each once.
---@param makefile string
---@return string[]
function M.targets(makefile)
  local list, seen = {}, {}
  for _, line in ipairs(require('nvconf.core.paths').read_lines(makefile) or {}) do
    local t = line:match(TARGET)
    if t and not t:match(SPECIAL) and not line:sub(#t + 2):match(ASSIGNMENT) and not seen[t] then
      seen[t] = true
      table.insert(list, t)
    end
  end
  return list
end

local running = {} ---@type table<integer, vim.SystemObj> output buffer -> its make

---Runs a target in its Makefile's dir; the output streams into the scratch split.
---@param makefile string
---@param target string
function M.run(makefile, target)
  local log = require('nvconf.core.log')
  local buf = buffers.scratch(OUTPUT_NAME:format(target), {})
  if running[buf] then
    running[buf]:kill('sigterm')
  end
  local proc
  -- run in the Makefile's dir (not make -C, which adds "Entering directory" lines)
  proc = platform.run_async({ MAKE, target }, {
    cwd = vim.fs.dirname(makefile),
    on_output = function(lines)
      if running[buf] == proc then
        buffers.append(buf, lines)
      end
    end,
  }, function(res)
    if running[buf] ~= proc then
      return
    end
    running[buf] = nil
    if res.ok then
      log.info(('make %s: done'):format(target))
    else
      log.warn(('make %s failed (exit %d)%s'):format(target, res.code, res.code < 0 and (': ' .. res.stderr) or ''))
    end
  end)
  running[buf] = proc
end

---Picks a target of the nearest Makefile and runs it.
function M.pick()
  local makefile = M.find_makefile(vim.fn.getcwd())
  if not makefile then
    require('nvconf.core.log').warn('No Makefile found in the current directory or its parents')
    return
  end
  local targets = M.targets(makefile)
  if #targets == 0 then
    require('nvconf.core.log').warn('No targets in ' .. makefile)
    return
  end
  require('nvconf.picker').pick(targets, {
    title = 'Makefile Targets',
    on_choice = function(items)
      M.run(makefile, items[1].text)
    end,
  })
end

function M.setup()
  command.command('MakefileTargets', M.pick, { desc = 'Pick a target of the nearest Makefile and run it (output in a split)' })
end

return M
