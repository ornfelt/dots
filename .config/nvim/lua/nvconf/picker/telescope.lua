-- The telescope adapter of nvconf.picker. Its keys and the plugin's setup are in
-- nvconf.plugins.setup.telescope.
local flags = require('nvconf.core.flags')

local M = {}

local PLUGIN = 'telescope.nvim'
-- telescope's prompt modes a picker key is mapped in
local MODES = { 'i', 'n' }

---@return boolean
function M.available()
  return require('nvconf.plugins.manager').load(PLUGIN) and pcall(require, 'telescope')
end

---@param item nvconf.PickItem
---@return table
local function entry(item)
  return {
    value = item,
    display = item.hl and function(e)
      return e.value.text, e.value.hl
    end or item.text,
    ordinal = item.text,
    path = item.path,
    filename = item.path,
    lnum = item.lnum,
    col = item.col,
  }
end

---The marked entries, else the one under the cursor; empty when nothing matches.
---@param bufnr integer
---@return nvconf.PickItem[]
local function chosen(bufnr)
  local state = require('telescope.actions.state')
  local list = {}
  for _, e in ipairs(state.get_current_picker(bufnr):get_multi_selection()) do
    if type(e) == 'table' then
      table.insert(list, e.value)
    end
  end
  if #list == 0 then
    local e = state.get_selected_entry()
    if e then
      list = { e.value }
    end
  end
  return list
end

---@param items nvconf.PickItem[]
---@param opts nvconf.PickOpts
function M.pick(items, opts)
  local pickers = require('telescope.pickers')
  local finders = require('telescope.finders')
  local conf = require('telescope.config').values
  local actions = require('telescope.actions')
  local state = require('telescope.actions.state')
  local picker = require('nvconf.picker')

  local function finder(list)
    return finders.new_table({ results = list, entry_maker = entry })
  end

  local previewer
  if opts.preview then
    previewer = (items[1].lnum and conf.qflist_previewer or conf.file_previewer)({})
  end

  ---@param bufnr integer
  ---@param fn fun(list: nvconf.PickItem[], ctx: nvconf.PickContext)
  ---@param keep_open? boolean
  local function run(bufnr, fn, keep_open)
    local list = chosen(bufnr)
    if keep_open then
      local current = state.get_current_picker(bufnr)
      if #list > 0 then
        fn(list, {
          refresh = function(new_items)
            local row = current:get_selection_row()
            current:refresh(finder(picker.items(new_items)), { reset_prompt = false })
            vim.schedule(function()
              current:set_selection(row)
            end)
          end,
        })
      end
      return
    end
    actions.close(bufnr)
    if #list > 0 then
      picker.after_close(function()
        fn(list, {
          refresh = function(new_items)
            M.pick(picker.items(new_items), opts)
          end,
        })
      end)
    end
  end

  pickers
    .new({}, {
      prompt_title = opts.title,
      finder = finder(items),
      sorter = conf.generic_sorter({}),
      previewer = previewer,
      attach_mappings = function(bufnr, map)
        local function choose()
          run(bufnr, opts.on_choice)
        end
        actions.select_default:replace(choose)
        if not items[1].path then
          -- telescope's split and tab keys open a file: a list without files chooses instead
          actions.select_horizontal:replace(choose)
          actions.select_vertical:replace(choose)
          actions.select_tab:replace(choose)
        end
        for _, a in ipairs(opts.actions or {}) do
          for _, mode in ipairs(a.mode and flags.to_modes(a.mode) or MODES) do
            map(mode, a[1], function()
              run(bufnr, a[2], a.keep_open)
            end)
          end
        end
        return true
      end,
    })
    :find()
end

---@param opts nvconf.FilesOpts
function M.files(opts)
  local builtin = require('telescope.builtin')
  local args = { cwd = opts.cwd, previewer = true, prompt_title = opts.title }
  if opts.on_choice then
    args.attach_mappings = function(bufnr)
      local actions = require('telescope.actions')
      actions.select_default:replace(function()
        local e = require('telescope.actions.state').get_selected_entry()
        actions.close(bufnr)
        if e then
          local path = e.path or require('nvconf.core.paths').join(opts.cwd, e.value)
          require('nvconf.picker').after_close(function()
            opts.on_choice(path)
          end)
        end
      end)
      return true
    end
  end
  if opts.git and require('nvconf.core.paths').git_root(opts.cwd) then
    builtin.git_files(args)
  else
    args.hidden = opts.hidden or false
    builtin.find_files(args)
  end
end

return M
