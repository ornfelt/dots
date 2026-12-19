-- The old shared module, kept as a thin layer over nvconf for the old modules that still call it;
-- it goes when the last of them is revamped (the ledger's Gaps). New code uses nvconf.core.* and
-- nvconf.settings directly.
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

-- frames from registry.caller() to the old module's call: keymap.map, then M.map, then it
local LEGACY_MAP_LEVEL = 3
-- what the old ps_profile_path was on a PC without the variable (tostring(nil) .. '/'); the old
-- modules test for it (path_operations.lua), so it stays until they move to nvconf.core.paths,
-- whose roots() gives nil (B6)
local UNSET_PS_PROFILE = 'nil/'

local roots = paths.roots()

---@param root string?
---@return string with a trailing slash
local function slashed(root)
  return (root or roots.home) .. '/'
end

M.home_dir = slashed(roots.home)
M.my_notes_path = slashed(roots.my_notes_path)
M.code_root_dir = slashed(roots.code_root_dir)
M.ps_profile_path = roots.ps_profile_path and (roots.ps_profile_path .. '/') or UNSET_PS_PROFILE
M.user_domain = roots.user_domain or roots.home

M.FilePicker = settings.PICKERS
M.GrepBackend = settings.GREP_BACKENDS
M.show_tab_index = settings.get('ShowTabIndex')

---@param path string?
---@return string?
function M.normalize_path(path)
  return paths.normalize(path)
end

---The repo root of the cwd and true, or the cwd and false.
---@return string, boolean
function M.get_git_root()
  local cwd = paths.cwd()
  local root = paths.git_root(cwd)
  if root then
    return root, true
  end
  return cwd, false
end

---@return string
function M.get_conf_dir()
  return roots.conf_dir
end

---@param file string
---@param transform? boolean resolve {placeholders}, normalize, drop carriage returns
---@return string[]
function M.read_lines_from_file(file, transform)
  local lines = assert(paths.read_lines(file))
  if transform then
    for i, line in ipairs(lines) do
      lines[i] = paths.resolve(line, { missing = 'empty' })
    end
  end
  return lines
end

---@param name string
---@return boolean
function M.is_plugin_installed(name)
  return (pcall(require, name))
end

---@param cmd string
---@return boolean
function M.is_callable(cmd)
  return platform.executable(cmd)
end

---@param mode string|string[]
---@param lhs string
---@param rhs string|function
function M.map(mode, lhs, rhs)
  keymap.map(lhs, rhs, { mode = flags.from_modes(mode), legacy = true, _level = LEGACY_MAP_LEVEL })
end

function M.should_debug_print()
  return settings.get('DebugPrint')
end

function M.should_prioritize_build_script()
  return settings.get('PrioritizeBuildScript')
end

function M.use_file_picker_for_commands()
  return settings.get('UseFilePickerForCommands')
end

function M.should_use_custom_statusline()
  return settings.get('UseCustomStatusline')
end

function M.should_use_custom_lsp_for_sql()
  return settings.get('UseCustomLspForSql')
end

function M.should_use_ts_md_viewer()
  return settings.get('UseTsMdViewer')
end

function M.get_py_command()
  return settings.get('PythonExecCommand')
end

function M.get_sql_exec_lang()
  return settings.get('SqlExecLang')
end

function M.get_ai_mode()
  return settings.get('AiMode')
end

function M.get_file_picker()
  return settings.get('SelectedFilePicker')
end

function M.get_available_grep_backends()
  return settings.available_grep_backends()
end

function M.get_grep_backend()
  return settings.get('GrepBackend')
end

function M.get_llama_url_override()
  return settings.get('LlamaUrl')
end

function M.get_ollama_url_override()
  return settings.get('OllamaUrl')
end

---@param key string
---@param value string?
function M.set_config(key, value)
  local ok, err = settings.set(key, value or '', { quiet = true })
  if not ok then
    require('nvconf.core.log').error(err --[[@as string]])
  end
end

return M
