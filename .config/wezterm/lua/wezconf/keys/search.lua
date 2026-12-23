-- Finding text: copy mode, searches, quick select.
local wezterm = require('wezterm')
local browsers = require('wezconf.adapters.browsers')
local log = require('wezconf.core.log')
local map = require('wezconf.core.map')
local text = require('wezconf.core.text')

local M = {}

local act, mods = wezterm.action, map.mods

-- What quick select offers. Examples of what each should match: {my_notes_path}/wez_quickselect_test.txt
--
-- A word: up to a colon with a number after it (file.lua:12), a > or a quote. It never starts with
-- tmux's border │. Words of one or two letters are left out, unless one of these ends them.
local WORDS = { [[[^│\s]\S*?(?=:\d|[>"']|$)|[^│\s]\S{2,}?(?=[>"']|$| )]] }
local PATHS = {
  [[(?:[-._~#+/a-zA-Z0-9$])*/(?:[-._~#+/a-zA-Z0-9$]*)]], -- /usr/bin, src/main.c
  [[[a-zA-Z]:[/\\]+(?:[-._#$:+~a-zA-Z0-9/\\ ]+)]], -- C:\dir with spaces
  [[\\\\[-.a-zA-Z0-9]+[/\\]+(?:[-._#$:+~a-zA-Z0-9/\\ ]+)]], -- \\server\share
  [[\$env:[a-zA-Z_][a-zA-Z0-9_]*[\\/]+(?:[-._~#+/a-zA-Z0-9$]*)]], -- $env:APPDATA/dir
}
local URLS = { [[https?://\S+]] }

-- A closing bracket at the end of a URL belongs to it when it was opened there: /wiki/Lua_(language)
local OPENING = { [')'] = '(', [']'] = '[', ['}'] = '{' }
local PUNCTUATION = '[%.,;:!%?\'"`>]'

---@param url string
---@param char string
---@return integer
local function count(url, char)
  return select(2, url:gsub('%' .. char, ''))
end

--- A URL without what the sentence around it put at its end: a comma, a quote, a bracket.
---@param url string
---@return string
function M.trim_url(url)
  while url ~= '' do
    local last = url:sub(-1)
    local opening = OPENING[last]
    local extra = last:match(PUNCTUATION) or opening and count(url, last) > count(url, opening)
    if not extra then
      break
    end
    url = url:sub(1, -2)
  end
  return url
end

--- A search that starts with the selected text. Without one wezterm brings back the tab's last
--- search, with its own kind of match; CTRL+r in the search changes that.
---@param kind 'CaseInSensitiveString'|'CaseSensitiveString'|'Regex'
local function search(kind)
  return function(window, pane)
    local selected = text.first_line(window:get_selection_text_for_pane(pane))
    if kind == 'Regex' then
      selected = text.escape_regex(selected)
    end
    window:perform_action(act.Search({ [kind] = selected }), pane)
  end
end

---@param window table
---@param pane table
local function open_selected_url(window, pane)
  local url = M.trim_url(window:get_selection_text_for_pane(pane))
  log.info('opening ' .. url)
  browsers.open_default(url)
end

function M.setup()
  map.key('v', mods.LEADER, act.ActivateCopyMode, { desc = 'Copy mode: select with vim keys' })
  map.key('f', mods.LEADER, search('CaseInSensitiveString'), { desc = 'Search, upper and lower case alike' })
  map.key('f', mods.LEADER_CTRL, search('CaseSensitiveString'), { desc = 'Search, case sensitive' })
  map.key('f', mods.LEADER_ALT, search('Regex'), { desc = 'Search with a regular expression' })

  map.key(' ', mods.ALT_SHIFT, act.QuickSelect, { desc = 'Quick select: copy a link, a file name, a hash, ...' })
  map.key('w', mods.ALT_SHIFT, act.QuickSelectArgs({ label = 'quickselect words', patterns = WORDS }), {
    desc = 'Quick select: copy a word',
  })
  map.key('e', mods.ALT_SHIFT, act.QuickSelectArgs({ label = 'quickselect paths', patterns = PATHS }), {
    desc = 'Quick select: copy a path',
  })
  map.key(
    'o',
    mods.ALT_SHIFT,
    act.QuickSelectArgs({ label = 'open url', patterns = URLS, action = map.callback('open url', open_selected_url) }),
    { desc = 'Quick select: open a URL in the default browser' }
  )
end

return M
