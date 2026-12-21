-- Small tools: a Lua calculator (<M-+>: a prompt in insert mode, the current line or the selected
-- lines otherwise), run the command written on the line or in the selection (<leader>,), count
-- the characters of a word or the selection (<leader>cc), copy the command / search history to the
-- clipboard (:CopyHist).
local command = require('nvconf.core.command').command
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')

local M = {}

local CLIPBOARD = '+'
-- a leading comment marker <leader>, removes: #, /, //, --, and mixes such as #--
local COMMENT_PREFIX = '^%s*([#/]?/?%-?%-?)'
local HISTORY_DEFAULT_COUNT = 50
-- every history :CopyHist reads without a type (B106: '?' is the same list as '/', 'i' the same as
-- '@', and '!' is none, so entries came twice)
local HISTORIES = { ':', '/', '=', '@', '>' }
-- the history names histget() takes, for the completion
local HISTORY_NAMES = { 'cmd', 'search', 'expr', 'input', 'debug', ':', '/', '=', '@', '>' }

local MSG_CALC_ERROR = 'E15: Invalid expression: %s'
local MSG_COPIED = 'Copied to clipboard: %s'
local MSG_COUNT = 'Character count: %d'
local MSG_COUNT_BYTES = 'Character count: %d (%d bytes)'
local MSG_HISTORY_COPIED = 'Copied %d history items to clipboard'
local MSG_NO_HISTORY = 'No history items found'

---Evaluates text as a Lua expression (2^10, math.sqrt(2), 10 * 3.5: any Lua, with full access).
---Something that is not an expression is reported as vim reports one (E15) and gives nil; a nil
---or false result gives nil too, silently.
---@param text string
---@return any
function M.calc(text)
  local chunk = load('return ' .. text)
  local ok, value = false, nil
  if chunk then
    ok, value = pcall(chunk)
  end
  if not ok then
    log.error(MSG_CALC_ERROR:format(vim.trim(text)))
    return nil
  end
  return value or nil
end

---<M-+> in insert mode: asks for an expression and types the result at the cursor.
function M.calc_prompt()
  vim.ui.input({ prompt = 'Calc: ' }, function(input)
    local value = input and M.calc(input)
    if value ~= nil then
      vim.api.nvim_feedkeys(tostring(value), 'ni', true)
    end
  end)
end

---<M-+> in normal mode: the current line's result on a new line below, the cursor on it.
function M.calc_line()
  local value = M.calc(vim.api.nvim_get_current_line())
  if value ~= nil then
    vim.fn.append(vim.fn.line('.'), tostring(value))
    vim.cmd('normal! j')
  end
end

---<M-+> in visual mode: the selected lines (whole lines) as one expression, the result on a new
---line below them, the cursor on it (B104: a selection made upwards read no lines).
function M.calc_selection()
  local lines = keymap.selection('V') or {}
  local last = math.max(vim.fn.line('v'), vim.fn.line('.'))
  local value = M.calc(table.concat(lines, '\n'))
  if value == nil then
    return
  end
  keymap.exit_visual()
  vim.fn.append(last, tostring(value))
  vim.api.nvim_win_set_cursor(0, { last + 1, 0 })
end

---The selection as a yank would give it (a linewise one ends with a line break), read off the
---buffer (B105: it was yanked into register v), visual mode left; else nil.
---@return string?
local function selected_text()
  local lines, mode = keymap.selection()
  if not lines then
    return nil
  end
  keymap.exit_visual()
  return table.concat(lines, '\n') .. (mode == 'V' and '\n' or '')
end

---<leader>,: runs the current line (or the selection) as Ex commands, a leading comment marker
---removed; with DebugPrint on it copies it to the clipboard instead. A failure is reported as vim
---reports it (E492: Not an editor command: ...).
function M.run_line()
  local text = selected_text() or vim.api.nvim_get_current_line()
  text = text:gsub(COMMENT_PREFIX, ''):gsub('^%s+', '')
  if require('nvconf.settings').get('DebugPrint') then
    vim.fn.setreg(CLIPBOARD, text)
    log.info(MSG_COPIED:format(text))
    return
  end
  local ok, err = pcall(vim.cmd, text)
  if not ok then
    log.error(log.vim_message(err))
  end
end

---<leader>cc: the length of the word under the cursor or the selection in characters, the bytes too
---when they differ (B105: only the bytes, so Malmö was 6). A linewise selection counts its line
---breaks.
function M.count()
  local text = selected_text() or vim.fn.expand('<cword>')
  local chars = vim.fn.strchars(text)
  log.info(chars == #text and MSG_COUNT:format(chars) or MSG_COUNT_BYTES:format(chars, #text))
end

---:CopyHist [N] [type]: the last N (default 50) entries of a history (cmd / :, search / /, expr,
---input, debug; default every one of them, N each) to the clipboard, newest first. A lone type
---works too (:CopyHist cmd).
---@param opts { fargs: string[] }
function M.copy_history(opts)
  local args = vim.deepcopy(opts.fargs)
  local count = tonumber(args[1])
  if count then
    table.remove(args, 1)
  end
  count = count or HISTORY_DEFAULT_COUNT
  local lines = {}
  for _, hist in ipairs(args[1] and { args[1] } or HISTORIES) do
    for i = 1, count do
      local item = vim.fn.histget(hist, -i)
      if item ~= '' then
        table.insert(lines, item)
      end
    end
  end
  if #lines == 0 then
    log.info(MSG_NO_HISTORY)
    return
  end
  vim.fn.setreg(CLIPBOARD, table.concat(lines, '\n'))
  log.info(MSG_HISTORY_COPIED:format(#lines))
end

function M.setup()
  keymap.map('<M-+>', M.calc_prompt, { mode = flags.mode.I, desc = 'Calculator: type a Lua expression, its result goes in at the cursor' })
  keymap.map('<M-+>', M.calc_line, { desc = 'Calculator: the line as a Lua expression, its result on a new line below' })
  keymap.map('<M-+>', M.calc_selection, { mode = flags.mode.X, desc = 'Calculator: the selected lines as one Lua expression, its result below them' })
  keymap.map('<leader>,', M.run_line, { mode = flags.mode.NX, desc = 'Run the line (or the selection) as Ex commands, a comment marker removed' })
  keymap.map('<leader>cc', M.count, { mode = flags.mode.NX, desc = 'Count the characters of the word under the cursor (or the selection)' })
  command('CopyHist', M.copy_history, {
    nargs = '*',
    complete = function(lead)
      return vim.tbl_filter(function(name)
        return vim.startswith(name, lead)
      end, HISTORY_NAMES)
    end,
    desc = 'Copy the last N history entries (default 50, every history) to the clipboard: [N] [type]',
  })
end

return M
