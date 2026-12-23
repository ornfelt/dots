local wezterm = require('wezterm')

local MAX_COLUMNS = 20 -- the tab_max_width setting

--- The title of a tab as text; tab replaces fields of its TabInformation.
local function title(t, uri, tab)
  t.shims.handlers = {}
  t.load('status.title').setup()
  local information = t.shims.tab_information(uri)
  for name, value in pairs(tab or {}) do
    information[name] = value
  end
  return t.look(t.shims.handlers['format-tab-title'][1](information))
end

local function check(t, cases)
  for uri, expected in pairs(cases) do
    local got = title(t, uri)
    t.eq(got, expected, uri)
    t.eq(wezterm.column_width(got) <= MAX_COLUMNS, true, uri .. ' fits')
  end
end

return {
  {
    'the dir, centered in 12 columns, a space on each side when it is longer',
    function(t)
      check(t, {
        ['file://host/home/tester'] = '     ~/     ',
        ['file://host/home/tester/dev/x/'] = '  ~/dev/x   ',
        ['file://host/home/tester/dev/c%23'] = '  ~/dev/c#  ',
        ['file://host/srv/eleven2'] = ' srv/eleven2 ',
        ['file://host/srv/a/twelve'] = ' srv/a/twelve ',
        ['file://host/'] = '     /      ',
      })
    end,
  },
  {
    'too long: its start is cut off, by columns, so a letter of two bytes stays whole',
    function(t)
      check(t, {
        ['file://host/srv/eighteen/columns'] = ' …/eighteen/columns ',
        ['file://host/srv/%C3%A5%C3%A4%C3%B6/%C3%A5%C3%A4%C3%B6/%C3%A5%C3%A4%C3%B6%C3%A5%C3%A4%C3%B6%C3%A5%C3%A4'] = ' …/åäö/åäö/åäöåäöåä ',
      })
    end,
  },
  {
    'Windows: drives, UNC paths, the PowerShell prefix',
    function(t)
      t.on('windows')
      check(t, {
        ['file:///C:/'] = '    C:/     ',
        ['file:///C:/Users/Tester'] = '     ~/     ',
        ['file://server/share/dir'] = ' server/share/dir ',
        ['file:///Microsoft.PowerShell.Core%5CFileSystem::%5C%5Cserver%5Cshare%5Cdir'] = ' server/share/dir ',
      })
    end,
  },
  {
    'a name replaces the dir, cut at its end; without a dir it is the title of the pane',
    function(t)
      local uri = 'file://host/srv'
      t.eq(title(t, uri, { tab_title = 'notes' }), '   notes    ')
      t.eq(title(t, uri, { tab_title = '' }), '    srv     ')
      local long = title(t, uri, { tab_title = 'a name with too many letters' })
      t.eq(long, ' a name with too m… ')
      t.eq(title(t, nil), '    zsh     ')
      t.eq(title(t, nil, { active_pane = {} }), (' '):rep(12))
    end,
  },
  {
    'only the name of the dir, by setting',
    function(t)
      t.load('core.settings').definitions.tab_title_full_path.default = false
      check(t, {
        ['file://host/home/tester'] = '     ~/     ',
        ['file://host/srv/one/two'] = '    two     ',
        ['file://host/'] = '     /      ',
      })
    end,
  },
  {
    'the icon of a finished agent goes in front and takes from the title',
    function(t)
      local icon, color = '✨ ', nil
      t.load('agents.markers').tab_icon = function()
        return icon, color
      end
      t.eq(title(t, 'file://host/srv/x'), '  ✨ srv/x  ')
      local long = title(t, 'file://host/srv/eighteen/columns')
      t.eq(long, ' ✨ …ghteen/columns ')
      t.eq(wezterm.column_width(long), MAX_COLUMNS)
      icon, color = '💥 ', '#fe8019'
      t.eq(title(t, 'file://host/srv/x'), '  <#fe8019>💥 <reset>srv/x  ')
    end,
  },
}
