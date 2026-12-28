-- The rows of the command picker (<leader><leader>): a label and what it runs. A row is one of
--   cmd  = an Ex command line, run as it is
--   edit = text put on the command line for the user to finish (a file name, a value)
--   fn   = a Lua function
-- show = true sends what the row prints (cmd) or returns (fn) into an output split instead of the
-- message area. A cmd / edit row is listed only while its command exists (a plugin not loaded, a
-- buffer-local command of another filetype, the vim.pack rows under lazy.nvim are left out:
-- B65); `when` gates a row on a setting as maps are gated. The settings rows are generated from
-- nvconf.settings.defs (init.lua).

---@class nvconf.CommandRow
---@field [1] string the label
---@field cmd? string
---@field edit? string
---@field fn? fun(): any
---@field show? boolean
---@field when? nvconf.Gate
---@field settings? boolean the place of the generated settings rows

-- the last visual selection: the gp rows labelled "selected" / "visual" act on it (B65)
local SEL = "'<,'>"
-- the gate of the vim.pack rows: listed only while vim.pack is the plugin manager
local PACK = { setting = 'PluginManager', value = 'pack' }

---The first client of this buffer, else any.
---@return vim.lsp.Client?
local function a_client()
  return vim.lsp.get_clients({ bufnr = 0 })[1] or vim.lsp.get_clients()[1]
end

---Runs an Ex command in every window, then goes back to the window it started in (B64: windo
---left the cursor in the last one).
---@param cmd string
local function in_every_window(cmd)
  local win = vim.api.nvim_get_current_win()
  vim.cmd.windo(cmd)
  vim.api.nvim_set_current_win(win)
end

