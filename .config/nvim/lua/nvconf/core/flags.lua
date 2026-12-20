-- Bit flags, like a C# [Flags] enum: modes for maps, OS gates for maps, commands and servers,
-- terminal gates for maps.
-- Combine with bit.bor (or +, as no flag repeats), test with has().
--
--   local F = require('nvconf.core.flags')
--   map('<leader>y', yank, { mode = F.mode.NV, desc = '...' })    -- normal + visual
--   F.has(F.mode.NV, F.mode.X)                                     -- true
--   F.to_modes(F.mode.NV)                                          -- { 'n', 'v' }
local bit = require('bit')

local M = {}

local MODE_N, MODE_X, MODE_S, MODE_O = 0x01, 0x02, 0x04, 0x08
local MODE_I, MODE_C, MODE_T, MODE_L = 0x10, 0x20, 0x40, 0x80

---Single modes and the combinations the config uses. V is vim's 'v' (visual and select), X visual
---only: a map meant for a selection should be X, select mode gains nothing from it.
---@enum nvconf.Mode
M.mode = {
  N = MODE_N, -- normal
  X = MODE_X, -- visual
  S = MODE_S, -- select
  O = MODE_O, -- operator-pending
  I = MODE_I, -- insert
  C = MODE_C, -- command line
  T = MODE_T, -- terminal
  L = MODE_L, -- language arguments (:lmap)
  V = MODE_X + MODE_S, -- vim's 'v'
  NV = MODE_N + MODE_X + MODE_S, -- { 'n', 'v' }
  NX = MODE_N + MODE_X,
  XO = MODE_X + MODE_O, -- text objects
  NXO = MODE_N + MODE_X + MODE_O,
  NVO = MODE_N + MODE_X + MODE_S + MODE_O, -- vim's '' (:map)
  NI = MODE_N + MODE_I,
  NVI = MODE_N + MODE_X + MODE_S + MODE_I,
  IC = MODE_I + MODE_C, -- vim's '!'
  NT = MODE_N + MODE_T,
  ALL = MODE_N + MODE_X + MODE_S + MODE_O + MODE_I + MODE_C + MODE_T,
}

---@enum nvconf.Os
M.os = {
  LINUX = 0x01,
  WINDOWS = 0x02,
  MAC = 0x04,
  UNIX = 0x01 + 0x04,
  ANY = 0x01 + 0x02 + 0x04,
}

-- The terminal nvim runs in, from $TERM_PROGRAM: wezterm keeps Alt+hjkl for its own panes, so the
-- window keys differ there (nvconf.keymaps.windows).
---@enum nvconf.Term
M.term = {
  WEZTERM = 0x01,
  TMUX = 0x02,
  OTHER = 0x04, -- any other terminal, or none known
  MUX = 0x01 + 0x02, -- a multiplexer with its own pane keys
  NOT_WEZTERM = 0x02 + 0x04,
  ANY = 0x01 + 0x02 + 0x04,
}

-- $TERM_PROGRAM values (lower case) and their flag
local TERM_PROGRAMS = { wezterm = M.term.WEZTERM, tmux = M.term.TMUX }

-- single mode bits in the order maps list them, with vim's letter
local MODE_LETTERS = {
  { MODE_N, 'n' },
  { MODE_X, 'x' },
  { MODE_S, 's' },
  { MODE_O, 'o' },
  { MODE_I, 'i' },
  { MODE_C, 'c' },
  { MODE_T, 't' },
  { MODE_L, 'l' },
}

-- vim's shorthands for bit sets: the keymap API sets them as one map, as the old config did
local MODE_SHORTHANDS = {
  { MODE_N + MODE_X + MODE_S + MODE_O, '' },
  { MODE_X + MODE_S, 'v' },
  { MODE_I + MODE_C, '!' },
}

