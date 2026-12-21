-- nvconf.ai: the AI keys' dispatch by AiMode (plugins replaced by spy commands), the lazy plugin
-- setups, the local model commands against a stand-in curl (tests/fixtures/fakebin, Unix only),
-- the endpoint resolution and the model lists. No test reaches a provider: run.sh unsets the keys.
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local settings = require('nvconf.settings')
local manager = require('nvconf.plugins.manager')
local ai = require('nvconf.ai')
local endpoint = require('nvconf.ai.endpoint')

local FAKEBIN = vim.fs.joinpath(vim.env.NVCONF_TEST_ROOT, 'fixtures', 'fakebin')
local UNIX = vim.fn.has('win32') == 0
local WAIT_MS = 5000

---Runs fn with the stand-in programs first on PATH and their log at log; returns the log's lines.
---@param vars table<string, string|false>
---@param fn fun(log: string)
---@return string[]
local function with_fakes(vars, fn)
  local log = vim.fs.joinpath(t.tmpdir('fake_' .. vim.uv.hrtime()), 'log')
  vars = vim.tbl_extend('force', { PATH = FAKEBIN .. ':' .. vim.env.PATH, FAKE_LOG = log }, vars)
  t.with_env(vars, function()
    fn(log)
  end)
  return t.read(log)
end

---Spy commands in place of the plugins' (each records its range and args), the manager's load
---recording instead of loading, and every plugin available unless listed in missing.
---@param names string[]
---@param missing? table<string, boolean>
---@param fn fun(calls: table[], loaded: string[])
local function with_spies(names, missing, fn)
  local calls, loaded = {}, {}
  for _, name in ipairs(names) do
    vim.api.nvim_create_user_command(name, function(a)
      table.insert(calls, { name, a.args, a.range, a.line1, a.line2 })
    end, { nargs = '*', range = name:match('^Gp') ~= nil or name == 'Model' })
  end
  local load, available = manager.load, manager.available
  manager.load = function(name)
    table.insert(loaded, name)
  end
  manager.available = function(name)
    return not (missing or {})[name]
  end
  local ok, err = pcall(fn, calls, loaded)
  manager.load, manager.available = load, available
  for _, name in ipairs(names) do
    pcall(vim.api.nvim_del_user_command, name)
  end
  if not ok then
    error(err, 0)
  end
end

---@param mode string
---@param fn fun()
local function with_mode(mode, fn)
  local before = settings.get('AiMode')
  settings.set('AiMode', mode, { quiet = true })
  local ok, err = pcall(fn)
  settings.set('AiMode', before, { quiet = true })
  if not ok then
    error(err, 0)
  end
end

local LINES = { 'one', 'two', 'three', 'four' }

