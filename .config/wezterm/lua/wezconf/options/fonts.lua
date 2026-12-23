-- The text font, and the sizes of the status line's icons.
--
-- The icons are glyphs of wezterm's bundled nerd font, scaled to fit next to the text. The status
-- line is part of the retro tab bar, which uses the terminal font, and wezterm can only scale a
-- whole font. So the nerd font is named as the fallback, once for normal text and once for each
-- text style that marks an icon:
--
--   normal       every other icon    ICON_SCALE
--   italic       the keyboard icon   KEYBOARD_ICON_SCALE
--   italic, dim  the vim icon        VIM_ICON_SCALE
--
-- The nerd font keeps its normal style in the italic rules, so no icon is slanted, and Regular
-- weight in the dim one, so it isn't faded. Text itself looks as with wezterm's default rules.
-- wezterm adds its own fallback fonts (emoji, ...) and its rules for bold and dim after these.
local wezterm = require('wezterm')
local settings = require('wezconf.core.settings')

local M = {}

local TEXT_FONT = 'JetBrains Mono' -- wezterm's default, named so the fallback can follow it
local ICON_FONT = 'Symbols Nerd Font Mono'
local ICON_SCALE = 0.8 -- 1.0 is the font's own size
-- Small enough that the space after them looks about as wide as the one in front
local KEYBOARD_ICON_SCALE = 0.75
local VIM_ICON_SCALE = 0.75

---@param config table
function M.apply(config)
  config.font_size = settings.get('font_size')
  config.warn_about_missing_glyphs = false
  config.adjust_window_size_when_changing_font_size = false

  config.font = wezterm.font_with_fallback({
    TEXT_FONT,
    { family = ICON_FONT, scale = ICON_SCALE },
  })
  config.font_rules = {
    {
      intensity = 'Normal',
      italic = true,
      font = wezterm.font_with_fallback({
        { family = TEXT_FONT, style = 'Italic' },
        { family = ICON_FONT, style = 'Normal', scale = KEYBOARD_ICON_SCALE },
      }),
    },
    {
      intensity = 'Half',
      italic = true,
      font = wezterm.font_with_fallback({
        { family = TEXT_FONT, weight = 'Light', style = 'Italic' },
        { family = ICON_FONT, weight = 'Regular', style = 'Normal', scale = VIM_ICON_SCALE },
      }),
    },
  }
end

return M
