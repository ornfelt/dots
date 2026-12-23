-- Copies what a pane printed: the latest command with its output, the latest few, the latest lines.
-- tmux keeps its own scrollback, so there the keys go to tmux, which has scripts for the same.
local clipboard = require('wezconf.adapters.clipboard')
local files = require('wezconf.core.files')
local log = require('wezconf.core.log')
local map = require('wezconf.core.map')
local message = require('wezconf.status.message')
local paths = require('wezconf.core.paths')
local platform = require('wezconf.core.platform')
local text = require('wezconf.core.text')
local tmux = require('wezconf.adapters.tmux')

local M = {}

local COMMANDS_COPIED = 5
local LINES_COPIED = 300
local BETWEEN_COMMANDS = '\n---\n\n'
-- Written with the latest command, to look at in an editor: all of the text, and the commands in it
local RAW_FILE = paths.in_home('wez_text_dbg.txt')
local COMMANDS_FILE = paths.in_home('wez_text.txt')
local DEFAULT_USER = 'jonas'

--- The user name as the prompt has it. On a work PC (its domain is s...corp) the account is called
--- <x>-<name>-<y> and the prompt shows the middle part.
---@return string
local function prompt_user()
  if platform.is_linux then
    return paths.env('USER') or DEFAULT_USER
  end
  local user = paths.env('USERNAME') or DEFAULT_USER
  local on_work_pc = (paths.env('USERDOMAIN') or ''):lower():match('^s.*corp$')
  return on_work_pc and user:match('^[^-]+-([^-]+)-') or user
end

-- 'jonas:~/dev (main) $ ls' on Linux, 'jonas: C:/dev> ls' on Windows
local PROMPT = '^' .. text.escape_pattern(prompt_user()) .. (platform.is_linux and ':.*%$ ' or ':.*> ')

---@class wezconf.Command
---@field input string # the whole prompt line
---@field output string # '' when it printed nothing

--- The commands in a pane's text and what each printed, blank lines left out.
---@param scrollback string
---@return wezconf.Command[]
function M.commands_in(scrollback)
  local commands = {}
  for line in scrollback:gmatch('[^\r\n]+') do
    local last = commands[#commands]
    if line:match(PROMPT) then
      commands[#commands + 1] = { input = line, output = '' }
    elseif last then
      last.output = last.output .. line .. '\n'
    end
  end
  return commands
end

--- The latest commands that printed something, oldest first.
---@param commands wezconf.Command[]
---@param count integer
---@return wezconf.Command[]
local function latest_with_output(commands, count)
  local found = {}
  for i = #commands, 1, -1 do
    if #found == count then
      break
    elseif commands[i].output:match('%S') then
      table.insert(found, 1, commands[i])
    end
  end
  return found
end

---@param pane table
---@return string
local function scrollback_of(pane)
  return pane:get_lines_as_text(pane:get_dimensions().scrollback_rows)
end

---@param path string
---@param contents string
local function save(path, contents)
  local ok, err = files.write(path, contents)
  if not ok then
    log.error(('cannot write %s: %s'):format(path, err))
  end
end

---@param window table
---@param contents string
---@param what string
local function copy(window, contents, what)
  clipboard.copy(window, contents)
  message.notify(window, 'Copied to Clipboard', what, message.kinds.SUCCESS)
end

---@param window table
---@param title string
---@param what string
local function nothing_found(window, title, what)
  message.notify(window, title, what, message.kinds.FAILURE)
end

---@param window table
---@param commands wezconf.Command[]
---@param done string
local function copy_commands(window, commands, done)
  if #commands == 0 then
    nothing_found(window, 'No Input/Output Found', 'No valid input/output detected in scrollback.')
    return
  end
  local parts = {}
  for i, command in ipairs(commands) do
    parts[i] = ('Input:\n%s\n\nOutput:\n%s'):format(command.input, command.output)
  end
  copy(window, table.concat(parts, BETWEEN_COMMANDS), done)
end

---@param window table
---@param pane table
local function copy_latest_command(window, pane)
  local scrollback = scrollback_of(pane)
  local commands = M.commands_in(scrollback)

  local listed = {}
  for i, command in ipairs(commands) do
    local output = command.output ~= '' and ('Output:\n%s\n'):format(command.output) or ''
    listed[i] = ('Input:\n%s\n%s\n'):format(command.input, output)
  end
  save(RAW_FILE, scrollback)
  save(COMMANDS_FILE, table.concat(listed))

  copy_commands(window, latest_with_output(commands, 1), 'Latest input and output have been copied.')
end

---@param window table
---@param pane table
local function copy_latest_commands(window, pane)
  local commands = latest_with_output(M.commands_in(scrollback_of(pane)), COMMANDS_COPIED)
  local what = #commands == 1 and 'entry' or 'entries'
  copy_commands(window, commands, ('Latest %d input/output %s copied.'):format(#commands, what))
end

---@param window table
---@param pane table
local function copy_latest_lines(window, pane)
  local scrollback = scrollback_of(pane)
  if not scrollback:match('%S') then
    nothing_found(window, 'No Lines Found', 'No scrollback lines detected in this pane.')
    return
  end
  local lines = {}
  -- The blank lines below the cursor don't count
  for line in (scrollback:gsub('\r?\n%s*$', '') .. '\n'):gmatch('(.-)\r?\n') do
    lines[#lines + 1] = line
  end
  local first = math.max(1, #lines - LINES_COPIED + 1)
  local count = #lines - first + 1
  local what = count == 1 and 'line' or 'lines'
  copy(window, table.concat(lines, '\n', first), ('Latest %d %s copied.'):format(count, what))
end

function M.setup()
  local with_shift = map.mods.ALT_CTRL_SHIFT
  for _, item in ipairs({
    { 'l', copy_latest_command, 'Copy the latest command and its output' },
    { 'k', copy_latest_commands, ('Copy the latest %d commands and their output'):format(COMMANDS_COPIED) },
    { 'j', copy_latest_lines, ('Copy the latest %d lines'):format(LINES_COPIED) },
  }) do
    local key, fn, desc = table.unpack(item)
    map.key(key, with_shift, tmux.key_or(key, map.mods.ALT_CTRL, fn), { desc = desc .. ' (tmux: its own)' })
  end
end

return M
