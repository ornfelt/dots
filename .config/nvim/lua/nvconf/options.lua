-- Editor options: only the ones that differ from nvim's defaults (nvim already has hlsearch,
-- incsearch, smarttab, autoindent, autoread, wildmenu, utf-8, filetype plugin indent on, no
-- bells). Filetype-local ones live in after/ftplugin; the completion options with completion.
local paths = require('nvconf.core.paths')
local platform = require('nvconf.core.platform')

local M = {}

-- cd to the buffer's git root once at startup instead of following each file with 'autochdir'
local USE_ROOTER = false
local GIT_MARKER = '.git'
-- the undo files' dir under the home dir ($USERPROFILE on Windows), as the old vim setup had it
local UNDO_DIR = '.vim/undodir'
local LANG = 'en_US.UTF-8'
local PYTHON_ENV = 'PYTHON_PATH' -- the python the python provider runs; without it the provider is off
local PROVIDER_OFF = 0
-- 'shell' on Windows, nvim's own default there without $SHELL
local WINDOWS_SHELL = 'cmd.exe'

---@return string
local function undo_dir()
  local home = platform.is_windows and paths.env('USERPROFILE') or paths.env('HOME')
  local dir = paths.join(home and paths.normalize(home) or paths.roots().home, UNDO_DIR)
  paths.make_dir(dir)
  return dir
end

---nvim's python provider (:python3, plugins written in python; needs the pynvim package): on only
---with $PYTHON_PATH. No plugin here needs it, but nvim's python ftplugin asks for it, and the search
---took ~200 ms at the first python file on Windows (R46).
function M.python_provider()
  local python = paths.env(PYTHON_ENV)
  if python then
    vim.g.python3_host_prog = python
  else
    vim.g.loaded_python3_provider = PROVIDER_OFF
  end
end

function M.setup()
  local o, opt = vim.o, vim.opt

  -- look
  o.termguicolors = true
  o.background = 'dark'
  o.number = true
  o.cursorline = true
  o.scrolloff = 8 -- lines kept above and below the cursor
  o.wrap = false

  -- typing: how long a mapped sequence waits for its next key, and the idle time before
  -- CursorHold (hover, diagnostics) and a swap write
  o.timeoutlen = 500
  o.updatetime = 500

  -- indent with 4 spaces; softtabstop follows shiftwidth
  o.expandtab = true
  o.smartindent = true
  o.tabstop = 4
  o.shiftwidth = 4
  o.softtabstop = -1
  o.shiftround = true

  -- search: any case, unless the pattern has a capital (B2, R15); \C / \c override either way
  o.ignorecase = true
  o.smartcase = true

  -- the system clipboard for every yank and put
  o.clipboard = 'unnamedplus'

  -- files: no swap or backup files, persistent undo, write on :next / :make and friends
  o.writebackup = false
  o.swapfile = false
  o.undofile = true
  o.undodir = undo_dir()
  o.autowrite = true
  o.autochdir = not USE_ROOTER

  -- windows, history, sessions
  o.splitbelow = true
  o.splitright = true
  o.history = 50
  -- :mksession (<leader>m) saves only what is on screen: tabs, their windows and sizes, each
  -- window's file and cursor. Left out of the default: buffers (every hidden buffer came back on
  -- load and the file only grew), folds, curdir ('autochdir' moves it anyway; without it the
  -- paths are written in full), blank, help and terminal windows.
  o.sessionoptions = 'tabpages,winsize'

  -- :find and gf search below the cwd; the completion of :e skips node_modules
  opt.path:append('**')
  opt.wildignore:append('*/node_modules/*')
  -- insert completion also from the spell dictionary when 'spell' is on; no completion messages
  opt.complete:append('kspell')
  opt.shortmess:append('c')

  -- started from Git Bash, nvim takes 'shell' from $SHELL (bash) but keeps cmd's flags (/s /c), so
  -- every :! and system() failed (R35)
  if platform.is_windows then
    o.shell = WINDOWS_SHELL
  end

  M.python_provider()
  vim.env.LANG = LANG

  vim.diagnostic.config({ virtual_text = true })

  if USE_ROOTER then
    local au = require('nvconf.core.autocmd')
    au.autocmd('VimEnter', {
      group = au.augroup('nvconf.options'),
      once = true,
      callback = function()
        vim.cmd.cd(paths.ex(vim.fs.root(0, GIT_MARKER) or '.'))
      end,
      desc = 'Options: cd to the git root of the first buffer',
    })
  end
end

return M
