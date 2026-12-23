local GITHUB = 'https://github.com/user/repo'

return {
  {
    'the web address of a remote, without a user or token in it',
    function(t)
      local web_url = t.load('keys.repo').web_url
      for _, remote in ipairs({
        'git@github.com:user/repo.git',
        'ssh://git@github.com/user/repo',
        'https://github.com/user/repo.git',
        'https://token@github.com/user/repo.git',
        'https://user:token@github.com/user/repo',
        'org-12@github.com:user/repo.git',
      }) do
        t.eq(web_url(remote), GITHUB, remote)
      end
      t.eq(web_url('/srv/git/repo.git'), nil)
      t.eq(web_url('C:/git/repo'), nil)
    end,
  },
  {
    'a branch with a # in it',
    function(t)
      -- git's answers, by the last argument
      local answers = { origin = 'git@github.com:user/repo.git\n', HEAD = 'fix/#12\n', ['--show-prefix'] = 'c#/a b/\n' }
      t.load('core.process').run = function(args)
        return answers[args[#args]] ~= nil, answers[args[#args]] or '', ''
      end
      t.shims.new_scene({ cwd = 'file://host/x', tabs = 2 })
      t.eq(t.press('LEADER+g'), {
        ('open_with("%s/tree/fix/%%2312/c%%23/a%%20b")'):format(GITHUB),
        'window:set_right_status("<#98971a>✓ Opening repo/c#/a b @ fix/#12<reset>  ")',
      })
    end,
  },
  {
    'without a dir or a web address it says so',
    function(t)
      t.shims.new_scene({ tabs = 2 })
      t.contains(t.press('LEADER+g')[1], '✗ Failed to determine current working directory.')
      t.load('core.process').run = function()
        return true, '/srv/git/repo.git\n', ''
      end
      t.shims.new_scene({ cwd = 'file://host/x', tabs = 2 })
      t.contains(t.press('LEADER+g')[1], '✗ Not a web address: /srv/git/repo.git')
    end,
  },
}
