-- Comment.nvim (the ornfelt fork): comments lines and blocks. Its own maps are off; the ones the
-- old config ended up with are set here, so the keymap export sees them: <C-k> toggles the line
-- (normal) or the selection (visual), gb the block, gco / gcO / gcA add a comment below / above /
-- at the end of the line. nvim's own gc / gcc stay as they are.
local F = require('nvconf.core.flags')

local M = {}

local LINE, BLOCK = '<C-k>', 'gb'

---A count-aware toggle: the current line(s) without a count, count lines with one.
---@param kind 'linewise'|'blockwise'
---@return fun(): string
local function toggle_current(kind)
  return function()
    return vim.v.count == 0 and ('<Plug>(comment_toggle_%s_current)'):format(kind) or ('<Plug>(comment_toggle_%s_count)'):format(kind)
  end
end

---@param plugin { map: fun(lhs: string, rhs: string|function, opts: table) }
function M.init(plugin)
  plugin.map(LINE, toggle_current('linewise'), { expr = true, silent = false, desc = 'Comment toggle current line' })
  plugin.map(BLOCK, toggle_current('blockwise'), { expr = true, silent = false, desc = 'Comment toggle current block' })
  plugin.map(LINE, '<Plug>(comment_toggle_linewise_visual)', { mode = F.mode.X, silent = false, desc = 'Comment toggle linewise (visual)' })
  plugin.map(BLOCK, '<Plug>(comment_toggle_blockwise_visual)', { mode = F.mode.X, silent = false, desc = 'Comment toggle blockwise (visual)' })
  plugin.map('gco', function()
    require('Comment.api').insert.linewise.below()
  end, { silent = false, desc = 'Comment insert below' })
  plugin.map('gcO', function()
    require('Comment.api').insert.linewise.above()
  end, { silent = false, desc = 'Comment insert above' })
  plugin.map('gcA', function()
    require('Comment.api').locked('insert.linewise.eol')()
  end, { silent = false, desc = 'Comment insert end of line' })
end

function M.setup()
  require('Comment').setup({
    padding = false, -- no space between the comment string and the text
    toggler = { line = LINE, block = BLOCK },
    opleader = { line = LINE, block = BLOCK },
    mappings = { basic = false, extra = false },
  })
end

return M
