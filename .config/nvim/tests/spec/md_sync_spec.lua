-- nvconf.features.md_sync: :MdCopy / :MdCopyAs / :MdUnlink / :MdOpen and the copy on save, in a
-- scratch $code_root_dir (the viewer projects are made there), notes in scratch dirs; :MdOpen's
-- browser is stood in for (vim.ui.open).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local md = require('nvconf.features.md_sync')

local SETTING = 'UseTsMdViewer'
local BRANCH = 'trunk'
local REMOTE_WITH_TOKEN = 'https://someone:tok3n-not-real@example.com/widgets.git'
local REMOTE_CLEAN = 'https://example.com/widgets.git'

---Runs fn with $code_root_dir at a fresh scratch dir and the py viewer in force (the store is a
---copy of the user's); fn gets the py project and a notes dir.
---@param name string
---@param fn fun(project: nvconf.MdProject, notes: string)
local function in_root(name, fn)
  local root = t.tmpdir('md_' .. name)
  t.with_env({ code_root_dir = root .. '/code' }, function()
    t.with_setting(SETTING, false, function()
      fn(md.project('py'), root .. '/notes')
    end)
  end)
  vim.cmd('silent! %bwipeout!')
end

---Writes a note and opens it.
---@param path string
---@param lines string[]
local function open_note(path, lines)
  t.write(path, lines)
  vim.cmd('edit! ' .. vim.fn.fnameescape(path))
end

---Replaces the note's text and saves it.
---@param lines string[]
local function save(lines)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd('silent write')
end

---Runs a command, returns the messages it gave.
---@param cmd string
---@return string[]
local function run(cmd)
  local msgs = {}
  for _, n in ipairs(t.notifications(function()
    vim.cmd(cmd)
  end)) do
    table.insert(msgs, n[1])
  end
  return msgs
end

---@param ... string
local function git(dir, ...)
  local res = vim.system({ 'git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@example.com', ... }, { text = true }):wait()
  assert(res.code == 0, res.stderr)
end

t.describe('md viewer copies', function()
  t.it(':MdCopy copies the note and writes down its path outside a repo', function()
    in_root('copy', function(p, notes)
      local note = notes .. '/plan.md'
      open_note(note, { '# plan' })
      t.write(p.meta, { '{"plan.md":{"linked_manually":true}}' })
      t.eq({ '[md] copied: plan.md  ->  py' }, run('MdCopy'))
      t.eq({ '# plan' }, t.read(p.md_files .. '/plan.md'))
      local entry = md.read_meta(p.meta)['plan.md']
      t.eq(note, entry.source_path)
      t.eq(true, entry.linked_manually, 'the entry keeps what the viewer wrote')
    end)
  end)
  t.it('in a repo it writes the root, the remote without credentials, the branch and the path (N49)', function()
    in_root('git', function(p, notes)
      local note = notes .. '/sub/n.md'
      t.write(note, { 'n' })
      git(notes, '-c', 'init.defaultBranch=' .. BRANCH, 'init', '-q')
      git(notes, 'remote', 'add', 'origin', REMOTE_WITH_TOKEN)
      git(notes, 'add', '-A')
      git(notes, 'commit', '-qm', 'n')
      vim.cmd('edit! ' .. vim.fn.fnameescape(note))
      run('MdCopy')
      t.eq({
        git_root = notes,
        remote_url = REMOTE_CLEAN,
        branch = BRANCH,
        relative_path = 'sub/n.md',
        source_path = note,
      }, md.read_meta(p.meta)['n.md'])
      t.truthy(not table.concat(t.read(p.meta)):find('tok3n', 1, true), 'no token in the file')
    end)
  end)
  t.it('strips user and token only from an http(s) remote', function()
    t.eq('https://github.com/a/b', md.strip_credentials('https://ghp_x@github.com/a/b'))
    t.eq('http://h/a@b', md.strip_credentials('http://u:p@h/a@b'))
    t.eq('git@github.com:a/b.git', md.strip_credentials('git@github.com:a/b.git'))
    t.eq('https://github.com/a/b', md.strip_credentials('https://github.com/a/b'))
  end)
  t.it(':MdCopyAs copies under a name, adding .md, keeping it in md_files', function()
    in_root('copyas', function(p, notes)
      open_note(notes .. '/README.md', { 'r' })
      t.eq({ '[md] copied: other.md  ->  py' }, run('MdCopyAs other'))
      t.eq({ '[md] copied: x.MD  ->  py' }, run('MdCopyAs x.MD'))
      t.eq({ '[md] copied: deep.md  ->  py' }, run('MdCopyAs sub/deep'))
      t.eq({ 'r' }, t.read(p.md_files .. '/deep.md'))
      t.raises(function()
        vim.cmd('MdCopyAs')
      end, 'E471')
    end)
  end)
  t.it('refuses a file that is not markdown and a buffer without a file', function()
    in_root('refuse', function(p, notes)
      open_note(notes .. '/a.txt', { 'a' })
      t.eq({ '[md] not a markdown file: ' .. notes .. '/a.txt' }, run('MdCopy'))
      vim.cmd('enew')
      t.eq({ '[md] no file' }, run('MdCopy'))
      t.eq({ '[md] no file' }, run('MdUnlink'))
      t.eq(false, vim.uv.fs_stat(p.md_files) ~= nil, 'nothing made')
    end)
  end)
  t.it('UseTsMdViewer puts the copy in the ts project', function()
    in_root('ts', function(_, notes)
      open_note(notes .. '/a.md', { 'a' })
      t.with_setting(SETTING, true, function()
        t.eq({ '[md] copied: a.md  ->  ts' }, run('MdCopy'))
        t.eq({ 'a' }, t.read(md.project().md_files .. '/a.md'))
        t.truthy(md.project().md_files:find('/dev/x/utils/md/ts/md_files$'), md.project().md_files)
      end)
    end)
  end)
end)

t.describe('md viewer sync on save', function()
  t.it('a copied note is copied again at once on :w (B114)', function()
    in_root('sync', function(p, notes)
      open_note(notes .. '/a.md', { 'one' })
      run('MdCopy')
      save({ 'two' })
      t.eq({ 'two' }, t.read(p.md_files .. '/a.md'), 'no wait needed')
    end)
  end)
  t.it(':wa copies every copied note it writes, not only the current one (B114)', function()
    in_root('wa', function(p, notes)
      open_note(notes .. '/a.md', { 'a1' })
      run('MdCopy')
      open_note(notes .. '/b.md', { 'b1' })
      run('MdCopy')
      vim.api.nvim_buf_set_lines(vim.fn.bufnr(notes .. '/a.md'), 0, -1, false, { 'a2' })
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'b2' })
      vim.cmd('silent wall')
      t.eq({ 'a2' }, t.read(p.md_files .. '/a.md'))
      t.eq({ 'b2' }, t.read(p.md_files .. '/b.md'))
    end)
  end)
  t.it('a note copied under another name is copied again under every name (B115)', function()
    in_root('names', function(p, notes)
      open_note(notes .. '/README.md', { 'one' })
      run('MdCopy')
      run('MdCopyAs readme-copy')
      save({ 'two' })
      t.eq({ 'two' }, t.read(p.md_files .. '/README.md'))
      t.eq({ 'two' }, t.read(p.md_files .. '/readme-copy.md'))
    end)
  end)
  t.it('a note never copied, or one of the same name as another copy, copies nothing', function()
    in_root('nosync', function(p, notes)
      open_note(notes .. '/a/README.md', { 'mine' })
      run('MdCopy')
      open_note(notes .. '/b/README.md', { 'theirs' })
      save({ 'theirs, saved' })
      t.eq({ 'mine' }, t.read(p.md_files .. '/README.md'))
      open_note(notes .. '/never.md', { 'x' })
      save({ 'y' })
      t.eq(nil, vim.uv.fs_stat(p.md_files .. '/never.md'))
    end)
  end)
  t.it('a copy made by hand (no entry) is kept in step, as before', function()
    in_root('byhand', function(p, notes)
      t.write(p.md_files .. '/h.md', { 'old' })
      open_note(notes .. '/h.md', { 'new' })
      save({ 'newer' })
      t.eq({ 'newer' }, t.read(p.md_files .. '/h.md'))
    end)
  end)
  t.it('reads a broken or list metadata.json as empty and writes an object', function()
    in_root('broken', function(p, notes)
      for _, text in ipairs({ '[]', '[1]', 'not json' }) do
        t.write(p.meta, { text })
        t.eq({}, md.read_meta(p.meta), text)
      end
      open_note(notes .. '/a.md', { 'a' })
      run('MdCopy')
      t.eq(notes .. '/a.md', md.read_meta(p.meta)['a.md'].source_path)
    end)
  end)
