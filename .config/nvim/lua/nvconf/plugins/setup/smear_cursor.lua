-- smear-cursor.nvim (optional): a smear trail behind the cursor when it jumps. Not installed
-- until the first :SmearCursorToggle, which installs and loads it, then toggles it on.
--
-- A wezterm built from source draws a cursor trail of its own, and two trails over one cursor
-- fight each other: there the toggle that loads the plugin leaves it off (run it again to turn
-- it on). That wezterm is told by WEZTERM_EXECUTABLE, which wezterm exports itself: the custom
-- build runs from its cargo target dir, the installed one does not (the version string can't
-- tell them apart: date and commit, the same shape in both). :SmearCursorInfo shows both checks.
local M = {}

-- presets from the plugin's README examples; PRESET picks one
local PRESETS = {
  NONE = {}, -- the plugin's defaults
  FASTER = { stiffness = 0.8, trailing_stiffness = 0.5, distance_stop_animating = 0.5 },
  SMOOTH_NO_SMEAR = { stiffness = 0.5, trailing_stiffness = 0.49, never_draw_over_target = false },
  -- the README shows a smooth caret without options: no smear, the cursor drawn as a bar (pair
  -- it with a bar cursor in guicursor)
  SMOOTH_CARET = { stiffness = 0.5, trailing_stiffness = 0.5, matrix_pixel_threshold = 0.5, vertical_bar_cursor = true },
  FIRE_HAZARD = {
    cursor_color = '#ff4000',
    particles_enabled = true,
    particle_max_num = 200,
    stiffness = 0.5,
    trailing_stiffness = 0.2,
    trailing_exponent = 5,
    damping = 0.6,
    gradient_exponent = 0,
    gamma = 1,
    never_draw_over_target = true,
    hide_target_hack = true,
    particle_spread = 1,
    particles_per_second = 500,
    particles_per_length = 50,
    particle_max_lifetime = 800,
    particle_max_initial_velocity = 20,
    particle_velocity_from_cursor = 0.5,
    particle_damping = 0.15,
    particle_gravity = -50,
    min_distance_emit_particles = 0,
  },
  HIGH_FRAMERATE = { time_interval = 7 }, -- drawn every 7 ms instead of 17
  BOUNCY = { damping = 0.65, damping_insert_mode = 0.65 }, -- overshoots the target
  TRANSPARENT_BG = { legacy_computing_symbols_support = true }, -- fonts with legacy computing symbols
  NO_GUI_COLORS = { cterm_cursor_colors = { 240, 245, 250, 255 }, cterm_bg = 235, hide_target_hack = true, never_draw_over_target = true },
}
local PRESET = PRESETS.NONE

local WEZTERM_ENV = 'WEZTERM_EXECUTABLE'
local BUILD_DIRS = { '/target/release/', '/target/debug/' }

---Whether the terminal draws its own trail: a wezterm run from its cargo target dir.
---@return boolean
local function terminal_draws_smear()
  local exe = os.getenv(WEZTERM_ENV)
  if not exe then
    return false
  end
  exe = exe:lower():gsub('\\', '/')
  for _, dir in ipairs(BUILD_DIRS) do
    if exe:find(dir, 1, true) then
      return true
    end
  end
  return false
end

-- :SmearCursorInfo's checks: each is printed as the :lua line it runs, its output under it, so
-- a line can be copied and run on its own (nvcs has the same command built in)
local INFO_CHECKS = {
  "local ok,m = pcall(require,'smear_cursor'); print(ok and ('smear enabled: '..tostring(m.enabled)) or 'smear plugin not loaded')",
  'print(os.getenv("' .. WEZTERM_ENV .. '"))',
}

local function info()
  for i, code in ipairs(INFO_CHECKS) do
    if i > 1 then
      print('')
    end
    print('[' .. i .. '] :lua ' .. code)
    local ok, err = pcall(vim.cmd, 'lua ' .. code)
    if not ok then
      print('error: ' .. tostring(err))
    end
  end
end

function M.init()
  require('nvconf.core.command').command('SmearCursorInfo', info, {
    desc = 'Why the cursor does or does not smear: the plugin loaded and on, the wezterm it runs in',
  })
end

function M.setup()
  -- the :SmearCursorToggle that loaded the plugin runs right after this and flips it
  require('smear_cursor').setup(vim.tbl_extend('force', PRESET, { enabled = terminal_draws_smear() }))
end

return M
