-- The fzf-lua adapter of nvconf.picker.
local M = {}

local PLUGIN = 'fzf-lua'
local ENTER = 'enter'
-- fzf-lua's own git_files command, names unquoted (N17: "\303\266.txt" opened a file that
-- does not exist)
local GIT_FILES_ARGS = { 'ls-files', '--exclude-standard' }

---@return boolean
function M.available()
  return require('nvconf.plugins.manager').load(PLUGIN) and pcall(require, 'fzf-lua')
end

---@param items nvconf.PickItem[]
---@param opts nvconf.PickOpts
function M.pick(items, opts)
  local picker = require('nvconf.picker')
  local by_text = picker.by_text(items)
  local texts = vim.tbl_map(function(it)
    return it.text
  end, items)

  ---@param fn fun(list: nvconf.PickItem[], ctx: nvconf.PickContext)
  local function action(fn)
    return function(selected)
      local list = {}
      for _, text in ipairs(selected or {}) do
        table.insert(list, by_text[text])
      end
      if #list > 0 then
        fn(list, {
          refresh = function(new_items)
            M.pick(picker.items(new_items), opts)
          end,
        })
      end
    end
  end

  local acts = { [ENTER] = action(opts.on_choice) }
  for _, a in ipairs(opts.actions or {}) do
    local k = picker.fzf_key(a)
    if k then
      acts[k] = action(a[2])
    end
  end
  require('fzf-lua').fzf_exec(texts, { prompt = opts.title .. '> ', actions = acts })
end

---@param opts nvconf.FilesOpts
function M.files(opts)
  local fzf = require('fzf-lua')
  local fopts = { cwd = opts.cwd }
  if opts.on_choice then
    fopts.actions = {
      [ENTER] = function(selected, o)
        if selected and selected[1] then
          -- the entry without its icon, joined to cwd (B74: the old code cut every name at its first letter)
          opts.on_choice(require('fzf-lua.path').entry_to_file(selected[1], o).path)
        end
      end,
    }
  end
  if opts.git and require('nvconf.core.paths').git_root(opts.cwd) then
    local cmd = vim.list_extend(vim.list_slice(require('nvconf.core.constants').GIT), GIT_FILES_ARGS)
    fopts.cmd = table.concat(cmd, ' ')
    fzf.git_files(fopts)
  else
    fzf.files(fopts)
  end
end

return M