end)

t.describe('md viewer unlink', function()
  t.it(":MdUnlink takes out every copy of the note and its entries, the last one leaving '{}' (B115)", function()
    in_root('unlink', function(p, notes)
      open_note(notes .. '/README.md', { 'r' })
      run('MdCopy')
      run('MdCopyAs readme-copy')
      t.eq({ '[md] unlinked: README.md, readme-copy.md' }, run('MdUnlink'))
      t.eq(nil, vim.uv.fs_stat(p.md_files .. '/README.md'))
      t.eq(nil, vim.uv.fs_stat(p.md_files .. '/readme-copy.md'))
      t.eq({ '{}' }, t.read(p.meta))
      save({ 'after' })
      t.eq(nil, vim.uv.fs_stat(p.md_files .. '/README.md'), 'no longer synced')
    end)
  end)
  t.it("leaves another note's copy of the same name, and says when there is nothing (B115)", function()
    in_root('unlink_other', function(p, notes)
      open_note(notes .. '/a/README.md', { 'mine' })
      run('MdCopy')
      open_note(notes .. '/b/README.md', { 'theirs' })
      t.eq({ '[md] not in the py viewer: README.md' }, run('MdUnlink'))
      t.eq({ 'mine' }, t.read(p.md_files .. '/README.md'))
      t.truthy(md.read_meta(p.meta)['README.md'], 'its entry kept')
    end)
  end)
end)

