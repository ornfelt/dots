-- A local model asked with plain curl: the whole buffer is the prompt and the answer continues the
-- cursor line (more lines go below it). llama.cpp's /completion (:Llm, :LlmStream) or Ollama's
-- /api/generate (:Ollama, :OllamaStream, an optional model name); where each server is: see
-- nvconf.ai.endpoint. The streamed answers go to the buffer and the spot the request started
-- from, tracked by an extmark, whatever buffer is current when a piece arrives (B59). No answer:
-- "<server> is sleeping... <url>" is written instead.
local command = require('nvconf.core.command').command
local endpoint = require('nvconf.ai.endpoint')
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')

local M = {}

local NAMESPACE = 'nvconf.ai.llm'
local OLLAMA_MODEL = 'llama3.2' -- :Ollama / :OllamaStream without an argument
local LLAMA_OPTIONS = { -- llama.cpp's sampling
  temp = 0.72,
  top_k = 100,
  top_p = 0.73,
  repeat_penalty = 1.100000023841858,
  n_predict = 256,
  stop = { '\n\n\n' },
}
-- a blocking request (:Llm, :Ollama) gives up after this long
local REQUEST_TIMEOUT_MS = 5 * 60 * 1000
-- -N: no output buffering, so the tokens come as they arrive
local CURL = { 'curl', '-k', '-sS', '-N', '-X', 'POST', '-H', 'Content-Type: application/json', '-d', '@-' }
local SSE_DATA = '^data:%s*(.+)$' -- a server-sent event line of llama.cpp's stream
local SSE_DONE = '[DONE]'
local MSG_SLEEPING = '%s is sleeping... %s'
local MSG_EXIT = '%s: curl exited with code %d'
local MSG_NO_CURL = '%s: failed to start curl job'

---The text of a llama.cpp answer: its own { content }, an OpenAI completion { choices[1].text } or
---a chat completion { choices[1].message.content }; Ollama's { response }.
---@param decoded table?
---@return string?
function M.text_of(decoded)
  if type(decoded) ~= 'table' then
    return nil
  end
  local first = type(decoded.choices) == 'table' and decoded.choices[1] or nil
  return decoded.content
    or decoded.response
    or (type(first) == 'table' and (first.text or (type(first.message) == 'table' and first.message.content)))
    or nil
end

---@param text string
---@return table?
local function decode(text)
  local ok, value = pcall(vim.json.decode, text, { luanil = { object = true, array = true } })
  return ok and value or nil
end

