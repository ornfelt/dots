-- The settings: one row each. nvconf.settings reads, checks, caches and changes them, and
-- generates their commands from these rows: Toggle<Key> for a boolean, Cycle<Key> for a choice,
-- Set<Key> for a string, unless `command` names another (the old names are kept).
--
-- Adding one: a row here, then settings.get('<Key>') where it is used. Its value lives in the
-- settings file (nvim_config.txt) only once it is changed; until then the default applies.

---@class nvconf.SettingDef
---@field key string the name in the settings file and the commands
---@field type 'boolean'|'choice'|'string'
---@field default boolean|string
---@field values? string[]|fun():string[] a choice's values, in cycle order
---@field aliases? table<string, string> other spellings a choice accepts (lower case)
---@field open? boolean a choice that takes any other value too: its values are only the cycle order
---@field desc string
---@field command? string the generated command's name, if not the usual one
---@field session? boolean the value read first is kept until restart (a flow chosen at startup)
---@field restart? boolean a change takes effect after a restart (the message says so)
---@field on_change? fun(value: boolean|string) runs after the value changed

local M = {}

M.PICKERS = { FZF = 'fzf', FZF_LUA = 'fzf_lua', TELESCOPE = 'telescope' }
M.GREP_BACKENDS = { VIMGREP = 'vimgrep', RIPGREP = 'ripgrep', GITGREP = 'gitgrep', GREP = 'grep' }
M.AI_MODES = { CHATGPT = 'chatgpt', GP = 'gp' }
M.PLUGIN_MANAGERS = { PACK = 'pack', LAZY = 'lazy' }
M.COMPLETION_ENGINES = { CMP = 'cmp', BLINK = 'blink', BUILTIN = 'builtin' }
M.PYTHON_SERVERS = { TY = 'ty', PYRIGHT = 'pyright' }

-- what each grep backend needs on PATH; vimgrep is vim's own search and always there
M.GREP_PROGRAMS = {
  [M.GREP_BACKENDS.RIPGREP] = 'rg',
  [M.GREP_BACKENDS.GITGREP] = 'git',
  [M.GREP_BACKENDS.GREP] = 'grep',
}

---The grep backends this PC can run, in cycle order.
---@return string[]
function M.available_grep_backends()
  local platform = require('nvconf.core.platform')
  local list = { M.GREP_BACKENDS.VIMGREP }
  for _, b in ipairs({ M.GREP_BACKENDS.RIPGREP, M.GREP_BACKENDS.GITGREP, M.GREP_BACKENDS.GREP }) do
    if platform.executable(M.GREP_PROGRAMS[b]) then
      table.insert(list, b)
    end
  end
  return list
end

