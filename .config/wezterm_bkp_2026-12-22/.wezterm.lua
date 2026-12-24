-- Pull in the wezterm API
local os              = require 'os'
local wezterm         = require 'wezterm' --[[@as Wezterm]]
local act             = wezterm.action
local mux             = wezterm.mux
local session_manager = require 'wezterm-session-manager/session-manager'
local status          = require 'status'
local claude          = require 'claude'
local nvim_server     = require 'nvim_server'
local bg_status       = require 'bg_status'
local claude_usage    = require 'claude_usage'

-- Hard-coded switch: set to true to enable the extra debug notifications and
-- log calls that are normally turned off. The notifications go through the
-- status line as well (or toasts, when the status line is disabled/hidden).
local DEBUG_MESSAGES = false

-- A plain table, not config_builder: that one converts the whole config again
-- for every option that is set (about 80 ms per load), and an option the build
-- doesn't know stops the whole config
local config = {}

config.adjust_window_size_when_changing_font_size = false
config.automatically_reload_config = true
config.color_scheme = 'Gruvbox Dark (Gogh)'
config.enable_scroll_bar = true

--config.enable_wayland = true
config.enable_wayland = false -- Required for hyprland?

--config.font = wezterm.font('Hack')
--config.font = wezterm.font('Monaspace Neon')

-- The status line icons (see bg_status.lua) come from wezterm's bundled nerd
-- font, which draws them a little small next to the text. The status line is
-- part of the retro tab bar (use_fancy_tab_bar is false), so it uses the
-- terminal font and the only way to size the icons is to scale that fallback.
-- 1.0 is the normal size; wezterm keeps its own fallback list after this one,
-- so emoji and every other glyph are unaffected.
local NERD_FONT_SCALE = 0.8
config.font = wezterm.font_with_fallback {
  'JetBrains Mono', -- wezterm's default, spelled out so the fallback can follow
  { family = 'Symbols Nerd Font Mono', scale = NERD_FONT_SCALE },
}

-- The vim and keyboard icons (bg_status.lua) are drawn a little bigger than
-- NERD_FONT_SCALE. wezterm can only scale a whole font, so bg_status
-- draws those two icons italic and this rule gives italic text its own nerd
-- font scale. The nerd font is pinned to its normal style, so the icons are
-- not slanted, and italic text itself still uses JetBrains Mono Italic.
-- The vim icon is drawn dim italic as well, which the second rule gives a
-- scale of its own (dim only lightens the font weight, it keeps the colour).
-- That rule keeps JetBrains Mono Light Italic for dim italic text, as wezterm's
-- default would, and pins the nerd font to Regular so the icon isn't faded.
-- wezterm keeps its default rules for bold and dim text after these.
local STATUS_ICON_SCALE = 0.9
local STATUS_VIM_ICON_SCALE = 0.85
config.font_rules = {
  {
    intensity = 'Normal',
    italic = true,
    font = wezterm.font_with_fallback {
      { family = 'JetBrains Mono', style = 'Italic' },
      { family = 'Symbols Nerd Font Mono', style = 'Normal', scale = STATUS_ICON_SCALE },
    },
  },
  {
    intensity = 'Half',
    italic = true,
    font = wezterm.font_with_fallback {
      { family = 'JetBrains Mono', weight = 'Light', style = 'Italic' },
      { family = 'Symbols Nerd Font Mono', weight = 'Regular', style = 'Normal', scale = STATUS_VIM_ICON_SCALE },
    },
  },
}

config.audible_bell = "Disabled"

local user_domain = os.getenv("USERDOMAIN") or ""
if string.lower(user_domain):find("lenovo2") then
  config.font_size = 10.0
  -- https://wezfurlong.org/wezterm/config/lua/config/max_fps.html
  config.max_fps = 240
elseif string.lower(user_domain):find("jonasus") then
  config.font_size = 10.0
else
  config.font_size = 11.0
  config.max_fps = 60 -- default
end

-- GPU / renderer presets
-- https://wezfurlong.org/wezterm/config/lua/config/front_end.html
-- https://wezfurlong.org/wezterm/config/lua/wezterm.gui/enumerate_gpus.html
-- Pick one of the presets below by assigning it to GPU_PRESET. NONE leaves the
-- renderer settings untouched, so wezterm picks whatever it defaults to.
local GPU_PRESETS = {
  NONE = 'none',                           -- don't touch any renderer setting
  WEBGPU_VULKAN = 'webgpu_vulkan',         -- WebGpu on the first Vulkan adapter
  WEBGPU_DX12 = 'webgpu_dx12',             -- WebGpu on the first Dx12 adapter (Windows)
  WEBGPU_DISCRETE = 'webgpu_discrete',     -- WebGpu on the first discrete GPU, any backend
  WEBGPU_INTEGRATED = 'webgpu_integrated', -- WebGpu on the integrated GPU (battery friendly)
  WEBGPU_HIGH_POWER = 'webgpu_high_power', -- WebGpu, let the driver pick the fast adapter
  WEBGPU_LOW_POWER = 'webgpu_low_power',   -- WebGpu, let the driver pick the low power adapter
  OPENGL = 'opengl',                       -- OpenGL, whatever the platform gives us
  OPENGL_EGL = 'opengl_egl',               -- OpenGL through EGL (ANGLE on Windows)
  OPENGL_NO_EGL = 'opengl_no_egl',         -- OpenGL through WGL/GLX instead of EGL
  SOFTWARE = 'software',                   -- CPU rendering, last resort / remote sessions
}

-- Set preset to use here:
local GPU_PRESET = GPU_PRESETS.NONE

-- Returns the first enumerated adapter matching backend and/or device_type
-- ('DiscreteGpu', 'IntegratedGpu', 'Cpu', 'Other'); nil means "don't care".
-- Falls back to a backend-only match, and returns nil when nothing fits, in
-- which case wezterm keeps choosing the adapter itself.
local function find_gpu(backend, device_type)
  if not wezterm.gui then
    return nil -- no gui available (mux server), nothing to enumerate
  end

  local backend_match
  for _, gpu in ipairs(wezterm.gui.enumerate_gpus()) do
    local backend_ok = backend == nil or gpu.backend == backend
    local device_ok = device_type == nil or gpu.device_type == device_type
    if backend_ok and device_ok then
      return gpu
    end
    if backend_ok and backend_match == nil then
      backend_match = gpu
    end
  end
  return backend_match
end

local function use_webgpu(adapter)
  config.front_end = 'WebGpu'
  config.webgpu_preferred_adapter = adapter
end

local gpu_preset_appliers = {
  [GPU_PRESETS.NONE] = function() end,

  [GPU_PRESETS.WEBGPU_VULKAN] = function()
    use_webgpu(find_gpu('Vulkan'))
  end,

  [GPU_PRESETS.WEBGPU_DX12] = function()
    use_webgpu(find_gpu('Dx12'))
  end,

  [GPU_PRESETS.WEBGPU_DISCRETE] = function()
    use_webgpu(find_gpu(nil, 'DiscreteGpu'))
    config.webgpu_power_preference = 'HighPerformance'
  end,

  [GPU_PRESETS.WEBGPU_INTEGRATED] = function()
    use_webgpu(find_gpu(nil, 'IntegratedGpu'))
    config.webgpu_power_preference = 'LowPower'
  end,

  [GPU_PRESETS.WEBGPU_HIGH_POWER] = function()
    config.front_end = 'WebGpu'
    config.webgpu_power_preference = 'HighPerformance'
  end,

  [GPU_PRESETS.WEBGPU_LOW_POWER] = function()
    config.front_end = 'WebGpu'
    config.webgpu_power_preference = 'LowPower'
  end,

  [GPU_PRESETS.OPENGL] = function()
    config.front_end = 'OpenGL'
  end,

  [GPU_PRESETS.OPENGL_EGL] = function()
    config.front_end = 'OpenGL'
    config.prefer_egl = true
  end,

  [GPU_PRESETS.OPENGL_NO_EGL] = function()
    config.front_end = 'OpenGL'
    config.prefer_egl = false
  end,

  [GPU_PRESETS.SOFTWARE] = function()
    config.front_end = 'Software'
  end,
}

local apply_gpu_preset = gpu_preset_appliers[GPU_PRESET]
if apply_gpu_preset then
  apply_gpu_preset()
  if DEBUG_MESSAGES then
    wezterm.log_info('gpu preset: ' .. GPU_PRESET ..
      ', adapter: ' .. wezterm.to_string(config.webgpu_preferred_adapter))
  end
else
  wezterm.log_error('unknown gpu preset: ' .. tostring(GPU_PRESET))
end

-- https://wezfurlong.org/wezterm/hyperlinks.html#implicit-hyperlinks
config.hyperlink_rules = wezterm.default_hyperlink_rules()

table.insert(config.hyperlink_rules, {
  regex = [[\b[tt](\d+)\b]],
  format = 'https://example.com/tasks/?t=$1',
})

table.insert(config.hyperlink_rules, {
  regex = [[["]?([\w\d]{1}[-\w\d]+)(/){1}([-\w\d\.]+)["]?]],
  format = 'https://www.github.com/$1/$3',
})

-- https://wezfurlong.org/wezterm/quickselect.html
-- https://wezfurlong.org/wezterm/config/lua/keyassignment/QuickSelect.html
-- config.quick_select_patterns = {
--   -- match things that look like sha1 hashes
--   -- (this is actually one of the default patterns)
--   '[0-9a-f]{7,40}',
-- }
-- Filenames
config.quick_select_patterns = {
  -- Match filenames with an optional path (e.g., test.txt, /path/to/init.lua)
  '[^\\s]+\\.[a-zA-Z0-9]+',
}

config.hide_tab_bar_if_only_one_tab = true
-- The status line lives in the tab bar, so let status.lua know when it's hidden
status.tab_bar_hidden_with_single_tab = config.hide_tab_bar_if_only_one_tab

-- Tells every spawned pane which headless nvim server to attach to; empty
-- unless nvim_server.enabled is set (see ~/.wezterm/nvim_server.lua)
config.set_environment_variables = nvim_server.env()

config.mouse_bindings = {
  -- Open URLs with Ctrl+Click
  -- bind mouse-ctrl-left-up: act.OpenLinkAtMouseCursor
  {
    event = { Up = { streak = 1, button = 'Left' } },
    mods = 'CTRL',
    action = act.OpenLinkAtMouseCursor,
  },

  -- Triple-click selects a semantic zone (word/path/etc)
  -- https://github.com/wez/wezterm/discussions/2343
  -- bind mouse-left-down(3): wezterm.action.SelectTextAtMouseCursor('SemanticZone')
  {
    event = { Down = { streak = 3, button = 'Left' } },
    action = wezterm.action.SelectTextAtMouseCursor 'SemanticZone',
    mods = 'NONE',
  },
}

