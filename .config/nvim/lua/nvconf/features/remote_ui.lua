-- nvim as a server with a UI attached: on Windows <C-z> detaches the UI (:detach) and the server
-- keeps running, to be attached again with `nvim --remote-ui --server <address>`; nvim's own
-- <C-z> (suspend through job control) does not exist there. :NvimServerInfo says whether a remote
-- (socket) UI is attached and whether this nvim runs headless.
local command = require('nvconf.core.command')
local flags = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local SOCKET = 'socket'
local HEADLESS_ARG = '--headless'

---Whether any attached UI talks over a socket.
---@return boolean
function M.is_remote_ui()
  for _, ui in ipairs(vim.api.nvim_list_uis()) do
    if ui.chan and vim.api.nvim_get_chan_info(ui.chan).stream == SOCKET then
      return true
    end
  end
  return false
end

---Whether nvim was started with --headless.
---@return boolean
function M.is_headless()
  return vim.tbl_contains(vim.v.argv, HEADLESS_ARG)
end

function M.setup()
  keymap.map('<C-z>', '<Cmd>detach<CR>', { os = flags.os.WINDOWS, overrides = true, desc = 'Detach the UI; the nvim server keeps running' })
  command.command('NvimServerInfo', function()
    print('Remote UI:       ' .. tostring(M.is_remote_ui()))
    print('Headless server: ' .. tostring(M.is_headless()))
  end, { desc = 'Print whether a remote (socket) UI is attached and whether nvim runs headless' })
end

return M