---A vim.pack update of every plugin with these options, each clone pointed at the src the config
---names first (the adapter's update()).
---@param opts? vim.pack.keyset.update
---@return fun()
local function pack_update(opts)
  return function()
    require('nvconf.plugins.manager.pack').update(opts)
  end
end

---@type nvconf.CommandRow[]
return {
  -- the config's own commands
  { 'Diff', cmd = 'Diff' },
  { 'Diffi', cmd = 'Diffi' },
  { 'Diffg', cmd = 'Diffg' },
  { 'Diffgf', cmd = 'Diffgf' },
  { 'DiffCp', cmd = 'DiffCp' },
  { 'DiffTab', cmd = 'DiffTab' },
  { 'DiffHere', cmd = 'DiffHere' },
  { 'GitTab', cmd = 'GitTab' },
  { 'GitTabC', cmd = 'GitTabC' },
  { 'GitTabHere', cmd = 'GitTabHere' },
  { 'GitTabCHere', cmd = 'GitTabCHere' },
  { 'MakefileTargets', cmd = 'MakefileTargets' },
  { 'GoLangTestFiles', cmd = 'GoLangTestFiles' },
  { 'Config', settings = true }, -- here: a row per setting's command, then PrintConfig
  -- the blocking Llama / Ollama rows went with :Llm / :Ollama (R8)
  { 'LlamaStream', cmd = 'LlmStream' },
  { 'OllamaStream', cmd = 'OllamaStream' },
  { 'SkeletonCopy', cmd = 'SkeletonCopy', show = true },
  { 'SkeletonCopy with comments', cmd = 'SkeletonCopy!', show = true },
  { 'SkeletonCopy with metadata', cmd = 'SkeletonCopy metadata', show = true },
  { 'FindCustomTypes', cmd = 'FindCustomTypes' },
  { 'FindCustomTypes via quickfix', cmd = 'FindCustomTypes!' },
  { 'RemoveSession', cmd = 'RemoveSession' },
  { 'ToSnake', cmd = 'ToSnake' },
  { 'ToKebab', cmd = 'ToKebab' },
  { 'ToCamel', cmd = 'ToCamel' },
  { 'ToPascal', cmd = 'ToPascal' },
  { 'FileInfo', cmd = 'FileInfo', show = true },
  { 'CopyHist x type', cmd = 'CopyHist' },
  { 'PrintAiModels', cmd = 'PrintAiModels' },
  { 'PrintAiModelsByRequest openai/anthropic/googleai', cmd = 'PrintAiModelsByRequest' },
  { 'LocalIP', cmd = 'LocalIP', show = true },
  { 'ExpandPaths', cmd = 'ExpandPaths' },
  { 'LspServers', cmd = 'LspServers', show = true },
  { 'KeymapExport', cmd = 'KeymapExport' },
  { 'Keymaps', cmd = 'Keymaps' },
  -- the custom SQL completion
  { 'SqlMiniDump', cmd = 'SqlMiniDump' },
  { 'SqlMiniSwitch idx', edit = 'SqlMiniSwitch ' },
  -- sqls.nvim (buffer-local, while sqls is attached)
  { 'SqlsExecuteQuery', cmd = 'SqlsExecuteQuery' },
  { 'SqlsShowSchemas', cmd = 'SqlsShowSchemas' },
  { 'SqlsShowTables', cmd = 'SqlsShowTables' },
  { 'SqlsShowDatabases', cmd = 'SqlsShowDatabases' },
  { 'SqlsSwitchDatabase', cmd = 'SqlsSwitchDatabase' },
  { 'SqlsShowConnections', cmd = 'SqlsShowConnections' },
  { 'SqlsSwitchConnection', cmd = 'SqlsSwitchConnection' },
  -- the markdown viewer
  { 'MdCopy', cmd = 'MdCopy' },
  { 'MdCopyAs', cmd = 'MdCopyAs' },
  { 'MdUnlink', cmd = 'MdUnlink' },
  { 'MdOpen', cmd = 'MdOpen' },
  -- gp.nvim
  { 'GpChatNew - New chat', cmd = 'GpChatNew' },
  { 'GpChatPaste - Visual chat paste', cmd = 'GpChatPaste' },
  { 'GpChatToggle - Toggle chat', cmd = 'GpChatToggle' },
  { 'GpChatFinder - Find chat history', cmd = 'GpChatFinder' },
  { 'GpChatRespond - Request a GPT response for current chat', cmd = 'GpChatRespond' },
  { 'GpChatDelete - Delete the current chat', cmd = 'GpChatDelete' },
  { 'GpRewrite - Rewrite using a prompt', cmd = 'GpRewrite' },
  { 'GpAppend - Add GPT response after current content', cmd = 'GpAppend' },
  { 'GpPrepend - Add GPT response before current content', cmd = 'GpPrepend' },
  { 'GpEnew - Add GPT response into a new buffer', cmd = 'GpEnew' },
  { 'GpNew - Add GPT response into a new horizontal split', cmd = 'GpNew' },
  { 'GpVnew - Add GPT response into a new vertical split', cmd = 'GpVnew' },
  { 'GpTabnew - Add GPT response into a new tab', cmd = 'GpTabnew' },
  { 'GpPopup - Add GPT response into a pop-up window', cmd = 'GpPopup' },
  { 'GpImplement - Use comments to develop code', cmd = 'GpImplement' },
  { 'GpContext - Provide custom context per repository', cmd = 'GpContext' },
  { 'GpWhisper - Transcribe and replace content', cmd = 'GpWhisper' },
  { 'GpWhisperRewrite - Transcribe and rewrite content', cmd = 'GpWhisperRewrite' },
  { 'GpWhisperAppend - Transcribe and append content', cmd = 'GpWhisperAppend' },
  { 'GpWhisperPrepend - Transcribe and prepend content', cmd = 'GpWhisperPrepend' },
  { 'GpWhisperEnew - Transcribe into a new buffer', cmd = 'GpWhisperEnew' },
  { 'GpWhisperPopup - Transcribe into a pop-up window', cmd = 'GpWhisperPopup' },
  { 'GpNextAgent - Switch to the next agent', cmd = 'GpNextAgent' },
  { 'GpStop - Stop all ongoing responses', cmd = 'GpStop' },
  { 'GpInspectPlugin - Inspect the GPT plugin object', cmd = 'GpInspectPlugin' },
  { 'GpChatNew - Visual new chat for selected content', cmd = SEL .. 'GpChatNew' },
  { 'GpChatPaste - Visual chat paste for selection', cmd = SEL .. 'GpChatPaste' },
  { 'GpChatToggle - Visual toggle chat for selection', cmd = SEL .. 'GpChatToggle' },
  { 'GpRewrite - Rewrite content inline', cmd = 'GpRewrite' },
  { 'GpAppend - Append content inline', cmd = 'GpAppend' },
  { 'GpPrepend - Prepend content inline', cmd = 'GpPrepend' },
  { 'GpRewrite - Rewrite selected content', cmd = SEL .. 'GpRewrite' },
  { 'GpAppend - Append after selected content', cmd = SEL .. 'GpAppend' },
  { 'GpPrepend - Prepend before selected content', cmd = SEL .. 'GpPrepend' },
  { 'GpPopup - Add GPT response to a visual pop-up window', cmd = SEL .. 'GpPopup' },
  { 'GpEnew - Add GPT response to a visual new buffer', cmd = SEL .. 'GpEnew' },
  { 'GpNew - Add GPT response to a visual horizontal split', cmd = SEL .. 'GpNew' },
  { 'GpVnew - Add GPT response to a visual vertical split', cmd = SEL .. 'GpVnew' },
  { 'GpTabnew - Add GPT response to a visual new tab', cmd = SEL .. 'GpTabnew' },
  -- ChatGPT.nvim
  { 'ChatGPTRun Translate - Translate content', cmd = 'ChatGPTRun translate' },
  { 'ChatGPTRun Keywords - Generate keywords', cmd = 'ChatGPTRun keywords' },
  { 'ChatGPTRun Fix Bugs - Fix bugs in code', cmd = 'ChatGPTRun fix_bugs' },
  { 'ChatGPTRun Roxygen Edit - Edit Roxygen comments', cmd = 'ChatGPTRun roxygen_edit' },
  { 'ChatGPTEditWithInstructions - Edit with instructions', cmd = 'ChatGPTEditWithInstructions' },
  { 'ChatGPTRun Explain Code - Explain the code', cmd = 'ChatGPTRun explain_code' },
  { 'ChatGPTRun Complete Code - Complete selected code', cmd = 'ChatGPTRun complete_code' },
  { 'ChatGPTRun Summarize - Summarize selected content', cmd = 'ChatGPTRun summarize' },
  { 'ChatGPTRun Grammar Correction - Correct grammar', cmd = 'ChatGPTRun grammar_correction' },
  { 'ChatGPTRun Docstring - Generate docstring', cmd = 'ChatGPTRun docstring' },
  { 'ChatGPTRun Add Tests - Add tests for code', cmd = 'ChatGPTRun add_tests' },
  { 'ChatGPTRun Optimize Code - Optimize the code', cmd = 'ChatGPTRun optimize_code' },
  { 'ChatGPTRun Code Readability Analysis - Analyze code readability', cmd = 'ChatGPTRun code_readability_analysis' },
  { 'ChatGPT - Run ChatGPT for selection', cmd = 'ChatGPT' },
  -- LSP
  {
    'LSP Info',
    fn = function()
      vim.cmd(vim.fn.exists(':LspInfo') == 2 and 'LspInfo' or 'checkhealth vim.lsp')
    end,
  },
  {
    'LSP Log',
    fn = function()
      if vim.fn.exists(':LspLog') == 2 then
        vim.cmd('LspLog')
      else
        require('nvconf.core.paths').open(vim.lsp.log.get_filename(), 'tabedit')
      end
    end,
  },
  { 'LSP Document Symbols', fn = vim.lsp.buf.document_symbol },
  {
    'LSP Client Attached',
    show = true,
    fn = function()
      return #vim.lsp.get_clients({ bufnr = 0 }) > 0
    end,
  },
  {
    'LSP Client Capabilities',
    show = true,
    fn = function()
      local c = a_client()
      return c and c.server_capabilities or 'no active clients'
    end,
  },
  {
    'LSP Client Name',
    show = true,
    fn = function()
      local c = a_client()
      return c and c.name or 'no active clients'
    end,
  },
  { 'LSP Active Clients', show = true, fn = vim.lsp.get_clients },
  { 'LSP Start Client', edit = "lua vim.lsp.start({ name = 'example', cmd = { 'path/to/server' } })" },
  {
    'LSP Stop Client',
    fn = function()
      for _, client in ipairs(vim.lsp.get_clients()) do
        client:stop()
      end
    end,
  },
  -- telescope pickers
  { 'Telescope Find files', cmd = 'Telescope find_files' },
  { 'Telescope Git files', cmd = 'Telescope git_files' },
  { 'Telescope Grep string', cmd = 'Telescope grep_string' },
  { 'Telescope Live grep', cmd = 'Telescope live_grep' },
  { 'Telescope Buffers', cmd = 'Telescope buffers' },
  { 'Telescope Old files', cmd = 'Telescope oldfiles' },
  { 'Telescope Commands', cmd = 'Telescope commands' },
  { 'Telescope Tags', cmd = 'Telescope tags' },
  { 'Telescope Command history', cmd = 'Telescope command_history' },
  { 'Telescope Search history', cmd = 'Telescope search_history' },
  { 'Telescope Help tags', cmd = 'Telescope help_tags' },
  { 'Telescope Man pages', cmd = 'Telescope man_pages' },
  { 'Telescope Marks', cmd = 'Telescope marks' },
  { 'Telescope Colorscheme', cmd = 'Telescope colorscheme' },
  { 'Telescope Quickfix', cmd = 'Telescope quickfix' },
  { 'Telescope Loclist', cmd = 'Telescope loclist' },
  { 'Telescope Jumplist', cmd = 'Telescope jumplist' },
  { 'Telescope Vim options', cmd = 'Telescope vim_options' },
  { 'Telescope Registers', cmd = 'Telescope registers' },
  { 'Telescope Keymaps', cmd = 'Telescope keymaps' },
  { 'Telescope Filetypes', cmd = 'Telescope filetypes' },
  { 'Telescope Highlights', cmd = 'Telescope highlights' },
  { 'Telescope Resume last picker', cmd = 'Telescope resume' },
  { 'Telescope Pickers', cmd = 'Telescope pickers' },
  { 'Telescope LSP references', cmd = 'Telescope lsp_references' },
  { 'Telescope LSP incoming calls', cmd = 'Telescope lsp_incoming_calls' },
  { 'Telescope LSP outgoing calls', cmd = 'Telescope lsp_outgoing_calls' },
  { 'Telescope LSP document symbols', cmd = 'Telescope lsp_document_symbols' },
  { 'Telescope LSP workspace symbols', cmd = 'Telescope lsp_workspace_symbols' },
  { 'Telescope LSP dynamic workspace symbols', cmd = 'Telescope lsp_dynamic_workspace_symbols' },
  { 'Telescope Diagnostics', cmd = 'Telescope diagnostics' },
  { 'Telescope LSP implementations', cmd = 'Telescope lsp_implementations' },
  { 'Telescope LSP definitions', cmd = 'Telescope lsp_definitions' },
  { 'Telescope LSP type definitions', cmd = 'Telescope lsp_type_definitions' },
  { 'Telescope Git commits', cmd = 'Telescope git_commits' },
  { 'Telescope Git branches', cmd = 'Telescope git_branches' },
  { 'Telescope Git status', cmd = 'Telescope git_status' },
  { 'Telescope Git stash', cmd = 'Telescope git_stash' },
  { 'Telescope Treesitter', cmd = 'Telescope treesitter' },
  { 'Telescope Planets', cmd = 'Telescope planets' },
  { 'Telescope Built-in pickers', cmd = 'Telescope builtin' },
  { 'Telescope Lua reloader', cmd = 'Telescope reloader' },
  { 'Telescope Symbols', cmd = 'Telescope symbols' },
  -- treesitter (highlighting is vim.treesitter's own since nvim-treesitter's main branch)
  {
    'Treesitter Toggle Highlighting',
    fn = function()
      if vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] then
        vim.treesitter.stop()
      else
        vim.treesitter.start()
      end
    end,
  },
  { 'Treesitter Inspect Tree', cmd = 'InspectTree' },
  { 'Treesitter Install info', cmd = "lua print(vim.inspect(require('nvim-treesitter').get_installed()))", show = true },
  { 'Treesitter check health', cmd = 'checkhealth nvim-treesitter' },
  -- diagnostics (the cursor's: get() on its line)
  {
    'Diagnostics Buffer',
    show = true,
    fn = function()
      return vim.diagnostic.get(0)
    end,
  },
  { 'Diagnostics Workspace', show = true, fn = vim.diagnostic.get },
  {
    'Diagnostics Cursor',
    show = true,
    fn = function()
      return vim.diagnostic.get(0, { lnum = vim.fn.line('.') - 1 })
    end,
  },
  -- trouble.nvim
  { 'Trouble diagnostics', cmd = 'Trouble diagnostics' },
  { 'Trouble fzf', cmd = 'Trouble fzf' },
  { 'Trouble fzf_files', cmd = 'Trouble fzf_files' },
  { 'Trouble loclist', cmd = 'Trouble loclist' },
  { 'Trouble lsp', cmd = 'Trouble lsp' },
  { 'Trouble lsp_command', cmd = 'Trouble lsp_command' },
  { 'Trouble lsp_declarations', cmd = 'Trouble lsp_declarations' },
  { 'Trouble lsp_definitions', cmd = 'Trouble lsp_definitions' },
  { 'Trouble lsp_document_symbols', cmd = 'Trouble lsp_document_symbols' },
  { 'Trouble lsp_implementations', cmd = 'Trouble lsp_implementations' },
  { 'Trouble lsp_incoming_calls', cmd = 'Trouble lsp_incoming_calls' },
  { 'Trouble lsp_outgoing_calls', cmd = 'Trouble lsp_outgoing_calls' },
  { 'Trouble lsp_references', cmd = 'Trouble lsp_references' },
  { 'Trouble lsp_type_definitions', cmd = 'Trouble lsp_type_definitions' },
  { 'Trouble qflist', cmd = 'Trouble qflist' },
  { 'Trouble quickfix', cmd = 'Trouble quickfix' },
  { 'Trouble symbols', cmd = 'Trouble symbols' },
  { 'Trouble telescope', cmd = 'Trouble telescope' },
  { 'Trouble telescope_files', cmd = 'Trouble telescope_files' },
  -- general
  { 'NvimServerInfo', cmd = 'NvimServerInfo', show = true },
  { 'NvimInfo', cmd = 'NvimInfo', show = true },
  { 'SmearCursorInfo', cmd = 'SmearCursorInfo', show = true },
  { 'messages', cmd = 'messages', show = true },
  { 'List Buffers', show = true, fn = vim.api.nvim_list_bufs },
  { 'Buffers', cmd = 'buffers' },
  { 'undolist', cmd = 'undolist' },
  {
    'Toggle Relative Numbers',
    fn = function()
      vim.o.relativenumber = not vim.o.relativenumber
    end,
  },
  {
    -- $NVIM_LOG_FILE, else stdpath('log')/nvim.log
    'Neovim Log',
    fn = function()
      local f = vim.env.NVIM_LOG_FILE
      if not f or f == '' then
        f = vim.fs.joinpath(vim.fn.stdpath('log'), 'nvim.log')
      end
      require('nvconf.core.paths').open(f, 'tabedit')
    end,
  },
  { 'Check Health', cmd = 'checkhealth' },
  -- vim's diff commands: diffthis in every window; get / put / update from the current one (B64)
  {
    'diffthis',
    fn = function()
      in_every_window('diffthis')
    end,
  },
  { 'diffoff', cmd = 'diffoff!' },
  { 'diffget', cmd = 'diffget' },
  { 'diffput', cmd = 'diffput' },
  { 'diffpatch', edit = 'diffpatch ' },
  { 'diffsplit', edit = 'vert diffsplit ' },
  { 'diffupdate', cmd = 'diffupdate' },
  -- diffview.nvim
  { 'DiffviewOpen - Diff working tree against index', cmd = 'DiffviewOpen' },
  { 'DiffviewFileHistory % - History for the current file', cmd = 'DiffviewFileHistory %' },
  { 'DiffviewFileHistory - History for the whole repo', cmd = 'DiffviewFileHistory' },
  { 'DiffviewDiffFiles - Diff two arbitrary files', edit = 'DiffviewDiffFiles ' },
  { 'DiffviewClose - Close the current diffview', cmd = 'DiffviewClose' },
  -- vim.pack (only while it is the plugin manager)
  { 'VimPackGet', show = true, fn = vim.pack.get, when = PACK },
  { 'VimPackUpdate', when = PACK, fn = pack_update() },
  -- applies the updates right away, without the confirmation buffer
  { 'VimPackUpdateForce', when = PACK, fn = pack_update({ force = true }) },
  -- the confirmation buffer for updates already downloaded (no fetch)
  { 'VimPackPending', when = PACK, fn = pack_update({ offline = true }) },
  -- every plugin back to its revision in nvim-pack-lock.json (asks to confirm)
  { 'VimPackRevertToLockfile', when = PACK, fn = pack_update({ target = 'lockfile' }) },
  { 'VimPackCleanInactive', cmd = 'VimPackCleanInactive' },
  { 'VimPackLog', cmd = 'VimPackLog' },
  { 'VimPackStatus', cmd = 'VimPackStatus', show = true },
  -- lazy.nvim
  { 'Lazy', cmd = 'Lazy' },
}