config.unzoom_on_switch_pane = true
config.pane_focus_follows_mouse = false
config.scrollback_lines = 10000 -- Default is 3500
config.use_dead_keys = false
config.warn_about_missing_glyphs = false

--config.window_decorations = 'TITLE | RESIZE'
--config.window_decorations = 'NONE'
config.window_decorations = 'RESIZE'

if wezterm.target_triple == 'x86_64-pc-windows-msvc' or wezterm.target_triple == 'x86_64-pc-windows-gnu' then
  -- The leader is similar to how tmux defines a set of keys to hit in order to
  -- invoke tmux bindings. Binding to ctrl-a here to mimic tmux
  config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }

  config.window_padding = {
    left = 15,
    right = 5,
    top = 20,
    bottom = 10,
  }
  --config.use_fancy_tab_bar = true
  config.use_fancy_tab_bar = false
else
  config.leader = { key = 'b', mods = 'CTRL', timeout_milliseconds = 1000 }
  --config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }

  config.window_padding = {
    left = 10,
    right = -3,
    top = 10,
    bottom = 0,
  }
  config.window_close_confirmation = "NeverPrompt"
  --config.enable_tab_bar = false
  config.use_fancy_tab_bar = false
end

-- Tab bar
config.tab_bar_at_bottom = true
config.show_new_tab_button_in_tab_bar = false
config.switch_to_last_active_tab_when_closing_tab = true

local TAB_MAX_WIDTH = 20
config.tab_max_width = TAB_MAX_WIDTH
-- true: full cwd path in tab titles, start truncated with …; false: dir name only
local TAB_TITLE_FULL_PATH = true

config.colors = {
  tab_bar = {
    active_tab = {
      fg_color = '#3c3836',
      bg_color = '#7e56c2',
    }
  }
}

-- The selected tab's color tells the variants apart (they all load this file):
-- the installed wezterm keeps the wezterm website's deep purple above, the custom
-- Rust fork (running from dev/rs/wezterm/target) gets blue, and WecTerm (the C
-- port, ~/dev/c/WecTerm, whose binary is wecterm-gui) gets green.
-- All of them export WEZTERM_EXECUTABLE.
local wezterm_exe = (os.getenv('WEZTERM_EXECUTABLE') or ''):lower():gsub('\\', '/')
local is_wecterm = wezterm_exe:find('wecterm%-gui') ~= nil
local is_rust_fork = wezterm_exe:find('dev/rs/wezterm/target/', 1, true) ~= nil
if is_wecterm then
  config.colors.tab_bar.active_tab.bg_color = '#689d6a'
elseif is_rust_fork then
  config.colors.tab_bar.active_tab.bg_color = '#458588'
end

config.force_reverse_video_cursor = true

-- Neovide style smear/trail animation for the cursor. Only the custom wezterm
-- build from ~/Downloads/wezterm knows about this option; a stock wezterm would
-- reject the unknown config key, so it is guarded by the flag that only the
-- custom build sets (it reads as nil elsewhere).
if wezterm.has_smear_cursor then
  config.smear_cursor = {
    enabled = true,
    -- Speed: how long a short movement takes. Lower is snappier.
    duration_ms = 105,
    -- Ceiling for a movement that crosses the window; the duration scales with
    -- the distance between this and duration_ms.
    max_duration_ms = 190,
    -- How far the trailing corners lag behind, 0..1. Higher is a longer smear.
    trail_size = 0.58,
    -- Movements smaller than this many cells snap, so typing does not smear.
    min_distance_cells = 0.5,
  }
end

-- Setup muxing by default
config.unix_domains = {
  {
    name = 'unix',
  },
}

-- https://wezfurlong.org/wezterm/config/default-keys.html
-- config.disable_default_key_bindings = true,

-- Session manager
wezterm.on("save_session", function(window) session_manager.save_state(window) end)
wezterm.on("load_session", function(window) session_manager.load_state(window) end)
wezterm.on("restore_session", function(window) session_manager.restore_state(window) end)
wezterm.on("show_session", function(window, pane) session_manager.show_state(window, pane) end)

-- Git status cache
local git_cache = {} -- { [cwd] = { branch=..., color=..., time=... } }
-- How often to update git status (seconds):
local git_cache_ttl = 5
--local git_cache_ttl = 10
local git_cache_force_next = false

local function invalidate_git_cache()
  git_cache_force_next = true
end
-- Note: Tab switch doesn't have a dedicated event, but pane-focused fires
-- when you activate a different tab too, so the above covers both cases.
-- Note 2: It seems this didn't quite work, so I added the cache invalidate
-- inside split_nav and tab keybinds instead...
--wezterm.on("pane-focused", function(_pane) invalidate_git_cache() end)

-- Seamless vim pane integration
-- I have a somewhat customized version of these that 
-- enable me to navigate panes via wezterm-tmux-nvim
-- https://github.com/letieu/wezterm-move.nvim
-- https://github.com/mrjones2014/smart-splits.nvim

-- Next and Prev is also available as dir keys
local direction_keys = {
  h = "Left",
  j = "Down",
  k = "Up",
  l = "Right",
}

local resize_keys = {
  y = "Left",
  u = "Down",
  i = "Up",
  o = "Right",
}

-- Log to a simple file
local log_file = (os.getenv("HOME") or os.getenv("USERPROFILE")) .. "/wez_log.txt"
---@diagnostic disable-next-line: unused-local, unused-function
local function log_to_file(message)
  local file = io.open(log_file, "a") -- Open in append mode
  if file then
    file:write(message .. "\n")
    file:close()
  else
    wezterm.log_error("Failed to open log file: " .. log_file)
  end
end

local is_linux = (wezterm.target_triple ~= "x86_64-pc-windows-msvc" and wezterm.target_triple ~= "x86_64-pc-windows-gnu")
local TOAST_TIMEOUT_MS = is_linux and 3000 or 2000
-- Keep the toast fallback in status.lua on the same timeout as the old toasts
status.toast_timeout_ms = TOAST_TIMEOUT_MS

-- Paste the clipboard without its trailing newlines (\n or \r\n, any number).
-- wezterm has no lua api to read the clipboard, so ask xclip / win32yank
-- (~10ms, ships with neovim) / powershell (~170ms+, blocks the gui meanwhile);
-- if that fails, fall back to a plain (untrimmed) paste.
local function paste_clipboard_trimmed(window, pane)
  local candidates
  if is_linux then
    -- timeout: never leave the gui waiting on a stuck clipboard owner
    candidates = { { "timeout", "2", "xclip", "-out", "-selection", "clipboard" } }
  else
    candidates = {
      { "win32yank.exe", "-o" },
      -- UTF-8 output so å/ä/ö survive; Write adds no newline of its own
      { "powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
        "[Console]::OutputEncoding = [Text.Encoding]::UTF8; [Console]::Out.Write((Get-Clipboard -Raw))" },
    }
  end
  local ok, success, stdout
  for _, args in ipairs(candidates) do
    ok, success, stdout = pcall(wezterm.run_child_process, args)
    if ok and success and stdout then
      break
    end
  end
  if ok and success and stdout then
    local text = stdout:gsub("[\r\n]+$", "")
    if text ~= "" then
      pane:paste(text)
      -- PasteFrom jumps to the prompt line (scroll_to_bottom_on_input); pane:paste does not
      window:perform_action(act.ScrollToBottom, pane)
    end
  else
    window:perform_action(act.PasteFrom(is_linux and "Clipboard" or "PrimarySelection"), pane)
  end
end

local function get_prompt_username()
  if is_linux then
    return os.getenv("USER") or "jonas"
  end

  local username = os.getenv("USERNAME") or "jonas"
  local ud = string.lower(os.getenv("USERDOMAIN") or "")

  if ud:match("^s.*corp$") then
    local middle = username:match("^[^-]+-([^-]+)-")
    if middle then
      username = middle
    end
  end

  return username
end

local prompt_user = get_prompt_username()

---@diagnostic disable-next-line: unused-local, unused-function
local function is_vim(pane)
  local process_info = pane:get_foreground_process_info()
  local process_name = process_info and process_info.name
  if DEBUG_MESSAGES then
    wezterm.log_info("process_name: " .. (process_name or "nil"))
    log_to_file("process_name: " .. (process_name or "nil"))
  end

  return process_name == "nvim" or process_name == "vim"
end

local function is_tmux(pane)
  if not is_linux then
    return false
  end

  local process_info = pane:get_foreground_process_info()
  local process_name = process_info and process_info.name
  if DEBUG_MESSAGES then
    wezterm.log_info("process_name: " .. (process_name or "nil"))
    log_to_file("process_name: " .. (process_name or "nil"))
  end

  return process_name and string.find(process_name, "tmux", 1, true) ~= nil
end

-- Which coding agent CLI runs in the pane: "claude" (Claude Code), "copilot" (GitHub Copilot
-- CLI) or nil. It is searched for below the foreground process too, since wrappers (ccs.sh,
-- the npm node loader of copilot) put another process in front of it. "claude.exe" and
-- "copilot.exe" are the Windows binaries.
-- On Windows the "foreground" process is the youngest one in the pane, which is a child of
-- the agent (an MCP server, an LSP, a tool shell) once it has spawned one, so its ancestors
-- are searched as well, up to the terminal itself.
local AGENT_MAX_ANCESTORS = 8
local AGENT_PROCESS_NAMES = {
  ["claude"] = "claude",
  ["claude.exe"] = "claude",
  ["copilot"] = "copilot",
  ["copilot.exe"] = "copilot",
}
local function agent_in_pane(pane)
  local function find_agent(process_info)
    if not process_info then
      return nil
    end
    local agent = AGENT_PROCESS_NAMES[(process_info.name or ""):lower()]
    if agent then
      return agent
    end
    for _, child in pairs(process_info.children or {}) do
      agent = find_agent(child)
      if agent then
        return agent
      end
    end
    return nil
  end

  local process_info = pane:get_foreground_process_info()
  local agent = find_agent(process_info)
  if agent then
    return agent
  end
  for _ = 1, AGENT_MAX_ANCESTORS do
    if not process_info or not process_info.ppid or process_info.ppid == 0 then
      return nil
    end
    process_info = wezterm.procinfo.get_info_for_pid(process_info.ppid)
    local process_name = ((process_info or {}).name or ""):lower()
    agent = AGENT_PROCESS_NAMES[process_name]
    if agent then
      return agent
    end
    if process_name:find("wezterm-gui", 1, true) or process_name:find("wecterm-gui", 1, true) then
      return nil
    end
  end
  return nil
end

