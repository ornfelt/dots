-- :ToSnake, :ToKebab, :ToCamel, :ToPascal: the name under the cursor (or the next one on the line)
-- in another case: UseTestingMode -> use_testing_mode, use-testing-mode, useTestingMode,
-- UseTestingMode. A name is a run of letters, digits, _ and - (so a kebab-case name is taken
-- whole); only that run changes, the punctuation around it stays (B85: the whole WORD was
-- replaced, `UseTestingMode;` lost its `;`). Leading and trailing _ / - stay as they are
-- (_privateVar -> _private_var).
local command = require('nvconf.core.command').command
local log = require('nvconf.core.log')

local M = {}

local NAME_CHAR = '[%w_-]'
local EDGE = '[_-]'
local MSG_NO_WORD = 'No word under cursor'
local MSG_SAME = 'Could not convert: already in target case?'
-- the commands and their styles (M.STYLES)
local COMMANDS = { { 'ToSnake', 'snake' }, { 'ToKebab', 'kebab' }, { 'ToCamel', 'camel' }, { 'ToPascal', 'pascal' } }

---The parts of a name, lower-cased: PascalCase / camelCase words, a run of capitals kept together
---(HTTPServer -> http, server; DrawBB2 -> draw, bb2), digits staying with the part before them
---(getX2Value -> get, x2, value); _ and - separate parts.
---@param word string
---@return string[]
function M.split(word)
  local parts = {}
  local i, n = 1, #word
  local function at(k)
    return word:sub(k, k)
  end
  while i <= n do
    local c = at(i)
    if c:match('[A-Z]') then
      local j = i
      while j <= n and at(j):match('[A-Z]') do
        j = j + 1
      end
      if j > i + 1 then
        if j <= n and at(j):match('[a-z]') then
          -- capitals before a capitalized word: all but the last one (HTTP in HTTPServer)
          table.insert(parts, word:sub(i, j - 2):lower())
          i = j - 1
        else
          -- capitals to the end or a delimiter, with the digits after them (BB2)
          while j <= n and at(j):match('%d') do
            j = j + 1
          end
          table.insert(parts, word:sub(i, j - 1):lower())
          i = j
        end
      else
        -- one capital and the lower-case letters and digits after it
        local k = i + 1
        while k <= n and at(k):match('[a-z%d]') do
          k = k + 1
        end
        table.insert(parts, word:sub(i, k - 1):lower())
        i = k
      end
    elseif c:match('[a-z%d]') then
      local j = i
      while j <= n and at(j):match('[a-z%d]') do
        j = j + 1
      end
      table.insert(parts, word:sub(i, j - 1))
      i = j
    else
      i = i + 1 -- _ or -
    end
  end
  return parts
end

---@param s string
---@return string
local function capitalize(s)
  return (s:gsub('^%l', string.upper))
end

-- each style: parts -> the name
M.STYLES = {
  snake = function(parts)
    return table.concat(parts, '_')
  end,
  kebab = function(parts)
    return table.concat(parts, '-')
  end,
  camel = function(parts)
    local out = { parts[1] }
    for i = 2, #parts do
      out[i] = capitalize(parts[i])
    end
    return table.concat(out)
  end,
  pascal = function(parts)
    return table.concat(vim.tbl_map(capitalize, parts))
  end,
}

---The name at or after col (0-based) on the line: its byte span, 1-based and inclusive, edges
---(_ and -) left out; nil when the line has none there.
---@param line string
---@param col integer
---@return integer?, integer?
function M.name_at(line, col)
  local pos = line:sub(col + 1, col + 1):match(NAME_CHAR) and col + 1 or line:find(NAME_CHAR, col + 1)
  if not pos then
    return nil
  end
  local s, e = pos, pos
  while s > 1 and line:sub(s - 1, s - 1):match(NAME_CHAR) do
    s = s - 1
  end
  while e < #line and line:sub(e + 1, e + 1):match(NAME_CHAR) do
    e = e + 1
  end
  while s <= e and line:sub(s, s):match(EDGE) do
    s = s + 1
  end
  while e >= s and line:sub(e, e):match(EDGE) do
    e = e - 1
  end
  if s > e then
    return nil
  end
  return s, e
end

---Converts the name under the cursor to a style ('snake', 'kebab', 'camel', 'pascal'); the cursor
---ends on its last character.
---@param style string
function M.convert(style)
  local cursor = vim.api.nvim_win_get_cursor(0)
  local row, col = cursor[1], cursor[2]
  local line = vim.api.nvim_get_current_line()
  local s, e = M.name_at(line, col)
  if not s then
    log.warn(MSG_NO_WORD)
    return
  end
  local word = line:sub(s, e)
  local parts = M.split(word)
  local new = #parts > 0 and M.STYLES[style](parts) or word
  if new == word then
    log.info(MSG_SAME)
    return
  end
  vim.api.nvim_buf_set_text(0, row - 1, s - 1, row - 1, e, { new })
  vim.api.nvim_win_set_cursor(0, { row, s - 1 + #new - 1 })
end

function M.setup()
  for _, c in ipairs(COMMANDS) do
    command(c[1], function()
      M.convert(c[2])
    end, { desc = ('The name under the cursor to %s case'):format(c[2]) })
  end
end

return M