---Whether mask holds every bit of flag.
---@param mask integer
---@param flag integer
---@return boolean
function M.has(mask, flag)
  return bit.band(mask, flag) == flag
end

---Whether the two masks share a bit.
---@param a integer
---@param b integer
---@return boolean
function M.overlaps(a, b)
  return bit.band(a, b) ~= 0
end

---The mode list vim.keymap.set takes, shorthands first ('v' for visual + select).
---@param mask integer
---@return string[]
function M.to_modes(mask)
  local modes, rest = {}, mask
  for _, sh in ipairs(MODE_SHORTHANDS) do
    if M.has(rest, sh[1]) then
      table.insert(modes, sh[2])
      rest = bit.band(rest, bit.bnot(sh[1]))
    end
  end
  for _, ml in ipairs(MODE_LETTERS) do
    if M.has(rest, ml[1]) then
      table.insert(modes, ml[2])
    end
  end
  return modes
end

---The mask of a mode string or list as vim.keymap.set takes it ('n', { 'n', 'v' }, '', '!').
---@param modes string|string[]
---@return integer
function M.from_modes(modes)
  if type(modes) == 'string' then
    modes = { modes }
  end
  local mask = 0
  for _, m in ipairs(modes) do
    local found = false
    for _, sh in ipairs(MODE_SHORTHANDS) do
      if m == sh[2] then
        mask, found = bit.bor(mask, sh[1]), true
      end
    end
    for _, ml in ipairs(MODE_LETTERS) do
      if m == ml[2] then
        mask, found = bit.bor(mask, ml[1]), true
      end
    end
    assert(found, 'unknown mode: ' .. vim.inspect(m))
  end
  return mask
end

---Short readable mode names for lists and the export, sorted: 'n,v', 'i,n,x', 'n,o,v' (:map).
---@param mask integer
---@return string
function M.mode_names(mask)
  local names = {}
  for _, m in ipairs(M.to_modes(mask)) do
    if m == '' then
      vim.list_extend(names, { 'n', 'o', 'v' })
    elseif m == '!' then
      vim.list_extend(names, { 'c', 'i' })
    else
      table.insert(names, m)
    end
  end
  table.sort(names)
  return table.concat(names, ',')
end

---The flag of the running OS.
---@return integer
function M.current_os()
  local platform = require('nvconf.core.platform')
  return platform.is_windows and M.os.WINDOWS or platform.is_mac and M.os.MAC or M.os.LINUX
end

---Whether an OS gate allows the running OS (nil allows every OS).
---@param gate integer?
---@return boolean
function M.os_allows(gate)
  return gate == nil or M.overlaps(gate, M.current_os())
end

---The flag of the terminal nvim runs in.
---@return integer
function M.current_term()
  return TERM_PROGRAMS[require('nvconf.core.platform').term_program] or M.term.OTHER
end

---Whether a terminal gate allows the running terminal (nil allows every one).
---@param gate integer?
---@return boolean
function M.term_allows(gate)
  return gate == nil or M.overlaps(gate, M.current_term())
end

---Short names of a terminal gate for lists and the export: 'tmux,wezterm'.
---@param gate integer
---@return string
function M.term_names(gate)
  local names = {}
  for name, flag in pairs(TERM_PROGRAMS) do
    if M.has(gate, flag) then
      table.insert(names, name)
    end
  end
  if M.has(gate, M.term.OTHER) then
    table.insert(names, 'other terminals')
  end
  table.sort(names)
  return table.concat(names, ',')
end

---Short names of an OS gate: 'windows', 'linux,mac'.
---@param gate integer
---@return string
function M.os_names(gate)
  local names = {}
  for _, pair in ipairs({ { M.os.LINUX, 'linux' }, { M.os.MAC, 'mac' }, { M.os.WINDOWS, 'windows' } }) do
    if M.has(gate, pair[1]) then
      table.insert(names, pair[2])
    end
  end
  return table.concat(names, ',')
end

return M
