-- Opens web pages in a browser that is running, so a link doesn't start another one.
local wezterm = require('wezterm')
local platform = require('wezconf.core.platform')
local process = require('wezconf.core.process')
local text = require('wezconf.core.text')

local M = {}

M.DEFAULT_NAME = 'default browser'

---@class wezconf.Browser
---@field name string
---@field processes string[] # Linux: as ps has them, cut to 15 characters
---@field commands string[] # Linux: how it may be called on PATH
---@field exe string? # Windows: its process; also how "start" finds it, as browsers aren't on PATH there

-- In order of preference
---@type wezconf.Browser[]
local BROWSERS = {
  {
    name = 'firefox',
    processes = { 'firefox', 'firefox-esr', 'firefox-bin' },
    commands = { 'firefox', 'firefox-esr' },
    exe = 'firefox.exe',
  },
  {
    name = 'chrome',
    processes = { 'chrome' },
    commands = { 'google-chrome', 'google-chrome-stable' },
    exe = 'chrome.exe',
  },
  {
    name = 'chromium',
    processes = { 'chromium', 'chromium-browse' },
    commands = { 'chromium', 'chromium-browser' },
  },
  {
    name = 'edge',
    processes = { 'msedge' },
    commands = { 'microsoft-edge', 'microsoft-edge-stable' },
    exe = 'msedge.exe',
  },
  { name = 'brave', processes = { 'brave' }, commands = { 'brave-browser', 'brave' }, exe = 'brave.exe' },
  { name = 'vivaldi', processes = { 'vivaldi-bin' }, commands = { 'vivaldi' }, exe = 'vivaldi.exe' },
  { name = 'opera', processes = { 'opera' }, commands = { 'opera' }, exe = 'opera.exe' },
}

local LIST_PROCESSES = {
  linux = { 'ps', '-A', '-o', 'comm=' },
  windows = { 'tasklist', '/NH', '/FO', 'CSV' },
}

--- The names of all running processes, lower case. One list for every browser: asking for each
--- would block the window that many times.
---@return table<string, boolean>
local function running_processes()
  local _, stdout = process.run(LIST_PROCESSES[platform.os])
  local running = {}
  for line in stdout:gmatch('[^\r\n]+') do
    -- tasklist: "firefox.exe","1234",...
    local name = platform.is_windows and line:match('^"([^"]+)"') or text.trim(line)
    running[name:lower()] = true
  end
  return running
end

---@param names string[]
---@param test fun(name: string): any
---@return any # the first answer that isn't nil or false
local function first(names, test)
  for _, name in ipairs(names) do
    local answer = test(name)
    if answer then
      return answer
    end
  end
end

--- How to open a URL in a browser that is running; nil when it isn't.
---@param browser wezconf.Browser
---@param running table<string, boolean>
---@param url string
---@return string[]?
local function command_for(browser, running, url)
  if platform.is_windows then
    return browser.exe and running[browser.exe] and { 'cmd.exe', '/c', 'start', '', browser.exe, url } or nil
  end
  local is_running = first(browser.processes, function(name)
    return running[name]
  end)
  local path = is_running and first(browser.commands, process.on_path)
  return path and { path, url } or nil
end

--- Opens a URL in the system's default browser.
---@param url string
function M.open_default(url)
  wezterm.open_with(url)
end

--- Opens a URL in the first preferred browser that is running, else in the default one.
---@param url string
---@return string name
function M.open(url)
  local running = running_processes()
  for _, browser in ipairs(BROWSERS) do
    local command = command_for(browser, running, url)
    if command then
      process.run_background(command) -- run would wait until the browser closes
      return browser.name
    end
  end
  M.open_default(url)
  return M.DEFAULT_NAME
end

return M
