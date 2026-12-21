-- `hellow<Tab>` in insert mode puts the filetype's hello world below the cursor line and leaves
-- insert mode, the cursor on its first line: a starting point for a new file. The templates are
-- {code_root_dir}/dev/x/utils/hellow/hellow.<ext>, one per language (37 filetypes). The text is
-- read in without :read, so the template file does not become the alternate file (`<C-^>`, `:e #`
-- stay on the file before, N42).
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')

local M = {}

local TRIGGER = 'hellow<Tab>'
local TEMPLATE_DIR = 'dev/x/utils/hellow' -- under $code_root_dir
local TEMPLATE_NAME = 'hellow.'
local MSG_MISSING = 'hellow: no template %s'
local LEAVE_AND_READ = "<Esc><Cmd>lua require('nvconf.features.hellow').read()<CR>"

-- filetype -> the template's extension (the filetype itself when they match)
M.TEMPLATES = {
  asm = 'asm',
  c = 'c',
  clojure = 'clj',
  cobol = 'cob',
  cpp = 'cpp',
  cs = 'cs',
  dart = 'dart',
  erlang = 'erl',
  elixir = 'ex',
  fortran = 'f90',
  fsharp = 'fs',
  go = 'go',
  groovy = 'groovy',
  haskell = 'hs',
  java = 'java',
  julia = 'jl',
  javascript = 'js',
  javascriptreact = 'js',
  kotlin = 'kt',
  lua = 'lua',
  ocaml = 'ml',
  nim = 'nim',
  pascal = 'pas',
  perl = 'pl',
  php = 'php',
  python = 'py',
  r = 'r',
  ruby = 'rb',
  rust = 'rs',
  scala = 'scala',
  scheme = 'scm',
  st = 'st',
  swift = 'swift',
  typescript = 'ts',
  typescriptreact = 'ts',
  vb = 'vb',
  zig = 'zig',
}

---The template file of a filetype (nil when it has none).
---@param filetype string
---@return string?
function M.template(filetype)
  local ext = M.TEMPLATES[filetype]
  return ext and paths.join(paths.code_root(), TEMPLATE_DIR, TEMPLATE_NAME .. ext) or nil
end

---Puts the buffer's template below the cursor line, the cursor on the first non-blank of its first
---line (as :read does).
function M.read()
  local file = M.template(vim.bo.filetype)
  local lines = file and paths.read_lines(file)
  if not lines then
    log.warn(MSG_MISSING:format(file or vim.bo.filetype))
    return
  end
  local row = vim.api.nvim_win_get_cursor(0)[1]
  vim.api.nvim_buf_set_lines(0, row, row, false, lines)
  local first = lines[1] or ''
  vim.api.nvim_win_set_cursor(0, { row + 1, #first:match('^%s*') })
end

function M.setup()
  -- sorted, so the keymap export lists them the same way on every start (N48)
  local filetypes = vim.tbl_keys(M.TEMPLATES)
  table.sort(filetypes)
  keymap.buffer_set('hellow', {
    -- insert mode ends first (the cursor moves left, as <Esc> does), then the text goes in
    { TRIGGER, LEAVE_AND_READ, mode = F.mode.I, desc = "Insert the filetype's hello world below the line" },
  }, { filetypes = filetypes })
end

return M