-- GitHub Copilot CLI has no configurable keys, so alt-shift-j/k can't be bound to a line
-- scroll the way ~/.claude/keybindings.json does for Claude Code. Its full screen timeline
-- (alt screen, `mouse` on by default) scrolls with the mouse wheel though, so a wheel
-- event (SGR mouse report, about 3 lines) is sent instead. Outside the alt screen (a
-- `copilot -p` run printing to the terminal) wezterm's own scrollback is scrolled.
local COPILOT_WHEEL_EVENTS_PER_PRESS = 1
local function copilot_scroll(win, pane, direction)
  local ok, alt_screen = pcall(function() return pane:is_alt_screen_active() end)
  if ok and not alt_screen then
    win:perform_action(wezterm.action.ScrollByLine(direction), pane)
    return
  end
  local dimensions = pane:get_dimensions()
  -- SGR mouse coordinates are 1-based; aim at the middle of the timeline
  local column = math.max(1, math.floor((dimensions.cols or 80) / 2))
  local row = math.max(1, math.floor((dimensions.viewport_rows or 24) / 3))
  local button = direction < 0 and 64 or 65
  local report = string.format("\x1b[<%d;%d;%dM", button, column, row)
  pane:send_text(string.rep(report, COPILOT_WHEEL_EVENTS_PER_PRESS))
end

-- Handle pane split in wezterm, tmux, or vim
local function split_nav(key)
  return {
    key = key,
    mods = "ALT",
    action = wezterm.action_callback(function(win, pane)
      -- Check if there are multiple panes to navigate
      local dir = direction_keys[key]
      local tab = pane:tab()

      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = key, mods = "ALT" } }, pane)
        return
      end

      local opposite_dir = dir == "Left" and "Right" or dir == "Right" and "Left" or dir == "Up" and "Down" or "Up"

      -- Use nvim pane switching if pane is zoomed
      -- https://wezfurlong.org/wezterm/config/lua/MuxTab/panes_with_info.html
      --local is_zoomed = pane.is_zoomed
      local is_zoomed = false
      for _, pane_info in ipairs(tab:panes_with_info()) do
        if pane_info.is_zoomed then
          is_zoomed = true
          break
        end
      end

      if tab:get_pane_direction(dir) and not is_zoomed then
        invalidate_git_cache()
        win:perform_action({ ActivatePaneDirection = dir }, pane)
      elseif tab:get_pane_direction(opposite_dir) and not is_zoomed then
        invalidate_git_cache()
        win:perform_action({ ActivatePaneDirection = opposite_dir }, pane)
      else
        -- Send the key sequence to process, e.g., vim
        -- win:perform_action({
        -- SendKey = { key = key, mods = "ALT" }
        -- }, pane)
        win:perform_action({
          SendKey = { key = "w", mods = "CTRL" },
        }, pane)
        win:perform_action({
          SendKey = { key = key },
        }, pane)
      end
    end),
  }
end

-- Handle resize in wezterm, tmux or vim
local function resize_pane(key)
  return {
    key = key,
    mods = "ALT",
    action = wezterm.action_callback(function(win, pane)
      local dir = resize_keys[key]
      local tab = pane:tab()

      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = key, mods = "ALT" } }, pane)
        return
      end

      local is_zoomed = false
      for _, pane_info in ipairs(tab:panes_with_info()) do
        if pane_info.is_zoomed then
          is_zoomed = true
          break
        end
      end

      -- Check if there's a pane in either primary dir or opposite
      local opposite_dir = dir == "Left" and "Right" or dir == "Right" and "Left" or dir == "Up" and "Down" or "Up"
      if (tab:get_pane_direction(dir) or tab:get_pane_direction(opposite_dir)) and not is_zoomed then
        win:perform_action(act.AdjustPaneSize { dir, 1 }, pane)
      else
        -- Send ALT + SHIFT + key to Vim for resizing inside Vim
        -- win:perform_action({ SendKey = { key = key:upper(), mods = "ALT|SHIFT" } }, pane)
        win:perform_action({ SendKey = { key = key, mods = "ALT|CTRL" } }, pane)
      end
    end),
  }
end

local function rotate_panes(key, direction)
  return {
    key = key,
    mods = "ALT|SHIFT",
    action = wezterm.action_callback(function(win, pane)
      local tab = pane:tab()

      if #tab:panes_with_info() > 1 then
        win:perform_action(act.RotatePanes(direction), pane)
        if direction == "Clockwise" then
          win:perform_action(act.ActivatePaneDirection 'Next', pane)
        else
          win:perform_action(act.ActivatePaneDirection 'Prev', pane)
        end
      else
        win:perform_action({ SendKey = { key = key, mods = "ALT|SHIFT" } }, pane)
      end
    end),
  }
end