t.describe('the AI keys', function()
  t.it('load no AI plugin at startup (lazy: ChatGPT.nvim, gp, model.nvim, telescope)', function()
    for _, mod in ipairs({ 'chatgpt', 'gp', 'model', 'telescope' }) do
      t.eq(nil, package.loaded[mod], mod)
    end
  end)
  t.it('are set in normal and visual mode, not select mode (R20)', function()
    for _, a in ipairs(ai.ACTIONS) do
      for mode, want in pairs({ n = true, x = true, s = false }) do
        t.eq(want, vim.fn.maparg(a[1], mode) ~= '', a[1] .. ' ' .. mode)
      end
    end
  end)
  t.it('gp mode: normal mode runs the command, visual mode on the selected lines (B58)', function()
    with_mode('gp', function()
      with_spies({ 'GpRewrite' }, nil, function(calls, loaded)
        t.buf(LINES, { 3, 0 })
        t.feed('<leader>g')
        t.feed('2GVj<leader>g')
        t.eq({ { 'GpRewrite', '', 0, 3, 3 }, { 'GpRewrite', '', 2, 2, 3 } }, calls)
        t.eq({ 'gp.nvim', 'gp.nvim' }, loaded)
        t.eq('n', vim.fn.mode())
      end)
    end)
  end)
  t.it('chatgpt mode: the command with its argument, the selection left to ChatGPT.nvim', function()
    with_mode('chatgpt', function()
      with_spies({ 'ChatGPTRun', 'ChatGPT' }, nil, function(calls, loaded)
        t.buf(LINES, { 1, 0 })
        local mode
        vim.api.nvim_create_user_command('ChatGPTRun', function(a)
          mode = vim.fn.mode()
          table.insert(calls, { 'ChatGPTRun', a.args })
        end, { nargs = '*', force = true })
        t.feed('Vj<leader>x')
        t.feed('<Esc><leader>0')
        t.eq({ { 'ChatGPTRun', 'explain_code' }, { 'ChatGPT', '', 0, 1, 1 } }, calls)
        t.eq('V', mode, 'ChatGPTRun runs with the selection still on')
        t.eq({ 'ChatGPT.nvim', 'ChatGPT.nvim' }, loaded)
      end)
    end)
  end)
  t.it("falls back to gp when the mode's plugin is not in the list, warns when none is", function()
    with_mode('chatgpt', function()
      with_spies({ 'GpChatNew' }, { ['ChatGPT.nvim'] = true }, function(calls)
        t.buf(LINES)
        t.feed('<leader>9')
        t.eq('GpChatNew', calls[1] and calls[1][1])
      end)
      with_spies({}, { ['ChatGPT.nvim'] = true, ['gp.nvim'] = true }, function()
        local seen = t.notifications(function()
          ai.run('chat')
        end)
        t.eq('No AI plugin available for mode: chatgpt', seen[1] and seen[1][1])
      end)
    end)
  end)
  t.it('reports a failing command without a Lua traceback', function()
    with_mode('gp', function()
      with_spies({}, nil, function()
        local seen = t.notifications(function()
          ai.run('chat') -- no GpChatToggle: E492
        end)
        t.truthy(seen[1] and seen[1][1]:match('^E492: Not an editor command: GpChatToggle'), seen[1] and seen[1][1])
      end)
    end)
  end)
  t.it('<M-->: model.nvim zephyr on the buffer, on the selection from visual mode (B58)', function()
    with_spies({ 'Model' }, nil, function(calls, loaded)
      t.buf(LINES, { 2, 0 })
      t.feed('<M-->')
      t.feed('3GVj<M-->')
      t.eq({ { 'Model', 'zephyr', 0, 2, 2 }, { 'Model', 'zephyr', 2, 3, 4 } }, calls)
      t.eq({ 'model.nvim', 'model.nvim' }, loaded)
    end)
  end)
  t.it('<M-->: :LlmStream when model.nvim is not in the list (R8)', function()
    local llm = require('nvconf.ai.llm')
    local orig, ran = llm.llm_stream, false
    rawset(llm, 'llm_stream', function()
      ran = true
    end)
    with_spies({}, { ['model.nvim'] = true }, function()
      t.buf(LINES)
      t.feed('<M-->')
    end)
    rawset(llm, 'llm_stream', orig)
    t.truthy(ran)
  end)
  t.it('the blocking :Llm and :Ollama are gone, the streaming ones stay (R8)', function()
    local cmds = vim.api.nvim_get_commands({})
    t.eq(nil, cmds.Llm)
    t.eq(nil, cmds.Ollama)
    t.truthy(cmds.LlmStream)
    t.truthy(cmds.OllamaStream)
  end)
end)

t.describe('the lazy AI plugins', function()
  t.it("gp loads on a :Gp* command, with Ollama's OpenAI endpoint on", function()
    t.eq(0, vim.fn.exists(':GpChatNew'))
    -- unknown before the load: CmdUndefined loads gp, which defines it, then it runs (it echoes
    -- the agents)
    vim.fn.execute('GpAgent')
    t.truthy(package.loaded['gp'], 'gp loaded')
    t.eq(2, vim.fn.exists(':GpChatNew'))
    local ollama = require('gp').dispatcher.providers.ollama
    t.eq('http://localhost:11434/v1/chat/completions', ollama.endpoint)
    t.eq(false, ollama.disable)
  end)
  t.it('model.nvim gets the server url when a request is made, so LlamaUrl counts (B62)', function()
    local got
    local saved = { model = package.loaded['model'], llamacpp = package.loaded['model.providers.llamacpp'] }
    local prompts
    package.loaded['model'] = {
      setup = function(o)
        prompts = o.prompts
      end,
    }
    package.loaded['model.providers.llamacpp'] = {
      request_completion = function(_, _, opts)
        got = opts.url
      end,
    }
    local before = settings.get('LlamaUrl')
    local ok, err = pcall(function()
      require('nvconf.ai.model').setup()
      local zephyr = prompts.zephyr
      settings.set('LlamaUrl', 'myhost:9000', { quiet = true })
      zephyr.provider.request_completion({}, {}, {})
      t.eq('http://myhost:9000', got)
      settings.set('LlamaUrl', 'gpu-box', { quiet = true })
      zephyr.provider.request_completion({}, {}, nil)
      t.eq('http://gpu-box:8080', got)
      local built = zephyr.builder('fix this', { args = '' })
      t.eq('<|system|>You are a helpful assistant\n</s>\n<|user|>\nfix this</s>\n<|assistant|>', built.prompt)
      t.eq({ '</s>' }, built.stop)
      t.eq('You are terse', zephyr.builder('x', { args = 'You are terse' }).prompt:match('^<|system|>(.-)\n'))
    end)
    settings.set('LlamaUrl', before, { quiet = true })
    package.loaded['model'], package.loaded['model.providers.llamacpp'] = saved.model, saved.llamacpp
    if not ok then
      error(err, 0)
    end
  end)
end)

