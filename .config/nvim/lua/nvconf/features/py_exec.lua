-- The user's python scripts ({code_root_dir}/dev/py/my_py/scripts) on the current file:
--   <leader>h / :RunPythonCommand  saves, then types `:!python <scripts>/ <file> <line>` with the
--     cursor after `scripts/` for the script's name; from visual mode `:'<,'>!python <scripts>/`,
--     which filters the selected lines through the script.
--   <M-c>  saves, then runs the PythonExecCommand script (gpt by default; gpt_model_based when the
--     first line holds `--model:`) on the file from the cursor line, or on the selected lines, and
--     shows what it printed in a 20-line split below. nvim does not wait for it (I43).
local buffers = require('nvconf.core.buffers')
local command = require('nvconf.core.command').command
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

local SCRIPTS = 'dev/py/my_py/scripts' -- under $code_root_dir
local PYTHON = 'python'
local SETTING = 'PythonExecCommand'
-- a first line holding this (spaces removed, any case) picks the per-file model script
local MODEL_LINE = '--model:'
local MODEL_SCRIPT = 'gpt_model_based'
local OUTPUT_OPEN = 'belowright 20new'
local MSG_RUNNING = 'Running %s.py ...'
local MSG_FAILED = '%s.py: exit %d'

---The scripts dir.
---@return string
function M.scripts_dir()
  local roots = paths.roots()
  return paths.join(roots.code_root_dir or roots.home, SCRIPTS)
end

---Writes the buffer; false (and E32 or the like reported) when it cannot be written.
---@return boolean
local function save()
  local ok, err = pcall(vim.cmd.write)
  if not ok then
    log.error(log.vim_message(err))
  end
  return ok
end

---The script <M-c> runs for a buffer: PythonExecCommand, or gpt_model_based for a model line.
---@param buf integer
---@return string
function M.script_for(buf)
  local first = (vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ''):gsub('%s+', ''):lower()
  -- a plain find: as a pattern "--model:" would be "model:" after any number of dashes
  if first:find(MODEL_LINE, 1, true) then
    return MODEL_SCRIPT
  end
  return settings.get(SETTING)
end

---The line numbers a run covers: the cursor line, or the first and last selected lines (in order;
---any visual mode, blockwise too).
---@return integer[]
function M.lines()
  local cur = vim.fn.line('.')
  if keymap.VISUAL_MODES[vim.fn.mode()] then
    local other = vim.fn.line('v')
    return { math.min(cur, other), math.max(cur, other) }
  end
  return { cur }
end

---<leader>h: the half-written :!python command on the command line.
function M.type_command()
  if not save() then
    return
  end
  local cmd = '!' .. PYTHON .. ' ' .. paths.shell(M.scripts_dir() .. '/', true)
  local keys = ':' .. cmd
  if not keymap.VISUAL_MODES[vim.fn.mode()] then
    -- the file and the line after the cursor; back over them by characters, not bytes (B97)
    local args = ' ' .. paths.shell(vim.fn.expand('%:p'), true) .. ' ' .. vim.fn.line('.')
    keys = keys .. args .. string.rep('<Left>', vim.fn.strchars(args))
  end
  -- in visual mode ':' starts the line with '<,'>, so the command filters the selected lines
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'n', false)
end

---<M-c>: runs the script on the file and the line(s); the output in a split when it is done.
function M.exec()
  if not save() then
    return
  end
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local name = M.script_for(buf)
  local script = paths.join(M.scripts_dir(), name .. '.py')
  log.debug(script)
  local args = { vim.api.nvim_buf_get_name(buf) }
  for _, n in ipairs(M.lines()) do
    table.insert(args, tostring(n))
  end
  keymap.exit_visual()
  -- the old message's form: the file quoted, then the line(s)
  log.debug(('args: "%s" %s'):format(args[1], table.concat(args, ' ', 2)))
  vim.api.nvim_echo({ { MSG_RUNNING:format(name) } }, false, {})
  platform.run_async(vim.list_extend({ PYTHON, script }, args), {}, function(res)
    local lines = res.lines
    if not res.ok then
      vim.list_extend(lines, platform.split_lines(res.stderr))
      log.warn(MSG_FAILED:format(name, res.code))
    end
    vim.cmd.stopinsert() -- <M-c> from insert mode: the output is for reading
    buffers.scratch(nil, lines, { open = OUTPUT_OPEN, from = win })
  end)
end

function M.setup()
  command('RunPythonCommand', M.type_command, { desc = 'Save, then type :!python <my_py scripts>/ <file> <line> for a script name (the selection: filter it)' })
  keymap.map('<leader>h', M.type_command, { mode = F.mode.NX, desc = 'Save, then type :!python <my_py scripts>/ <file> <line> (the selection: filter it through a script)' })
  keymap.map('<M-c>', M.exec, { mode = F.mode.NI + F.mode.X, desc = 'Save, then run the PythonExecCommand script on the file from the cursor line or on the selection; output in a split' })
end

return M
