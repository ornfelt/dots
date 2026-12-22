-- The pieces both statuslines show (the custom one and lualine), one copy each (I9):
--   tab_info()    "2/3": the tab's number and the tab count ("2/3 (5/12)" with the buffer info)
--   words()       the word count of a text / markdown buffer
--   lsp_names()   the LSP clients attached to the buffer
--   encoding()    the file's encoding ('encoding' for a buffer that has none yet)
--   branch()      the buffer's git branch            } run in the background per buffer, cached,
--   diff()        its added / modified / removed lines } refreshed on events, never on a redraw
--
-- Every function works on the current buffer: a statusline drawn with %{%...%} (the custom one,
-- lualine) is evaluated with the drawn window's buffer current.
local M = {}

local SHOW_TAB_INFO = true
local SHOW_BUFFER_INFO = false
local ICONS = false
local BRANCH_ICON, LSP_ICON = ' ', ' '
-- counting the words of a big file on every refresh is slow
local MAX_WORDCOUNT_LINES = 6000
local WORDS_REFRESH_MS = 2000
local WORD_FILETYPES = { md = true, text = true, txt = true, vtxt = true, markdown = true }
local HIDDEN_CLIENTS = { ['null-ls'] = true }
-- git: wait this long after an event before running (one run for a burst of buffer switches),
-- and run again on entering a buffer whose result is older than GIT_MAX_AGE_MS
local GIT_DEBOUNCE_MS = 100
local GIT_MAX_AGE_MS = 10000
local GROUP = 'nvconf.statusline'

---@class nvconf.GitInfo
---@field time integer vim.uv.now() of the last run
---@field branch? string
---@field diff? { added: integer, modified: integer, removed: integer }

---@type table<integer, nvconf.GitInfo>
local git = {}
---@type table<string, boolean> what the statusline in use shows: 'branch', 'diff'
local wanted = {}
---@type fun()[]
local on_update = {}
local timer ---@type uv.uv_timer_t?
local words_cache = {} ---@type table<integer, { tick: integer, time: integer, value: string }>

---"2/3", or "2/3 (5/12)" with the buffer info.
---@return string
function M.tab_info()
  if not SHOW_TAB_INFO then
    return ''
  end
  local result = ('%d/%d'):format(vim.fn.tabpagenr(), vim.fn.tabpagenr('$'))
  if SHOW_BUFFER_INFO then
    local listed = #vim.tbl_filter(function(b)
      return vim.fn.buflisted(b) == 1
    end, vim.api.nvim_list_bufs())
    result = ('%s (%d/%d)'):format(result, vim.api.nvim_get_current_buf(), listed)
  end
  return result
end

---The word count of a text or markdown buffer ('' for other filetypes and big files), counted
---again at most every WORDS_REFRESH_MS while it changes.
---@return string
function M.words()
  local buf = vim.api.nvim_get_current_buf()
  if not WORD_FILETYPES[vim.bo[buf].filetype] or vim.api.nvim_buf_line_count(buf) > MAX_WORDCOUNT_LINES then
    return ''
  end
  local tick, now = vim.b[buf].changedtick, vim.uv.now()
  local c = words_cache[buf]
  if not c or (c.tick ~= tick and now - c.time >= WORDS_REFRESH_MS) then
    c = { tick = tick, time = now, value = tostring(vim.fn.wordcount().words) }
    words_cache[buf] = c
  end
  return c.value
end

---The buffer's file encoding, 'encoding' when it has none yet (a new buffer).
---@return string
function M.encoding()
  return vim.bo.fileencoding ~= '' and vim.bo.fileencoding or vim.o.encoding
end

---The names of the LSP clients attached to the buffer, comma separated.
---@return string
function M.lsp_names()
  local names = {}
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    if not HIDDEN_CLIENTS[c.name] then
      table.insert(names, c.name)
    end
  end
  if #names == 0 then
    return ''
  end
  local result = table.concat(names, ', ')
  return ICONS and (LSP_ICON .. result) or result
end

---The buffer's git branch ('' outside a repo or before the first run finished).
---@return string
function M.branch()
  local info = git[vim.api.nvim_get_current_buf()]
  local branch = info and info.branch or ''
  if branch == '' then
    return ''
  end
  return ICONS and (BRANCH_ICON .. branch) or branch
end

