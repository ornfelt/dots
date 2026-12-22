-- The user's markdown viewer ({code_root_dir}/dev/x/utils/md/py or .../ts, a local web app on port
-- 5000 / 5001) shows copies of notes kept in its md_files/ dir; its metadata.json says where each
-- came from (the repo, branch and path in it, for the viewer's GitHub button; outside a repo only
-- the path). :MdCopy / :MdCopyAs put the current note there, and from then on every save of the
-- note copies it again, under every name it was copied as. :MdUnlink takes the note's copies out,
-- :MdOpen shows it in the browser. UseTsMdViewer picks the ts viewer, asked on every command.
local au = require('nvconf.core.autocmd')
local command = require('nvconf.core.command')
local git = require('nvconf.core.git')
local log = require('nvconf.core.log')
local paths = require('nvconf.core.paths')
local settings = require('nvconf.settings')

local M = {}

local GROUP = 'nvconf.md_sync'
local PATTERN = '*.md'
local EXT = 'md'
local SETTING = 'UseTsMdViewer'
-- the viewer projects, relative to paths.code_root(): one dir per variant
M.VIEWER_DIR = 'dev/x/utils/md'
M.PORTS = { py = 5000, ts = 5001 }
local VARIANT = { PY = 'py', TS = 'ts' }
local MD_FILES = 'md_files'
local META_FILE = 'metadata.json'
local URL = 'http://127.0.0.1:%d/view/%s'
-- the viewer reads metadata.json as an object: an empty table must not be written as a list ([])
local EMPTY_OBJECT = '{}'
local DEFAULT_BRANCH = 'main'
local REMOTE = 'remote.origin.url'
-- user:token@ in an http(s) remote: never written down (N49)
local CREDENTIALS = '^(https?://)[^/@]*@'
local PREFIX = '[md] '
local MSG = {
  NO_FILE = 'no file',
  NOT_MD = 'not a markdown file: %s',
  COPIED = 'copied: %s  ->  %s',
  COPY_FAILED = 'copy failed: %s',
  SYNC_FAILED = 'sync of %s failed: %s',
  UNLINKED = 'unlinked: %s',
  UNLINK_FAILED = 'unlink of %s failed: %s',
  NOT_IN_VIEWER = 'not in the %s viewer: %s',
  META_FAILED = 'cannot write %s: %s',
}
local NOT_FOUND = '^ENOENT'

---@param msg string
local function info(msg)
  log.info(PREFIX .. msg)
end

---@param msg string
local function fail(msg)
  log.error(PREFIX .. msg)
end

---@param file string
---@return boolean
local function is_md(file)
  return vim.fn.fnamemodify(file, ':e'):lower() == EXT
end

---'ts' or 'py': the viewer UseTsMdViewer picks.
---@return string
function M.variant()
  return settings.get(SETTING) and VARIANT.TS or VARIANT.PY
end

---@class nvconf.MdProject
---@field variant string
---@field dir string the viewer project
---@field md_files string where the copies go
---@field meta string its metadata.json
---@field port integer

---The viewer project of a variant (default the one in force).
---@param variant? string
---@return nvconf.MdProject
function M.project(variant)
  variant = variant or M.variant()
  local dir = paths.join(paths.code_root(), M.VIEWER_DIR, variant)
  return {
    variant = variant,
    dir = dir,
    md_files = paths.join(dir, MD_FILES),
    meta = paths.join(dir, META_FILE),
    port = M.PORTS[variant],
  }
end

---metadata.json as a table: name -> entry. Missing, broken or not an object: empty.
---@param path string
---@return table<string, table>
function M.read_meta(path)
  local lines = paths.read_lines(path)
  if not lines then
    return {}
  end
  local ok, meta = pcall(vim.json.decode, table.concat(lines, '\n'), { luanil = { object = true, array = true } })
  if not ok or type(meta) ~= 'table' or (next(meta) ~= nil and vim.islist(meta)) then
    return {}
  end
  return meta
end

---@param path string
---@param meta table<string, table>
local function write_meta(path, meta)
  local ok, err = paths.write_lines(path, { next(meta) == nil and EMPTY_OBJECT or vim.json.encode(meta) })
  if not ok then
    fail(MSG.META_FAILED:format(path, err))
  end
end

---A git remote without the user name and token an http(s) url may carry (N49).
---@param url string
---@return string
function M.strip_credentials(url)
  return (url:gsub(CREDENTIALS, '%1'))
end

---Where file comes from in git: its repo's root, the origin remote (no credentials), the branch
---and the path in the repo; nil outside a repo.
---@param file string normalized
---@return table?
function M.git_info(file)
  local root = paths.git_root(vim.fs.dirname(file))
  if not root then
    return nil
  end
  local function ask(...)
    local res = git.run(root, { ... })
    return res.ok and vim.trim(res.stdout) or nil
  end
  return {
    git_root = root,
    remote_url = M.strip_credentials(ask('config', '--get', REMOTE) or ''),
    branch = ask('rev-parse', '--abbrev-ref', 'HEAD') or DEFAULT_BRANCH,
    relative_path = paths.under(file, root) or file,
    source_path = file,
  }
end

