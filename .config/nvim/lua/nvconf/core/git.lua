-- How the config runs git: list-form commands with the paths in their output printed as they are,
-- and the NUL-separated output of the -z options read field by field.
--
--   local git = require('nvconf.core.git')
--   local res = git.run(root, { 'status', '--porcelain=v1', '-z' })
--   for field in git.fields(res.stdout) do ... end
--   git.cmd({ 'ls-files' })          -- the command itself, for a plugin or an own platform.run()
local platform = require('nvconf.core.platform')

local M = {}

M.PROGRAM = 'git'
-- core.quotePath quotes names with non-ASCII bytes ("\303\266.txt") in ls-files / status / log /
-- diff output (B77, N17)
local UNQUOTED = { '-c', 'core.quotePath=false' }

---The git command for args, run in root (a dir in the repo) when given.
---@param args string[]
---@param root? string
---@return string[]
function M.cmd(args, root)
  local cmd = { M.PROGRAM, unpack(UNQUOTED) }
  if root then
    vim.list_extend(cmd, { '-C', root })
  end
  return vim.list_extend(cmd, args)
end

---Runs git in root and waits for it.
---@param root string
---@param args string[]
---@param opts? nvconf.RunOpts
---@return nvconf.RunResult
function M.run(root, args, opts)
  return platform.run(M.cmd(args, root), opts)
end

---The fields of a -z output, one by one (nil after the last): a format whose records span several
---fields takes the next one by calling the iterator again.
---@param out string
---@return fun():string?
function M.fields(out)
  local list, i = vim.split(out, '\0', { plain = true }), 0
  if list[#list] == '' then
    table.remove(list) -- after the last NUL
  end
  return function()
    i = i + 1
    return list[i]
  end
end

return M
