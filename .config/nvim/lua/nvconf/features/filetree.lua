-- The file tree keys: <M-e> opens the tree at the current file's dir with the cursor on the file,
-- <M-w> at the home dir; either one in the tree goes back to the file it came from. The tree is
-- oil.nvim, or mini.files when only that is installed (an adapter each below).
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local OIL_FILETYPE = 'oil'
local MINI_FILETYPE = 'minifiles'
local MSG_NONE = 'No file tree plugin installed (oil.nvim or mini.files)'

---@class nvconf.TreeAdapter
---@field name string
---@field open fun(dir: string?, file: string?) a dir (nil: the cwd), the cursor on file's entry
---@field is_tree fun(): boolean whether the current buffer is the tree

---The line of a directory listing whose entry is named name (exact, else ignoring case).
---@param buf integer
---@param name string
---@param entry_name fun(buf: integer, lnum: integer): string?
---@return integer?
local function find_entry(buf, name, entry_name)
  local folded
  for lnum = 1, vim.api.nvim_buf_line_count(buf) do
    local n = entry_name(buf, lnum)
    if n == name then
      return lnum
    end
    if not folded and n and n:lower() == name:lower() then
      folded = lnum
    end
  end
  return folded
end

---@type table<string, fun(): nvconf.TreeAdapter?>
local ADAPTERS = {
  oil = function()
    local ok, oil = pcall(require, 'oil')
    if not ok then
      return nil
    end
    return {
      name = 'oil',
      is_tree = function()
        return vim.bo.filetype == OIL_FILETYPE
      end,
      -- oil.open() calls back once the listing is drawn (I36: two timers waited for it)
      open = function(dir, file)
        oil.open(dir, nil, function()
          if not file then
            return
          end
          local buf = vim.api.nvim_get_current_buf()
          local lnum = find_entry(buf, file, function(b, l)
            local e = oil.get_entry_on_line(b, l)
            return e and e.name or nil
          end)
          if lnum then
            vim.api.nvim_win_set_cursor(0, { lnum, 0 })
          end
        end)
      end,
    }
  end,
  mini = function()
    local ok, files = pcall(require, 'mini.files')
    if not ok then
      return nil
    end
    files.setup()
    return {
      name = 'mini.files',
      is_tree = function()
        return vim.bo.filetype == MINI_FILETYPE
      end,
      open = function(dir)
        files.open(dir)
      end,
    }
  end,
}
local ADAPTER_ORDER = { 'oil', 'mini' }

local adapter ---@type nvconf.TreeAdapter|false|nil false: none installed

---The tree adapter: the first installed of ADAPTER_ORDER, found once.
---@return nvconf.TreeAdapter?
function M.adapter()
  if adapter == nil then
    adapter = false
    for _, name in ipairs(ADAPTER_ORDER) do
      adapter = ADAPTERS[name]() or false
      if adapter then
        break
      end
    end
  end
  return adapter or nil
end

---Leaves the tree for the file it came from (the alternate buffer), or an empty buffer when there
---is none (B82: :b# failed then).
function M.close()
  local alt = vim.fn.bufnr('#')
  if alt > 0 and vim.fn.buflisted(alt) == 1 then
    vim.cmd.buffer(alt)
  else
    vim.cmd.enew()
  end
end

---The dir the tree opens for a file (its dir; the cwd for a buffer without one). On Windows a UNC
---dir under the mapped home drive is opened in its drive form (H:/...); one oil cannot show any
---other way opens the cwd (nil) (B132: every dir off H: opened the cwd).
---@param file string the buffer's full path, '' for none
---@return string?
function M.dir_for(file)
  local dir = file ~= '' and vim.fs.dirname(paths.normalize(file) --[[@as string]]) or paths.cwd()
  if platform.is_windows and paths.is_unc(dir) then
    dir = paths.to_drive(dir)
    if paths.is_unc(dir) then
      return nil
    end
  end
  return dir
end

---Runs fn(adapter) when a tree plugin is installed, else says there is none. In the tree, the
---key closes it instead.
---@param fn fun(a: nvconf.TreeAdapter)
local function with_tree(fn)
  local a = M.adapter()
  if not a then
    require('nvconf.core.log').warn(MSG_NONE)
  elseif a.is_tree() then
    M.close()
  else
    fn(a)
  end
end

---<M-e>: the tree at the current file's dir, the cursor on the file.
function M.toggle()
  with_tree(function(a)
    local file = vim.fn.expand('%:p')
    local dir = M.dir_for(file)
    require('nvconf.core.log').debug(('file tree: %s'):format(tostring(dir)))
    a.open(dir, file ~= '' and vim.fs.basename(file) or nil)
  end)
end

---<M-w>: the tree at the home dir.
function M.toggle_home()
  with_tree(function(a)
    a.open(paths.roots().home)
  end)
end

function M.setup()
  keymap.map('<M-e>', M.toggle, { desc = "File tree at the file's dir, the cursor on the file (in the tree: back)" })
  keymap.map('<M-w>', M.toggle_home, { desc = 'File tree at the home dir (in the tree: back)' })
end

return M
