-- <leader>? and :Keymaps: a two-level cheat sheet of the config's maps, commands and autocmds.
-- Pick a category (a module, such as Grep or Qf), then a line of it
-- (`m-f | Grep every file below the cwd (n,v) | lua/nvconf/grep/init.lua:<line>`), which is
-- copied to the clipboard. The lines are the keymap export's (nvconf.core.registry), read from
-- memory, so they are always current. While old modules remain (until the revamp's last group)
-- their categories come from the keybind tool's nvim.txt in my_js, when it is there (B103: its
-- absence was a Lua error).
local command = require('nvconf.core.command')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local picker = require('nvconf.picker')
local registry = require('nvconf.core.registry')

local M = {}

-- the keybind tool's list, relative to $code_root_dir: the old modules' -- bind comments
local NVIM_TXT = 'dev/js/my_js/keybinds/keybinds/public/keybinds/editors/nvim.txt'
local HEADING = '^##%s*(.+)$'
local MAX_LINE = 160
local ELLIPSIS = '...'
local CATEGORY_TITLE = 'Category'
local MSG_COPIED = 'Copied to clipboard: %s'
local CLIPBOARD = '+'

---Categories and their lines from text in nvim.txt's format: lines before the first '## ' and
---lines starting with '#' are skipped, long lines cut to MAX_LINE.
---@param lines string[]
---@return table<string, string[]>
function M.parse(lines)
  local cats, current = {}, nil
  for _, line in ipairs(lines) do
    local heading = line:match(HEADING)
    if heading then
      current = vim.trim(heading)
      cats[current] = cats[current] or {}
    elseif current and not line:match('^%s*$') and not line:match('^#') then
      local entry = vim.trim(line)
      if #entry > MAX_LINE then
        entry = entry:sub(1, MAX_LINE) .. ELLIPSIS
      end
      table.insert(cats[current], entry)
    end
  end
  return cats
end

---Every category with its lines: the registry's, then the old modules' from nvim.txt (only the
---categories the registry has not).
---@param nvim_txt? string the tool's list (default {code_root_dir}/NVIM_TXT)
---@return table<string, string[]>
function M.categories(nvim_txt)
  local cats = M.parse(registry.export_lines())
  local root = paths.roots().code_root_dir
  nvim_txt = nvim_txt or (root and paths.join(root, NVIM_TXT))
  local old = nvim_txt and paths.read_lines(nvim_txt)
  for name, lines in pairs(old and M.parse(old) or {}) do
    if not cats[name] then
      cats[name] = lines
    end
  end
  return cats
end

---@param line string
local function copy(line)
  vim.fn.setreg(CLIPBOARD, line)
  require('nvconf.core.log').info(MSG_COPIED:format(line))
end

---Picks a line of a category (lines: its lines) and copies it.
---@param name string
---@param lines string[]
local function pick_line(name, lines)
  picker.pick(lines, {
    title = name,
    command = true,
    on_choice = function(items)
      copy(items[1].text)
    end,
  })
end

---Picks a category, then a line of it; with a name, that category's lines straight away.
---@param name? string
function M.pick(name)
  local cats = M.categories()
  if name and name ~= '' then
    for cat, lines in pairs(cats) do
      if cat:lower() == name:lower() then
        return pick_line(cat, lines)
      end
    end
    require('nvconf.core.log').warn('No keymap category ' .. name)
    return
  end
  local names = vim.tbl_keys(cats)
  table.sort(names)
  picker.pick(names, {
    title = CATEGORY_TITLE,
    command = true,
    on_choice = function(items)
      local cat = items[1].text
      pick_line(cat, cats[cat])
    end,
  })
end

function M.setup()
  keymap.map('<leader>?', function()
    M.pick()
  end, { desc = 'Keymap cheat sheet: pick a category, then a line to copy' })
  command.command('Keymaps', function(args)
    M.pick(args.args)
  end, {
    nargs = '?',
    complete = function(lead)
      local names = vim.tbl_filter(function(n)
        return vim.startswith(n:lower(), lead:lower())
      end, vim.tbl_keys(M.categories()))
      table.sort(names)
      return names
    end,
    desc = 'Keymap cheat sheet: :Keymaps [category]; the chosen line is copied',
  })
end

return M
