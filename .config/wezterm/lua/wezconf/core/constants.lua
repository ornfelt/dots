-- Names shared by more than one module. A value only one module uses lives at the top of it.
local M = {}

-- The namespace dir under lua/, also the title of messages that have no better one
M.NAMESPACE = 'wezconf'

-- Gruvbox, plus the two purples / blues that are not in it
M.colors = {
  bg_soft = '#3c3836',
  red = '#cc241d',
  green = '#98971a',
  aqua = '#689d6a',
  aqua_bright = '#8ec07c',
  blue = '#458588',
  blue_bright = '#83a598',
  orange_bright = '#fe8019',
  yellow_bright = '#fabd2f',
  purple = '#b16286',
  purple_bright = '#d3869b',
  gray = '#665c54',
  gray_light = '#928374',
  purple_deep = '#7e56c2', -- the wezterm website's
}

-- Environment variables read by more than one module or set by the tests
M.env = {
  STATE_DIR = 'WEZCONF_STATE_DIR', -- replaces ~/.wezterm (the tests)
  EXPORT = 'WEZCONF_EXPORT', -- a file to write the list of keys to (core/export.lua)
  NOTES_DIR = 'my_notes_path', -- the my_notes repo
}

M.events = {
  STATUS = 'update-right-status', -- about once a second per window
}

return M
