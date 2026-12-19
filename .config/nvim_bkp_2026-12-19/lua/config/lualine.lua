require('dbg_log').log_file(debug.getinfo(1, 'S').source)

--local show_tab_buffer_info = false
local show_tab_buffer_info = true

local show_buffer_info = false
--local show_buffer_info = true

local function getTabBufferInfo()
  if not show_tab_buffer_info then
    return ''
  end

  local tab_num = vim.fn.tabpagenr()
  local tab_count = vim.fn.tabpagenr('$')
  local result = string.format('%d/%d', tab_num, tab_count)

  if show_buffer_info then
    local buf_num = vim.api.nvim_get_current_buf()
    local buf_count = 0
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.fn.buflisted(buf) == 1 then
        buf_count = buf_count + 1
      end
    end
    result = string.format('%s (%d/%d)', result, buf_num, buf_count)
  end

  return result
end

-- Skip the word count in very large files, counting them is slow
local max_wordcount_lines = 6000

local function getWords()
  if vim.api.nvim_buf_line_count(0) > max_wordcount_lines then
    return ""
  end

  if vim.bo.filetype == "md" or vim.bo.filetype == "text" or vim.bo.filetype == "txt" or vim.bo.filetype == "vtxt" or vim.bo.filetype == "markdown" then
    return tostring(vim.fn.wordcount().words)
  else
    return ""
  end
end

local function lsp_clients()
  -- Neovim ≥0.10: pass { bufnr = 0 } for "current buffer"
  -- For 0.9-: use vim.lsp.get_active_clients() and filter manually
  local clients = vim.lsp.get_clients({ bufnr = 0 })

  if #clients == 0 then
    return '' -- no LSP for this buffer
  end

  local names = {}
  for _, c in pairs(clients) do
    -- Skip pseudo-clients such as null-ls
    if c.name ~= 'null-ls' then
      table.insert(names, c.name)
    end
  end
  if vim.tbl_isempty(names) then
    return ''
  end

  --return '  ' .. table.concat(names, ', ')
  --return 'lsp: ' .. table.concat(names, ', ')
  return table.concat(names, ', ')
end

-- Source for the 'diff' component. lualine's built-in one spawns `git diff` on
-- every BufEnter, blocking ~40 ms on Windows, which made jumps to another file
-- (<C-o>/<C-i>, :b, gd, ...) lag. This one caches the counts per buffer and runs
-- git in the background, debounced, after the jump: on first visit, after a
-- write, after focus returns (git may have changed things) or when stale.
local git_diff = { cache = {}, max_age_ms = 10000 }

local function parse_git_diff(stdout)
  local added, removed, modified = 0, 0, 0
  for line in vim.gsplit(stdout or '', '\n', { plain = true }) do
    local old, new = line:match('^@@ %-%d+,?(%d*) %+%d+,?(%d*)')
    if old then
      old = old == '' and 1 or tonumber(old)
      new = new == '' and 1 or tonumber(new)
      if old == 0 and new > 0 then
        added = added + new
      elseif old > 0 and new == 0 then
        removed = removed + old
      else
        local min = math.min(old, new)
        modified = modified + min
        added = added + new - min
        removed = removed + old - min
      end
    end
  end
  return { added = added, modified = modified, removed = removed }
end

local function update_git_diff(buf)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' or vim.bo[buf].buftype ~= '' or vim.fn.filereadable(name) == 0 then
    git_diff.cache[buf] = nil
    return
  end
  local entry = git_diff.cache[buf] or {}
  entry.time = vim.uv.now()
  git_diff.cache[buf] = entry
  local cmd = { 'git', '-C', vim.fs.dirname(name), '--no-pager', 'diff', '--no-color', '--no-ext-diff', '-U0', '--', vim.fs.basename(name) }
  local ok = pcall(vim.system, cmd, { text = true }, function(res)
    vim.schedule(function()
      if git_diff.cache[buf] ~= entry then return end
      entry.counts = (res.code == 0) and parse_git_diff(res.stdout) or nil
      pcall(require('lualine').refresh, { place = { 'statusline' } })
    end)
  end)
  if not ok then entry.counts = nil end
end

local git_diff_timer = vim.uv.new_timer()
local function schedule_git_diff(force)
  git_diff_timer:stop()
  git_diff_timer:start(100, 0, vim.schedule_wrap(function()
    local buf = vim.api.nvim_get_current_buf()
    local entry = git_diff.cache[buf]
    if force or not entry or vim.uv.now() - entry.time > git_diff.max_age_ms then
      update_git_diff(buf)
    end
  end))
end

local git_diff_group = vim.api.nvim_create_augroup('LualineAsyncGitDiff', { clear = true })
vim.api.nvim_create_autocmd('BufEnter', { group = git_diff_group, callback = function() schedule_git_diff(false) end })
vim.api.nvim_create_autocmd({ 'BufWritePost', 'FocusGained', 'ShellCmdPost' }, {
  group = git_diff_group,
  callback = function() schedule_git_diff(true) end,
})
vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
  group = git_diff_group,
  callback = function(ev) git_diff.cache[ev.buf] = nil end,
})

local function git_diff_source()
  local entry = git_diff.cache[vim.api.nvim_get_current_buf()]
  return entry and entry.counts
end

local options = {
  --icons_enabled = true,
  icons_enabled = false,
  theme = 'gruvbox',
  -- globalstatus = true,
  refresh = {
    statusline = 1000,
    tabline = 1000,
    winbar = 1000,
  }
}

if vim.fn.has('win32') == 1 then
  options.component_separators = { left = '', right = '|' }
end

require('lualine').setup {
  options = options,
  sections = {
    lualine_a = {'mode'},
    lualine_b = {'branch', { 'diff', source = git_diff_source }, 'diagnostics'},
    lualine_c = {'filename'},
    lualine_x = {
      lsp_clients,
      getWords,
      getTabBufferInfo,
      'encoding',
      {
        'fileformat',
        symbols = {
          unix = 'unix',
          dos = 'win',
          mac = 'mac'
        }
      },
      'filetype'
    },
    lualine_y = {'progress'},
    lualine_z = {'location'}
  },
  inactive_sections = {
    lualine_a = {},
    lualine_b = {},
    lualine_c = {'filename'},
    lualine_x = {'location'},
    lualine_y = {},
    lualine_z = {}
  },
  tabline = {},
  winbar = {},
  inactive_winbar = {},
  extensions = {}
}

