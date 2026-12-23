return {
  {
    'replace: the old contents until the new ones are whole, also where rename refuses an existing file',
    function(t)
      local files = t.load('core.files')
      local path = os.tmpname()
      t.eq({ files.replace(path, 'one') }, { true })
      t.eq({ files.read(path), files.exists(path .. '.new') }, { 'one', false })
      local rename = os.rename
      os.rename = function(from, to) -- as on Windows
        if files.exists(to) then
          return nil, 'File exists'
        end
        return rename(from, to)
      end
      local ok, err = pcall(files.replace, path, 'two')
      os.rename = rename
      t.eq({ ok, err, files.read(path) }, { true, true, 'two' })
      os.remove(path)
      t.eq(files.replace('/no/such/dir/x', 'three'), false)
    end,
  },
}
