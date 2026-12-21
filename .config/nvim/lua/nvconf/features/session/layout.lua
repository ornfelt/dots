-- What <leader>m writes besides the :mksession file: the session's name, chosen from the files the
-- tabs show, and the layout file's lines. The layout file is read by nvcs (the user's C# editor),
-- so its format stays as it is:
--
--   3                                   tabs written
--   2                                   windows of tab 1, then their full paths
--   /home/me/dev/x/gfx/a.c
--   /home/me/dev/x/gfx/b.c
--   1                                   tab 2 ...
--   /home/me/dev/x/gfx/c.c
--   ...
--   TAB:1                               the active tab among those written
--   CUR:1:2:40:7                        tab, window, line, column (characters) when not 1:1
--   LAYOUT:1:2:row(60x22,59x22)         tab, active window, the split shape (winlayout(),
--                                       width x height per window, '-' without 'winsize')
--
-- Only windows that show a file are written or counted (not help, terminal, quickfix or
-- unnamed buffers, nor floating windows); a tab without one is left out.
local paths = require('nvconf.core.paths')

local M = {}

local TAB_LINE = 'TAB:%d'
local CURSOR_LINE = 'CUR:%d:%d:%d:%d'
local SHAPE_LINE = 'LAYOUT:%d:%d:%s'
local NO_SIZE = '-'
local SIZE = '%dx%d'
-- a name from hard_coded_paths.txt wins when this many windows show a file under it
local PATTERN_MIN_WINDOWS = 2
-- the parts of a hard_coded_paths.txt line the session is named after (code/ml/llama.cpp ->
-- code_ml_llama.cpp)
local PATTERN_NAME_PARTS = 3
-- tabs with notes in them that make the session the default one
local NOTES_MIN_TABS = 2
local NAME_SEP = '_'

---@param win integer
---@return boolean
local function is_float(win)
  return vim.api.nvim_win_get_config(win).relative ~= ''
end

