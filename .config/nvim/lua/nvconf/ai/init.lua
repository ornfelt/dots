-- The AI keys: ten <leader> keys, each an action the AiMode setting's plugin runs (gp.nvim by
-- default, ChatGPT.nvim; gp when the chosen one is not in the plugin list), read when the key is
-- pressed, so :CycleAiMode needs no restart. From visual mode a plugin that works on a range gets
-- the selection (B58). <M--> asks a local model: model.nvim's zephyr prompt (the selection or the
-- buffer), else :LlmStream (R8). The plugins load on first use (nvconf.plugins.manager); each adapter
-- (nvconf.ai.chatgpt, .gp, .model) holds its plugin's setup and commands, so another AI plugin
-- is one more adapter and AiMode value.
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local settings = require('nvconf.settings')

local M = {}

local SETTING = 'AiMode'
local MODES = settings.AI_MODES
---@type table<string, string> AiMode value -> adapter module
local ADAPTERS = {
  [MODES.CHATGPT] = 'nvconf.ai.chatgpt',
  [MODES.GP] = 'nvconf.ai.gp',
}
local FALLBACK = MODES.GP -- when AiMode's plugin is not in the list (as before: gp, else nothing)
local LOCAL_MODEL_KEY = '<M-->'
local MSG_NO_PLUGIN = 'No AI plugin available for mode: %s'

-- the keys, in the old order; the action names are the adapters' command table keys
M.ACTIONS = {
  { '<leader>e', 'edit' },
  { '<leader>x', 'explain' },
  { '<leader>v', 'summarize' },
  -- also the start of <leader>gl / gs / gb / gt / gc and visual <leader>gu (B61, asked)
  { '<leader>g', 'rewrite', prefix = true },
  { '<leader>6', 'docstring' },
  { '<leader>7', 'tests' },
  { '<leader>8', 'optimize' },
  { '<leader>9', 'readability' },
  { '<leader>0', 'chat' },
  -- also the start of <leader>cc and <leader>ca (B61, asked)
  { '<leader>c', 'request', prefix = true },
}

---@param mode string
---@return table
local function adapter(mode)
  return (require(ADAPTERS[mode]))
end

---The AiMode value whose plugin runs the keys now, nil when none is in the plugin list.
---@return string?
function M.active_mode()
  local manager = require('nvconf.plugins.manager')
  local mode = settings.get(SETTING)
  for _, m in ipairs({ mode, FALLBACK }) do
    if ADAPTERS[m] and manager.available(adapter(m).PLUGIN) then
      return m
    end
  end
  return nil
end

---Runs an Ex command, an error reported as vim reports it (no Lua traceback).
---@param cmd string
local function run(cmd)
  local ok, err = pcall(vim.cmd, cmd)
  if not ok then
    log.error(log.vim_message(err))
  end
end

---The command a run from visual mode gets: on the selection's lines ('<,'>) for a plugin that
---works on a range, else as it is with visual mode still on.
---@param cmd string
---@param takes_range boolean
---@return string
local function on_selection(cmd, takes_range)
  if takes_range and keymap.VISUAL_MODES[vim.fn.mode()] then
    keymap.exit_visual()
    return "'<,'>" .. cmd
  end
  return cmd
end

---Runs an action with the active AI plugin, loading it first.
---@param action string
function M.run(action)
  local mode = M.active_mode()
  if not mode then
    log.warn(MSG_NO_PLUGIN:format(settings.get(SETTING)))
    return
  end
  local a = adapter(mode)
  require('nvconf.plugins.manager').load(a.PLUGIN)
  run(on_selection(a.commands[action], a.takes_range))
end

---<M-->: model.nvim's zephyr prompt (the selection from visual mode, else the buffer); :LlmStream
---when model.nvim is not in the plugin list (R8: the blocking :Llm is gone).
function M.ask_local_model()
  local manager = require('nvconf.plugins.manager')
  local model = require('nvconf.ai.model')
  if not manager.available(model.PLUGIN) then
    require('nvconf.ai.llm').llm_stream()
    return
  end
  manager.load(model.PLUGIN)
  run(on_selection('Model ' .. model.PROMPT, true))
end

---The map description of an action: each AiMode's command.
---@param action string
---@return string
local function describe(action)
  local parts = {}
  for _, mode in ipairs({ MODES.CHATGPT, MODES.GP }) do
    table.insert(parts, (':%s (%s)'):format(adapter(mode).commands[action], mode))
  end
  return 'AI by AiMode: ' .. table.concat(parts, ' / ')
end

function M.setup()
  for _, a in ipairs(M.ACTIONS) do
    keymap.map(a[1], function()
      M.run(a[2])
    end, { mode = F.mode.NX, prefix = a.prefix, desc = describe(a[2]) })
  end
  keymap.map(LOCAL_MODEL_KEY, M.ask_local_model, {
    mode = F.mode.NI + F.mode.X,
    desc = 'Ask the local model: :Model zephyr (model.nvim) on the selection or the buffer; without model.nvim :LlmStream',
  })
  require('nvconf.ai.llm').setup()
  require('nvconf.ai.models').setup()
end

return M