t.describe('endpoint', function()
  t.it("resolves the settings: local / empty, host, host:port (B62), a whole url", function()
    local before = settings.get('LlamaUrl')
    local ip = endpoint.local_ipv4()
    t.truthy(ip:match('^%d+%.%d+%.%d+%.%d+$'), ip)
    for value, want in pairs({
      [''] = 'http://' .. ip .. ':8080/completion',
      ['local'] = 'http://' .. ip .. ':8080/completion',
      ['myhost'] = 'http://myhost:8080/completion',
      ['myhost:9000'] = 'http://myhost:9000/completion',
      ['10.0.0.5:8081'] = 'http://10.0.0.5:8081/completion',
      ['https://llm.example/v1/completions'] = 'https://llm.example/v1/completions',
    }) do
      settings.set('LlamaUrl', value, { quiet = true })
      t.eq(want, endpoint.url(endpoint.LLAMA), value)
    end
    settings.set('LlamaUrl', before, { quiet = true })
    t.eq('http://gpu-box:11434/api/generate', (function()
      local b = settings.get('OllamaUrl')
      settings.set('OllamaUrl', 'gpu-box', { quiet = true })
      local u = endpoint.url(endpoint.OLLAMA)
      settings.set('OllamaUrl', b, { quiet = true })
      return u
    end)())
  end)
  t.it(':LocalIP prints the address, the lookup way with it', function()
    local out = vim.fn.execute('LocalIP')
    t.truthy(out:match('get_local_ipv4: %d+%.%d+%.%d+%.%d+ %(branch: [^)]+%)'), out)
    t.truthy(out:match('Local IPv4: %d+%.%d+%.%d+%.%d+'), out)
  end)
end)

---Sets LlamaUrl / OllamaUrl to a fixed host while fn runs.
---@param fn fun()
local function fixed_hosts(fn)
  local b1, b2 = settings.get('LlamaUrl'), settings.get('OllamaUrl')
  settings.set('LlamaUrl', 'llama.test:8080', { quiet = true })
  settings.set('OllamaUrl', 'ollama.test', { quiet = true })
  local ok, err = pcall(fn)
  settings.set('LlamaUrl', b1, { quiet = true })
  settings.set('OllamaUrl', b2, { quiet = true })
  if not ok then
    error(err, 0)
  end
end

---@param name string
---@param lines string[]
---@return string
local function reply_file(name, lines)
  local f = vim.fs.joinpath(t.tmpdir('replies'), name)
  t.write(f, lines)
  return f
end

if not UNIX then
  t.skip('the local model commands', 'the stand-in curl is a bash script')
