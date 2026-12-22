local function get(t, os_name, env, name)
  t.on(os_name, env)
  local settings = t.load('core.settings')
  return { settings.get(name), settings.source(name) }
end

return {
  {
    'env before host before OS before default',
    function(t)
      t.eq(get(t, 'linux', {}, 'font_size'), { 11, 'default' })
      t.eq(get(t, 'windows', { USERDOMAIN = 'LENOVO2' }, 'font_size'), { 10, 'host lenovo2' })
      t.eq(get(t, 'windows', { USERDOMAIN = 'LENOVO2' }, 'max_fps'), { 240, 'host lenovo2' })
      t.eq(get(t, 'windows', { USERDOMAIN = 'JONASUS' }, 'max_fps'), { 60, 'default' })
      t.eq(get(t, 'windows', {}, 'leader_key'), { 'a', 'os windows' })
      t.eq(get(t, 'linux', {}, 'leader_key'), { 'b', 'default' })
      t.eq(get(t, 'windows', { WEZ_BG_TASKS = '0' }, 'background_worker'), { false, 'env WEZ_BG_TASKS' })
    end,
  },
  {
    'off, 0, false and no turn a switch off, blanks are unset, anything else turns it on',
    function(t)
      for text, value in pairs({ OFF = false, [' 0 '] = false, False = false, no = false, on = true, x = true }) do
        t.eq(get(t, 'linux', { WEZ_BG_TASKS = text }, 'background_worker')[1], value, text)
      end
      t.eq(get(t, 'linux', { WEZ_BG_TASKS = ' ' }, 'background_worker'), { true, 'default' })
    end,
  },
  {
    'the nvim servers: off on Linux unless a switch says otherwise, WEZ_NVIM_SERVERS wins',
    function(t)
      t.eq(get(t, 'windows', {}, 'nvim_servers')[1], true)
      t.eq(get(t, 'windows', { WEZ_ENABLE_ON_LINUX = '0' }, 'nvim_servers')[1], true)
      t.eq(get(t, 'windows', { WEZ_NVIM_SERVERS = '0' }, 'nvim_servers')[1], false)
      t.eq(get(t, 'linux', {}, 'nvim_servers')[1], false)
      t.eq(get(t, 'linux', { WEZ_ENABLE_ON_LINUX = '1' }, 'nvim_servers')[1], true)
      t.eq(get(t, 'linux', { WEZ_ENABLE_ON_LINUX = '0' }, 'nvim_servers')[1], false)
      t.eq(get(t, 'linux', { WEZ_ENABLE_ON_LINUX = '1', WEZ_NVIM_SERVERS = 'off' }, 'nvim_servers')[1], false)
      t.eq(get(t, 'linux', { WEZ_NVIM_SERVERS = '1' }, 'nvim_servers')[1], true)
    end,
  },
  {
    'an env value that does not fit is skipped with a warning',
    function(t)
      t.on('linux', { SIZE = 'big', PRESET = 'OpenGL' })
      local settings = t.load('core.settings')
      settings.definitions.font_size.env = { 'SIZE' }
      settings.definitions.gpu_preset.env = { 'PRESET' }
      t.eq(settings.get('font_size'), 11)
      t.contains(table.concat(t.shims.take()), 'setting font_size: SIZE=big is not a number it knows')
      t.eq(settings.get('gpu_preset'), 'opengl')
    end,
  },
  {
    'every definition is complete and its values have its type',
    function(t)
      for _, os_name in ipairs({ 'linux', 'windows' }) do
        t.on(os_name)
        for name, definition in pairs(t.load('core.settings').definitions) do
          local expected = definition.type == 'choice' and 'string' or definition.type
          t.eq(definition.desc ~= nil and definition.desc ~= '', true, name .. ' desc')
          local values = { definition.default }
          for _, group in ipairs({ definition.os or {}, definition.host or {} }) do
            for _, value in pairs(group) do
              values[#values + 1] = value
            end
          end
          for _, value in ipairs(values) do
            t.eq(type(value), expected, name)
          end
        end
      end
    end,
  },
  {
    'an unknown setting is an error',
    function(t)
      t.contains(t.error_of(t.load('core.settings').get, 'font_sise'), 'unknown setting: font_sise')
    end,
  },
}