-- https://wezfurlong.org/wezterm/config/lua/pane/get_lines_as_text.html
local io = require 'io'
wezterm.on('trigger-vim-with-scrollback', function(window, pane)
  local text = pane:get_lines_as_text(pane:get_dimensions().scrollback_rows)

  --local name = os.tmpname()
  local name = (os.getenv("HOME") or os.getenv("USERPROFILE")) .. "/wez_text_dbg.txt"
  -- see file:
  --vim $env:USERPROFILE/wez_text_dbg.txt
  -- or:
  --vim $HOME/wez_text_dbg.txt

  local f, err = io.open(name, "w+")
  if not f then
    error("Failed to open file '" .. tostring(name) .. "': " .. tostring(err))
  end
  f:write(text)
  f:flush()
  f:close()

  pane:paste("vim " .. name)

  --window:perform_action(
  --  act.SpawnCommandInNewTab {
  --    --act.SpawnCommandInNewWindow {
  --    args = { 'vim', name },
  --  },
  --  pane
  --)

  -- Wait "enough" time for vim to read the file before we remove it.
  -- The window creation and process spawn are asynchronous wrt. running
  -- this script and are not awaitable, so we just pick a number.
  --
  -- Note: We don't strictly need to remove this file, but it is nice
  -- to avoid cluttering up the temporary directory.
  --wezterm.sleep_ms(2000)
  --os.remove(name)
end)

wezterm.on('trigger-vim-with-scrollback-copy-latest', function(window, pane)
  local text = pane:get_lines_as_text(pane:get_dimensions().scrollback_rows)
  -- Note: The %$ escapes the dollar sign since $ means end-of-string in Lua patterns.
  local prompt_pattern = is_linux
    and ("^" .. prompt_user .. ":.*%$ ")
    or  ("^" .. prompt_user .. ":.*> ")
  local inputs_outputs = {}

  for line in text:gmatch("[^\r\n]+") do
    if line:match(prompt_pattern) then
      table.insert(inputs_outputs, {input = line, output = nil})
    elseif #inputs_outputs > 0 then
      inputs_outputs[#inputs_outputs].output = (inputs_outputs[#inputs_outputs].output or "") .. line .. "\n"
    end
  end

  -- print raw full scrollback text to wez_text_dbg.txt
  local scrollback_file = (os.getenv("HOME") or os.getenv("USERPROFILE")) .. "/wez_text_dbg.txt"
  local scrollback_f, scrollback_err = io.open(scrollback_file, "w+")

  if not scrollback_f then
    error("Failed to open file '" .. tostring(scrollback_file) .. "': " .. tostring(scrollback_err))
  end

  scrollback_f:write(text)
  scrollback_f:flush()
  scrollback_f:close()

  -- print parsed input/output block to wez_text.txt
  local wez_text_file = (os.getenv("HOME") or os.getenv("USERPROFILE")) .. "/wez_text.txt"
  local wez_text_f, wez_text_err = io.open(wez_text_file, "w+")

  if not wez_text_f then
    error("Failed to open file '" .. tostring(wez_text_file) .. "': " .. tostring(wez_text_err))
  end

  for _, entry in ipairs(inputs_outputs) do
    wez_text_f:write("Input:\n" .. entry.input .. "\n")
    if entry.output then
      wez_text_f:write("Output:\n" .. entry.output .. "\n")
    end
    wez_text_f:write("\n")
  end
  wez_text_f:flush()
  wez_text_f:close()

  local latest_entry = nil
  for i = #inputs_outputs, 1, -1 do
    if inputs_outputs[i].output and inputs_outputs[i].output:match("%S") then
      latest_entry = inputs_outputs[i]
      break
    end
  end

  if latest_entry then
    local latest_input = latest_entry.input
    local latest_output = latest_entry.output or ""
    local clipboard_text = "Input:\n" .. latest_input .. "\n\nOutput:\n" .. latest_output

    if is_linux then
      window:copy_to_clipboard(clipboard_text, 'Clipboard')
    else
      window:copy_to_clipboard(clipboard_text, 'PrimarySelection')
    end

    status.notify(window, "Copied to Clipboard", "Latest input and output have been copied.", true)
  else
    status.notify(window, "No Input/Output Found", "No valid input/output detected in scrollback.", false)
  end
end)

wezterm.on('trigger-copy-latest-n', function(window, pane)
  local N = 5 -- how many to copy
  local text = pane:get_lines_as_text(pane:get_dimensions().scrollback_rows)
  -- Note: The %$ escapes the dollar sign since $ means end-of-string in Lua patterns.
  local prompt_pattern = is_linux
    and ("^" .. prompt_user .. ":.*%$ ")
    or  ("^" .. prompt_user .. ":.*> ")
  local inputs_outputs = {}

  for line in text:gmatch("[^\r\n]+") do
    if line:match(prompt_pattern) then
      table.insert(inputs_outputs, {input = line, output = nil})
    elseif #inputs_outputs > 0 then
      inputs_outputs[#inputs_outputs].output = (inputs_outputs[#inputs_outputs].output or "") .. line .. "\n"
    end
  end

  -- Collect entries with non-empty output, walking backward
  local entries = {}
  for i = #inputs_outputs, 1, -1 do
    if inputs_outputs[i].output and inputs_outputs[i].output:match("%S") then
      table.insert(entries, 1, inputs_outputs[i]) -- insert at front to preserve order
      if #entries >= N then break end
    end
  end

  if #entries > 0 then
    local parts = {}
    for _, entry in ipairs(entries) do
      table.insert(parts, "Input:\n" .. entry.input .. "\n\nOutput:\n" .. (entry.output or ""))
    end
    local clipboard_text = table.concat(parts, "\n---\n\n")
    if is_linux then
      window:copy_to_clipboard(clipboard_text, 'Clipboard')
    else
      window:copy_to_clipboard(clipboard_text, 'PrimarySelection')
    end
    status.notify(
      window,
      "Copied to Clipboard",
      "Latest " .. #entries .. " input/output entr" .. (#entries == 1 and "y" or "ies") .. " copied.",
      true
    )
  else
    status.notify(window, "No Input/Output Found", "No valid input/output detected in scrollback.", false)
  end
end)

wezterm.on('trigger-copy-latest-lines', function(window, pane)
  local N = 300 -- how many lines to copy
  local text = pane:get_lines_as_text(pane:get_dimensions().scrollback_rows)
  local lines = {}

  for line in (text .. "\n"):gmatch("(.-)\r?\n") do
    table.insert(lines, line)
  end

  -- Drop the blank lines below the cursor so N counts actual output
  while #lines > 0 and not lines[#lines]:match("%S") do
    table.remove(lines)
  end

  if #lines > 0 then
    local first = math.max(1, #lines - N + 1)
    local copied = #lines - first + 1
    local clipboard_text = table.concat(lines, "\n", first, #lines)
    if is_linux then
      window:copy_to_clipboard(clipboard_text, 'Clipboard')
    else
      window:copy_to_clipboard(clipboard_text, 'PrimarySelection')
    end
    status.notify(
      window,
      "Copied to Clipboard",
      "Latest " .. copied .. " line" .. (copied == 1 and "" or "s") .. " copied.",
      true
    )
  else
    status.notify(window, "No Lines Found", "No scrollback lines detected in this pane.", false)
  end
end)

-- Custom key bindings
config.keys = {
  -- Leader is defined as Ctrl-A but this allows it to be sent to programs like vim when pressed twice
  -- bind leader-ctrl-a: wezterm.action.SendKey (pass through to programs like vim)
  { key = 'a', mods = 'LEADER|CTRL', action = wezterm.action.SendKey { key = 'a', mods = 'CTRL' }, },

  -- Copy/vim mode
  -- bind leader-v: act.ActivateCopyMode
  { key = 'v', mods = 'LEADER', action = act.ActivateCopyMode, },
  -- bind leader-f: wezterm.action.Search
  { key = 'f', mods = 'LEADER', action = wezterm.action.Search {CaseInSensitiveString = '' } },
  -- bind leader-ctrl-f: wezterm.action.Search
  { key = 'f', mods = 'LEADER|CTRL', action = wezterm.action.Search {CaseSensitiveString = '' } },
  -- bind leader-alt-f: wezterm.action.Search
  { key = 'f', mods = 'LEADER|ALT', action = wezterm.action.Search {Regex = ''} },

  -- Show tab navigator; similar to listing panes in tmux
  -- bind leader-w: act.ShowTabNavigator
  {
    key = 'w',
    mods = 'LEADER',
    action = act.ShowTabNavigator,
  },

  -- Rename current tab; analagous to command in tmux
  -- bind leader-alt-,: act.PromptInputLine (rename tab)
  {
    key = ',',
    mods = 'LEADER|ALT',
    action = act.PromptInputLine {
      description = 'Enter new name for tab',
      action = wezterm.action_callback(
        function(window, pane, line)
          if line then
            window:active_tab():set_title(line)
          end
        end
      ),
    },
  },

  -- Move to next/previous TAB
  --{
  --    key = 'n',
  --    mods = 'LEADER',
  --    action = act.ActivateTabRelative(1),
  --},
  --{
  --    key = 'p',
  --    mods = 'LEADER',
  --    action = act.ActivateTabRelative(-1),
  --},

  -- Close tab
  -- bind leader-shift-q: act.CloseCurrentTab
  {
    key = 'q',
    mods = 'LEADER|SHIFT',
    action = nvim_server.on_close_tab(act.CloseCurrentTab{ confirm = true }),
  },

  -- ----------------------------------------------------------------
  -- PANES
  --
  -- These are great and get me most of the way to replacing tmux
  -- entirely, particularly as you can use "wezterm ssh" to ssh to another
  -- server, and still retain Wezterm as your terminal there.
  -- ----------------------------------------------------------------

  -- Vertical split
  -- bind leader-enter: act.SplitPane (vertical/right)
  {
    key = 'Enter',
    mods = 'LEADER',
    action = nvim_server.on_new_pane(act.SplitPane {
      direction = 'Right',
      size = { Percent = 50 },
    }),
  },
  -- Horizontal split
  -- bind leader-<: act.SplitPane (horizontal/down)
  {
    key = '<',
    mods = 'LEADER',
    action = nvim_server.on_new_pane(act.SplitPane {
      direction = 'Down',
      size = { Percent = 50 },
    }),
  },
  -- bind leader-h: act.ActivatePaneDirection Left
  { key = "h", mods = "LEADER", action = act.ActivatePaneDirection("Left") },
  -- bind leader-j: act.ActivatePaneDirection Down
  { key = "j", mods = "LEADER", action = act.ActivatePaneDirection("Down") },
  -- bind leader-k: act.ActivatePaneDirection Up
  { key = "k", mods = "LEADER", action = act.ActivatePaneDirection("Up") },
  -- bind leader-l: act.ActivatePaneDirection Right
  { key = "l", mods = "LEADER", action = act.ActivatePaneDirection("Right") },
  -- bind leader-y: act.AdjustPaneSize Left
  { key = 'y', mods = 'LEADER', action = act.AdjustPaneSize { 'Left', 1 }, },
  -- bind leader-u: act.AdjustPaneSize Down
  { key = 'u', mods = 'LEADER', action = act.AdjustPaneSize { 'Down', 1 }, },
  -- bind leader-i: act.AdjustPaneSize Up
  { key = 'i', mods = 'LEADER', action = act.AdjustPaneSize { 'Up', 1 } },
  -- bind leader-o: act.AdjustPaneSize Right
  { key = 'o', mods = 'LEADER', action = act.AdjustPaneSize { 'Right', 1 }, },
  -- bind leader-q: act.CloseCurrentPane
  { key = "q", mods = "LEADER", action = nvim_server.on_close_pane(act.CloseCurrentPane { confirm = false }) },
  -- bind leader-ctrl-q: act.CloseCurrentPane
  { key = "q", mods = "LEADER|CTRL", action = nvim_server.on_close_pane(act.CloseCurrentPane { confirm = false }) },

  -- Swap active pane with another one
  -- bind leader-shift-t: act.PaneSelect (swap with active)
  {
    key = 'T',
    mods = 'LEADER|SHIFT',
    action = act.PaneSelect { mode = "SwapWithActiveKeepFocus" },
  },
  -- Zoom current pane (toggle)
  -- bind leader-z: act.TogglePaneZoomState
  {
    key = 'z',
    mods = 'LEADER',
    action = act.TogglePaneZoomState,
  },
  -- bind leader-shift-f: act.TogglePaneZoomState
  {
    key = 'f',
    mods = 'LEADER|SHIFT',
    action = act.TogglePaneZoomState,
  },
  -- Move to next/previous pane
  --{
  --    key = ';',
  --    mods = 'LEADER',
  --    action = act.ActivatePaneDirection('Prev'),
  --},
  --{
  --    key = 'o',
  --    mods = 'LEADER',
  --    action = act.ActivatePaneDirection('Next'),
  --},

  ---- Attach to muxer
  --{
  --  key = 'a',
  --  mods = 'LEADER',
  --  action = act.AttachDomain 'unix',
  --},

  -- Detach from muxer
  --{
  --  key = 'd',
  --  mods = 'LEADER',
  --  action = act.DetachDomain { DomainName = 'unix' },
  --},

  -- Show list of workspaces
  -- bind leader-s: act.ShowLauncherArgs WORKSPACES
  {
    key = 's',
    mods = 'LEADER',
    action = act.ShowLauncherArgs { flags = 'WORKSPACES' },
  },

  -- Rename current session; analagous to command in tmux
  -- bind leader-alt--: act.PromptInputLine (rename session)
  {
    key = '-',
    mods = 'LEADER|ALT',
    action = act.PromptInputLine {
      description = 'Enter new name for session',
      action = wezterm.action_callback(
        function(window, pane, line)
          if line then
            mux.rename_workspace(
              window:mux_window():get_workspace(),
              line
            )
          end
        end
      ),
    },
  },

  -- Scroll
  -- bind alt-shift-j: wezterm.action.ScrollByLine (down)
  {
    key = 'J',
    mods = 'ALT|SHIFT',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = 'J', mods = 'ALT|SHIFT' } }, pane)
        return
      end
      local agent = agent_in_pane(pane)
      if agent == "claude" then
        -- ~/.claude/keybindings.json maps it to scroll:lineDown, one line per press
        for _ = 1, 3 do
          win:perform_action({ SendKey = { key = 'J', mods = 'ALT|SHIFT' } }, pane)
        end
      elseif agent == "copilot" then
        copilot_scroll(win, pane, 1)
      else
        win:perform_action(wezterm.action.ScrollByLine(1), pane)
      end
    end),
  },
  -- bind alt-shift-k: wezterm.action.ScrollByLine (up)
  {
    key = 'K',
    mods = 'ALT|SHIFT',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = 'K', mods = 'ALT|SHIFT' } }, pane)
        return
      end
      local agent = agent_in_pane(pane)
      if agent == "claude" then
        -- ~/.claude/keybindings.json maps it to scroll:lineUp, one line per press
        for _ = 1, 3 do
          win:perform_action({ SendKey = { key = 'K', mods = 'ALT|SHIFT' } }, pane)
        end
      elseif agent == "copilot" then
        copilot_scroll(win, pane, -1)
      else
        win:perform_action(wezterm.action.ScrollByLine(-1), pane)
      end
    end),
  },

  -- Copying
  -- bind alt-shift-c: wezterm.action.CopyTo ClipboardAndPrimarySelection
  { key = 'C', mods = 'ALT|SHIFT', action = wezterm.action.CopyTo 'ClipboardAndPrimarySelection', },
  -- Old plain paste (keeps trailing newlines):
  --{ key = 'V', mods = 'ALT|SHIFT', action = is_linux and wezterm.action.PasteFrom 'Clipboard' or wezterm.action.PasteFrom 'PrimarySelection' },
  -- bind alt-shift-v: paste the clipboard without trailing newlines
  { key = 'V', mods = 'ALT|SHIFT', action = wezterm.action_callback(paste_clipboard_trimmed) },

  -- Session manager
  -- bind leader-m: wezterm.action.EmitEvent save_session
  {key = "m", mods = "LEADER", action = wezterm.action{EmitEvent = "save_session"}},
  -- bind leader-.: wezterm.action.EmitEvent restore_session
  {key = ".", mods = "LEADER", action = nvim_server.on_new_pane(wezterm.action{EmitEvent = "restore_session"})},
  -- bind leader-shift-s: show the saved session (tmux's when tmux runs in the pane)
  {
    key = 'S',
    mods = 'LEADER|SHIFT',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        -- tmux's prefix + S (see ~/.tmux.conf) shows the tmux-resurrect session
        win:perform_action(act.Multiple { act.SendKey { key = 'a', mods = 'CTRL' }, act.SendString 'S' }, pane)
      else
        wezterm.emit('show_session', win, pane)
      end
    end),
  },
  --{key = "p", mods = "LEADER", action = wezterm.action{EmitEvent = "load_session"}},

  -- Disable default
  -- bind alt-enter: wezterm.action.DisableDefaultAssignment
  { key = 'Enter', mods = 'ALT', action = wezterm.action.DisableDefaultAssignment, },
  -- bind alt-l: wezterm.action.DisableDefaultAssignment
  { key = 'l', mods = 'ALT', action = wezterm.action.DisableDefaultAssignment, },
  -- bind alt-h: wezterm.action.DisableDefaultAssignment
  { key = 'h', mods = 'ALT', action = wezterm.action.DisableDefaultAssignment, },
  -- bind alt-j: wezterm.action.DisableDefaultAssignment
  { key = 'j', mods = 'ALT', action = wezterm.action.DisableDefaultAssignment, },
  -- bind alt-k: wezterm.action.DisableDefaultAssignment
  { key = 'k', mods = 'ALT', action = wezterm.action.DisableDefaultAssignment, },
  -- bind ctrl-shift-n: wezterm.action.DisableDefaultAssignment
  { key = 'N', mods = 'CTRL|SHIFT', action = wezterm.action.DisableDefaultAssignment },
  --{ key = 'C', mods = 'ALT|SHIFT', action = wezterm.action.DisableDefaultAssignment, },

  -- Tabs
  -- bind leader-1: wezterm.action.ActivateTab 0
  { key = "1", mods = "LEADER", action = wezterm.action{ActivateTab=0}, },
  -- bind leader-2: wezterm.action.ActivateTab 1
  { key = "2", mods = "LEADER", action = wezterm.action{ActivateTab=1}, },
  -- bind leader-3: wezterm.action.ActivateTab 2
  { key = "3", mods = "LEADER", action = wezterm.action{ActivateTab=2}, },
  -- bind leader-4: wezterm.action.ActivateTab 3
  { key = "4", mods = "LEADER", action = wezterm.action{ActivateTab=3}, },
  -- bind leader-5: wezterm.action.ActivateTab 4
  { key = "5", mods = "LEADER", action = wezterm.action{ActivateTab=4}, },
  -- bind leader-6: wezterm.action.ActivateTab 5
  { key = "6", mods = "LEADER", action = wezterm.action{ActivateTab=5}, },
  -- bind leader-7: wezterm.action.ActivateTab 6
  { key = "7", mods = "LEADER", action = wezterm.action{ActivateTab=6}, },
  -- bind leader-8: wezterm.action.ActivateTab 7
  { key = "8", mods = "LEADER", action = wezterm.action{ActivateTab=7}, },
  -- bind leader-9: wezterm.action.ActivateTab 8
  { key = "9", mods = "LEADER", action = wezterm.action{ActivateTab=8}, },
  -- bind leader-0: wezterm.action.ActivateTab 9
  { key = "0", mods = "LEADER", action = wezterm.action{ActivateTab=9}, },
  -- bind leader-t: wezterm.action.SpawnTab
  { key = 't', mods = "LEADER", action = nvim_server.on_new_pane(wezterm.action{SpawnTab="DefaultDomain"}), },
  -- bind leader-shift-q: wezterm.action.QuitApplication
  { key = 'q', mods = 'LEADER|SHIFT', action = nvim_server.on_quit(wezterm.action.QuitApplication) },

  -- Reconcile headless nvim servers now and log a breakdown to wez_nvim_log.txt
  -- bind leader-n: nvim_server.sync_now
  {
    key = 'n',
    mods = 'LEADER',
    action = wezterm.action_callback(function(window, _pane)
      nvim_server.sync_now(window)
    end),
  },
  -- Dump the state of tabs/panes/servers to wez_nvim_log.txt, changing nothing
  -- bind leader-r: nvim_server.report
  {
    key = 'r',
    mods = 'LEADER',
    action = wezterm.action_callback(function(window, _pane)
      nvim_server.report(window)
    end),
  },

  -- Seamless wezterm/tmux/vim pane integration
  -- bind alt-h: split_nav Left
  split_nav("h"),
  -- bind alt-j: split_nav Down
  split_nav("j"),
  -- bind alt-k: split_nav Up
  split_nav("k"),
  -- bind alt-l: split_nav Right
  split_nav("l"),
  -- bind alt-y: resize_pane Left
  resize_pane("y"),
  -- bind alt-u: resize_pane Down
  resize_pane("u"),
  -- bind alt-i: resize_pane Up
  resize_pane("i"),
  -- bind alt-o: resize_pane Right
  resize_pane("o"),
  -- bind alt-shift-h: rotate_panes CounterClockwise
  rotate_panes("H", "CounterClockwise"),
  -- bind alt-shift-l: rotate_panes Clockwise
  rotate_panes("L", "Clockwise"),

  -- QuickSelect
  -- shift-ctrl-space is provided by default
  -- https://wezfurlong.org/wezterm/config/default-keys.html
  -- bind alt-shift-space: wezterm.action.QuickSelect
  -- { key = ' ', mods = 'SHIFT|CTRL', action = wezterm.action.QuickSelect },
  { key = ' ', mods = 'ALT|SHIFT', action = wezterm.action.QuickSelect },

  -- For below regex, see test cases: {my_notes_path}/wez_quickselect_test.txt
  -- bind alt-shift-w: wezterm.action.QuickSelectArgs (words)
  {
    key = 'w',
    mods = 'ALT|SHIFT',
    action = wezterm.action.QuickSelectArgs {
      label = 'quickselect words',
      --\S+ for every word without spaces, below also makes sure there's at least 2 chars
      --patterns = {
      --  [[\S{2,}]],
      --},
      -- Same as above but the match stops at the first colon.
      -- \S+? — a non-greedy match of non-space characters
      -- (?=:\d) — a lookahead to ensure the match stops before a colon followed by a digit
      -- | \S{2,} — fallback to match full non-space words of at least 2 characters when the lookahead doesn’t apply
      -- patterns = {
      --   [[\S+?(?=:\d)|\S{2,}]]
      -- }
      -- Same as above but remove leading tmux split char
      --patterns = {
      --  [[[^│\s]\S*?(?=:\d)|[^│\s]\S{2,}]]
      --}
      -- Same as above but remove any trailing > or ' or "
      -- [>"'] → matches a greater-than, double quote, or single quote.
      -- This is inside a lookahead (?=...), so it stops before those characters rather than consuming them.
      patterns = {
        [[[^│\s]\S*?(?=:\d|[>"']|$)|[^│\s]\S{2,}?(?=[>"']|$| )]]
      }
      --action = wezterm.action.QuickSelect
    },
  },

  -- bind alt-shift-e: wezterm.action.QuickSelectArgs (paths)
  {
    key = 'e',
    mods = 'ALT|SHIFT',
    action = wezterm.action.QuickSelectArgs {
      label = 'quickselect paths',
      --patterns = {
      --  [[(?:[-._~/a-zA-Z0-9])*/(?:[-._~/a-zA-Z0-9]*)]],
      --  [[[a-zA-Z]:\\(?:[-._a-zA-Z0-9\\ ]+)]],
      --},
      patterns = {
        -- Unix-style paths (including #, $, + and spaces)
        [[(?:[-._~#+/a-zA-Z0-9$])*/(?:[-._~#+/a-zA-Z0-9$]*)]],
        -- Windows-style paths (including #, $, + and spaces)
        [[[a-zA-Z]:[/\\]+(?:[-._#$:+~a-zA-Z0-9/\\ ]+)]],
        [[\\\\seusers\.*\.com[/\\](?:[-._#$:+~a-zA-Z0-9/\\ ]+)]],
        [[\\\\seusers\.*\.com[/\\]+(?:[-._#$:+~a-zA-Z0-9/\\ ]+)]],
        [[\$env:[a-zA-Z_][a-zA-Z0-9_]*[\\/]+(?:[-._~#+/a-zA-Z0-9$]*)]],
      },
    },
  },

  -- Customizing QuickSelect
  -- https://wezfurlong.org/wezterm/config/lua/keyassignment/QuickSelectArgs.html
  -- bind alt-shift-o: wezterm.action.QuickSelectArgs (open url)
  {
    --key = ' ',
    --mods = 'SHIFT|CTRL',
    key = 'o',
    mods = 'ALT|SHIFT',
    action = wezterm.action.QuickSelectArgs {
      label = 'open url',
      patterns = {
        'https?://\\S+',
      },
      action = wezterm.action_callback(function(window, pane)
        local url = window:get_selection_text_for_pane(pane)
        url = url:gsub(',', '')
        wezterm.log_info('opening: ' .. url)
        --pane:paste(url)
        wezterm.open_with(url)
      end),
    },
  },

  -- Make ctrl-tab cycle tabs / windows for both wezterm and tmux
  -- bind ctrl-tab: act.ActivateTabRelative (next, with tmux support)
  {
    key = "Tab",
    mods = "CTRL",
    --action = wezterm.action.Multiple({
    --  act.ActivateTabRelative(1),
    --  wezterm.action.SendKey({ key = "Tab", mods = "CTRL" }),
    --}),
    action = wezterm.action_callback(function(window, pane)
      -- With several wezterm tabs open, cycle those instead of tmux windows
      if is_tmux(pane) and #window:mux_window():tabs() == 1 then
        --wezterm.action.SendKey({ key = "Tab", mods = "CTRL" })
        local success, stdout, stderr = wezterm.run_child_process({"tmux", "next-window"})
        if not success then
          wezterm.log_error("Failed to switch tmux window: " .. (stderr or "unknown error"))
        end
      else
        invalidate_git_cache()
        window:perform_action(act.ActivateTabRelative(1), pane)
      end
    end),
  },

  --{
  --  key = "Tab",
  --  mods = "CTRL|SHIFT",
  --  action = wezterm.action.Multiple({
  --    act.ActivateTabRelative(-1),
  --    --wezterm.action.SendKey({ key = "Tab", mods = "CTRL|SHIFT" }),
  --  }),
  --},
  -- Fix for debian...
  -- bind ctrl-shift-tab: act.ActivateTabRelative (previous, with tmux support)
  {
    key = "Tab",
    mods = "CTRL|SHIFT",
    action = wezterm.action_callback(function(window, pane)
      -- With several wezterm tabs open, cycle those instead of tmux windows
      if is_tmux(pane) and #window:mux_window():tabs() == 1 then
        local success, stdout, stderr = wezterm.run_child_process({"tmux", "previous-window"})
        if not success then
          wezterm.log_error("Failed to switch tmux window: " .. (stderr or "unknown error"))
        end
      else
        invalidate_git_cache()
        window:perform_action(act.ActivateTabRelative(-1), pane)
        --window:perform_action(act.SendKey({ key = "Tab", mods = "CTRL|SHIFT" }), pane)
      end
    end),
  },

  --{
  --  key = 'L',
  --  mods = 'ALT|CTRL',
  --  action = wezterm.action_callback(function(window, pane)
  --    local scrollback = pane:get_lines_as_text()
  --    window:copy_to_clipboard(scrollback)
  --    status.notify(window, "WezTerm", "Copied all scrollback and output", true)
  --  end),
  --},
  -- wezterm cli can also be used, for example:
  -- wezterm cli get-text --start-line -10000 > wez_text.txt
  -- https://wezfurlong.org/wezterm/cli/cli/get-text.html
  -- bind alt-ctrl-l: copy latest input/output (wezterm or tmux)
  {
    key = 'L',
    mods = 'ALT|CTRL',
    --action = act.EmitEvent 'trigger-vim-with-scrollback',
    --action = act.EmitEvent 'trigger-vim-with-scrollback-copy-latest',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = 'l', mods = 'ALT|CTRL' } }, pane)
      else
        wezterm.emit('trigger-vim-with-scrollback-copy-latest', win, pane)
      end
    end),
  },
  -- bind alt-ctrl-k: copy latest N input/output (wezterm or tmux)
  {
    key = 'K',
    mods = 'ALT|CTRL',
    --action = act.EmitEvent 'trigger-copy-latest-n',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = 'k', mods = 'ALT|CTRL' } }, pane)
      else
        wezterm.emit('trigger-copy-latest-n', win, pane)
      end
    end),
  },
  -- bind alt-ctrl-j: copy latest 300 lines of this pane (wezterm or tmux)
  {
    key = 'J',
    mods = 'ALT|CTRL',
    action = wezterm.action_callback(function(win, pane)
      if is_tmux(pane) then
        win:perform_action({ SendKey = { key = 'j', mods = 'ALT|CTRL' } }, pane)
      else
        wezterm.emit('trigger-copy-latest-lines', win, pane)
      end
    end),
  },
}

-- Read dir path and start a split pane
local function split_to_directory_with_delay(win, pane)
  local userprofile = os.getenv("HOME") or os.getenv("USERPROFILE")
  local file_path = userprofile .. "/new_wez_dir.txt"
  -- Otherwise the dir of last time is opened when vim finds no path or is slow
  os.remove(file_path)

  -- Save dir under cursor into file in vim...
  win:perform_action({
    SendKey = { key = "w", mods = "CTRL" },
  }, pane)
  win:perform_action({
    SendKey = { key = "d" },
  }, pane)

  wezterm.sleep_ms(500)

  -- Open the saved dir in wezterm pane
  if DEBUG_MESSAGES then
    print("file_path:" .. file_path)
    status.notify(win, "WezTerm Notification", "file_path: " .. file_path, true)
  end

  local file = io.open(file_path, "r")
  if not file then
    if DEBUG_MESSAGES then
      wezterm.log_info("File not found: " .. file_path)
    end
    status.notify(win, "WezTerm Notification", "File not found: " .. file_path, false)
    return
  end

  -- Read dir path from file
  local directory = file:read("*line")
  file:close()

  -- Validate path
  -- Might be in: %TEMP%\wezterm.log or /tmp/wezterm.log
  -- https://wezfurlong.org/wezterm/troubleshooting.html
  if directory and directory ~= "" then --and wezterm.path.exists(directory) then
    if DEBUG_MESSAGES then
      wezterm.log_info("Splitting to directory: " .. directory)
      status.notify(win, "WezTerm Notification", "Splitting to dir: " .. directory, true)
    end

    local command = {
      cwd = directory
    }

    win:perform_action(
      wezterm.action.SplitPane {
        direction = "Right",
        size = { Percent = 50 },
        command = command
        -- command = { cwd = directory }
      },
      pane
    )
    nvim_server.panes_added(win)
  elseif DEBUG_MESSAGES then
    wezterm.log_info("Invalid directory path: " .. (directory or "nil"))
    status.notify(win, "WezTerm Notification", "Invalid directory path: " .. (directory or "nil"), false)
  end
end

-- bind leader-d: split_to_directory_with_delay
table.insert(config.keys, {
  key = "d",
  mods = "LEADER",
  action = wezterm.action_callback(split_to_directory_with_delay),
})

-- Turns a pane cwd URI into a plain path. The OSC 7 payload is a URI, so a dir
-- like C:/Users/jonas/dev/cs/BloogBot arrives percent-encoded (%23) and has
-- to be decoded here, or everything below looks at a path that does not exist.
-- cwd_uri.file_path is not usable for those dirs: wezterm decodes the payload
-- before parsing it, so the '#' opens a URL fragment and file_path comes back
-- cut short ("/C:/Users/jonas/dev/c"). tostring() keeps the whole path.
local function path_from_cwd_uri(cwd_uri)
  -- Strip the scheme and the host; the host is the machine name, so matching
  -- one by name only worked on the machine it was written for
  local cwd = tostring(cwd_uri):gsub("^file://[^/]*", "")
  cwd = cwd:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  cwd = cwd:gsub("^/([A-Za-z]:)", "%1") -- handle /C: on Windows
  return cwd
end

-- Title used for every notification raised from open_github_repo
local GITHUB_NOTIFY_TITLE = "WezTerm Notification"
-- The status line has no room for a full git error, so they are cut down
local MAX_STATUS_ERROR_LEN = 60
-- Browsers the repo can be opened in, in order of preference; the first one
-- found running is used. linux_processes are the names ps reports (comm, cut
-- to 15 chars), linux_commands what is looked up on PATH to launch it, and
-- windows_process the image name tasklist reports, which "start" also resolves
-- through App Paths since browser installers rarely put themselves on PATH
local GITHUB_BROWSERS = {
  { name = "firefox",  linux_processes = { "firefox", "firefox-esr", "firefox-bin" },
    linux_commands = { "firefox", "firefox-esr" },                 windows_process = "firefox.exe" },
  { name = "chrome",   linux_processes = { "chrome" },
    linux_commands = { "google-chrome", "google-chrome-stable" },  windows_process = "chrome.exe" },
  { name = "chromium", linux_processes = { "chromium", "chromium-browse" },
    linux_commands = { "chromium", "chromium-browser" } },
  { name = "edge",     linux_processes = { "msedge" },
    linux_commands = { "microsoft-edge", "microsoft-edge-stable" }, windows_process = "msedge.exe" },
  { name = "brave",    linux_processes = { "brave" },
    linux_commands = { "brave-browser", "brave" },                 windows_process = "brave.exe" },
  { name = "vivaldi",  linux_processes = { "vivaldi-bin" },
    linux_commands = { "vivaldi" },                                windows_process = "vivaldi.exe" },
  { name = "opera",    linux_processes = { "opera" },
    linux_commands = { "opera" },                                  windows_process = "opera.exe" },
}

-- Full path of a command on PATH, or nil
local function find_on_path(command)
  for dir in (os.getenv("PATH") or ""):gmatch("[^:]+") do
    local candidate = dir .. "/" .. command
    local file = io.open(candidate, "r")
    if file then
      file:close()
      return candidate
    end
  end
  return nil
end

-- Set of running process names, lowercased; one process listing covers every
-- browser instead of one pgrep/tasklist per browser on the gui thread
local function running_processes()
  local args = is_linux and { "ps", "-A", "-o", "comm=" } or { "tasklist", "/NH", "/FO", "CSV" }
  local success, stdout = wezterm.run_child_process(args)
  local running = {}
  if not success or not stdout then
    return running
  end
  for line in stdout:gmatch("[^\r\n]+") do
    -- tasklist CSV rows start with the quoted image name: "firefox.exe","1234",...
    local name = is_linux and line:gsub("^%s+", ""):gsub("%s+$", "") or line:match('^"([^"]+)"')
    if name then
      running[name:lower()] = true
    end
  end
  return running
end

-- Launch command for the first preferred browser that is running, plus its
-- name, or nil when none is
local function running_browser_command(url)
  local running = running_processes()
  for _, browser in ipairs(GITHUB_BROWSERS) do
    if is_linux then
      for _, process in ipairs(browser.linux_processes) do
        if running[process] then
          for _, command in ipairs(browser.linux_commands) do
            local path = find_on_path(command)
            if path then
              return { path, url }, browser.name
            end
          end
        end
      end
    elseif browser.windows_process and running[browser.windows_process] then
      return { "cmd.exe", "/c", "start", "", browser.windows_process, url }, browser.name
    end
  end
  return nil
end

-- First line of a git error, short enough for the status line
local function short_error(text, fallback)
  local message = ((text or ""):match("^[^\r\n]*") or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if message == "" then
    message = fallback or ""
  end
  if #message > MAX_STATUS_ERROR_LEN then
    message = message:sub(1, MAX_STATUS_ERROR_LEN) .. "…"
  end
  return message
end

-- github needs everything that is not URL-safe escaped in a path, or a
-- directory like c#/my_web_wow cuts the link short at the '#'
local function url_encode_path(path)
  return (path:gsub("[^A-Za-z0-9%-._~/]", function(char)
    return string.format("%%%02X", string.byte(char))
  end))
end

-- Runs git in a directory and returns its output, or nil plus the error.
-- Going through cmd.exe ("cd /d <dir> & git ...") cannot report failure: when
-- the cd fails, cmd still runs git in whatever directory the child inherited
-- and returns that output with exit code 0, so a path git never saw is
-- reported as some unrelated repository instead of as an error.
local function git_in(cwd, ...)
  -- gsub also returns the replacement count, and a call in the last slot of a
  -- table constructor expands every value it returns, so the count would end
  -- up in the argument list as a stray "0"
  local args = { "git", "--no-optional-locks", "-C", (cwd:gsub("\\", "/")) }
  for _, arg in ipairs({ ... }) do
    table.insert(args, arg)
  end

  local success, stdout, stderr = wezterm.run_child_process(args)

  -- Debug
  if DEBUG_MESSAGES then
    log_to_file(string.format("git_in: %s -> success=%s stdout=[%s] stderr=[%s]",
      table.concat(args, " "), tostring(success), tostring(stdout), tostring(stderr)))
  end

  local out = (stdout or ""):gsub("%s+$", "")
  if not success or out == "" then
    return nil, stderr
  end
  return out
end

-- Open the github repo, on the branch checked out here, in a running browser
local function open_github_repo(win, pane)
  local cwd_uri = pane:get_current_working_dir()
  if not cwd_uri then
    if DEBUG_MESSAGES then
      wezterm.log_error("Failed to determine current working directory.")
    end
    status.notify(win, GITHUB_NOTIFY_TITLE, "Failed to determine current working directory.", false)
    return
  end

  local cwd = path_from_cwd_uri(cwd_uri)

  if is_tmux(pane) then
    -- If tmux, use: tmux display -p -F "#{pane_current_path}"
    local success, stdout = wezterm.run_child_process({"tmux", "display", "-p", "-F", "#{pane_current_path}"})
    if success and stdout ~= nil and stdout ~= "" then
      cwd = stdout:gsub("[\r\n]+$", "")
    end
  end

  -- Debug
  if DEBUG_MESSAGES then
    log_to_file(cwd)
  end
  -- see file:
  --vim $env:USERPROFILE/wez_log.txt
  -- or:
  --vim $HOME/wez_log.txt

  local remote, remote_error = git_in(cwd, "remote", "get-url", "origin")
  if not remote then
    status.notify(win, GITHUB_NOTIFY_TITLE,
      "No git remote: " .. short_error(remote_error, cwd), false)
    return
  end

  local branch, branch_error = git_in(cwd, "rev-parse", "--abbrev-ref", "HEAD")
  -- A detached HEAD reports "HEAD"; the commit itself works in a tree URL
  if branch == "HEAD" then
    branch, branch_error = git_in(cwd, "rev-parse", "HEAD")
  end
  if not branch then
    status.notify(win, GITHUB_NOTIFY_TITLE,
      "No git branch: " .. short_error(branch_error, cwd), false)
    return
  end

  -- git@github.com:user/repo.git and ssh://git@github.com/user/repo both have
  -- to become https://github.com/user/repo before the branch is appended
  local remote_url = remote
    :gsub("^ssh://git@", "https://")
    :gsub("^git@([^:]+):", "https://%1/")
    :gsub("^(https?://)[^/]*@", "%1") -- no user or token in the browser's history
    :gsub("%.git$", "")
  -- Where the pane sits inside the repo, so a subdirectory opens at that
  -- subdirectory instead of at the repo root. It is empty at the repo root,
  -- which git_in reports as a failure; the repo is known good by this point,
  -- so an empty answer is the only thing that can be behind it
  local subdir = git_in(cwd, "rev-parse", "--show-prefix")
  subdir = subdir and (subdir:gsub("/$", ""))

  local github_url = remote_url .. "/tree/" .. url_encode_path(branch)
  if subdir then
    github_url = github_url .. "/" .. url_encode_path(subdir)
  end

  -- Debug
  if DEBUG_MESSAGES then
    log_to_file("github_url: " .. github_url)
  end

  -- background_child_process returns right away; run_child_process would block
  -- the gui thread until the browser exits, which is the whole session when it
  -- was not already running
  local browser_command, browser_name = running_browser_command(github_url)
  if browser_command then
    wezterm.background_child_process(browser_command)
  else
    -- No known browser running: leave it to the system default browser
    browser_name = "default browser"
    wezterm.open_with(github_url)
  end

  -- Debug
  if DEBUG_MESSAGES then
    log_to_file("github browser: " .. browser_name)
  end

  local repo = remote_url:match("([^/]+)$") or remote_url
  if subdir then
    repo = repo .. "/" .. subdir
  end
  status.notify(win, GITHUB_NOTIFY_TITLE, "Opening " .. repo .. " @ " .. branch, true)
end

-- bind leader-g: open_github_repo
table.insert(config.keys, {
  key = "g",
  mods = "LEADER",
  action = wezterm.action_callback(open_github_repo),
})

-- Show / hide the Claude Code usage on the status line (see claude_usage.lua);
-- hidden also means the worker stops fetching it
-- bind leader-c: claude_usage.toggle
table.insert(config.keys, {
  key = "c",
  mods = "LEADER",
  action = wezterm.action_callback(function(win, _pane)
    claude_usage.toggle(win)
  end),
})

-- Free text from {my_notes_path}/status_msg.txt on the status line, hidden until
-- toggled. The file is read on every status tick while shown, so edits show up
-- by themselves; nothing is drawn if it is missing or blank.
local STATUS_MSG_FILE = "status_msg.txt"
local STATUS_MSG_COLOR = "#d3869b"
local STATUS_MSG_SEPARATOR = "  "

local function status_msg_segments()
  local notes_dir = os.getenv("my_notes_path")
  -- wezterm.GLOBAL keeps the toggle across config reloads
  if not wezterm.GLOBAL.status_msg_visible or not notes_dir then
    return {}
  end
  local file = io.open(notes_dir .. "/" .. STATUS_MSG_FILE, "r")
  if not file then
    return {}
  end
  local text = file:read("*a") or ""
  file:close()

  -- Drop a UTF-8 BOM and put everything on one line
  text = text:gsub("^\239\187\191", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if text == "" then
    return {}
  end
  return {
    { Foreground = { Color = STATUS_MSG_COLOR } },
    { Text = text },
    "ResetAttributes",
    { Text = STATUS_MSG_SEPARATOR },
  }
end

-- Show / hide the text from status_msg.txt on the status line
-- bind leader-M: toggle status_msg.txt
table.insert(config.keys, {
  key = "M",
  mods = "LEADER|SHIFT",
  action = wezterm.action_callback(function(win, pane)
    wezterm.GLOBAL.status_msg_visible = not wezterm.GLOBAL.status_msg_visible
    -- Redraw now instead of on the next tick
    wezterm.emit("update-right-status", win, pane)
  end),
})

-- Show a mocked failed Claude Code notification, then a finished one, to see
-- how they look on the status line (see claude.lua)
-- bind leader-C: claude.demo
table.insert(config.keys, {
  key = "C",
  mods = "LEADER|SHIFT",
  action = wezterm.action_callback(function(win, pane)
    claude.demo(win, pane)
  end),
})

-- Bring out / put away the OpenWhip style whip cursor: it follows the mouse,
-- left click cracks it and knocks the text it hits about (on screen only),
-- right click swaps the lash over to the other side of the handle (it hangs to
-- the left by default; config.whip_cursor = { side = "Right" } changes that).
-- Like smear_cursor only the custom wezterm build knows about it, so it is
-- guarded by the flag that only that build sets. config.whip_cursor = { ... }
-- tweaks it; the defaults are made for gruvbox dark.
-- bind leader-W: act.ToggleWhipCursor
if wezterm.has_whip_cursor then
  table.insert(config.keys, {
    key = "W",
    mods = "LEADER|SHIFT",
    action = wezterm.action.ToggleWhipCursor,
  })
end

-- Swap the whip's lash over to the other side of the handle, as right click
-- does. Newer than the rest of the whip, and builds of the fork from before it
-- set has_whip_cursor too, so it is guarded by has_action instead.
-- bind leader-alt-w: act.SwapWhipCursorSide
if wezterm.has_action("SwapWhipCursorSide") then
  table.insert(config.keys, {
    key = "w",
    mods = "LEADER|ALT",
    action = wezterm.action.SwapWhipCursorSide,
  })
end

-- Show the running build's version and commit. All three variants bake
-- `<commit date>-<commit time>-<8 char hash>` into wezterm.version (the Rust
-- wezterm-version/build.rs, WecTerm's src/wezterm_version/CMakeLists.txt), so
-- that is the commit the running binary was built from. The Rust fork and
-- WecTerm also compare it with the HEAD of the checkout the binary lives in.
local VERSION_NOTIFY_TITLE = "WezTerm Version"
local VERSION_NOTIFY_MS = 8000

local function git_in(dir, ...)
  local ok, success, stdout = pcall(wezterm.run_child_process, { "git", "-C", dir, ... })
  if ok and success and stdout then
    return (stdout:gsub("%s+$", ""))
  end
  return nil
end

local function show_version(win, _pane)
  local name = is_wecterm and "WecTerm" or (is_rust_fork and "WezTerm fork" or "WezTerm")
  local stamp, commit = wezterm.version:match("^(.*)%-(%x+)$")
  local function notify(message, ok)
    status.notify(win, VERSION_NOTIFY_TITLE, message, ok, nil, VERSION_NOTIFY_MS)
  end
  if not commit then
    notify(name .. " " .. wezterm.version .. " (no commit in the version)", "warning")
    return
  end
  local built = name .. " " .. stamp .. " @ " .. commit
  if not (is_wecterm or is_rust_fork) then
    notify(built, true)
    return
  end

  -- target/release (fork) and build-*/bin (WecTerm) sit inside the checkout
  local repo = git_in(wezterm.executable_dir, "rev-parse", "--show-toplevel")
  local head = repo and git_in(repo, "rev-parse", "HEAD")
  if not head then
    notify(built .. ", no git checkout at " .. wezterm.executable_dir, "warning")
    return
  end
  local branch = git_in(repo, "rev-parse", "--abbrev-ref", "HEAD") or "?"
  local head_desc = head:sub(1, #commit) .. " (" .. branch .. ")"
  if head:sub(1, #commit) == commit then
    notify(built .. ", up to date with " .. head_desc, true)
    return
  end
  local behind = tonumber(git_in(repo, "rev-list", "--count", commit .. "..HEAD") or "")
  local ahead = tonumber(git_in(repo, "rev-list", "--count", "HEAD.." .. commit) or "")
  if not behind or not ahead then
    notify(built .. ", commit not in the repo, HEAD is " .. head_desc, "warning")
    return
  end
  local parts = {}
  if behind > 0 then table.insert(parts, behind .. " behind") end
  if ahead > 0 then table.insert(parts, ahead .. " ahead of") end
  notify(built .. ", " .. table.concat(parts, ", ") .. " HEAD " .. head_desc, "warning")
end

-- bind leader-V: show_version
table.insert(config.keys, {
  key = "V",
  mods = "LEADER|SHIFT",
  action = wezterm.action_callback(show_version),
})

--config.default_gui_startup_args = { 'connect', 'unix' }
if wezterm.target_triple == 'x86_64-pc-windows-msvc' or wezterm.target_triple == 'x86_64-pc-windows-gnu' then
  --config.default_prog = { 'pwsh.exe', '-NoLogo' }
  -- -NoLogo: without the banner the cursor is still on the first row when
  -- gui-startup maximizes the window, which sidesteps the rewrap bug that put
  -- the prompt's first letter at the end of the row above (wezterm #7994,
  -- fixed by PR #8021). Switch back once every build has that fix.
  --config.default_prog = { 'powershell.exe' }
  config.default_prog = { 'powershell.exe', '-NoLogo' }

  wezterm.on('gui-startup', function(cmd)
    -- Background worker for the keychron/ahk swap and the nvim server check;
    -- it makes sure only one copy runs, however many wezterms are started
    bg_status.start()

    -- allow `wezterm start -- something` to affect what we spawn
    -- in our initial window
    local spawn = cmd or {}
    spawn.workspace = 'coding'

    ---- Set a workspace for coding on a current project
    ---- Top pane is for the editor, bottom pane is for the build tool
    --local project_dir = wezterm.home_dir .. '/wezterm'
    --local tab, build_pane, window = mux.spawn_window {
    --  workspace = 'coding',
    --  cwd = project_dir,
    --  args = args,
    --}
    --local editor_pane = build_pane:split {
    --  direction = 'Top',
    --  size = 0.6,
    --  cwd = project_dir,
    --}
    ---- may as well kick off a build in that pane
    --build_pane:send_text 'cargo build\n'

    ---- A workspace for interacting with a local machine that
    ---- runs some docker containners for home automation
    ----local tab, pane, window = mux.spawn_window {
    ----  workspace = 'automation',
    ----  args = { 'ssh', 'vault' },
    ----}

    ---- We want to startup in the coding workspace
    --mux.set_active_workspace 'coding'

    -- Try to attach...
    -- Check if the workspace 'coding' exists
    --local workspace_name = 'coding'
    --local existing_workspace = false
    --for _, workspace in ipairs(mux.get_workspaces()) do
    --  if workspace == workspace_name then
    --    existing_workspace = true
    --    break
    --  end
    --end

    --if existing_workspace then
    --    window = mux.attach_workspace(workspace_name)
    --else

    --local unix = mux.get_domain("unix")
    --mux.set_default_domain(unix)
    --unix:attach()
    --mux.set_active_workspace 'coding'

    --local code_root_dir = os.getenv("code_root_dir")
    --local full_path = code_root_dir .. "/dev/cpp"
    ----local tab1, pane, window = mux.spawn_window(cmd or {})
    local tab1, pane, window = mux.spawn_window(spawn)
    window:gui_window():maximize()
    --tab1:set_title("one - pwsh")

    --local code_root_dir = "~/"
    --local tab2, second_pane, _ = window:spawn_tab { cwd = code_root_dir, workspace = 'coding' }
    --tab2:set_title("two - pwsh")
    --local tab3, third_pane, _ = window:spawn_tab { cwd = "C:\\", workspace = 'coding' }
    --tab3:set_title("three - pwsh")
    ----third_pane:send_text ".cdc\n"
    --local tab4, fourth_pane, _ = window:spawn_tab { cwd = "~/", workspace = 'coding' }
    --tab4:set_title("four - pwsh")
    ----fourth_pane:send_text ".cdp\n"

    --tab1:activate()
    --end

    --session_manager.restore_state(window)
  end)
end

wezterm.on("format-tab-title", function(tab)
  -- Percent-decode through the shared helper: a dir like C:/Users/jonas/dev/cs/BloogBot
  -- arrives as C%23 in the OSC 7 URI and was shown that way in the tab. The leading
  -- slash is dropped so the home-dir match below (which also drops it) still works.
  local new_title = path_from_cwd_uri(tab.active_pane.current_working_dir):gsub("^/", "")
  -- Normalize slashes
  new_title = new_title:gsub("\\", "/")
  new_title = new_title:gsub("//+", "/")
  -- Drop a trailing slash (the cwd on Linux ends in one), a drive root like C:/ kept
  new_title = new_title:gsub("([^:/])/$", "%1")

  -- Replace home dir with ~
  local home = is_linux and os.getenv("HOME") or os.getenv("USERPROFILE")
  if home then
    home = home:gsub("\\", "/")
    home = home:gsub("^/", "")

    if new_title == home then
      new_title = "~/"
    elseif new_title:sub(1, #home + 1) == home .. "/" then
      new_title = "~/" .. new_title:sub(#home + 2)
    end
  end

  if not TAB_TITLE_FULL_PATH and new_title ~= "~/" then
    new_title = new_title:match("([^/]+)/?$") or new_title
  end

  -- The name given with leader-alt-, comes first
  if tab.tab_title and tab.tab_title ~= "" then
    new_title = tab.tab_title
  end

  new_title = " " .. new_title .. " "

  -- Claude Code / GitHub Copilot: robot icon while a finished response hasn't been visited
  -- yet, a dead robot in the warning color when it ended on an API error
  local claude_icon, claude_icon_color = claude.tab_icon(tab)

  --local max_title_len = 20 -- If use_fancy_tab_bar
  local max_title_len = TAB_MAX_WIDTH - (claude_icon and claude.icon_width or 0)
  local min_title_len = 12

  if wezterm.column_width(new_title) > max_title_len then
    --new_title = ".." .. new_title:sub(-(max_title_len-3)) -- If use_fancy_tab_bar
    -- Cut by columns, not bytes: half an "å" is an error, and wezterm then draws its own title
    new_title = " …" .. wezterm.truncate_left(new_title, max_title_len-3)
  end

  -- Pad and center if too short. The width is in columns (#new_title counted
  -- bytes), the Claude icon is centered along with the path, and the leading
  -- and trailing spaces are left out (the padding takes their place).
  local pad_left = ""
  local content = (new_title:gsub("^ ", ""):gsub(" $", ""))
  local content_width = wezterm.column_width((claude_icon or "") .. content)
  if content_width < min_title_len then
    local pad_total = min_title_len - content_width
    pad_left  = string.rep(" ", math.floor(pad_total / 2))
    new_title = content .. string.rep(" ", pad_total - #pad_left)
  else
    -- Leading space in front of the Claude icon too
    pad_left, new_title = " ", content .. " "
  end

  if claude_icon and claude_icon_color then
    return {
      { Text = pad_left },
      { Foreground = { Color = claude_icon_color } },
      { Text = claude_icon },
      'ResetAttributes',
      { Text = new_title },
    }
  end

  if claude_icon then
    new_title = claude_icon .. new_title
  end

  return {
    { Text = pad_left .. new_title }
  }
end)

-- Testing right-status: https://wezfurlong.org/wezterm/config/lua/window/set_right_status.html
--wezterm.on('update-right-status', function(window, pane)
--  local date = wezterm.strftime '%Y-%m-%d %H:%M:%S'
--  -- Make it italic and underlined
--  window:set_right_status(wezterm.format {
--    { Attribute = { Underline = 'Single' } },
--    { Attribute = { Italic = true } },
--    { Text = date },
--  })
--end)

--wezterm.on("update-right-status", function(window, pane)
--  local cwd_uri = tostring(pane:get_current_working_dir())
--
--  local cwd = cwd_uri:gsub("file://ornf", "")
--  cwd = cwd:gsub("file://", "")
--  cwd = cwd:gsub("^/([A-Za-z]:)", "%1")
--
--  local git_branch = nil
--  local is_windows = wezterm.target_triple:find("windows") ~= nil
--
--  if cwd then
--    local git_cmd
--    if is_windows then
--      git_cmd = string.format(
--        'cd "%s"; git rev-parse --abbrev-ref HEAD 2>$null',
--        cwd:gsub("\\", "/")
--      )
--    else
--      git_cmd = string.format(
--        "cd '%s' && git rev-parse --abbrev-ref HEAD 2>/dev/null",
--        cwd
--      )
--    end
--
--    local success, stdout, stderr = wezterm.run_child_process({
--      is_windows and "powershell" or "bash",
--      is_windows and "-Command" or "-c",
--      git_cmd,
--    })
--
--    if success and stdout and stdout:match("%S") then
--      git_branch = stdout:gsub("%s+$", "") -- Trim trailing whitespace
--    end
--  end
--
--  local right_status = git_branch or wezterm.hostname()
--
--  window:set_right_status(wezterm.format({
--    { Text = right_status },
--  }))
--end)

wezterm.on("update-right-status", function(window, pane)
  -- Claude Code markers; this event is also what expires status messages
  claude.poll(window, pane)
  -- Starts the headless nvim server job / fills the pool on the first tick
  nvim_server.poll(window)
  -- Starts the background worker on the first tick (see bg_status.lua); its
  -- last result is only read from the state file below, never computed here
  bg_status.poll(window)
  -- Tells the worker to keep fetching the Claude usage while it is shown
  claude_usage.poll(window)

  -- status_msg.txt, Claude usage, then the worker's icons (nvim / keyboard)
  local function worker_segments()
    local segments = claude_usage.segments()
    for _, segment in ipairs(bg_status.segments()) do
      table.insert(segments, segment)
    end
    -- First, so a long text is what gets cut off when the bar is full
    for i, segment in ipairs(status_msg_segments()) do
      table.insert(segments, i, segment)
    end
    return segments
  end

  local cwd_uri = pane:get_current_working_dir()
  if not cwd_uri then
    status.render(window, worker_segments())
    return
  end

  -- Normalize cwd from file:// URI
  local cwd = path_from_cwd_uri(cwd_uri)

  local is_windows = wezterm.target_triple:find("windows") ~= nil

  local git_branch = nil
  -- Base color: in sync
  --local branch_color = "green"
  --local branch_color = "#689d6a"
  --local branch_color = "#8ec07c"
  local branch_color = "#98971a"

  if cwd and #cwd > 0 then
    local cached = git_cache[cwd]
    local now = os.time()

    if cached and not git_cache_force_next and (now - cached.time) < git_cache_ttl then
      git_branch = cached.branch
      branch_color = cached.color
      -- For debugging (add c suffix if the branch comes from cached):
      --git_branch = git_branch and (git_branch .. " c") or nil
    else
      git_cache_force_next = false

      -- run_child_process blocks the gui thread, so nothing that runs here
      -- may be slow. Going through a shell meant spawning a powershell.exe
      -- that loads the whole profile first (~1.3s per tick, every
      -- git_cache_ttl seconds, per window) - which is what made a freshly
      -- opened pane sit at the powershell banner. "git -C" needs no shell
      -- at all (~0.1s), and --no-optional-locks keeps it from touching the
      -- index, so it can never block on an index.lock held by a git command
      -- running in a pane.
      local success, stdout, stderr = wezterm.run_child_process({
        "git", "--no-optional-locks", "-C", cwd:gsub("\\", "/"),
        "status", "--porcelain", "-b",
      })

      if success and stdout and stdout:match("%S") then
        local first_line, rest = stdout:match("([^\n]*)\n?(.*)")
        first_line = first_line or ""
        rest = rest or ""

        local branch = first_line:gsub("^## ", "")
        branch = branch:gsub("^No commits yet on ", "")
        branch = branch:gsub("%.%.%..*$", "") -- strip remote "...origin/main"
        branch = branch:gsub(" .*$", "") -- strip " [ahead 1]" etc
        git_branch = branch ~= "" and branch or nil

        local has_changes = rest:match("%S") ~= nil

        -- Remote state overrides base color
        if first_line:find("diverged") then
          --branch_color = "magenta"
          branch_color = "#b16286"
        elseif first_line:find("behind") then
          --branch_color = "red"
          branch_color = "#cc241d"
        elseif first_line:find("ahead") then
          --branch_color = "cyan"
        --branch_color = "#83a598"
          branch_color = "#458588"
        end

        if has_changes then
          --branch_color = "yellow"
          branch_color = "#fabd2f"
        end
      end

      git_cache[cwd] = { branch = git_branch, color = branch_color, time = now }
    end
  end

  -- Worker output (Claude usage, nvim servers / keyboard) goes in front of the
  -- branch
  local segments = worker_segments()

  if git_branch then
    table.insert(segments, { Foreground = { Color = branch_color } })
    table.insert(segments, { Text = git_branch })
  else
    -- Not a git repo: show hostname in default color
    table.insert(segments, { Text = wezterm.hostname() })
  end
  if is_windows then
    table.insert(segments, { Text = " " })
  end

  -- Draw/expire status messages in front of the branch (see status.lua)
  status.render(window, segments)
end)

-- Return config to wezterm
return config
