-- Where the local model servers are. The LlamaUrl / OllamaUrl settings name a server: empty or
-- "local" means this machine's own IPv4 address (the LAN-facing one, so a server bound to it is
-- found as well as one on all addresses), a value with a / is the whole url, anything else a host
-- or host:port that gets the server's usual port (unless it has one, B62) and path. Resolved on
-- every request, so a changed setting counts at once.
--
--   local endpoint = require('nvconf.ai.endpoint')
--   endpoint.url(endpoint.LLAMA)               -- http://192.168.1.20:8080/completion
--   endpoint.url(endpoint.OLLAMA)              -- http://192.168.1.20:11434/api/generate
--   endpoint.url(endpoint.LLAMA, { path = '' }) -- http://192.168.1.20:8080 (model.nvim's base url)
--   endpoint.local_ipv4()                      -- '192.168.1.20', 'linux/ip addr'
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')
local settings = require('nvconf.settings')

local M = {}

---@class nvconf.ai.Server
---@field name string the server's name in messages
---@field setting string the setting that overrides where it is
---@field port integer its usual port
---@field path string the endpoint the config posts to

---@type nvconf.ai.Server
M.LLAMA = { name = 'llama', setting = 'LlamaUrl', port = 8080, path = '/completion' }
---@type nvconf.ai.Server
M.OLLAMA = { name = 'ollama', setting = 'OllamaUrl', port = 11434, path = '/api/generate' }

local LOCAL_WORD = 'local'
local LOOPBACK = '127.0.0.1'
local URL = 'http://%s:%d%s'
local URL_WITH_PORT = 'http://%s%s'
local IPV4 = '^%d+%.%d+%.%d+%.%d+$'
local HOST_PORT = '^[^:/]+:%d+$'
-- a public address to route towards: no packet is sent, the kernel only picks the source address
local ROUTE_PROBE = '1.1.1.1'
local UDP_PROBE = '8.8.8.8'

-- Windows: the host name's first IPv4 that is not loopback or link-local (169.254.*)
local PS_SCRIPT = [[
$hostEntry = [System.Net.Dns]::GetHostEntry([System.Net.Dns]::GetHostName());
foreach ($addr in $hostEntry.AddressList) {
  if ($addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
    $ipStr = $addr.IPAddressToString
    if ($ipStr -ne '127.0.0.1' -and $ipStr -notlike '169.254.*') {
      Write-Output $ipStr
      break
    }
  }
}
]]
-- any OS: the source address of a UDP socket "connected" to a public address
local PY_SCRIPT = ("import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.connect(('%s',80)); print(s.getsockname()[0]); s.close()"):format(UDP_PROBE)

---@param text string?
---@return string?
local function ipv4(text)
  text = vim.trim(text or '')
  return text:match(IPV4) and text or nil
end

---Linux: the first IPv4 of `ip addr` that is not a loopback one, in interface order.
---@return string?
local function from_ip_addr()
  for _, line in ipairs(platform.run({ 'ip', '-4', '-o', 'addr', 'show' }).lines) do
    local ip = line:match('inet (%d+%.%d+%.%d+%.%d+)/')
    if ip and not ip:match('^127%.') then
      return ip
    end
  end
end

---Linux: the source address of the default route.
---@return string?
local function from_ip_route()
  local out = platform.run({ 'ip', '-4', 'route', 'get', ROUTE_PROBE }).stdout
  return ipv4(out:match(' src (%d+%.%d+%.%d+%.%d+)'))
end

-- the ways tried, in order: { how, OS gate (nil: any), lookup }
local LOOKUPS = {
  {
    'windows/.NET DNS HostEntry',
    'is_windows',
    function()
      return ipv4(platform.run({ 'powershell', '-NoProfile', '-NonInteractive', '-Command', PS_SCRIPT }).stdout)
    end,
  },
  { 'linux/ip addr', 'is_linux', from_ip_addr },
  { 'linux/ip route get src', 'is_linux', from_ip_route },
  {
    'python/udp route trick',
    nil,
    function()
      return ipv4(platform.run({ platform.PYTHON, '-c', PY_SCRIPT }).stdout)
    end,
  },
}

---This machine's IPv4 address and the way it was found; 127.0.0.1 ('default') when no way works.
---trace prints which way answered (:LocalIP).
---@param trace? boolean
---@return string ip, string how
function M.local_ipv4(trace)
  local ip, how = LOOPBACK, 'default'
  for _, l in ipairs(LOOKUPS) do
    if l[2] == nil or platform[l[2]] then
      local found = l[3]()
      if found then
        ip, how = found, l[1]
        break
      end
    end
  end
  if trace then
    print(('get_local_ipv4: %s (branch: %s)'):format(ip, how))
  end
  return ip, how
end

---The url of a server's endpoint, from its setting (see the top of the file).
---@param server nvconf.ai.Server
---@param opts? { path?: string } another path ('' for the base url)
---@return string
function M.url(server, opts)
  local path = opts and opts.path or server.path
  local override = vim.trim(settings.get(server.setting) or '')
  if override == '' or override:lower() == LOCAL_WORD then
    local ip = M.local_ipv4()
    log.debug('resolve_url local ip: ' .. ip)
    return URL:format(ip, server.port, path)
  end
  if override:find('/', 1, true) then
    return override
  end
  if override:match(HOST_PORT) then
    return URL_WITH_PORT:format(override, path)
  end
  return URL:format(override, server.port, path)
end

return M
