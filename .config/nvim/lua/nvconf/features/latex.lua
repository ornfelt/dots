-- Saving a .tex file builds its PDF: pdflatex runs on it in the background, in the file's dir (the
-- .pdf, .aux and .log land beside the .tex). It never stops to ask (B112: without nonstopmode a
-- LaTeX error left pdflatex waiting on its input for good, one more per save); a failed build says
-- so with the error pdflatex reported. A save while a build of the same file runs builds once more
-- after it, so the PDF always shows the last save. Nothing happens where pdflatex is not
-- installed. <M-x> (nvconf.features.compile) builds and opens the PDF in a terminal instead.
local au = require('nvconf.core.autocmd')
local log = require('nvconf.core.log')
local platform = require('nvconf.core.platform')

local M = {}

local GROUP = 'nvconf.latex'
local PATTERN = '*.tex'
M.PROGRAM = 'pdflatex'
M.ARGS = { '-interaction=nonstopmode', '-halt-on-error', '-file-line-error' }
-- the line of pdflatex's output that names the error: -file-line-error's "<file>:<line>: <what>",
-- else TeX's own "! <what>"
local ERROR_LINES = { '^[^:]+:%d+: .+', '^! .+' }
local MSG_FAILED = 'pdflatex %s: exit %d%s'

---@type table<string, 'running'|'again'> the files being built: 'again' when saved meanwhile
local building = {}

---The error line in pdflatex's output, if it printed one.
---@param lines string[]
---@return string?
local function error_line(lines)
  for _, pattern in ipairs(ERROR_LINES) do
    for _, line in ipairs(lines) do
      if line:match(pattern) then
        return line
      end
    end
  end
  return nil
end

---Builds the PDF of a .tex file (a second call while it runs queues one more build).
---@param file string the .tex file's full path
function M.build(file)
  if building[file] then
    building[file] = 'again'
    return
  end
  building[file] = 'running'
  local cmd = vim.list_extend({ M.PROGRAM }, M.ARGS)
  table.insert(cmd, vim.fs.basename(file))
  platform.run_async(cmd, { cwd = vim.fs.dirname(file) }, function(res)
    local again = building[file] == 'again'
    building[file] = nil
    if res.code ~= 0 then
      local why = error_line(res.lines) or (res.code < 0 and res.stderr or nil)
      log.warn(MSG_FAILED:format(vim.fs.basename(file), res.code, why and (': ' .. why) or ''))
    end
    if again then
      M.build(file)
    end
  end)
end

---Whether a build is running.
---@return boolean
function M.is_building()
  return next(building) ~= nil
end

function M.setup()
  au.autocmd('BufWritePost', {
    group = au.augroup(GROUP),
    pattern = PATTERN,
    callback = function(ev)
      if platform.executable(M.PROGRAM) then
        M.build(vim.api.nvim_buf_get_name(ev.buf))
      end
    end,
    desc = 'Build the PDF with pdflatex',
  })
end

return M
