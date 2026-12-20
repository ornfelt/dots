require('dbg_log').log_file(debug.getinfo(1, 'S').source)

local myconfig = require("myconfig")

-- Only <leader>wo is left here until R23 (the path cycling fix and the env-var key) is answered;
-- the rest of the old file is nvconf.features.paths (group 7), whose toggle_line() is the
-- recommended replacement.

local my_notes_path = myconfig.my_notes_path
local code_root_dir = myconfig.code_root_dir
local ps_profile_path = myconfig.ps_profile_path

-- {code_root_dir} only collapses a path that carries on into one of these (loosely: a prefix)
local CODE_ROOT_SUBDIRS = { "code", "dev" }

-- vim.pesc() escapes a string so it can be used as a lua PATTERN. A
-- REPLACEMENT needs the opposite escaping -- '%' is the only character that
-- means anything there -- so a pattern escape used as one writes its own
-- backslashes into the result: lua 5.1 quietly drops the '%' and lua 5.4
-- refuses the whole gsub with "invalid use of '%' in replacement string".
local function resc(s)
  return (s:gsub("%%", "%%%%"))
end

-- myconfig builds ps_profile_path out of an environment variable, and an
-- unset one leaves the string "nil" behind. There is nothing to collapse to
-- in that case -- and collapsing it anyway rewrites a literal "nil/" in
-- ordinary text.
local function has_ps_profile_path()
  return ps_profile_path ~= nil and ps_profile_path ~= "" and not ps_profile_path:match("^nil/?$")
end

function ReplacePathBasedOnContext()
  if not my_notes_path or not code_root_dir then
    print("Environment variables 'my_notes_path' or 'code_root_dir' are not set.")
    return
  end

  local line = vim.fn.getline(".")
  local is_windows = vim.loop.os_uname().sysname:lower():find("windows") ~= nil
  local home_directory = os.getenv("HOME")

  if myconfig.should_debug_print() then
    print("input line: " .. line)
    print("my_notes_path: " .. my_notes_path)
    print("code_root_dir: " .. code_root_dir)
    print("ps_profile_path: " .. ps_profile_path)
    print("conf_dir: " .. myconfig.get_conf_dir())
    print("home_directory: " .. (home_directory or "nil"))
  end

  -- vim.pesc escapes the directory for use as a lua pattern (the left hand
  -- side); resc escapes it for use as a replacement (the right hand side).
  if line:find("{my_notes_path}/", 1, true) or line:find("{code_root_dir}/", 1, true) or line:find("{conf_dir}/", 1, true) then
    line = line:gsub("{my_notes_path}", resc(my_notes_path))
    line = line:gsub("{code_root_dir}", resc(code_root_dir))
    line = line:gsub("{conf_dir}", resc(myconfig.get_conf_dir()))
  else
    line = line:gsub(vim.pesc(my_notes_path), "{my_notes_path}/")
    --line = line:gsub(vim.pesc(code_root_dir), "{code_root_dir}/")
    -- only below the code dirs (code, dev): the whole home dir must not collapse
    for _, sub in ipairs(CODE_ROOT_SUBDIRS) do
      line = line:gsub(vim.pesc(code_root_dir) .. "(/?" .. sub .. ")", "{code_root_dir}/%1")
    end
    line = line:gsub(vim.pesc(myconfig.get_conf_dir()), "{conf_dir}/")
  end

  if has_ps_profile_path() then
    if line:find("{ps_profile_path}/", 1, true) then
      line = line:gsub("{ps_profile_path}", resc(ps_profile_path))
    else
      line = line:gsub(vim.pesc(ps_profile_path), "{ps_profile_path}/")
    end
  end

  -- HOME replacement handling for unix
  -- Keep track of home replacement since we don't want to translate
  -- /home/jonas -> $HOME and then translate back later...
  local home_replaced = false
  if not is_windows and home_directory then
    if line:find(home_directory, 1, true) then
      line = line:gsub(vim.pesc(home_directory), "$HOME")
      home_replaced = true
    else
      line = line:gsub("%$HOME", resc(home_directory))
    end
  end

  -- Generalized Unix-like environment variables replacement
  line = line:gsub('%$([%w_]+)', function(env_var_name)
    if env_var_name == "HOME" and home_replaced then
      return "$" .. env_var_name
    end
    local env_var_value = os.getenv(env_var_name)
    if env_var_value then
      -- what a gsub callback hands back is used verbatim, so no escaping here
      return env_var_value
    else
      return "$" .. env_var_name -- Leave as is if not found
    end
  end)

  -- Handle potential Windows environment paths like $env:variable_name
  if is_windows then
    line = line:gsub('%$env:([%w_]+)', function(env_var_name)
      local env_var_value = os.getenv(env_var_name)
      if env_var_value then
        return env_var_value
      else
        return "$env:" .. env_var_name -- Leave as is if not found
      end
    end)
  end

  line = myconfig.normalize_path(line) -- Just to replace any consecutive slashes again...
  -- Update line in buffer
  vim.fn.setline(".", line)
end

-- bind leader-wo: ReplacePathBasedOnContext (n)
vim.api.nvim_set_keymap('n', '<leader>wo', ':lua ReplacePathBasedOnContext()<CR>', { noremap = true, silent = true })