---@type nvconf.SettingDef[]
M.list = {
  {
    key = 'PythonExecCommand',
    type = 'choice',
    default = 'gpt',
    values = { 'read_file', 'gpt', 'claude/claude', 'gemini/gemini', 'mistral/mistral' },
    -- any script in the dir runs, as before (N39); the cycle goes through these five
    open = true,
    desc = 'The my_py script the py exec keys run on the buffer (dev/py/my_py/scripts/<value>.py)',
  },
  {
    key = 'SqlExecLang',
    type = 'choice',
    default = 'cs',
    values = { 'cs', 'cpp', 'go', 'java', 'python', 'rust', 'typescript' },
    aliases = { golang = 'go', ['c++'] = 'cpp', py = 'python', rs = 'rust', ts = 'typescript' },
    desc = 'Which sql_exec build (dev/sql/my_sql/sql_exec/<lang>) runs SQL buffers',
  },
  {
    key = 'PrioritizeBuildScript',
    type = 'boolean',
    default = false,
    desc = "The compile keys run the project's build script before its build system",
  },
  {
    key = 'SelectedFilePicker',
    type = 'choice',
    default = M.PICKERS.TELESCOPE,
    values = { M.PICKERS.FZF, M.PICKERS.FZF_LUA, M.PICKERS.TELESCOPE },
    command = 'CycleFilePicker',
    desc = 'The picker behind file, grep, buffer and list searches',
  },
  {
    key = 'UseFilePickerForCommands',
    type = 'boolean',
    default = false,
    desc = 'Lists such as sessions and diffs open in the picker instead of vim.ui.select',
  },
  {
    key = 'UseCustomStatusline',
    type = 'boolean',
    default = true,
    restart = true,
    desc = "The config's own statusline instead of lualine",
  },
  {
    key = 'UseCustomLspForSql',
    type = 'boolean',
    default = false,
    session = true,
    restart = true,
    desc = 'SQL buffers get the custom SQL completion instead of the sqls server',
  },
  {
    key = 'AiMode',
    type = 'choice',
    default = M.AI_MODES.GP,
    values = { M.AI_MODES.CHATGPT, M.AI_MODES.GP },
    desc = 'The AI plugin the AI keys drive',
  },
  {
    key = 'LlamaUrl',
    type = 'string',
    default = '',
    desc = 'llama.cpp endpoint: an ip, host name or full url; empty or "local" for the default',
  },
  {
    key = 'OllamaUrl',
    type = 'string',
    default = '',
    desc = 'ollama endpoint: an ip, host name or full url; empty or "local" for the default',
  },
  {
    key = 'GrepBackend',
    type = 'choice',
    default = M.GREP_BACKENDS.VIMGREP,
    values = M.available_grep_backends,
    desc = 'The program the grep keys run (only the installed ones can be picked)',
  },
  {
    key = 'UseTsMdViewer',
    type = 'boolean',
    default = false,
    desc = 'The markdown viewer is the TypeScript one (else the Python one)',
  },
  {
    key = 'DebugPrint',
    type = 'boolean',
    default = false,
    desc = 'Features print what they do (paths, commands, choices)',
  },
  {
    key = 'ShowTabIndex',
    type = 'boolean',
    default = false,
    desc = 'The tabline shows each tab\'s number in front of its name ("1:name")',
    on_change = function(value)
      vim.g.tabline_show_index = value
      vim.cmd.redrawtabline()
    end,
  },
  {
    key = 'PluginManager',
    type = 'choice',
    default = M.PLUGIN_MANAGERS.PACK,
    values = { M.PLUGIN_MANAGERS.PACK, M.PLUGIN_MANAGERS.LAZY },
    session = true,
    restart = true,
    desc = "Which plugin manager installs and loads the plugins: nvim's vim.pack or lazy.nvim",
  },
  {
    key = 'CompletionEngine',
    type = 'choice',
    default = M.COMPLETION_ENGINES.CMP,
    values = { M.COMPLETION_ENGINES.CMP, M.COMPLETION_ENGINES.BLINK, M.COMPLETION_ENGINES.BUILTIN },
    session = true,
    restart = true,
    desc = "What completes while typing: nvim-cmp, blink.cmp or nvim's own completion (same keys; only the chosen one is loaded)",
  },
  {
    key = 'PythonServer',
    type = 'choice',
    default = M.PYTHON_SERVERS.TY,
    values = { M.PYTHON_SERVERS.TY, M.PYTHON_SERVERS.PYRIGHT },
    session = true,
    restart = true,
    desc = 'The Python language servers: ty (types) with ruff (lint, format), or pyright alone',
  },
  {
    key = 'KeymapExport',
    type = 'boolean',
    default = true,
    desc = 'Write every map, command and autocmd to the keybind export after startup',
  },
  {
    key = 'KeymapWarnConflicts',
    type = 'boolean',
    default = true,
    desc = 'Warn when a map takes a key another map of the config already holds',
  },
  {
    key = 'KeymapWarnBuiltin',
    type = 'boolean',
    default = false,
    desc = "Warn when a map replaces one of nvim's own keys or a plugin's map",
  },
  {
    key = 'LoadLog',
    type = 'boolean',
    default = true,
    desc = 'Record which lua files of the config ran (lua_file_usage.log)',
  },
}

return M