else
  t.describe('the local model commands', function()
    t.it(':LlmStream continues the cursor line with the answer, the buffer as the prompt', function()
      fixed_hosts(function()
        local log = with_fakes({ FAKE_CURL_REPLY = reply_file('llm', { 'data: {"content":" world\\nsecond"}', 'data: [DONE]' }) }, function()
          t.buf({ 'say', 'hello' }, { 2, 0 })
          vim.cmd('LlmStream')
          vim.wait(WAIT_MS, function()
            return #t.lines() == 3
          end)
        end)
        t.eq({ 'say', 'hello world', 'second' }, t.lines())
        t.truthy(log[1]:match('^ARGS: %-k %-sS %-N %-X POST %-H Content%-Type: application/json %-d @%- http://llama%.test:8080/completion$'), log[1])
      end)
    end)
    t.it(':LlmStream sends the payload on stdin, says the server sleeps when there is no answer', function()
      fixed_hosts(function()
        local stdin
        with_fakes({}, function(log)
          t.buf({ 'prompt here' })
          vim.cmd('LlmStream')
          vim.wait(WAIT_MS, function()
            return t.lines()[1] ~= 'prompt here'
          end)
          stdin = vim.json.decode(table.concat(t.read(log .. '.stdin.1'), '\n'))
        end)
        t.eq({ 'prompt herellama is sleeping... http://llama.test:8080/completion' }, t.lines())
        t.eq('prompt here', stdin.prompt)
        t.eq(true, stdin.stream)
        t.eq(256, stdin.n_predict)
      end)
    end)
    t.it(':OllamaStream [model] reads response, the default model llama3.2', function()
      fixed_hosts(function()
        local reply = reply_file('ollama', { '{"response":"!","done":true}' })
        local stdins = {}
        with_fakes({ FAKE_CURL_REPLY = reply }, function(log)
          t.buf({ 'hi' })
          vim.cmd('OllamaStream')
          vim.wait(WAIT_MS, function()
            return t.lines()[1] == 'hi!'
          end)
          vim.cmd('OllamaStream mistral')
          vim.wait(WAIT_MS, function()
            return t.lines()[1] == 'hi!!'
          end)
          for i = 1, 2 do
            stdins[i] = vim.json.decode(table.concat(t.read(log .. '.stdin.' .. i), '\n')).model
          end
        end)
        t.eq({ 'hi!!' }, t.lines())
        t.eq({ 'llama3.2', 'mistral' }, stdins)
      end)
    end)
    t.it(":LlmStream writes into the buffer it started in after a switch (B59)", function()
      fixed_hosts(function()
        local reply = reply_file('sse', { 'data: {"content":"AAA"}', 'data: {"content":"BBB\\nCCC"}', 'data: [DONE]' })
        with_fakes({ FAKE_CURL_REPLY = reply, FAKE_CURL_DELAY = '0.3' }, function()
          t.buf({ 'prompt here' })
          vim.bo.bufhidden = 'hide'
          local a = vim.api.nvim_get_current_buf()
          vim.cmd('LlmStream')
          vim.wait(WAIT_MS, function()
            return vim.api.nvim_buf_get_lines(a, 0, -1, false)[1] ~= 'prompt here'
          end)
          vim.cmd('enew')
          local b = vim.api.nvim_get_current_buf()
          vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'other buffer' })
          vim.wait(WAIT_MS, function()
            return #vim.api.nvim_buf_get_lines(a, 0, -1, false) == 2
          end)
          t.eq({ 'prompt hereAAABBB', 'CCC' }, vim.api.nvim_buf_get_lines(a, 0, -1, false))
          t.eq({ 'other buffer' }, vim.api.nvim_buf_get_lines(b, 0, -1, false))
          vim.api.nvim_buf_delete(a, { force = true })
        end)
      end)
    end)
    t.it(':LlmStream keeps its spot when lines are added above it', function()
      fixed_hosts(function()
        local reply = reply_file('sse2', { 'data: {"content":"A"}', 'data: {"content":"B"}' })
        with_fakes({ FAKE_CURL_REPLY = reply, FAKE_CURL_DELAY = '0.3' }, function()
          t.buf({ 'top', 'q' }, { 2, 0 })
          vim.cmd('LlmStream')
          vim.wait(WAIT_MS, function()
            return t.lines()[2] == 'qA'
          end)
          vim.api.nvim_buf_set_lines(0, 0, 0, false, { 'new' })
          vim.wait(WAIT_MS, function()
            return t.lines()[3] == 'qAB'
          end)
          t.eq({ 'new', 'top', 'qAB' }, t.lines())
        end)
      end)
    end)
    t.it(':OllamaStream writes response pieces and errors; no answer: sleeping and the exit code', function()
      fixed_hosts(function()
        local reply = reply_file('jsonl', { '{"response":"x"}', '{"response":"y","done":false}', '{"error":"model not found"}' })
        with_fakes({ FAKE_CURL_REPLY = reply }, function()
          t.buf({ '' })
          vim.cmd('OllamaStream')
          vim.wait(WAIT_MS, function()
            return t.lines()[1]:find('error', 1, true) ~= nil
          end)
          t.eq({ 'xyollama error: model not found' }, t.lines())
        end)
        local seen
        with_fakes({ FAKE_CURL_EXIT = '7' }, function()
          t.buf({ '' })
          seen = t.notifications(function(s)
            vim.cmd('OllamaStream')
            vim.wait(WAIT_MS, function()
              return #s > 0
            end)
          end)
        end)
        t.eq({ 'ollama is sleeping... http://ollama.test:11434/api/generate' }, t.lines())
        t.eq('ollama_stream: curl exited with code 7', seen[1] and seen[1][1])
      end)
    end)
  end)
end

