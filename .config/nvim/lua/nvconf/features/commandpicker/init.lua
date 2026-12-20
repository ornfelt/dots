-- <leader><leader>: a picker of labelled commands (the rows in rows.lua, plus one per setting):
-- the config's own commands, AI, SQL, LSP and diagnostic checks, telescope / trouble / diffview
-- pickers, treesitter, diff and plugin-manager commands. It is a list of commands, so it opens in
-- vim.ui.select unless UseFilePickerForCommands is on (then the SelectedFilePicker). A row that
-- prints (show) has its output put into a small split below, the same one each time.
local buffers = require('nvconf.core.buffers')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local settings = require('nvconf.settings')

local M = {}

local TITLE = 'Choose Command'
local OUTPUT_NAME = 'Command Output'
local OUTPUT_OPEN = 'belowright 10new'
local CONFIG_LABEL = 'Config - %s'
local PRINT_CONFIG = 'PrintConfig'
local EXISTS = 2 -- exists(':Name'): a full command name

---The command a cmd / edit row runs: the name after a range (`'<,'>GpRewrite`), without a bang.
---@param text string
---@return string?
function M.command_of(text)
  return text:gsub("^['<>,.%%$%d]*", ''):match('^(%a[%w_]*)')
end

---The settings rows, in the settings' order: their Toggle / Cycle / Set commands (a Set row puts
---the command on the command line for the value: run bare it emptied the value), then PrintConfig.
---@return nvconf.CommandRow[]
local function settings_rows()
  local out = {}
  for _, d in ipairs(settings.defs()) do
    local name = settings.command_name(d)
    local row = { CONFIG_LABEL:format(name) }
    if d.type == 'string' then
      row.edit = name .. ' '
    else
      row.cmd, row.show = name, true
    end
    table.insert(out, row)
  end
  table.insert(out, { CONFIG_LABEL:format(PRINT_CONFIG), cmd = PRINT_CONFIG, show = true })
  return out
end

---Whether a row can run here: its gate holds and its command exists (in the current buffer).
---@param row nvconf.CommandRow
---@return boolean
local function available(row)
  if not settings.holds(row.when) then
    return false
  end
  local text = row.cmd or row.edit
  if not text then
    return true
  end
  local name = M.command_of(text)
  return name ~= nil and vim.fn.exists(':' .. name) == EXISTS
end

---The rows that can run now, the settings rows in their place.
---@return nvconf.CommandRow[]
function M.rows()
  local out = {}
  for _, row in ipairs(require('nvconf.features.commandpicker.rows')) do
    if row.settings then
      vim.list_extend(out, settings_rows())
    elseif available(row) then
      table.insert(out, row)
    end
  end
  return out
end

---What a value looks like in the output split.
---@param value any
---@return string[]
local function to_lines(value)
  local text = type(value) == 'string' and value or vim.inspect(value)
  return vim.split(text, '\n', { plain = true })
end

---Shows lines in the output split (made, or reused and refilled) and moves there.
---@param lines string[]
function M.show(lines)
  local buf = buffers.scratch(OUTPUT_NAME, lines, { open = OUTPUT_OPEN })
  local win = vim.fn.win_findbuf(buf)[1]
  if win then
    vim.api.nvim_set_current_win(win)
  end
end

---Runs a row.
---@param row nvconf.CommandRow
function M.run(row)
  if row.edit then
    vim.api.nvim_feedkeys(':' .. row.edit, 'n', false)
    return
  end
  local ok, err = pcall(function()
    if row.fn then
      local value = row.fn()
      if row.show then
        M.show(to_lines(value))
      end
    elseif row.show then
      -- execute() starts its output with a newline
      M.show(to_lines((vim.fn.execute(row.cmd):gsub('^\n', ''))))
    else
      vim.cmd(row.cmd)
    end
  end)
  if not ok then
    log.error(('%s: %s'):format(row[1], tostring(err):match('E%d+:.*') or tostring(err)))
  end
end

---Opens the picker; the chosen row runs once the picker is closed.
function M.pick()
  local items = {}
  for _, row in ipairs(M.rows()) do
    table.insert(items, { text = row[1], value = row })
  end
  require('nvconf.picker').pick(items, {
    title = TITLE,
    command = true,
    on_choice = function(chosen)
      M.run(chosen[1].value)
    end,
  })
end

function M.setup()
  keymap.map('<leader><leader>', M.pick, { desc = 'Command picker: run one of the labelled commands' })
end

return M
