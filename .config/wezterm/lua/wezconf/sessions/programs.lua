-- The programs in saved panes: which are worth a mention, and how to start them again.
local M = {}

-- One of these in front means that the pane is idle
local SHELLS = {
  sh = true,
  bash = true,
  zsh = true,
  fish = true,
  dash = true,
  ksh = true,
  nu = true,
  cmd = true,
  powershell = true,
  pwsh = true,
}
local UNKNOWN = 'nil' -- what old files have for a program that wasn't known
local EDITOR = 'nvim'
local PLAIN_ARGUMENT = '^[%w%._/:=@%%+,-]+$' -- needs no quotes in a shell

--- A program's name from its path: '/usr/bin/zsh' is 'zsh', 'C:\...\pwsh.exe' is 'pwsh'.
---@param path string
---@return string
local function name_of(path)
  return ((path:match('[^/\\]+$') or path):lower():gsub('%.exe$', ''))
end

---@param path string?
---@return boolean
function M.is_shell(path)
  return path ~= nil and SHELLS[name_of(path)] == true
end

--- The name of the program that ran in a saved pane; nil for an idle shell or an unknown program.
---@param pane wezconf.SavedPane
---@return string?
function M.in_pane(pane)
  local path = pane.tty
  if type(path) ~= 'string' or path == '' or path == UNKNOWN or M.is_shell(path) then
    return nil
  end
  return name_of(path)
end

---@param argument string
---@return string
local function quote(argument)
  if argument:match(PLAIN_ARGUMENT) then
    return argument
  end
  return "'" .. argument:gsub("'", "'\\''") .. "'"
end

--- The line for a POSIX shell that starts a saved pane's program again; nil when there is none.
---@param pane wezconf.SavedPane
---@return string?
function M.command(pane)
  local name = M.in_pane(pane)
  if not name then
    return nil
  end
  local arguments = type(pane.argv) == 'table' and #pane.argv > 0 and pane.argv or { pane.tty }
  local command
  if #arguments == 1 and pane.argv and arguments[1]:find(' ', 1, true) then
    -- A program that sets its own title (node: "npm run dev") has its whole command line in there
    command = arguments[1]
  else
    local quoted = {}
    for i, argument in ipairs(arguments) do
      quoted[i] = quote(argument)
    end
    command = table.concat(quoted, ' ')
  end
  if name == EDITOR and #arguments == 1 then
    command = command .. ' .' -- it had no file open: open the dir
  end
  return command
end

return M
