-- The editor's own autocmds, the ones that belong to no feature: comment leaders are never
-- continued on a new line, a yank flashes, file windows keep their line numbers, a few filetypes
-- indent by two spaces, a C / C++ / C# / Rust file hides its build dirs from 'wildignore' globs,
-- and a .txt / .sql file with mixed line endings is read again as a DOS file.
--
-- The FileType ones run after nvim's own ftplugins (those are enabled before the user config is
-- read, so their autocmds come first): what they set here wins, as an after/ftplugin file would.
local au = require('nvconf.core.autocmd')
local paths = require('nvconf.core.paths')

local M = {}

local GROUP = 'nvconf.autocmds'
-- 'formatoptions' flags taken out in every buffer: c (wrap comments), r (<CR> continues a
-- comment), o (o / O continue a comment)
local NO_COMMENT_FLAGS = { 'c', 'r', 'o' }
-- filetypes indented with spaces, this many per level
M.INDENT_WIDTH = 2
M.INDENT_FILETYPES = {
  'lua',
  'json',
  'jsonc',
  'cmake',
  'yaml',
  'javascript',
  'javascriptreact',
  'typescript',
  'typescriptreact',
  'html',
  'css',
  'scss',
  'vue',
  'svelte',
}
-- build output dirs a filetype's projects have: added to the global 'wildignore' once a buffer
-- of that filetype is opened, so ** globs (:find, :vimgrep, gf) skip them from then on
M.BUILD_DIRS = {
  rust = { '*/target/*' },
  cs = { '*/bin/*', '*/obj/*' },
  c = { '*/build/*' },
  cpp = { '*/build/*' },
}
-- files read again as DOS (CRLF) files when their line endings are mixed (R33), which hides the
-- ^M of the CRLF lines; a save then writes every line with CRLF
M.DOS_PATTERNS = { '*.txt', '*.sql' }
local DOS = 'dos'
local UNIX = 'unix'
-- a line that still ends in a carriage return after a unix read
local CR_AT_EOL = [[\r$]]

---Adds a filetype's build dirs to 'wildignore' (each once).
---@param filetype string
function M.hide_build_dirs(filetype)
  local dirs = M.BUILD_DIRS[filetype]
  if not dirs then
    return
  end
  local list = vim.opt.wildignore:get()
  for _, dir in ipairs(dirs) do
    if not vim.tbl_contains(list, dir) then
      table.insert(list, dir)
    end
  end
  vim.opt.wildignore = list
end

---Sets the buffer's indent to INDENT_WIDTH spaces.
---@param buf integer
local function indent_with_spaces(buf)
  local bo = vim.bo[buf]
  bo.shiftwidth = M.INDENT_WIDTH
  bo.tabstop = M.INDENT_WIDTH
  bo.softtabstop = M.INDENT_WIDTH
  bo.expandtab = true
end

---Reads the buffer's file again as a DOS file when nvim read it as unix and a line still ends in
---a carriage return: a file with mixed line endings (B111, R33). An LF file and a CRLF file (nvim
---reads that as dos itself) stay as read, so a save keeps their line endings.
---@param buf integer
local function reread_mixed_as_dos(buf)
  if vim.bo[buf].fileformat ~= UNIX then
    return
  end
  vim.api.nvim_buf_call(buf, function()
    if vim.fn.search(CR_AT_EOL, 'cnw') == 0 then
      return
    end
    vim.cmd('edit ++ff=' .. DOS .. ' ' .. paths.ex(vim.api.nvim_buf_get_name(buf)))
  end)
end

function M.setup()
  local group = au.augroup(GROUP)
  au.autocmd('FileType', {
    group = group,
    callback = function()
      vim.opt_local.formatoptions:remove(NO_COMMENT_FLAGS)
    end,
    desc = "Don't continue comments: c, r and o out of 'formatoptions'",
  })
  au.autocmd('FileType', {
    group = group,
    pattern = M.INDENT_FILETYPES,
    callback = function(ev)
      indent_with_spaces(ev.buf)
    end,
    desc = 'Indent with 2 spaces',
  })
  -- sorted, so the keymap export lists them the same way on every start (N48)
  local build_filetypes = vim.tbl_keys(M.BUILD_DIRS)
  table.sort(build_filetypes)
  au.autocmd('FileType', {
    group = group,
    pattern = build_filetypes,
    callback = function(ev)
      M.hide_build_dirs(ev.match)
    end,
    desc = "Add the filetype's build dirs to 'wildignore'",
  })
  au.autocmd('TextYankPost', {
    group = group,
    callback = function()
      -- nvim 0.13 calls it hl_op and deprecates the old name
      (vim.hl.hl_op or vim.hl.on_yank)()
    end,
    desc = 'Flash the yanked text',
  })
  au.autocmd('BufWinEnter', {
    group = group,
    callback = function(ev)
      -- file buffers only: a terminal, help or plugin window keeps its own setting (B113)
      if vim.bo[ev.buf].buftype == '' then
        vim.wo.number = true
      end
    end,
    desc = 'Line numbers in every window that shows a file',
  })
  au.autocmd('BufRead', {
    group = group,
    pattern = M.DOS_PATTERNS,
    callback = function(ev)
      reread_mixed_as_dos(ev.buf)
    end,
    desc = 'Read a .txt / .sql file with mixed line endings again as DOS (no ^M)',
  })
end

return M
