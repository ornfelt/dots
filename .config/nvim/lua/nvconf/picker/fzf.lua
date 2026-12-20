-- The fzf adapter of nvconf.picker: the fzf plugin's own fzf#run (junegunn/fzf), with the fzf
-- program on PATH. Lists fill the window ('--reverse': the prompt on top) or a popup.
local M = {}

local PLUGIN = 'fzf'
local FZF_PROGRAM = 'fzf'
local POPUP = { width = 0.6, height = 0.6, border = 'rounded' }
-- :FZF's own options for a file list (the fzf plugin's s:cmd): several files, path scoring
local MULTI = '--multi'
local PATH_SCHEME = { '--scheme', 'path' }
-- the prompt on top (a list filling the window)
local REVERSE = '--reverse'
-- how much narrower than the screen a dir must be to be the prompt (:FZF's rule)
local PROMPT_MARGIN = 20
local DEFAULT_PROMPT = '> '
-- fzf#wrap's dict holds Vimscript funcrefs that come back to Lua as userdata and fail when passed
-- on (E718): the dict is handed over in this variable and wrapped and run on the Vimscript side
local WRAP_VAR = 'nvconf_fzf_files'
local WRAP_RUN = 'call fzf#run(fzf#wrap("FZF", g:%s, 0))'

---@return boolean
function M.available()
  return require('nvconf.plugins.manager').load(PLUGIN) and vim.fn.exists('*fzf#run') == 1 and vim.fn.executable(FZF_PROGRAM) == 1
end

---@param items nvconf.PickItem[]
---@param opts nvconf.PickOpts
function M.pick(items, opts)
  local picker = require('nvconf.picker')
  local by_text = picker.by_text(items)
  local texts = vim.tbl_map(function(it)
    return it.text
  end, items)

  local by_key, keys = {}, {}
  for _, a in ipairs(opts.actions or {}) do
    local k = picker.fzf_key(a)
    if k then
      by_key[k] = a[2]
      table.insert(keys, k)
    end
  end

  local options = { '--prompt', opts.title .. '> ' }
  if opts.multi then
    table.insert(options, MULTI)
  end
  if not opts.popup then
    table.insert(options, REVERSE)
  end
  if #keys > 0 then
    vim.list_extend(options, { '--expect', table.concat(keys, ',') })
  end

  vim.fn['fzf#run']({
    source = texts,
    options = options,
    window = opts.popup and POPUP or nil,
    sinklist = function(lines)
      lines = lines or {}
      local fn = opts.on_choice
      if #keys > 0 then
        -- with --expect the first line is the key that ended fzf ('' for Enter)
        fn = by_key[table.remove(lines, 1) or ''] or opts.on_choice
      end
      local list = {}
      for _, text in ipairs(lines) do
        table.insert(list, by_text[text])
      end
      if #list > 0 then
        fn(list, {
          refresh = function(new_items)
            M.pick(picker.items(new_items), opts)
          end,
        })
      end
    end,
  })
end

---As :FZF <dir>, without its parsing of the dir (a # or % in it stays as it is).
---@param opts nvconf.FilesOpts
function M.files(opts)
  local dir = vim.fn.fnamemodify(opts.cwd, ':~'):gsub('/*$', '/')
  local prompt = vim.fn.strwidth(dir) < vim.o.columns - PROMPT_MARGIN and dir or DEFAULT_PROMPT
  local options = vim.list_extend(vim.list_slice(PATH_SCHEME), { '--prompt', prompt })
  if opts.on_choice then
    -- fzf#run with a Lua sink works (only fzf#wrap's dict does not, see WRAP_VAR); one file
    local on_choice = opts.on_choice
    vim.fn['fzf#run']({
      dir = opts.cwd,
      options = vim.list_extend(options, opts.popup and {} or { REVERSE }),
      window = opts.popup and POPUP or nil,
      sinklist = function(lines)
        if lines and lines[1] then
          on_choice(require('nvconf.core.paths').join(opts.cwd, lines[1]))
        end
      end,
    })
    return
  end
  vim.g[WRAP_VAR] = { dir = opts.cwd, options = vim.list_extend({ MULTI }, options) }
  vim.cmd(WRAP_RUN:format(WRAP_VAR))
  vim.g[WRAP_VAR] = nil
end

return M
