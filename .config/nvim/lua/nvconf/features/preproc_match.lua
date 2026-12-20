-- Highlights the whole #if / #ifdef / #elif / #else / #endif group the cursor is on, the way
-- matchparen does for brackets, in C-like filetypes; <leader># toggles it. The highlight is a
-- window-local match in the current window only, so leaving the window or showing the buffer in
-- another one leaves nothing lit (B126). Jumping between the directives is matchit's `%`; jump()
-- is there for a map of your own:
--   require('nvconf.core.keymap').map(']#', function() require('nvconf.features.preproc_match').jump(1) end, { desc = '...' })
local au = require('nvconf.core.autocmd')
local keymap = require('nvconf.core.keymap')

local M = {}

local GROUP = 'nvconf.preproc_match'
local HL_GROUP = 'PreprocParen' -- linked to MatchParen unless a colorscheme sets it
local HL_LINK = 'MatchParen'
local PRIORITY = 10 -- matchparen's

M.config = {
  filetypes = { 'c', 'cpp', 'cs', 'objc', 'objcpp', 'cuda', 'glsl' },
  hl_group = HL_GROUP,
  whole_line = false, -- true: the whole directive line, not only `#if`
  toggle_key = '<leader>#',
}

M.enabled = true

local OPEN = { ['if'] = true, ifdef = true, ifndef = true }
local MID = { elif = true, elifdef = true, elifndef = true, ['else'] = true }
local CLOSE = { endif = true }

---@class nvconf.Directive
---@field kw string
---@field scol integer 0-based column of the '#'
---@field ecol integer 0-based, end exclusive
---@field lnum integer

---"  # ifdef FOO" -> { kw = "ifdef", scol = 2, ecol = 9 }
---@param line string
---@return nvconf.Directive?
local function parse(line)
  local _, last, hash, kw = line:find('^%s*()#%s*(%a+)')
  if not kw then
    return nil
  end
  return { kw = kw:lower(), scol = hash - 1, ecol = last }
end

---@type table<integer, { tick: integer, groups: nvconf.Directive[][], lookup: table<integer, nvconf.Directive[]> }>
local cache = {} -- per buffer, rescanned after an edit
---@type table<integer, integer> window -> its match id
local matches = {}
local filetypes = {} ---@type table<string, true>

---@param buf integer
local function scan(buf)
  local stack, groups, lookup = {}, {}, {}
  for lnum, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local d = parse(line)
    if d then
      d.lnum = lnum
      if OPEN[d.kw] then
        table.insert(stack, { d })
      elseif MID[d.kw] then
        local top = stack[#stack]
        if top then
          table.insert(top, d)
        end
      elseif CLOSE[d.kw] then
        local top = table.remove(stack)
        if top then
          table.insert(top, d)
          table.insert(groups, top)
        end
      end
    end
  end
  -- unterminated groups too, so a half-written block still highlights
  for i = #stack, 1, -1 do
    table.insert(groups, stack[i])
  end
  for _, g in ipairs(groups) do
    for _, d in ipairs(g) do
      lookup[d.lnum] = g
    end
  end
  return { groups = groups, lookup = lookup }
end

---@param buf integer
local function data(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local c = cache[buf]
  if not c or c.tick ~= tick then
    c = scan(buf)
    c.tick = tick
    cache[buf] = c
  end
  return c
end

---@param win integer
local function clear(win)
  local id = matches[win]
  matches[win] = nil
  if id and vim.api.nvim_win_is_valid(win) then
    pcall(vim.fn.matchdelete, id, win)
  end
end

---Highlights the group of the directive under the cursor in the current window.
function M.refresh()
  local win = vim.api.nvim_get_current_win()
  clear(win)
  local buf = vim.api.nvim_get_current_buf()
  if not (M.enabled and filetypes[vim.bo[buf].filetype]) then
    return
  end
  -- cheap bail-out: nothing to do unless the cursor line is a directive
  if not parse(vim.api.nvim_get_current_line()) then
    return
  end
  local group = data(buf).lookup[vim.api.nvim_win_get_cursor(win)[1]]
  if not group or #group < 2 then
    return
  end
  local pos = {}
  for _, d in ipairs(group) do
    table.insert(pos, M.config.whole_line and { d.lnum } or { d.lnum, d.scol + 1, d.ecol - d.scol })
  end
  matches[win] = vim.fn.matchaddpos(M.config.hl_group, pos, PRIORITY, -1, { window = win })
end

---Turns the highlighting on or off (every window).
function M.toggle()
  M.enabled = not M.enabled
  if M.enabled then
    M.refresh()
  else
    for win in pairs(matches) do
      clear(win)
    end
  end
  require('nvconf.core.log').info('preproc match: ' .. (M.enabled and 'on' or 'off'))
end

---Jumps to the next (dir 1) or previous (-1) directive of the group, cycling; from inside a block
---to the directives of the innermost group around it.
---@param dir integer
function M.jump(dir)
  local buf = vim.api.nvim_get_current_buf()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local d = data(buf)
  local group, target = d.lookup[lnum], nil
  if group then
    local idx = 1
    for i, g in ipairs(group) do
      if g.lnum == lnum then
        idx = i
        break
      end
    end
    target = group[((idx - 1 + dir) % #group) + 1]
  else
    local best
    for _, g in ipairs(d.groups) do
      if g[1].lnum < lnum and g[#g].lnum > lnum and (not best or g[1].lnum > best[1].lnum) then
        best = g
      end
    end
    if not best then
      return
    end
    local from, to, step = 1, #best, 1
    if dir < 0 then
      from, to, step = #best, 1, -1
    end
    for i = from, to, step do
      if (dir > 0 and best[i].lnum > lnum) or (dir < 0 and best[i].lnum < lnum) then
        target = best[i]
        break
      end
    end
    target = target or best[from]
  end
  if target then
    vim.cmd("normal! m'") -- keeps the jumplist usable
    vim.api.nvim_win_set_cursor(0, { target.lnum, target.scol })
  end
end

---@param opts? { filetypes?: string[], hl_group?: string, whole_line?: boolean, toggle_key?: string }
function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})
  filetypes = {}
  for _, ft in ipairs(M.config.filetypes) do
    filetypes[ft] = true
  end
  local function set_hl()
    vim.api.nvim_set_hl(0, HL_GROUP, { link = HL_LINK, default = true })
  end
  set_hl()

  local group = au.augroup(GROUP)
  au.autocmd('ColorScheme', { group = group, callback = set_hl, desc = 'Preproc match: link its highlight again' })
  au.autocmd({ 'CursorMoved', 'CursorMovedI', 'BufWinEnter', 'WinEnter' }, {
    group = group,
    callback = M.refresh,
    desc = 'Preproc match: highlight the #if group under the cursor',
  })
  au.autocmd('WinLeave', {
    group = group,
    callback = function()
      clear(vim.api.nvim_get_current_win())
    end,
    desc = 'Preproc match: clear the window being left',
  })
  au.autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = group,
    callback = function(ev)
      cache[ev.buf] = nil
    end,
    desc = 'Preproc match: forget the buffer',
  })
  au.autocmd('WinClosed', {
    group = group,
    callback = function(ev)
      matches[tonumber(ev.match)] = nil
    end,
    desc = 'Preproc match: forget the window',
  })

  keymap.map(M.config.toggle_key, M.toggle, { desc = 'Toggle preprocessor directive match highlight' })
end

return M