---The names file has in the viewer: the entries whose source_path is file, and its own name when
---md_files holds a copy by that name that no entry gives another source (a copy made by hand or
---before the metadata said where it came from). B115: a copy under another name counts, a
---same-named copy of another file does not.
---@param file string normalized
---@param project nvconf.MdProject
---@param meta table<string, table>
---@return string[] sorted
function M.names_of(file, project, meta)
  local names = {}
  for name, entry in pairs(meta) do
    if type(entry) == 'table' and type(entry.source_path) == 'string' and paths.same(entry.source_path, file) then
      table.insert(names, name)
    end
  end
  local own = vim.fs.basename(file)
  local entry = meta[own]
  if
    not vim.tbl_contains(names, own)
    and paths.is_file(paths.join(project.md_files, own))
    and (type(entry) ~= 'table' or entry.source_path == nil)
  then
    table.insert(names, own)
  end
  table.sort(names)
  return names
end

---The current buffer's file, normalized; nil (and says so) for a buffer without one.
---@return string?
local function current_file()
  local file = vim.api.nvim_buf_get_name(0)
  if file == '' then
    fail(MSG.NO_FILE)
    return nil
  end
  return paths.normalize(file)
end

---Copies a note into the viewer and writes down where it came from.
---@param opts? { file?: string, name?: string } file: default the current buffer's; name: the copy's
---name (default the file's own), without dirs
function M.copy(opts)
  opts = opts or {}
  local file = opts.file and paths.normalize(opts.file) or current_file()
  if not file then
    return
  end
  if not is_md(file) then
    return fail(MSG.NOT_MD:format(file))
  end
  local project = M.project()
  local name = vim.fs.basename(opts.name or file)
  vim.fn.mkdir(project.md_files, 'p')
  local ok, err = vim.uv.fs_copyfile(file, paths.join(project.md_files, name))
  if not ok then
    return fail(MSG.COPY_FAILED:format(err))
  end
  local meta = M.read_meta(project.meta)
  local source = M.git_info(file)
  if not source then
    -- outside a repo: the entry keeps what the viewer wrote into it (a link made by hand)
    source = type(meta[name]) == 'table' and meta[name] or {}
    source.source_path = file
  end
  meta[name] = source
  write_meta(project.meta, meta)
  info(MSG.COPIED:format(name, project.variant))
end

---On save: copies a note again under each name it has in the viewer (nothing when it has none).
---Synchronous, so it is done before :wq quits (B114).
---@param file string
function M.sync(file)
  file = paths.normalize(file) --[[@as string]]
  local project = M.project()
  if not is_md(file) or not paths.is_dir(project.md_files) then
    return
  end
  local meta = M.read_meta(project.meta)
  for _, name in ipairs(M.names_of(file, project, meta)) do
    local dst = paths.join(project.md_files, name)
    if paths.is_file(dst) then
      local ok, err = vim.uv.fs_copyfile(file, dst)
      if not ok then
        fail(MSG.SYNC_FAILED:format(name, err))
      end
    end
  end
end

---Takes the current note's copies out of the viewer, with their metadata entries.
function M.unlink()
  local file = current_file()
  if not file then
    return
  end
  local project = M.project()
  local meta = M.read_meta(project.meta)
  local names = M.names_of(file, project, meta)
  if #names == 0 then
    return info(MSG.NOT_IN_VIEWER:format(project.variant, vim.fs.basename(file)))
  end
  local removed = {}
  for _, name in ipairs(names) do
    local ok, err = vim.uv.fs_unlink(paths.join(project.md_files, name))
    if ok or tostring(err):match(NOT_FOUND) then
      meta[name] = nil
      table.insert(removed, name)
    else
      fail(MSG.UNLINK_FAILED:format(name, err))
    end
  end
  if #removed > 0 then
    write_meta(project.meta, meta)
    info(MSG.UNLINKED:format(table.concat(removed, ', ')))
  end
end

---The viewer's page of the current note (its first name in the viewer, else its own name), in the
---system's browser.
function M.open()
  local file = current_file()
  if not file then
    return
  end
  if not is_md(file) then
    return fail(MSG.NOT_MD:format(file))
  end
  local project = M.project()
  local name = M.names_of(file, project, M.read_meta(project.meta))[1] or vim.fs.basename(file)
  local encode = vim.uri and vim.uri.encode or vim.uri_encode -- nvim 0.13, 0.12
  require('nvconf.features.paths').open_external(URL:format(project.port, encode(name)))
end

function M.setup()
  command.command('MdCopy', function()
    M.copy()
  end, { desc = 'Copy this note into the md viewer; saving it then copies it again' })
  command.command('MdCopyAs', function(args)
    local name = args.args
    if not name:lower():match('%.' .. EXT .. '$') then
      name = name .. '.' .. EXT
    end
    M.copy({ name = name })
  end, { nargs = 1, desc = 'Copy this note into the md viewer under a name: :MdCopyAs <name>[.md]' })
  command.command('MdUnlink', function()
    M.unlink()
  end, { desc = "Take this note's copies out of the md viewer" })
  command.command('MdOpen', function()
    M.open()
  end, { desc = "Open this note's page in the md viewer, in the browser" })
  au.autocmd('BufWritePost', {
    group = au.augroup(GROUP),
    pattern = PATTERN,
    callback = function(ev)
      M.sync(vim.fn.fnamemodify(ev.match, ':p'))
    end,
    desc = 'Copy a saved note to the md viewer under each name it has there',
  })
end

return M
