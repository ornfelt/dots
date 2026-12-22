-- One picker API over telescope, fzf-lua, fzf (fzf#run) and vim.ui.select (I39). The
-- SelectedFilePicker setting chooses the adapter; a list of commands (opts.command) goes to
-- vim.ui.select while UseFilePickerForCommands is off. Nothing else in the config requires a
-- picker plugin: features build items and keys and call pick() or files().
--
--   local picker = require('nvconf.picker')
--   -- at load: the extra keys of a picker, declared for the keymap export
--   local KEYS = picker.actions('recent files', {
--     { '<C-t>', function(items) ... end, desc = 'Open the file in a new tab' },
--   })
--   -- on use:
--   picker.pick(items, { title = 'Recent git files', on_choice = open, actions = KEYS })
--   picker.files({ cwd = root, git = true })
--
-- An adapter module has pick(items, opts) and files(opts), plus available() when its plugin may
-- be missing; a missing one falls back to vim.ui.select.
local flags = require('nvconf.core.flags')

local M = {}

local SETTING = 'SelectedFilePicker'
local COMMANDS_SETTING = 'UseFilePickerForCommands'
local SELECT = 'nvconf.picker.select'
local ADAPTERS = {
  fzf = 'nvconf.picker.fzf',
  fzf_lua = 'nvconf.picker.fzf_lua',
  telescope = 'nvconf.picker.telescope',
}
-- the keys a picker action is declared with: telescope maps them in both modes of its prompt
local ACTION_MODES = flags.mode.NI
local SET_PREFIX = 'picker: '
-- frames from registry.caller() to the feature declaring the keys: declare(), actions(), it
local DECLARE_LEVEL = 3
-- an item's number in front of its text (PickOpts.numbered)
local NUMBERED = '%d: %s'

---@class nvconf.PickItem
---@field text string the line the list shows (fzf / fzf-lua hand it back: keep it unique)
---@field value? any anything the actions need
---@field path? string an absolute file path: preview, telescope's split / tab keys
---@field lnum? integer with path: a location (preview at the line)
---@field col? integer
---@field hl? table telescope only: highlights in text, { { { from, to }, 'Group' }, ... }

---@class nvconf.PickContext
---@field refresh fun(items: (string|nvconf.PickItem)[]) shows new items (an action with keep_open)

---@class nvconf.PickAction
---@field [1] string the key, vim notation ('<C-t>')
---@field [2] fun(items: nvconf.PickItem[], ctx: nvconf.PickContext)
---@field desc string
---@field keep_open? boolean telescope keeps the list open (others reopen it on ctx.refresh)
---@field mode? integer flags.mode: telescope's prompt modes (default insert and normal); fzf and
---fzf-lua take only <C-x> / <M-x> keys

---@class nvconf.PickOpts
---@field title string the prompt (fzf / fzf-lua: '<title>> ')
---@field on_choice fun(items: nvconf.PickItem[], ctx: nvconf.PickContext) Enter: the chosen items (one, or the marked ones)
---@field actions? nvconf.PickAction[] more keys, from actions()
---@field preview? boolean preview item.path (telescope; at item.lnum when set)
---@field multi? boolean several items can be marked (fzf: --multi; fzf-lua and telescope always)
---@field popup? boolean fzf: a centered popup instead of the whole window
---@field command? boolean a list of commands or choices: vim.ui.select when UseFilePickerForCommands is off
---@field numbered? boolean the items' text starts with their number ('1: s.vim'), except in vim.ui.select (it numbers them itself)

---@class nvconf.FilesOpts
---@field cwd string the dir to list
---@field git? boolean the tracked files when cwd is in a git work tree (telescope, fzf-lua)
---@field hidden? boolean telescope: hidden files too (fzf-lua's and fzf's own defaults apply)
---@field title? string
---@field on_choice? fun(path: string) Enter: gets the chosen file's absolute path instead of opening it
---@field popup? boolean fzf: a centered popup instead of the whole window

---Declares the extra keys of a picker at load time (the keymap export lists them under the
---feature, in the set 'picker: <name>'); returns the actions for pick().
---@param name string
---@param defs nvconf.PickAction[]
---@return nvconf.PickAction[]
function M.actions(name, defs)
  local keymap = require('nvconf.core.keymap')
  for _, d in ipairs(defs) do
    keymap.declare(d[1], { mode = d.mode or ACTION_MODES, set = SET_PREFIX .. name, prompt = true, desc = d.desc, _level = DECLARE_LEVEL })
  end
  return defs
end

---Items from strings or items, as the adapters take them.
---@param items (string|nvconf.PickItem)[]
---@return nvconf.PickItem[]
function M.items(items)
  local out = {}
  for _, it in ipairs(items) do
    table.insert(out, type(it) == 'string' and { text = it, value = it } or it)
  end
  return out
end

---The items' texts for fzf and fzf-lua, and the way back from the texts they return to the items
---(the first item of a repeated text).
---@param items nvconf.PickItem[]
---@return string[] texts, fun(chosen: string[]?): nvconf.PickItem[] items_of
function M.texts(items)
  local texts, by_text = {}, {}
  for i, it in ipairs(items) do
    texts[i] = it.text
    by_text[it.text] = by_text[it.text] or it
  end
  return texts, function(chosen)
    return vim.tbl_map(function(text)
      return by_text[text]
    end, chosen or {})
  end
end

---Hands the chosen items to a picker's function; nothing when there are none. ctx.refresh() opens
---the adapter's list again with new items.
---@param adapter { pick: fun(items: nvconf.PickItem[], opts: nvconf.PickOpts) }
---@param opts nvconf.PickOpts
---@param fn fun(items: nvconf.PickItem[], ctx: nvconf.PickContext)
---@param chosen nvconf.PickItem[]
function M.deliver(adapter, opts, fn, chosen)
  if #chosen > 0 then
    fn(chosen, {
      refresh = function(new_items)
        adapter.pick(M.items(new_items), opts)
      end,
    })
  end
end

---A vim key in fzf's notation (fzf's --expect, fzf-lua's actions): <C-t> -> ctrl-t, <M-x> ->
---alt-x; nil for a key fzf cannot take (<leader>x) or an action not in insert mode (fzf has no
---modes: its prompt is always typing).
---@param action nvconf.PickAction
---@return string?
function M.fzf_key(action)
  if action.mode and not flags.has(action.mode, flags.mode.I) then
    return nil
  end
  local mod, k = action[1]:match('^<([CcMmAa])%-(.)>$')
  if not mod then
    return nil
  end
  return (mod:lower() == 'c' and 'ctrl-' or 'alt-') .. k:lower()
end

local warned = {} ---@type table<string, boolean>

---The adapter for a picker of this kind.
---@param command? boolean
---@return table adapter, string name
function M.adapter(command)
  local settings = require('nvconf.settings')
  if command and not settings.get(COMMANDS_SETTING) then
    return require(SELECT), 'select'
  end
  local name = settings.get(SETTING)
  local mod = require(ADAPTERS[name] or ADAPTERS.telescope)
  if mod.available and not mod.available() then
    if not warned[name] then
      warned[name] = true
      require('nvconf.core.log').warn(('picker %s is not available: vim.ui.select instead'):format(name))
    end
    return require(SELECT), 'select'
  end
  return mod, name
end

---Shows items; Enter (or an action's key) gets the chosen ones. Nothing happens when none is
---chosen (an empty list, a prompt that matches nothing).
---@param items (string|nvconf.PickItem)[]
---@param opts nvconf.PickOpts
function M.pick(items, opts)
  local list = M.items(items)
  if #list == 0 then
    return
  end
  local adapter, name = M.adapter(opts.command)
  if opts.numbered and name ~= 'select' then
    for i, it in ipairs(list) do
      list[i] = vim.tbl_extend('force', it, { text = NUMBERED:format(i, it.text) })
    end
  end
  adapter.pick(list, opts)
end

---Lists the files under opts.cwd; the choice opens as the picker opens files (Enter: here), or
---goes to opts.on_choice.
---@param opts nvconf.FilesOpts
function M.files(opts)
  M.adapter().files(opts)
end

---Runs fn after the picker's window is gone and insert mode left (a picker's prompt is in insert
---mode: a command run straight away would draw under '-- INSERT --').
---@param fn fun()
function M.after_close(fn)
  vim.cmd.stopinsert()
  vim.schedule(fn)
end

return M
