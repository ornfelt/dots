-- Text clean-up and whole-file formatting. <leader>w*: find / remove trailing whitespace, remove
-- zero-width spaces and control characters, typographic characters (quotes, arrows, dashes, ...)
-- and math characters to ASCII; <leader>gu (visual) capitalizes every word on the selected lines;
-- <leader>= formats a JSON / XML buffer with an external tool, replacing the buffer only when the
-- tool succeeds.
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')

local M = {}

-- :substitute patterns (vim's default 'magic')
local TRAILING_WHITESPACE = [[\s\+$]]
local ZERO_WIDTH_SPACE = [[\%u200b]]
-- every ASCII control character, the Tab included (B84, R28: \t\@![[:cntrl:]] would keep Tabs)
local CONTROL_CHARS = '[[:cntrl:]]'
local WORD_START = [[\<.]]
local UPPER_MATCH = [[\u&]]
local WHOLE_FILE = '%'
local SELECTED_LINES = "'<,'>"

---@alias nvconf.CharMap { [1]: string, [2]: string }[] from -> to, applied in this order

---@type nvconf.CharMap
M.QUOTES = { { '’', "'" }, { '‘', "'" }, { '“', '"' }, { '”', '"' } }
---@type nvconf.CharMap
M.TYPOGRAPHY = {
  { '→', '->' },
  { '←', '<-' },
  { '“', '"' },
  { '”', '"' },
  { '’', "'" },
  { '‘', "'" },
  { '…', '...' },
  { '–', '-' }, -- en dash
  { '—', '-' }, -- em dash
  { '≈', '~' },
  { '·', '*' }, -- middle dot
}
---@type nvconf.CharMap
M.MATH = { { '²', '^2' }, { '³', '^3' }, { 'ⁿ', '^n' }, { '√', 'sqrt' } }

-- the reports of <leader>wa / <leader>wm; the number is the kinds of character found (B88, R28)
local MSG_FOUND = 'Total characters expected to be replaced: %d'
local MSG_FOUND_DEBUG = 'Total characters expected to be replaced (tbl_count): %d'
local MSG_FOUND_CHAR = "  '%s' -> %d occurrence(s)"
local MSG_NONE = 'No typographic characters found'
local MSG_UNSUPPORTED = 'Unsupported file type!'
local MSG_NO_TOOL = 'No %s formatter available!'
local MSG_TOOL_FAILED = '%s failed (exit %d): %s'

-- python is python3 on Linux; on Windows python3 may be the store's stub that only says how to
-- install it, so python goes first there
local PYTHONS = platform.is_windows and { 'python', 'python3' } or { 'python3', 'python' }
local PY_JSON = { '-m', 'json.tool' }
local PY_XML = { '-c', 'import sys, xml.dom.minidom as m; print(m.parse(sys.stdin).toprettyxml())' }

---@param tool string[]
---@param pythons_args string[]
---@return string[][]
local function with_pythons(tool, pythons_args)
  local list = { tool }
  for _, py in ipairs(PYTHONS) do
    table.insert(list, vim.list_extend({ py }, pythons_args))
  end
  return list
end

-- <leader>='s tools per filetype, the first one installed is used
M.FORMATTERS = {
  json = { label = 'JSON', tools = with_pythons({ 'jq', '.' }, PY_JSON) },
  xml = { label = 'XML', tools = with_pythons({ 'xmllint', '--format', '-' }, PY_XML) },
}

---Runs :s/pattern/replacement/g over range with the view and the last search pattern kept (B86:
---the cursor moved to the last changed line and the pattern became the last search). Nothing to
---change is reported as vim's E486, as before, without a Lua traceback.
---@param range string
---@param pattern string
---@param replacement string
---@return boolean changed
function M.substitute(range, pattern, replacement)
  local view = vim.fn.winsaveview()
  local ok, err = pcall(vim.cmd, ('keeppatterns %ss/%s/%s/g'):format(range, pattern, replacement))
  vim.fn.winrestview(view)
  if not ok then
    log.error(log.vim_message(err))
  end
  return ok
end

---Replaces characters in the whole buffer (one undo step, the view kept); returns how often each
---one was found, and the kinds found in list order.
---@param list nvconf.CharMap
---@return table<string, integer>, string[]
function M.replace_chars(list)
  local view = vim.fn.winsaveview()
  local counts, found = {}, {}
  for i, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local new = line
    for _, pair in ipairs(list) do
      local n
      -- a function replacement: the text is used as it is (no % escapes)
      new, n = new:gsub(vim.pesc(pair[1]), function()
        return pair[2]
      end)
      if n > 0 then
        if not counts[pair[1]] then
          table.insert(found, pair[1])
        end
        counts[pair[1]] = (counts[pair[1]] or 0) + n
      end
    end
    if new ~= line then
      vim.api.nvim_buf_set_lines(0, i - 1, i, false, { new })
    end
  end
  vim.fn.winrestview(view)
  return counts, found
end

---Replaces the characters and says how many kinds were found (each one's count with DebugPrint).
---@param list nvconf.CharMap
local function replace_and_report(list)
  local counts, found = M.replace_chars(list)
  if #found == 0 then
    log.info(MSG_NONE)
    return
  end
  log.info(MSG_FOUND:format(#found))
  log.debug(function()
    local lines = { MSG_FOUND_DEBUG:format(#found) }
    for _, ch in ipairs(found) do
      table.insert(lines, MSG_FOUND_CHAR:format(ch, counts[ch]))
    end
    return table.concat(lines, '\n')
  end)
end

---<leader>gu: the first letter of every word on the selected lines upper-cased; the search
---highlight is turned off afterwards, as before.
function M.capitalize_lines()
  keymap.exit_visual()
  M.substitute(SELECTED_LINES, WORD_START, UPPER_MATCH)
  vim.cmd.nohlsearch()
end

---<leader>=: formats the buffer with its filetype's tool; on a failure the buffer is unchanged and
---the tool's error shown (B87: the filter put the error into the buffer).
function M.format_file()
  local fmt = M.FORMATTERS[vim.bo.filetype]
  if not fmt then
    log.info(MSG_UNSUPPORTED)
    return
  end
  local tool ---@type string[]?
  for _, t in ipairs(fmt.tools) do
    if platform.executable(t[1]) then
      tool = t
      break
    end
  end
  if not tool then
    log.info(MSG_NO_TOOL:format(fmt.label))
    return
  end
  local res = platform.run(tool, { stdin = vim.api.nvim_buf_get_lines(0, 0, -1, false) })
  if not res.ok then
    log.error(MSG_TOOL_FAILED:format(tool[1], res.code, vim.trim(res.stderr)))
    return
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, res.lines)
end

function M.setup()
  -- a search on purpose: n / N walk on from it
  keymap.map('<leader>ws', '/' .. TRAILING_WHITESPACE .. '/<CR>', { desc = 'Find trailing whitespace (a search: n / N for the next)' })
  keymap.map('<leader>wr', function()
    M.substitute(WHOLE_FILE, TRAILING_WHITESPACE, '')
  end, { desc = 'Remove the trailing whitespace in the file' })
  keymap.map('<leader>wu', function()
    M.substitute(WHOLE_FILE, ZERO_WIDTH_SPACE, '')
  end, { desc = 'Remove the zero-width spaces (U+200B) in the file' })
  keymap.map('<leader>wb', function()
    M.substitute(WHOLE_FILE, CONTROL_CHARS, '')
  end, { desc = 'Remove the control characters (Tabs too, ^M, NUL, ...) in the file' })
  keymap.map('<leader>wq', function()
    M.replace_chars(M.QUOTES)
  end, { desc = 'Replace the typographic quotes ’ ‘ “ ” with ASCII quotes' })
  keymap.map('<leader>wa', function()
    replace_and_report(M.TYPOGRAPHY)
  end, { desc = 'Replace typographic characters (→ ← “ ” ’ ‘ … – — ≈ ·) with ASCII' })
  keymap.map('<leader>wm', function()
    replace_and_report(M.MATH)
  end, { desc = 'Replace the math characters ² ³ ⁿ √ with ^2 ^3 ^n sqrt' })
  keymap.map('<leader>gu', M.capitalize_lines, { mode = flags.mode.X, desc = 'Capitalize every word on the selected lines' })
  keymap.map('<leader>=', M.format_file, { desc = 'Format the JSON / XML file (jq / xmllint, else python)' })
end

return M
