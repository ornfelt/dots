-- :FileInfo [path]: a file's size (TB, GB, MB, KB, bytes), on Linux its type, permissions and
-- owner ids, and its modification time, as a notification. The path defaults to the current
-- buffer's file; file completion expands %, ~ and $VAR, and {name} placeholders, a PowerShell
-- provider prefix and backslashes are understood too (core.paths).
--
--   :FileInfo                         the file in the buffer
--   :FileInfo {my_notes_path}/wow.txt
local bit = require('bit')
local command = require('nvconf.core.command').command
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local KB = 1024
local SIZE_UNITS = { { 'TB', KB ^ 4 }, { 'GB', KB ^ 3 }, { 'MB', KB ^ 2 }, { 'KB', KB } }
-- rwx for user, group and others: the low 9 bits of the mode
local PERM_MASK = 0x1FF
local PERM_BITS = { 0x100, 0x80, 0x40, 0x20, 0x10, 0x8, 0x4, 0x2, 0x1 }
local PERM_LETTERS = { 'r', 'w', 'x', 'r', 'w', 'x', 'r', 'w', 'x' }
local TYPE_CHARS = { directory = 'd', link = 'l' } -- else '-'
local TIME_FORMAT = '%Y-%m-%d %H:%M:%S'
local MSG_NO_STAT = 'FileInfo: cannot stat file:'
local MSG_NO_NAME = 'FileInfo: current buffer has no file name.'

---The permissions as rwxr-xr-x and as octal (755).
---@param mode integer
---@return string, string
function M.perms(mode)
  local p = bit.band(mode, PERM_MASK)
  local out = {}
  for i, b in ipairs(PERM_BITS) do
    out[i] = bit.band(p, b) ~= 0 and PERM_LETTERS[i] or '-'
  end
  return table.concat(out), ('%03o'):format(p)
end

---The report's lines for a path, or nil when it cannot be stat'ed. A link shows as type l (N35:
---fs_stat follows links, so it never did); the size and the rest are its target's.
---@param path string
---@return string[]?
function M.lines(path)
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return nil
  end
  local lines = { ('File: %s'):format(path) }
  for _, unit in ipairs(SIZE_UNITS) do
    table.insert(lines, ('%-6s %.2f'):format(unit[1] .. ':', stat.size / unit[2]))
  end
  table.insert(lines, ('Bytes: %d'):format(stat.size))
  if platform.is_linux then
    local lstat = vim.uv.fs_lstat(path) or stat
    local perms, octal = M.perms(stat.mode)
    vim.list_extend(lines, {
      '',
      ('Type: %s'):format(TYPE_CHARS[lstat.type] or '-'),
      ('Perms: %s (%s)'):format(perms, octal),
      ('UID/GID: %s/%s'):format(stat.uid, stat.gid),
    })
  end
  table.insert(lines, ('Modified: %s'):format(os.date(TIME_FORMAT, stat.mtime.sec)))
  return lines
end

---:FileInfo [path]
---@param opts { args: string }
function M.command(opts)
  local path = opts.args ~= '' and paths.resolve(opts.args) or vim.api.nvim_buf_get_name(0)
  if path == nil or path == '' then
    log.info(MSG_NO_NAME)
    return
  end
  local lines = M.lines(path)
  log.info(table.concat(lines or { MSG_NO_STAT, path }, '\n'))
end

function M.setup()
  command('FileInfo', M.command, { nargs = '?', complete = 'file', desc = "A file's size, type, permissions and date (default: this buffer's)" })
end

return M
