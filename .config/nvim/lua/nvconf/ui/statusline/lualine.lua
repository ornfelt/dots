-- lualine (UseCustomStatusline off): the plugin's statusline with the config's pieces from parts:
-- the diff counts git gives in the background (lualine's own diff component runs git diff on
-- every BufEnter, ~40 ms on Windows, which made jumps lag), LSP clients, word count, tab info.
-- No other file requires lualine.
local parts = require('nvconf.ui.statusline.parts')

local M = {}

local THEME = 'gruvbox'
local REFRESH_MS = 1000
local WINDOWS_SEPARATORS = { left = '', right = '|' }
local FILEFORMAT_SYMBOLS = { unix = 'unix', dos = 'win', mac = 'mac' }

---Sets lualine up; false when lualine is not installed.
---@return boolean
function M.setup()
  local ok, lualine = pcall(require, 'lualine')
  if not ok then
    return false
  end
  parts.watch({
    diff = true,
    on_update = function()
      lualine.refresh({ place = { 'statusline' } })
    end,
  })
  local options = {
    icons_enabled = false,
    theme = THEME,
    refresh = { statusline = REFRESH_MS, tabline = REFRESH_MS, winbar = REFRESH_MS },
  }
  if require('nvconf.core.platform').is_windows then
    options.component_separators = WINDOWS_SEPARATORS
  end
  lualine.setup({
    options = options,
    sections = {
      lualine_a = { 'mode' },
      lualine_b = { 'branch', { 'diff', source = parts.diff }, 'diagnostics' },
      lualine_c = { 'filename' },
      lualine_x = {
        parts.lsp_names,
        parts.words,
        parts.tab_info,
        parts.encoding,
        { 'fileformat', symbols = FILEFORMAT_SYMBOLS },
        'filetype',
      },
      lualine_y = { 'progress' },
      lualine_z = { 'location' },
    },
    inactive_sections = {
      lualine_a = {},
      lualine_b = {},
      lualine_c = { 'filename' },
      lualine_x = { 'location' },
      lualine_y = {},
      lualine_z = {},
    },
    tabline = {},
    winbar = {},
    inactive_winbar = {},
    extensions = {},
  })
  return true
end

return M
