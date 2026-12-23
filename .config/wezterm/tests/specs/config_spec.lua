-- The config as a whole, and rules every module keeps to.
local wezterm = require('wezterm')

local VARIANTS = {
  { 'linux', {} },
  { 'linux', { WEZTERM_EXECUTABLE = '/x/wecterm-gui' } },
  { 'windows', {} },
  { 'windows', { USERDOMAIN = 'LENOVO2' } },
}
-- Options of newer builds, which the installed 20240203 ignores
local NEWER_OPTIONS = { show_close_tab_button_in_tabs = true }

-- wezterm's functions that only one module of the core may use
local OWNERS = {
  ['wezterm%.on%('] = 'core/events.lua',
  ['wezterm%.emit%('] = 'core/events.lua',
  ['wezterm%.action_callback'] = 'core/map.lua',
  ['config%.keys'] = 'core/map.lua',
  ['config%.mouse_bindings'] = 'core/map.lua',
  ['wezterm%.run_child_process'] = 'core/process.lua',
  ['wezterm%.background_child_process'] = 'core/process.lua',
  ['wezterm%.log_'] = 'core/log.lua',
  ['wezterm%.open_with'] = 'adapters/browsers.lua',
  ['io%.open'] = 'core/files.lua',
  ['target_triple'] = 'core/platform.lua',
  ['wezterm%.home_dir'] = 'none: paths.home()',
  ['config_builder%('] = 'core/platform.lua', -- to ask, not to build with: see init.lua
}
local GETENV = 'os%.getenv'
local GETENV_OWNERS = { ['core/platform.lua'] = true, ['core/paths.lua'] = true }
local MAX_LINES = 600

--- Every lua file of the config: its path below lua/wezconf/ and its lines.
local function each_file(t)
  local root = t.CONFIG_DIR .. '/lua/wezconf/'
  local files, dirs = {}, { '' }
  while #dirs > 0 do
    local dir = table.remove(dirs)
    for _, path in ipairs(wezterm.glob('*', root .. dir)) do
      if path:match('%.lua$') then
        local lines = {}
        for line in io.lines(root .. dir .. path) do
          lines[#lines + 1] = line
        end
        files[dir .. path] = lines
      else
        dirs[#dirs + 1] = dir .. path .. '/'
      end
    end
  end
  return files
end

return {
  {
    'every option has a name and a value wezterm takes',
    function(t)
      for _, variant in ipairs(VARIANTS) do
        t.on(variant[1], variant[2])
        local builder = wezterm.config_builder()
        for name, value in pairs(t.load('').build()) do
          local ok, err = pcall(function()
            builder[name] = value
          end)
          if not ok and not NEWER_OPTIONS[name] then
            error(name .. ': ' .. tostring(err))
          end
        end
      end
    end,
  },
  {
    'so has every GPU preset, and each sets a renderer',
    function(t)
      for _, preset in pairs(t.load('core.settings').gpu_presets) do
        t.reset()
        t.load('core.settings').definitions.gpu_preset.default = preset
        local builder, config = wezterm.config_builder(), {}
        t.load('options.gpu').apply(config)
        for name, value in pairs(config) do
          builder[name] = value
        end
        t.eq(config.front_end ~= nil, preset ~= 'none', preset)
      end
    end,
  },
  {
    'no key is bound twice, nothing is logged while loading',
    function(t)
      for _, variant in ipairs(VARIANTS) do
        t.on(variant[1], variant[2])
        t.load('').build()
        t.eq(t.load('core.map').conflicts(), {})
        t.eq(t.shims.take(), {})
      end
    end,
  },
  {
    "wezterm's functions are used through the core only",
    function(t)
      local found, count = {}, 0
      for file, lines in pairs(each_file(t)) do
        count = count + 1
        for number, line in ipairs(lines) do
          local code = line:gsub('%-%-.*', '')
          for pattern, owner in pairs(OWNERS) do
            if code:find(pattern) and file ~= owner then
              found[#found + 1] = ('%s:%d: %s belongs to %s'):format(file, number, pattern, owner)
            end
          end
          if code:find(GETENV) and not GETENV_OWNERS[file] then
            found[#found + 1] = ('%s:%d: read the environment with paths.env'):format(file, number)
          end
        end
        if #lines > MAX_LINES then
          found[#found + 1] = ('%s: %d lines, split it'):format(file, #lines)
        end
      end
      t.eq(found, {})
      t.eq(count > 20, true, 'files found')
    end,
  },
}
