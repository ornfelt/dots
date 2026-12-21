-- model.nvim, behind <M--> (nvconf.ai): one prompt, zephyr, for a llama.cpp server that runs a
-- Zephyr model (the input in Zephyr's chat template, stopping at </s>). The server's url is
-- resolved on each request from LlamaUrl, else this machine's address (B62: it was fixed at start
-- and LlamaUrl never reached it). Loaded by the first <M--> or the first :M / :Model* command.
local endpoint = require('nvconf.ai.endpoint')

local M = {}

M.PLUGIN = 'model.nvim'
M.PROMPT = 'zephyr'

local SYSTEM_DEFAULT = 'You are a helpful assistant'
local STOP = '</s>'

---The zephyr prompt: the input (the selection, else the buffer) in Zephyr's template; the
---command's argument, if any, is the system message.
---@param input string
---@param context { args: string? }
---@return table
local function build(input, context)
  local system = (context.args and context.args ~= '') and context.args or SYSTEM_DEFAULT
  return {
    prompt = '<|system|>' .. system .. '\n' .. STOP .. '\n<|user|>\n' .. input .. STOP .. '\n<|assistant|>',
    stop = { STOP },
  }
end

---On load (the spec's config).
function M.setup()
  local llamacpp = require('model.providers.llamacpp')
  -- llama.cpp's provider with the url filled in when the request is made
  local provider = {
    request_completion = function(handlers, params, options)
      local opts = vim.tbl_extend('force', options or {}, { url = endpoint.url(endpoint.LLAMA, { path = '' }) })
      return llamacpp.request_completion(handlers, params, opts)
    end,
  }
  require('model').setup({
    prompts = {
      [M.PROMPT] = { provider = provider, builder = build },
    },
  })
end

return M
