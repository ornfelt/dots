-- wezterm --config-file <this dir>/run.lua
local wezterm = require 'wezterm'
package.path = wezterm.config_dir .. '/?.lua;' .. package.path
return assert(loadfile(wezterm.config_dir .. '/.wezterm.lua'))()
