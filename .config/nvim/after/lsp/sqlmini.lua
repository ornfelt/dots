-- sqlmini: the user's own SQL language server (SqlMiniLsp, built under $code_root_dir), the
-- newest net*/ build nvconf.lsp.servers found. With UseCustomLspForSql it serves sql buffers
-- (sqls is off then); otherwise only *.csql files, for trying it out. The root is the nearest
-- dir with a .git or a *.sqlproj (B48: the old "sqlproj" marker matched no project file).
local SQL_FILETYPES = { 'sql', 'mysql' }
local TRY_FILETYPES = { 'csql' }

---@param name string
---@return boolean
local function root_marker(name)
  return name == '.git' or name:match('%.sqlproj$') ~= nil
end

local found = require('nvconf.lsp').found('sqlmini')

---@type vim.lsp.Config
return {
  cmd = found and vim.list_extend(vim.list_slice(found), { '--stdio' }) or nil,
  filetypes = require('nvconf.settings').get('UseCustomLspForSql') and SQL_FILETYPES or TRY_FILETYPES,
  root_dir = function(bufnr, on_dir)
    on_dir(vim.fs.root(bufnr, root_marker))
  end,
}
