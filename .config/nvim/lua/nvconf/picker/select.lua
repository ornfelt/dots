-- The vim.ui.select adapter of nvconf.picker: lists of commands while UseFilePickerForCommands is
-- off, and the fallback when the chosen picker plugin is missing. One item at a time, Enter only
-- (no extra keys).
local M = {}

-- files(): how deep and how many files a dir is listed (no plugin: vim.fs.dir)
local MAX_DEPTH = 8
local MAX_FILES = 5000

---@param items nvconf.PickItem[]
---@param opts nvconf.PickOpts
function M.pick(items, opts)
  vim.ui.select(items, {
    prompt = opts.title .. ':',
    format_item = function(it)
      return it.text
    end,
  }, function(choice)
    if choice then
      opts.on_choice({ choice }, {
        refresh = function(new_items)
          M.pick(require('nvconf.picker').items(new_items), opts)
        end,
      })
    end
  end)
end

---@param opts nvconf.FilesOpts
function M.files(opts)
  local paths = require('nvconf.core.paths')
  local files = {}
  for name, kind in vim.fs.dir(opts.cwd, {
    depth = MAX_DEPTH,
    skip = function(dir)
      return opts.hidden or not vim.fs.basename(dir):match('^%.')
    end,
  }) do
    if kind == 'file' and (opts.hidden or not name:match('^%.') and not name:match('/%.')) then
      table.insert(files, name)
      if #files >= MAX_FILES then
        break
      end
    end
  end
  M.pick(require('nvconf.picker').items(files), {
    title = opts.title or opts.cwd,
    on_choice = function(items)
      local path = paths.join(opts.cwd, items[1].text)
      if opts.on_choice then
        opts.on_choice(path)
      else
        paths.open(path)
      end
    end,
  })
end

return M
