-- The clipboard. wezterm can write it, but has no function to read it, so programs are asked.
local wezterm = require('wezterm')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')

local M = {}

local act = wezterm.action

-- Which of X11's clipboards. Windows has one, whatever it is called here.
local CLIPBOARD = 'Clipboard'

-- The first that answers. They block the window while they run: xclip and win32yank (it comes with
-- neovim) about 10 ms, PowerShell 170 ms and more.
---@type table<wezconf.Os, string[][]>
local READERS = {
  linux = {
    -- timeout: the program that owns the clipboard may hang
    { 'timeout', '2', 'xclip', '-out', '-selection', 'clipboard' },
  },
  windows = {
    { 'win32yank.exe', '-o' },
    {
      'powershell.exe',
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      -- UTF-8, or å becomes something else; Write adds no newline of its own
      '[Console]::OutputEncoding = [Text.Encoding]::UTF8; [Console]::Out.Write((Get-Clipboard -Raw))',
    },
  },
}

--- The clipboard's text; nil when no program could read it.
---@return string?
function M.read()
  for _, args in ipairs(READERS[platform.os]) do
    local ok, stdout = process.run(args)
    if ok then
      return stdout
    end
  end
end

---@param window table
---@param text string
function M.copy(window, text)
  window:copy_to_clipboard(text, CLIPBOARD)
end

--- wezterm's own paste, which needs no program.
---@param window table
---@param pane table
function M.paste_as_is(window, pane)
  window:perform_action(act.PasteFrom(CLIPBOARD), pane)
end

return M