---The buffer's diff counts against git's index, as lualine's diff component takes them.
---@return { added: integer, modified: integer, removed: integer }?
function M.diff()
  local info = git[vim.api.nvim_get_current_buf()]
  return info and info.diff
end

---Counts git diff -U0 hunks: a hunk replacing lines counts the overlap as modified.
---@param stdout string
---@return { added: integer, modified: integer, removed: integer }
function M.parse_diff(stdout)
  local added, removed, modified = 0, 0, 0
  for line in vim.gsplit(stdout or '', '\n', { plain = true }) do
    local old, new = line:match('^@@ %-%d+,?(%d*) %+%d+,?(%d*)')
    if old then
      old = old == '' and 1 or tonumber(old)
      new = new == '' and 1 or tonumber(new)
      if old == 0 and new > 0 then
        added = added + new
      elseif old > 0 and new == 0 then
        removed = removed + old
      else
        local min = math.min(old, new)
        modified = modified + min
        added = added + new - min
        removed = removed + old - min
      end
    end
  end
  return { added = added, modified = modified, removed = removed }
end

local function updated()
  for _, fn in ipairs(on_update) do
    pcall(fn)
  end
end

---Runs the wanted git commands for a buffer in the background.
---@param buf integer
local function run_git(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local git_core, platform = require('nvconf.core.git'), require('nvconf.core.platform')
  local name = vim.api.nvim_buf_get_name(buf)
  local is_file = name ~= '' and vim.bo[buf].buftype == '' and vim.fn.filereadable(name) == 1
  local dir = is_file and vim.fs.dirname(name) or vim.fn.getcwd()
  local info = { time = vim.uv.now() }
  local prev = git[buf]
  if prev then
    info.branch, info.diff = prev.branch, prev.diff
  end
  git[buf] = info
  local function done(field, value)
    if git[buf] == info then -- not replaced by a newer run
      info[field] = value
      updated()
    end
  end
  if wanted.branch then
    platform.run_async(git_core.cmd({ 'branch', '--show-current' }, dir), {}, function(res)
      done('branch', res.ok and vim.trim(res.stdout) or nil)
    end)
  end
  if wanted.diff then
    if not is_file then
      info.diff = nil
    else
      platform.run_async(git_core.cmd({ '--no-pager', 'diff', '--no-color', '--no-ext-diff', '-U0', '--', vim.fs.basename(name) }, dir), {}, function(res)
        done('diff', res.ok and M.parse_diff(res.stdout) or nil)
      end)
    end
  end
end

---Schedules a git run for the current buffer: forced, or when it has none or an old one.
---@param force boolean
local function schedule(force)
  timer = timer or vim.uv.new_timer()
  timer:stop()
  timer:start(
    GIT_DEBOUNCE_MS,
    0,
    vim.schedule_wrap(function()
      local buf = vim.api.nvim_get_current_buf()
      local info = git[buf]
      if force or not info or vim.uv.now() - info.time > GIT_MAX_AGE_MS then
        run_git(buf)
      end
    end)
  )
end

---Turns the git pieces on: which ones the statusline shows, and what to call when a result
---arrives (a redraw). The refresh events: entering a buffer (when its result is old), writing,
---focus back, a shell command, leaving a terminal (git may have run in either), a cwd change.
---@param opts { branch?: boolean, diff?: boolean, on_update: fun() }
function M.watch(opts)
  wanted.branch = wanted.branch or opts.branch
  wanted.diff = wanted.diff or opts.diff
  table.insert(on_update, opts.on_update)
  local au = require('nvconf.core.autocmd')
  local group = au.augroup(GROUP)
  au.autocmd('BufEnter', {
    group = group,
    callback = function()
      schedule(false)
    end,
    desc = 'Statusline: git branch / diff of the entered buffer when old',
  })
  au.autocmd({ 'BufWritePost', 'FocusGained', 'ShellCmdPost', 'TermLeave', 'DirChanged' }, {
    group = group,
    callback = function()
      schedule(true)
    end,
    desc = 'Statusline: git branch / diff again (git may have changed them)',
  })
  au.autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = group,
    callback = function(ev)
      git[ev.buf], words_cache[ev.buf] = nil, nil
    end,
    desc = 'Statusline: forget a deleted buffer',
  })
  schedule(true)
end

---Escapes text for a statusline format: a % in a file or branch name is not an item.
---@param text string
---@return string
function M.escape(text)
  return (text:gsub('%%', '%%%%'))
end

return M