---The full path of the file a window shows, or nil (no name, a special buffer).
---@param win integer
---@return string?
local function window_file(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' or vim.bo[buf].buftype ~= '' then
    return nil
  end
  return paths.normalize(vim.fn.fnamemodify(name, ':p'))
end

---The files shown in each tab's windows, read without visiting a tab or window (B100: visiting
---them fired every Enter / Leave autocmd and moved the previous tab and window); floating windows
---left out.
---@param tabs integer[] tab handles
---@return string[][]
function M.files_by_tab(tabs)
  local out = {}
  for _, tab in ipairs(tabs) do
    local files = {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      local file = not is_float(win) and window_file(win)
      if file then
        table.insert(files, file)
      end
    end
    table.insert(out, files)
  end
  return out
end

---The last n slash-separated parts of a path joined with underscores (code/ml/llama.cpp, 3 ->
---code_ml_llama.cpp).
---@param path string
---@param n integer
---@return string
local function last_parts(path, n)
  local parts = vim.split(path, '/', { trimempty = true })
  return table.concat(parts, NAME_SEP, math.max(1, #parts - n + 1))
end

---@class nvconf.SessionNameOpts
---@field notes? string the notes root: files under it in two tabs make the default session
---@field patterns? string[] hard_coded_paths.txt's lines (plain substrings of a path)

---The session's name part ('' for the default session s.vim, 'x_gfx' for s_x_gfx.vim), or nil
---when nothing names it (the caller numbers it). In order: files under the notes root in two or
---more tabs -> ''; a pattern that two or more windows' files contain (the most, the first listed on
---a tie) -> its last three parts; the two dirs above the files, the one most windows show (the
---first seen on a tie).
---@param files_by_tab string[][]
---@param opts nvconf.SessionNameOpts
---@return string?
function M.session_name(files_by_tab, opts)
  local notes_tabs = 0
  local pattern_counts = {} ---@type table<string, integer>
  local dir_counts, dir_order = {}, {} ---@type table<string, integer>, string[]
  for _, files in ipairs(files_by_tab) do
    local has_notes = false
    for _, file in ipairs(files) do
      has_notes = has_notes or (opts.notes ~= nil and vim.startswith(file, opts.notes .. '/'))
      for _, pattern in ipairs(opts.patterns or {}) do
        if file:find(pattern, 1, true) then
          pattern_counts[pattern] = (pattern_counts[pattern] or 0) + 1
        end
      end
      local dirs = file:match('.*/([^/]+/[^/]+)/[^/]+$')
      if dirs then
        dirs = dirs:gsub('/', NAME_SEP)
        if not dir_counts[dirs] then
          dir_counts[dirs] = 0
          table.insert(dir_order, dirs)
        end
        dir_counts[dirs] = dir_counts[dirs] + 1
      end
    end
    notes_tabs = notes_tabs + (has_notes and 1 or 0)
  end
  if notes_tabs >= NOTES_MIN_TABS then
    return ''
  end
  local best, best_count = nil, PATTERN_MIN_WINDOWS - 1
  for _, pattern in ipairs(opts.patterns or {}) do
    if (pattern_counts[pattern] or 0) > best_count then
      best, best_count = pattern, pattern_counts[pattern]
    end
  end
  if best then
    return last_parts(best, PATTERN_NAME_PARTS)
  end
  best_count = 0
  for _, dirs in ipairs(dir_order) do
    if dir_counts[dirs] > best_count then
      best, best_count = dirs, dir_counts[dirs]
    end
  end
  return best
end

---@class nvconf.LayoutTab
---@field wins { path: string, line: integer, col: integer }[]
---@field active integer the active window among wins
---@field shape string

---One tab's windows that show a file, in window order, with their cursors, and the split shape:
---winlayout() with each window as its width x height ('-' without sizes), the windows left out
---taken out of the shape too, so it always holds the windows listed.
---@param tab integer tab handle
---@param with_sizes boolean
---@return nvconf.LayoutTab
local function collect_tab(tab, with_sizes)
  local out = { wins = {}, active = 1, shape = NO_SIZE } ---@type nvconf.LayoutTab
  local current = vim.api.nvim_tabpage_get_win(tab)

  -- a split left with one window is that window; a split inside one of the same kind is part of
  -- it (winlayout() never nests a row in a row)
  local function join(kind, kids)
    local flat = {}
    for _, kid in ipairs(kids) do
      if kid.kind == kind then
        vim.list_extend(flat, kid.kids)
      else
        table.insert(flat, kid)
      end
    end
    if #flat <= 1 then
      return flat[1]
    end
    return { kind = kind, kids = flat }
  end

  local function walk(node)
    if node[1] == 'leaf' then
      local win = node[2]
      local path = window_file(win)
      if not path then
        return nil
      end
      local pos = vim.api.nvim_win_get_cursor(win)
      local text = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), pos[1] - 1, pos[1], false)[1] or ''
      -- the column in characters, not bytes
      table.insert(out.wins, { path = path, line = pos[1], col = vim.fn.strchars(text:sub(1, pos[2])) + 1 })
      if win == current then
        out.active = #out.wins
      end
      return { text = with_sizes and SIZE:format(vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)) or NO_SIZE }
    end
    local kids = {}
    for _, child in ipairs(node[2]) do
      local kid = walk(child)
      if kid then
        table.insert(kids, kid)
      end
    end
    return join(node[1], kids)
  end

  local function spell(shape)
    if not shape.kind then
      return shape.text
    end
    return shape.kind .. '(' .. table.concat(vim.tbl_map(spell, shape.kids), ',') .. ')'
  end

  local shape = walk(vim.fn.winlayout(vim.api.nvim_tabpage_get_number(tab)))
  out.shape = shape and spell(shape) or NO_SIZE
  return out
end

---The layout file's lines for these tabs: every tab, or only the current one when
---'sessionoptions' lacks "tabpages"; the sizes when it has "winsize" (as :mksession does).
---@param tabs integer[] tab handles, in order
---@return string[]
function M.lines(tabs)
  local ssop = vim.opt.sessionoptions:get()
  local all_tabs = vim.tbl_contains(ssop, 'tabpages')
  local with_sizes = vim.tbl_contains(ssop, 'winsize')
  local current = vim.api.nvim_get_current_tabpage()
  local current_nr = vim.api.nvim_tabpage_get_number(current)
  local kept, active = {}, 1
  for i, tab in ipairs(tabs) do
    if all_tabs or tab == current then
      local t = collect_tab(tab, with_sizes)
      if #t.wins > 0 then
        table.insert(kept, t)
        if i <= current_nr then
          active = #kept
        end
      end
    end
  end

  local lines = { tostring(#kept) }
  for _, t in ipairs(kept) do
    table.insert(lines, tostring(#t.wins))
    for _, w in ipairs(t.wins) do
      table.insert(lines, w.path)
    end
  end
  table.insert(lines, TAB_LINE:format(active))
  -- an old loader stops at TAB:; the rest is for nvcs
  for ti, t in ipairs(kept) do
    for wi, w in ipairs(t.wins) do
      if w.line > 1 or w.col > 1 then
        table.insert(lines, CURSOR_LINE:format(ti, wi, w.line, w.col))
      end
    end
  end
  for ti, t in ipairs(kept) do
    table.insert(lines, SHAPE_LINE:format(ti, t.active, t.shape))
  end
  return lines
end

return M