---A writer that continues a buffer's line with text (pieces of an answer; a newline starts a new
---line below), at the end of what it wrote last: an extmark follows edits above it and stays in
---that buffer when another one is current (B59). close() drops the mark.
---@param buf integer
---@param row integer 0-based
---@return fun(text: string) write, fun() close
function M.writer(buf, row)
  local ns = vim.api.nvim_create_namespace(NAMESPACE)
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
  local mark = vim.api.nvim_buf_set_extmark(buf, ns, row, #line, {})
  local function write(text)
    if text == '' or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    local pos = vim.api.nvim_buf_get_extmark_by_id(buf, ns, mark, {})
    -- the mark moves right as text is put at it: the next piece goes after this one
    vim.api.nvim_buf_set_text(buf, pos[1], pos[2], pos[1], pos[2], vim.split(text, '\n', { plain = true }))
  end
  local function close()
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_del_extmark(buf, ns, mark)
    end
  end
  return write, close
end

---@class nvconf.ai.Request
---@field server nvconf.ai.Server
---@field label string the message prefix (the old function names: llm, llm_stream, ...)
---@field body table the JSON payload but prompt and stream
---@field stream boolean
---@field parse fun(line: string): string? the text a line of the answer adds (stream)

---@param r nvconf.ai.Request
---@return string url, string payload, fun(text: string) write, fun() close
local function prepare(r)
  local url = endpoint.url(r.server)
  log.debug(('%s url: %s'):format(r.label, url))
  local buf = vim.api.nvim_get_current_buf()
  local prompt = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n')
  local body = vim.tbl_extend('force', r.body, { prompt = prompt, stream = r.stream })
  local write, close = M.writer(buf, vim.api.nvim_win_get_cursor(0)[1] - 1)
  return url, vim.json.encode(body), write, close
end

---Asks and waits for the whole answer (nvim waits too).
---@param r nvconf.ai.Request
local function ask(r)
  local url, payload, write, close = prepare(r)
  local res = platform.run(vim.list_extend(vim.deepcopy(CURL), { url }), { stdin = payload, timeout = REQUEST_TIMEOUT_MS })
  write(M.text_of(decode(res.stdout)) or MSG_SLEEPING:format(r.server.name, url))
  close()
end

---Asks without waiting; the answer is written as it comes.
---@param r nvconf.ai.Request
local function stream(r)
  local url, payload, write, close = prepare(r)
  local got = false
  platform.run_async(vim.list_extend(vim.deepcopy(CURL), { url }), {
    stdin = payload,
    on_output = function(lines)
      for _, line in ipairs(lines) do
        local text = line ~= '' and r.parse(line)
        if text and text ~= '' then
          got = true
          write(text)
        end
      end
    end,
    on_stderr = function(lines)
      for _, line in ipairs(lines) do
        if line ~= '' then
          log.debug(('%s stderr: %s'):format(r.label, line))
        end
      end
    end,
  }, function(res)
    if not got then
      write(MSG_SLEEPING:format(r.server.name, url))
    end
    close()
    if res.code < 0 then -- not started: no curl
      log.warn(MSG_NO_CURL:format(r.label) .. ': ' .. res.stderr)
    elseif res.code ~= 0 then
      log.warn(MSG_EXIT:format(r.label, res.code))
    end
  end)
end

---llama.cpp's stream: "data: {json}" events (or plain JSON lines from servers that send those).
---@param line string
---@return string?
local function parse_llama(line)
  local json = line:match(SSE_DATA) or (line:match('^%s*{') and line)
  if not json or json == SSE_DONE then
    return nil
  end
  return M.text_of(decode(json))
end

---Ollama's stream: one JSON object a line, the text in response; an error is written as text.
---@param line string
---@return string?
local function parse_ollama(line)
  local d = decode(line)
  if not d then
    return nil
  end
  local text = type(d.response) == 'string' and d.response or ''
  if type(d.error) == 'string' and d.error ~= '' then
    text = text .. 'ollama error: ' .. d.error
  end
  return text
end

---@param streamed boolean
---@return nvconf.ai.Request
local function llama(streamed)
  return {
    server = endpoint.LLAMA,
    label = streamed and 'llm_stream' or 'llm',
    body = LLAMA_OPTIONS,
    stream = streamed,
    parse = parse_llama,
  }
end

---@param model? string
---@param streamed boolean
---@return nvconf.ai.Request
local function ollama(model, streamed)
  return {
    server = endpoint.OLLAMA,
    label = streamed and 'ollama_stream' or 'ollama',
    body = { model = (model and model ~= '') and model or OLLAMA_MODEL },
    stream = streamed,
    parse = parse_ollama,
  }
end

---:Llm: the buffer to llama.cpp, the answer at the cursor (blocking).
function M.llm()
  ask(llama(false))
end

---:LlmStream: the same, streamed.
function M.llm_stream()
  stream(llama(true))
end

---:Ollama [model]: the buffer to Ollama (default llama3.2), the answer at the cursor (blocking).
---@param model? string
function M.ollama(model)
  ask(ollama(model, false))
end

---:OllamaStream [model]: the same, streamed.
---@param model? string
function M.ollama_stream(model)
  stream(ollama(model, true))
end

function M.setup()
  command('Llm', M.llm, { desc = 'Ask llama.cpp: the buffer is the prompt, the answer continues the cursor line (waits for it)' })
  command('LlmStream', M.llm_stream, { desc = 'Ask llama.cpp: the buffer is the prompt, the answer streams in at the cursor line' })
  command('Ollama', function(a)
    M.ollama(a.args)
  end, { nargs = '?', desc = 'Ask Ollama [model] (default llama3.2): the buffer is the prompt, the answer at the cursor (waits)' })
  command('OllamaStream', function(a)
    M.ollama_stream(a.args)
  end, { nargs = '?', desc = 'Ask Ollama [model] (default llama3.2): the buffer is the prompt, the answer streams in' })
  command('LocalIP', function()
    print('Local IPv4: ' .. endpoint.local_ipv4(true))
  end, { desc = "Print this machine's IPv4 address the local model servers default to, and how it was found" })
end

return M
