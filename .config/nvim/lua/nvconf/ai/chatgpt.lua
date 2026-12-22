-- ChatGPT.nvim, the AI keys' plugin with AiMode chatgpt (nvconf.ai): its setup and the command
-- each AI action runs. Loaded by the first AI key in chatgpt mode or the first :ChatGPT* command.
local M = {}

M.PLUGIN = 'ChatGPT.nvim'
-- it finds a selection itself (it reads the '< '> marks): a key from visual mode runs the
-- command with visual mode still on and no range
M.takes_range = false

---@type table<string, string> nvconf.ai action -> command
M.commands = {
  edit = 'ChatGPTEditWithInstructions',
  explain = 'ChatGPTRun explain_code',
  summarize = 'ChatGPTRun summarize',
  rewrite = 'ChatGPTRun grammar_correction',
  docstring = 'ChatGPTRun docstring',
  tests = 'ChatGPTRun add_tests',
  optimize = 'ChatGPTRun optimize_code',
  readability = 'ChatGPTRun code_readability_analysis',
  chat = 'ChatGPT',
  request = 'ChatGPTRun send_request',
}

-- The layout ChatGPT.nvim's windows use (nui.nvim, nui/layout/init.lua) calls vim.fn.bufwinid() with
-- the buffer number of a part that is already unmounted, nil, which raises: a guarded bufwinid
-- answers -1 for that instead. It replaces the builtin for the rest of the session, so it is only
-- put in once ChatGPT.nvim loads (I26: the ChatGPT.nvim fork cannot fix it, the call is nui's).
local function guard_bufwinid()
  local bufwinid = vim.fn.bufwinid
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.fn.bufwinid = function(buf)
    if type(buf) ~= 'number' and type(buf) ~= 'string' then
      vim.notify('[nui] bufwinid got nil bufnr, returning -1', vim.log.levels.DEBUG)
      return -1
    end
    return bufwinid(buf)
  end
end

---On load (the spec's config): the key from $OPENAI_API_KEY, then the guard.
function M.setup()
  require('chatgpt').setup({ openai_api_key = vim.env.OPENAI_API_KEY })
  guard_bufwinid()
end

return M
