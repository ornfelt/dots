-- The renderer: the gpu_preset setting picks one of the presets, 'none' leaves it to wezterm.
-- https://wezfurlong.org/wezterm/config/lua/config/front_end.html
local wezterm = require('wezterm')
local log = require('wezconf.core.log')
local settings = require('wezconf.core.settings')

local M = {}

local PRESETS = settings.gpu_presets
local WEBGPU, OPENGL, SOFTWARE = 'WebGpu', 'OpenGL', 'Software'
local HIGH_POWER, LOW_POWER = 'HighPerformance', 'LowPower'

--- The first adapter with this backend and device type ('DiscreteGpu', 'IntegratedGpu', 'Cpu',
--- 'Other'), nil meaning any; else the first with the backend; else nil, and wezterm chooses.
---@param backend string?
---@param device_type string?
---@return table?
local function find_gpu(backend, device_type)
  if not wezterm.gui then
    return nil -- the mux server has no GPUs to list
  end
  local backend_match
  for _, gpu in ipairs(wezterm.gui.enumerate_gpus()) do
    if backend == nil or gpu.backend == backend then
      if device_type == nil or gpu.device_type == device_type then
        return gpu
      end
      backend_match = backend_match or gpu
    end
  end
  return backend_match
end

-- What each preset sets. adapter: find_gpu's arguments
---@type table<string, { front_end: string, adapter: { backend: string?, device_type: string? }?, power: string?, egl: boolean? }>
local OPTIONS = {
  [PRESETS.WEBGPU_VULKAN] = { front_end = WEBGPU, adapter = { backend = 'Vulkan' } },
  [PRESETS.WEBGPU_DX12] = { front_end = WEBGPU, adapter = { backend = 'Dx12' } },
  [PRESETS.WEBGPU_DISCRETE] = { front_end = WEBGPU, adapter = { device_type = 'DiscreteGpu' }, power = HIGH_POWER },
  [PRESETS.WEBGPU_INTEGRATED] = { front_end = WEBGPU, adapter = { device_type = 'IntegratedGpu' }, power = LOW_POWER },
  [PRESETS.WEBGPU_HIGH_POWER] = { front_end = WEBGPU, power = HIGH_POWER },
  [PRESETS.WEBGPU_LOW_POWER] = { front_end = WEBGPU, power = LOW_POWER },
  [PRESETS.OPENGL] = { front_end = OPENGL },
  [PRESETS.OPENGL_EGL] = { front_end = OPENGL, egl = true },
  [PRESETS.OPENGL_NO_EGL] = { front_end = OPENGL, egl = false },
  [PRESETS.SOFTWARE] = { front_end = SOFTWARE },
}

---@param config table
function M.apply(config)
  config.max_fps = settings.get('max_fps')

  local preset = settings.get('gpu_preset')
  local options = OPTIONS[preset]
  if not options then
    return
  end
  config.front_end = options.front_end
  config.webgpu_power_preference = options.power
  config.prefer_egl = options.egl
  if options.adapter then
    config.webgpu_preferred_adapter = find_gpu(options.adapter.backend, options.adapter.device_type)
  end
  log.debug('gpu preset %s, adapter %s', preset, wezterm.to_string(config.webgpu_preferred_adapter))
end

return M
