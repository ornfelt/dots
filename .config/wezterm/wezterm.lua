-- The whole config is lua/wezconf/. Its dir comes first on package.path, so any copy of this dir
-- runs its own modules: wezterm --config-file <copy>/wezterm.lua
local wezterm = require('wezterm')

local lua_dir = wezterm.config_dir .. '/lua/'
package.path = lua_dir .. '?.lua;' .. lua_dir .. '?/init.lua;' .. package.path

return require('wezconf').build()