t.describe('md viewer open', function()
  ---@param fn fun(opened: string[])
  local function with_opener(fn)
    local opened = {}
    local orig = vim.ui.open
    vim.ui.open = function(target)
      table.insert(opened, target)
      return {
        wait = function()
          return { code = 0 }
        end,
      }
    end
    local ok, err = pcall(fn, opened)
    vim.ui.open = orig
    assert(ok, err)
  end
  t.it(':MdOpen opens the page of the note (URI-encoded) on the variant port', function()
    in_root('open', function(_, notes)
      with_opener(function(opened)
        open_note(notes .. '/release notes.md', { 'x' })
        vim.cmd('MdOpen')
        t.with_setting(SETTING, true, function()
          vim.cmd('MdOpen')
        end)
        t.eq({ 'http://127.0.0.1:5000/view/release%20notes.md', 'http://127.0.0.1:5001/view/release%20notes.md' }, opened)
      end)
    end)
  end)
  t.it("opens the name a note was copied under, and refuses what isn't markdown", function()
    in_root('open_as', function(_, notes)
      with_opener(function(opened)
        open_note(notes .. '/README.md', { 'x' })
        run('MdCopyAs widgets')
        vim.cmd('MdOpen')
        open_note(notes .. '/a.txt', { 'a' })
        t.eq({ '[md] not a markdown file: ' .. notes .. '/a.txt' }, run('MdOpen'))
        t.eq({ 'http://127.0.0.1:5000/view/widgets.md' }, opened)
      end)
    end)
  end)
end)
