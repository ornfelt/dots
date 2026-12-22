-- :checkhealth nvconf: what the config finds on this PC, and what is missing for which feature:
-- nvim and the config's files, the path roots, the settings file, the programs, the plugins, the
-- language servers and the keymap registry. Nothing is changed.
local constants = require('nvconf.core.constants')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')
local registry = require('nvconf.core.registry')
local settings = require('nvconf.settings')

local M = {}

local health = vim.health

---@class nvconf.HealthRoot
---@field [1] string the env var
---@field [2] string what goes without it
---@field windows? boolean only expected on Windows

-- env vars the user's paths are written with
---@type nvconf.HealthRoot[]
local ROOTS = {
  { 'my_notes_path', 'the notes keys, the session list, the settings seed' },
  { 'code_root_dir', 'the my_py scripts, SqlExec, the hellow templates, the md viewer (the home dir instead)' },
  { 'ps_profile_path', 'paths written with {ps_profile_path}', windows = true },
}

---@class nvconf.HealthProgram
---@field [1] string[] names, the first found counts
---@field [2] string what needs it
---@field unix? boolean only looked for outside Windows
---@field required? boolean

---@type nvconf.HealthProgram[]
local PROGRAMS = {
  { { 'git' }, 'installing plugins, the git pickers, diffs and the statusline', required = true },
  { { 'rg' }, 'the ripgrep GrepBackend, fzf-lua' },
  { { 'fzf' }, 'the fzf and fzf_lua SelectedFilePicker' },
  { { 'tree-sitter' }, 'building treesitter parsers (0.26.1 or later: :checkhealth nvim-treesitter)' },
  { { 'curl' }, ':LlmStream, :OllamaStream, :PrintAiModelsByRequest' },
  { { platform.PYTHON }, 'the my_py scripts (<M-c>, <leader>h), :PrintAiModels' },
  { { 'make' }, ':MakefileTargets' },
  { { 'jq', 'python3', 'python' }, '<leader>= on JSON' },
  { { 'xmllint', 'python3', 'python' }, '<leader>= on XML' },
  { { 'shellcheck' }, 'the warnings in shell scripts (bash-language-server runs it)' },
  { { 'shfmt' }, '<leader>= on shell scripts (bash-language-server runs it)' },
  { { 'grip' }, '<M-x> on markdown' },
  { { 'pdflatex' }, '<M-x> and the build on save of LaTeX files' },
  { { 'xclip', 'xsel', 'wl-copy' }, 'the clipboard (:checkhealth vim.provider)', unix = true },
}

local function check_core()
  health.start('nvconf: nvim and files')
  health.ok(('nvim %s, the config in %s'):format(tostring(vim.version()), paths.config_dir()))
  for _, f in ipairs({
    { 'keymap export', registry.export_path() },
    { 'load log', require('nvconf.core.log').log_path() },
    { 'language server check', require('nvconf.lsp').log_path() },
  }) do
    health.info(('%s: %s%s'):format(f[1], f[2], paths.is_file(f[2]) and '' or ' (not written yet)'))
  end
end

local function check_roots()
  health.start('nvconf: path roots')
  for _, r in ipairs(ROOTS) do
    local name, use = r[1], r[2]
    local value = paths.env(name)
    if not value and r.windows and not platform.is_windows then
      health.info(('$%s is not set (a Windows root)'):format(name))
    elseif not value then
      health.warn(('$%s is not set'):format(name), 'Needed for ' .. use)
    elseif not paths.is_dir(paths.normalize(value) --[[@as string]]) then
      health.warn(('$%s is no dir: %s'):format(name, value), 'Needed for ' .. use)
    else
      health.ok(('$%s: %s'):format(name, paths.normalize(value)))
    end
  end
end

local function check_settings()
  health.start('nvconf: settings')
  local store = require('nvconf.settings.store').path()
  if paths.is_file(store) then
    health.ok('settings file: ' .. store)
  else
    health.info('no settings file yet (' .. store .. '): every setting has its default')
  end
  for _, i in ipairs(settings.invalid()) do
    health.warn(('%s: %q is not allowed, %s is used'):format(i.key, i.raw, tostring(settings.stored(i.key))), ('Set it with :Setting %s <value> (Tab lists the values)'):format(i.key))
  end
  local unknown = settings.unknown()
  if #unknown > 0 then
    health.info('in the file, not used by the config: ' .. table.concat(unknown, ', '))
  end
  health.info('every value: :PrintConfig')
end

local function check_programs()
  health.start('nvconf: programs')
  for _, p in ipairs(PROGRAMS) do
    if not (p.unix and platform.is_windows) then
      local found = vim.iter(p[1]):find(platform.executable)
      local names = table.concat(p[1], ' / ')
      if found then
        health.ok(('%s: %s'):format(found, p[2]))
      elseif p.required then
        health.error(names .. ' not found', 'Needed for ' .. p[2])
      else
        health.warn(names .. ' not found', 'Needed for ' .. p[2])
      end
    end
  end
end

local function check_plugins()
  health.start('nvconf: plugins')
  local list = require('nvconf.plugins.manager').list()
  local waiting, missing = {}, {}
  for _, p in ipairs(list) do
    if not p.loaded then
      table.insert((p.lazy or p.optional or p.dependency) and waiting or missing, p.name)
    end
  end
  health.ok(('%d plugins through %s, %d loaded'):format(#list, settings.get('PluginManager'), #list - #waiting - #missing))
  if #waiting > 0 then
    health.info('loaded on first use: ' .. table.concat(waiting, ', '))
  end
  if #missing > 0 then
    health.error('not loaded at startup: ' .. table.concat(missing, ', '), 'See :VimPackStatus and :checkhealth vim.pack')
  end
  local picker, wanted = select(2, require('nvconf.picker').adapter()), settings.get('SelectedFilePicker')
  if picker == wanted then
    health.ok('picker: ' .. picker)
  else
    health.warn(('picker %s is not available, vim.ui.select is used'):format(wanted), 'Pick another one with :CycleFilePicker')
  end
end

local function check_servers()
  health.start('nvconf: language servers')
  local lsp = require('nvconf.lsp')
  local report = { [lsp.STATE.READY] = health.ok, [lsp.STATE.SKIPPED] = health.info, [lsp.STATE.MISSING] = health.warn, [lsp.STATE.INVALID] = health.error }
  for _, s in ipairs(lsp.servers()) do
    report[s.state](('%s: %s'):format(s.name, s.detail))
  end
  health.info('the clients running and their buffers: :checkhealth vim.lsp')
end

local function check_keymaps()
  health.start('nvconf: keymaps')
  local maps = registry.list({ kind = 'map' })
  local seen, clashes = {}, 0
  for _, e in ipairs(maps) do
    for _, c in ipairs(registry.conflicts(e)) do
      if not seen[c.entry] then
        clashes = clashes + 1
        health.warn(('%s is mapped at %s:%d and at %s:%d'):format(e.key, e.file, e.line, c.entry.file, c.entry.line))
      end
    end
    seen[e] = true
  end
  if clashes == 0 then
    health.ok(('%d maps, no key taken twice'):format(#maps))
  end
  health.info(('%d commands, %d autocmds: :Keymaps lists them'):format(#registry.list({ kind = 'command' }), #registry.list({ kind = 'autocmd' })))
end

function M.check()
  check_core()
  check_roots()
  check_settings()
  check_programs()
  check_plugins()
  check_servers()
  check_keymaps()
end

return M
