-- rust-analyzer: cargo features from $CARGO_FEATURES ("a,b" or "a b"), else all features; the
-- inactive-code hints off. nvim-lspconfig's lsp/rust_analyzer.lua finds the root (cargo
-- metadata's workspace) and adds its commands.
--
--   CARGO_FEATURES=use_sound,threadsafe nvim src/main.rs
local FEATURES_ENV = 'CARGO_FEATURES'

---@return string[]?
local function env_features()
  local value = require('nvconf.core.paths').env(FEATURES_ENV)
  if not value then
    return nil
  end
  local list = {}
  for feature in value:gmatch('[^,%s]+') do
    table.insert(list, feature)
  end
  return #list > 0 and list or nil
end

local features = env_features()

---@type vim.lsp.Config
return {
  settings = {
    ['rust-analyzer'] = {
      cargo = {
        features = features,
        allFeatures = features == nil,
      },
      diagnostics = { disabled = { 'inactive-code' } },
    },
  },
  -- with DebugPrint: the features the client starts with
  on_init = function()
    require('nvconf.core.log').debug(function()
      return '[rust-analyzer] ' .. FEATURES_ENV .. ': ' .. (features and table.concat(features, ', ') or '(not set, using allFeatures)')
    end)
  end,
}