t.describe(':PrintAiModels', function()
  t.it('says when the script is not there', function()
    local notes = t.tmpdir('notes_empty')
    t.with_env({ my_notes_path = notes }, function()
      local seen = t.notifications(function()
        vim.cmd('PrintAiModels')
      end)
      t.truthy(seen[1] and seen[1][1]:find("Error: The script file '", 1, true), seen[1] and seen[1][1])
    end)
  end)
  local python = vim.fn.executable('python') == 1
  if not python then
    t.skip('runs the script', 'no python on PATH')
    return
  end
  t.it("puts the script's output below the cursor line; a failure is reported, not inserted (B63)", function()
    local notes = t.tmpdir('notes')
    local script = vim.fs.joinpath(notes, 'scripts/gpt/gpt/print_all_models.py')
    t.with_env({ my_notes_path = notes }, function()
      t.write(script, { 'print("gpt-x")', 'print("claude-y")' })
      t.buf({ 'models:' })
      vim.cmd('PrintAiModels')
      t.eq({ 'models:', 'gpt-x', 'claude-y' }, t.lines())
      t.write(script, { 'import sys', 'print("partial")', 'sys.stderr.write("Traceback: boom\\n")', 'sys.exit(1)' })
      t.buf({ 'models:' })
      local seen = t.notifications(function()
        vim.cmd('PrintAiModels')
      end)
      t.eq({ 'models:' }, t.lines())
      t.eq('Error: print_all_models.py failed (exit 1): Traceback: boom', seen[1] and seen[1][1])
    end)
  end)
end)

t.describe(':PrintAiModelsByRequest', function()
  t.it('names the missing key, the unknown provider; completes the providers', function()
    for arg, want in pairs({
      openai = 'Error: OPENAI_API_KEY is not set.',
      claude = 'Error: ANTHROPIC_API_KEY is not set.',
      ['google-ai'] = 'Error: GEMINI_API_KEY or GOOGLE_API_KEY is not set.',
      mistral = "Error: Unknown provider. Use 'openai', 'anthropic', or 'googleai'.",
    }) do
      local seen = t.notifications(function()
        vim.cmd('PrintAiModelsByRequest ' .. arg)
      end)
      t.eq(want, seen[1] and seen[1][1], arg)
    end
    t.eq({ 'googleai' }, vim.fn.getcompletion('PrintAiModelsByRequest g', 'cmdline'))
    t.eq('openai', require('nvconf.ai.models').normalize('Chat-GPT'))
  end)
  if not UNIX then
    t.skip('asks the API', 'the stand-in curl is a bash script')
    return
  end
  t.it('puts the ids on one line; the key goes on stdin, not the command line (B63)', function()
    local log = with_fakes({ OPENAI_API_KEY = 'sk-test-fake', FAKE_CURL_REPLY = reply_file('models', { '{"data":[{"id":"gpt-a"},{"id":"gpt-b"}]}' }) }, function(l)
      t.buf({ 'x' })
      vim.cmd('PrintAiModelsByRequest')
      t.eq({ 'Authorization: Bearer sk-test-fake' }, t.read(l .. '.stdin.1'))
    end)
    t.eq({ 'x', 'gpt-a, gpt-b' }, t.lines())
    t.eq('ARGS: -sS -H @- https://api.openai.com/v1/models', log[1])
  end)
  t.it('reads every page (Anthropic) and reports an error answer without inserting (B63)', function()
    local reply = reply_file('page', { '{"data":[{"id":"c-1"}],"has_more":true,"last_id":"c-1"}' })
    t.write(reply .. '.2', { '{"data":[{"id":"c-2"}],"has_more":false,"last_id":"c-2"}' })
    local log = with_fakes({ ANTHROPIC_API_KEY = 'sk-ant-fake', FAKE_CURL_REPLY = reply }, function(l)
      t.buf({ 'x' })
      vim.cmd('PrintAiModelsByRequest anthropic')
      t.eq({ 'x-api-key: sk-ant-fake', 'anthropic-version: 2023-06-01' }, t.read(l .. '.stdin.1'))
    end)
    t.eq({ 'x', 'c-1, c-2' }, t.lines())
    t.eq('ARGS: -sS -H @- https://api.anthropic.com/v1/models?limit=1000&after_id=c-1', log[2])
    local seen
    with_fakes({ GEMINI_API_KEY = 'g-fake', FAKE_CURL_REPLY = reply_file('err', { '{"error":{"code":400,"message":"API key not valid"}}' }) }, function()
      t.buf({ 'x' })
      seen = t.notifications(function()
        vim.cmd('PrintAiModelsByRequest gemini')
      end)
    end)
    t.eq({ 'x' }, t.lines())
    t.eq('Error fetching models: API key not valid', seen[1] and seen[1][1])
  end)
end)
