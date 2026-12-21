-- Which models the AI providers offer, put below the cursor line: :PrintAiModels runs the user's
-- print_all_models.py ({my_notes_path}/scripts/gpt/gpt), :PrintAiModelsByRequest [provider] asks
-- one provider's API itself (openai by default; claude, chat-gpt, gemini, google-ai ... are read
-- as the provider they name) and puts its model ids on one comma-separated line. The API key goes
-- to curl on stdin, never on its command line (B63), every page of the list is read, and a failed
-- request is reported instead of written into the buffer.
local command = require('nvconf.core.command').command
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

local SCRIPT = 'scripts/gpt/gpt/print_all_models.py' -- relative to $my_notes_path
local SCRIPT_TIMEOUT_MS = 2 * 60 * 1000 -- the script asks three providers
local REQUEST_TIMEOUT_MS = 30 * 1000
local MAX_PAGES = 20
local DEFAULT_PROVIDER = 'openai'
-- curl reads the headers from stdin (-H @-): the key is never on a command line `ps` shows
local CURL = { 'curl', '-sS', '-H', '@-' }

---@class nvconf.ai.Provider
---@field keys string[] env vars holding its API key, the first set one is used
---@field url string the models endpoint, asking for the largest page
---@field headers string[] the key's header (%s) first
---@field list string the field holding the models
---@field id string a model's id field
---@field next? fun(d: table): string? the query that asks for the next page, nil on the last one

---@type table<string, nvconf.ai.Provider>
M.PROVIDERS = {
  openai = {
    keys = { 'OPENAI_API_KEY' },
    url = 'https://api.openai.com/v1/models',
    headers = { 'Authorization: Bearer %s' },
    list = 'data',
    id = 'id',
  },
  anthropic = {
    keys = { 'ANTHROPIC_API_KEY' },
    url = 'https://api.anthropic.com/v1/models?limit=1000',
    headers = { 'x-api-key: %s', 'anthropic-version: 2023-06-01' },
    list = 'data',
    id = 'id',
    next = function(d)
      return d.has_more and d.last_id and ('&after_id=' .. d.last_id) or nil
    end,
  },
  googleai = {
    keys = { 'GEMINI_API_KEY', 'GOOGLE_API_KEY' },
    url = 'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000',
    headers = { 'x-goog-api-key: %s' },
    list = 'models',
    id = 'name',
    next = function(d)
      return d.nextPageToken and ('&pageToken=' .. d.nextPageToken) or nil
    end,
  },
}
local PROVIDER_NAMES = { 'openai', 'anthropic', 'googleai' }

local MSG_NO_SCRIPT = "Error: The script file '%s' does not exist."
local MSG_SCRIPT_FAILED = 'Error: %s failed (exit %d): %s'
local MSG_NO_KEY = 'Error: %s is not set.'
local MSG_UNKNOWN = "Error: Unknown provider. Use 'openai', 'anthropic', or 'googleai'."
local MSG_FETCH = 'Error fetching models: %s'
local MSG_PARSE = 'Error parsing JSON response.'

---A provider name as typed -> the one it means: lower case, no - or _; *gpt* is openai, claude
---anthropic, *google* or gemini googleai.
---@param name string
---@return string
function M.normalize(name)
  local n = name:lower():gsub('[-_]', '')
  if n:find('gpt', 1, true) then
    return 'openai'
  elseif n == 'claude' then
    return 'anthropic'
  elseif n:find('google', 1, true) or n == 'gemini' then
    return 'googleai'
  end
  return n
end

---Puts lines below the cursor line.
---@param lines string[]
local function put(lines)
  vim.api.nvim_put(lines, 'l', true, true)
end

---:PrintAiModels: the script's output below the cursor line.
function M.print_from_script()
  local script = paths.join(paths.roots().my_notes_path or paths.roots().home, SCRIPT)
  if not paths.is_file(script) then
    log.error(MSG_NO_SCRIPT:format(script))
    return
  end
  local res = platform.run({ 'python', script }, { timeout = SCRIPT_TIMEOUT_MS })
  if not res.ok then
    local why = platform.split_lines(res.stderr)
    log.error(MSG_SCRIPT_FAILED:format(vim.fs.basename(script), res.code, why[#why] or ''))
    return
  end
  put(res.lines)
end

---One page of a provider's model list, or nil and why not.
---@param p nvconf.ai.Provider
---@param key string
---@param url string
---@return table?, string?
local function fetch(p, key, url)
  local headers = { p.headers[1]:format(key) }
  vim.list_extend(headers, vim.list_slice(p.headers, 2))
  log.debug('curl command: ' .. table.concat(CURL, ' ') .. ' ' .. url .. ' (headers on stdin)')
  local res = platform.run(vim.list_extend(vim.deepcopy(CURL), { url }), { stdin = table.concat(headers, '\n') .. '\n', timeout = REQUEST_TIMEOUT_MS })
  if not res.ok then
    return nil, vim.trim(res.stderr ~= '' and res.stderr or res.stdout)
  end
  log.debug(function()
    return 'Raw response:\n' .. res.stdout
  end)
  local ok, d = pcall(vim.json.decode, res.stdout, { luanil = { object = true, array = true } })
  if not ok or type(d) ~= 'table' then
    return nil, nil
  end
  if d.error then -- an HTTP error still exits 0 with curl -s: its JSON says what went wrong
    return nil, type(d.error) == 'table' and (d.error.message or vim.inspect(d.error)) or tostring(d.error)
  end
  if type(d[p.list]) ~= 'table' then
    return nil, nil
  end
  return d
end

---:PrintAiModelsByRequest [provider]: the provider's model ids, comma-separated, below the cursor.
---@param name? string
function M.print_by_request(name)
  local provider = M.normalize((name and name ~= '') and name or DEFAULT_PROVIDER)
  log.debug('provider arg: ' .. provider)
  local p = M.PROVIDERS[provider]
  if not p then
    log.error(MSG_UNKNOWN)
    return
  end
  local key
  for _, var in ipairs(p.keys) do
    key = key or paths.env(var)
  end
  if not key then
    log.error(MSG_NO_KEY:format(table.concat(p.keys, ' or ')))
    return
  end
  local models, url = {}, p.url
  for _ = 1, MAX_PAGES do
    local d, err = fetch(p, key, url)
    if not d then
      log.error(err and MSG_FETCH:format(err) or MSG_PARSE)
      return
    end
    for _, m in ipairs(d[p.list]) do
      table.insert(models, m[p.id])
    end
    local more = p.next and p.next(d)
    if not more then
      break
    end
    url = p.url .. more
  end
  put({ table.concat(models, ', ') })
end

function M.setup()
  command('PrintAiModels', M.print_from_script, { desc = "Put the output of my_notes' print_all_models.py below the cursor line" })
  command('PrintAiModelsByRequest', function(a)
    M.print_by_request(a.args)
  end, {
    nargs = '?',
    complete = function(lead)
      return vim.tbl_filter(function(n)
        return vim.startswith(n, lead:lower())
      end, PROVIDER_NAMES)
    end,
    desc = "Put a provider's model ids (openai, anthropic, googleai; default openai) below the cursor line",
  })
end

return M
