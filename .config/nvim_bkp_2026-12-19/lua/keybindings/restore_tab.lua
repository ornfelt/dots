require('dbg_log').log_file(debug.getinfo(1, 'S').source)

-- { index = tab number it had, buffers = { { name, position } } }
local last_closed_tab = nil

local function buf_is_modified(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end

  -- Only the buffers :q itself would stop for: a nofile, nowrite, terminal or
  -- prompt buffer cannot be written, so there is nothing to "save first".
  local buftype = vim.api.nvim_get_option_value("buftype", { buf = buf })
  if buftype == "nofile" or buftype == "nowrite" or buftype == "terminal" or buftype == "prompt" then
    return false
  end

  return vim.api.nvim_get_option_value("modified", { buf = buf })
end

local function any_buffer_is_modified()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf_is_modified(buf) then
      return true, buf
    end
  end

  return false, nil
end

local function save_and_close_tab()
  local tab_count = vim.fn.tabpagenr('$')
  local tabpage = vim.api.nvim_get_current_tabpage()
  local windows = vim.api.nvim_tabpage_list_wins(tabpage)

  local has_modified, modified_buf = any_buffer_is_modified()

  if has_modified and modified_buf ~= nil and tab_count <= 1 and #windows == 1 then
    local name = vim.api.nvim_buf_get_name(modified_buf)
    if name == "" then
      name = "[No Name]"
    end

    vim.notify(
      "There are unsaved changes in: " .. name .. ". Save first or use :q! manually.",
      vim.log.levels.WARN
    )
    return
  end

  if tab_count <= 1 then
    --print("Cannot save tab state: only one tab open.")
    vim.cmd("q")
    return
  end

  if #windows > 1 then
    vim.cmd("q")
    return
  end

  local buffers = {}

  for _, win in ipairs(windows) do
    local buf = vim.api.nvim_win_get_buf(win)
    local name = vim.api.nvim_buf_get_name(buf)
    -- A [No Name] buffer has nothing to reopen
    if name ~= "" then
      table.insert(buffers, {
        name = name,
        position = vim.api.nvim_win_get_cursor(win),
      })
    end
  end

  -- A tab with nothing worth reopening leaves the one remembered before alone
  if #buffers > 0 then
    last_closed_tab = { index = vim.fn.tabpagenr(), buffers = buffers }
  end
  vim.cmd("tabclose")
end

local function restore_tab()
  if not last_closed_tab or #last_closed_tab.buffers == 0 then
    print("No closed tab to restore.")
    return
  end

  -- Back where it was closed, whichever tab is current now: [N]tabnew opens
  -- the tab after tab N, and 0tabnew before the first
  local after = math.min(last_closed_tab.index - 1, vim.fn.tabpagenr("$"))
  vim.cmd(after .. "tabnew")

  for _, buf_data in ipairs(last_closed_tab.buffers) do
    vim.cmd.edit(vim.fn.fnameescape(buf_data.name))
    -- The file may have got shorter since the tab was closed
    local line = math.min(buf_data.position[1], vim.api.nvim_buf_line_count(0))
    vim.api.nvim_win_set_cursor(0, { line, buf_data.position[2] })
  end

  last_closed_tab = nil
end

-- bind m-q: save_and_close_tab (n)
vim.keymap.set("n", "<M-q>", save_and_close_tab, { noremap = true, silent = true })
-- bind m-s-t: restore_tab (n)
vim.keymap.set("n", "<M-S-T>", restore_tab, { noremap = true, silent = true })

if vim.fn.has("win32") == 1 then
  -- bind ctrl-z: detach current UI (n)
  vim.keymap.set("n", "<C-z>", "<Cmd>detach<CR>", { noremap = true, silent = true })
end

local function is_remote_ui()
  for _, ui in ipairs(vim.api.nvim_list_uis()) do
    local info = vim.api.nvim_get_chan_info(ui.chan)

    if info.stream == "socket" then
      return true
    end
  end

  return false
end

local function is_headless_server()
  return vim.tbl_contains(vim.v.argv, "--headless")
end

vim.api.nvim_create_user_command("NvimServerInfo", function()
  print("Remote UI:       " .. tostring(is_remote_ui()))
  print("Headless server: " .. tostring(is_headless_server()))
end, {})

-- Which nvim an exe is. My fork, rim (its Rust port) and an installed nvim are
-- all called nvim, so the dir the exe is in tells them apart
local FORK_NAME = "my fork (ornfelt/neovim)"
local RIM_NAME = "rim (the Rust port of my fork)"
local FORK_DIR = "/dev/c/neovim"
local RIM_DIR = "/dev/rs/rim"

local function clone_dir(dir)
  return (vim.env.code_root_dir or vim.fn.expand("~")) .. dir
end

local function nvim_variant(exe)
  local function fold(path)
    path = vim.fs.normalize(path)
    return vim.fn.has("win32") == 1 and path:lower() or path
  end

  local builds = {
    { FORK_NAME, clone_dir(FORK_DIR) },
    { RIM_NAME, clone_dir(RIM_DIR) },
  }
  -- where run-custom-nvim.ps1 installs the fork
  if vim.env.LOCALAPPDATA then
    table.insert(builds, { FORK_NAME, vim.env.LOCALAPPDATA .. "/nvim-fork" })
  end

  for _, build in ipairs(builds) do
    if vim.startswith(fold(exe), fold(build[2]) .. "/") then
      return build[1]
    end
  end

  return "installed nvim"
end

-- What the fork and rim follow (base), counted in the fork's clone: both versions
-- name a commit of the fork, rim's the one it is ported from. The same as in the
-- new config's nvconf/features/nvim_info.lua
local GIT_TIMEOUT_MS = 20000
local UPSTREAM_MASTER = "upstream/master"
local FORK_MASTER = "origin/master"
local RIM_MAIN = "origin/main"
local SOURCES = {
  [FORK_NAME] = {
    base = UPSTREAM_MASTER,
    base_name = "upstream",
    repo_name = "my fork's master",
    branches = { { FORK_DIR, UPSTREAM_MASTER }, { FORK_DIR, FORK_MASTER } },
  },
  [RIM_NAME] = {
    base = FORK_MASTER,
    base_name = "my fork",
    repo_name = "rim's main",
    branches = { { FORK_DIR, FORK_MASTER }, { RIM_DIR, RIM_MAIN } },
  },
}

-- The first line of the output, or nil and the first line of the error
local function git(dir, ...)
  local cmd = { "git", "-C", clone_dir(dir), ... }
  local ok, proc = pcall(vim.system, cmd, { text = true, env = { GIT_TERMINAL_PROMPT = "0" } })
  if not ok then
    return nil, tostring(proc)
  end
  local res = proc:wait(GIT_TIMEOUT_MS)
  if res.code ~= 0 then
    return nil, (res.stderr or ""):match("[^\r\n]+") or ("git ended with code " .. res.code)
  end
  return res.stdout:match("[^\r\n]*")
end

local function count_behind(commit, base)
  local count, err = git(FORK_DIR, "rev-list", "--count", commit .. ".." .. base, "--")
  return tonumber(count), err
end

local function describe_behind(count, base_name)
  if count == 0 then
    return "in sync with " .. base_name
  end
  return ("%d commit%s behind %s"):format(count, count == 1 and "" or "s", base_name)
end

local function nvim_fetch(source)
  for _, branch in ipairs(source.branches) do
    local remote, name = branch[2]:match("^([^/]+)/(.+)$")
    local _, err = git(branch[1], "fetch", "--quiet", "--no-tags", remote, name)
    if err then
      return err
    end
  end
end

-- Whether the running build is behind, by what git fetched last; and its own repo,
-- when that gives another answer
local function nvim_sync(source, version)
  local commit = version:match("%+g(%x+)")
  if not commit then
    return "unknown: no commit in the version"
  end
  local build, err = count_behind(commit, source.base)
  if not build then
    return "unknown: " .. err
  end
  local newest = git(FORK_DIR, "log", "-1", "--format=%h, %cs", source.base)
  local text = ("%s (%s)"):format(describe_behind(build, source.base_name), newest)

  local pushed = FORK_MASTER
  if source == SOURCES[RIM_NAME] then
    pushed = git(RIM_DIR, "show", RIM_MAIN .. ":upstream_info.txt")
  end
  local repo = pushed and count_behind(pushed, source.base)
  if repo and repo ~= build then
    text = ("%s; %s is %s"):format(text, source.repo_name, describe_behind(repo, "it"))
    if repo < build then
      text = text .. ": pull and rebuild"
    end
  end
  return text
end

-- :NvimInfo! fetches first
vim.api.nvim_create_user_command("NvimInfo", function(args)
  -- the first line of :version, vim.version() leaves out a dev build's commit count
  local version = vim.api.nvim_exec2("version", { output = true }).output:match("NVIM [^\n]+")
  local variant = nvim_variant(vim.v.progpath)
  print("Running: " .. variant)
  print("Version: " .. version)
  local source = SOURCES[variant]
  if source then
    local err = args.bang and nvim_fetch(source)
    print("Sync:    " .. nvim_sync(source, version) .. (err and ("; not fetched: " .. err) or ""))
  end
  print("Exe:     " .. vim.v.progpath)
  print("Runtime: " .. vim.env.VIMRUNTIME)
end, { bang = true })
