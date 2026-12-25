-- Helpers for text.
local wezterm = require('wezterm')

local M = {}

M.ELLIPSIS = '…'
local BYTE_ORDER_MARK = '^\xef\xbb\xbf'

--- Text that matches itself in a Lua pattern.
---@param text string
---@return string
function M.escape_pattern(text)
  return (text:gsub('%p', '%%%0'))
end

--- Text that matches itself in a regular expression (wezterm's searches).
---@param text string
---@return string
function M.escape_regex(text)
  return (text:gsub('[%^%$%(%)%[%]{}%.%*%+%?|\\]', '\\%0'))
end

--- A file's text without the mark some Windows programs start it with.
---@param text string
---@return string
function M.without_mark(text)
  return (text:gsub(BYTE_ORDER_MARK, ''))
end

--- Without the white space around it.
---@param text string
---@return string
function M.trim(text)
  return text:match('^%s*(.-)%s*$')
end

--- The first line, trimmed.
---@param text string
---@return string
function M.first_line(text)
  return M.trim(text:match('^[^\r\n]*'))
end

--- A number and what it counts: '1 pane', '2 panes'.
---@param number integer
---@param noun string
---@return string
function M.count(number, noun)
  return ('%d %s%s'):format(number, noun, number == 1 and '' or 's')
end

--- Cut to this many columns, '…' in place of what is left out.
---@param text string
---@param columns integer
---@return string
function M.shorten(text, columns)
  if not utf8.len(text) then
    text = text:gsub('[\128-\255]', '?') -- another encoding, which wezterm refuses to draw
  end
  if wezterm.column_width(text) <= columns then
    return text
  end
  return wezterm.truncate_right(text, columns) .. M.ELLIPSIS
end

--- A path as a URL has it: everything but letters, digits and -._~/ as %XX.
---@param path string
---@return string
function M.url_path(path)
  return (path:gsub('[^%w%-._~/]', function(char)
    return ('%%%02X'):format(char:byte())
  end))
end

return M
