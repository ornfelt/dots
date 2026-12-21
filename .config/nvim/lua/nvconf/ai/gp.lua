-- gp.nvim, the AI keys' plugin with AiMode gp (nvconf.ai, the default): its setup and the command
-- each AI action runs. Loaded by the first AI key in gp mode or the first :Gp* command.
local M = {}

M.PLUGIN = 'gp.nvim'
-- gp works on its command's range: a key from visual mode runs the command on '<,'> (B58)
M.takes_range = true

---@type table<string, string> nvconf.ai action -> command
M.commands = {
  edit = 'GpAppend',
  explain = 'GpTabnew',
  summarize = 'GpVnew',
  rewrite = 'GpRewrite',
  docstring = 'GpImplement',
  tests = 'GpChatRespond',
  optimize = 'GpNextAgent',
  readability = 'GpChatNew',
  chat = 'GpChatToggle',
  request = 'GpNew',
}

-- gp ships its ollama provider off and pointed at /api/chat; Ollama's OpenAI-compatible endpoint
-- takes gp's payload and stream as they are
local OLLAMA_ENDPOINT = 'http://localhost:11434/v1/chat/completions'

---On load (the spec's config): the OpenAI key from $OPENAI_API_KEY and the local Ollama on.
function M.setup()
  require('gp').setup({
    openai_api_key = vim.env.OPENAI_API_KEY,
    providers = {
      ollama = { disable = false, endpoint = OLLAMA_ENDPOINT },
    },
  })
end

return M
