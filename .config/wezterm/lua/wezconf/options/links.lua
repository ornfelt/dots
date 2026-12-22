-- What counts as a link in the output, and what quick select offers.
-- https://wezfurlong.org/wezterm/hyperlinks.html, https://wezfurlong.org/wezterm/quickselect.html
local wezterm = require('wezterm')

local M = {}

-- "user/repo", in quotes (as plugin managers' configs have it), opens on GitHub. Without the quotes
-- every path like src/main would be a link.
local GITHUB_REPO = {
  regex = [["([\w\d][-\w\d]+)/([-\w\d\.]+)"]],
  format = 'https://www.github.com/$1/$2',
}

-- A file name with an extension, with or without a path: test.txt, /path/to/init.lua
local FILE_NAME = [=[[^\s]+\.[a-zA-Z0-9]+]=]

---@param config table
function M.apply(config)
  config.hyperlink_rules = wezterm.default_hyperlink_rules()
  table.insert(config.hyperlink_rules, GITHUB_REPO)
  config.quick_select_patterns = { FILE_NAME }
end

return M
