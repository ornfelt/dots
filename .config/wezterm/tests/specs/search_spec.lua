return {
  {
    'a URL loses what the sentence put after it, and nothing of its own',
    function(t)
      local trim = t.load('keys.search').trim_url
      local cases = {
        ['https://x.com/a,b'] = 'https://x.com/a,b',
        ['https://x.com/a,'] = 'https://x.com/a',
        ['https://x.com/a).'] = 'https://x.com/a',
        ['https://x.com/a">'] = 'https://x.com/a',
        ['https://x.com/a/'] = 'https://x.com/a/',
        ['https://x.com/Lua_(language)'] = 'https://x.com/Lua_(language)',
        ['https://x.com/Lua_(language)),'] = 'https://x.com/Lua_(language)',
        ['https://x.com/?a=[1]'] = 'https://x.com/?a=[1]',
        [''] = '',
      }
      for url, expected in pairs(cases) do
        t.eq(trim(url), expected)
      end
    end,
  },
  {
    'a search starts with the first selected line; a regular expression matches it as it is',
    function(t)
      t.shims.new_scene({ selection = 'a.b (c)  \nsecond' })
      t.eq(t.press('LEADER+f'), { 'window:perform_action({Search={CaseInSensitiveString="a.b (c)"}})' })
      t.eq(t.press('LEADER|CTRL+f'), { 'window:perform_action({Search={CaseSensitiveString="a.b (c)"}})' })
      t.eq(t.press('LEADER|ALT+f'), { [[window:perform_action({Search={Regex="a\.b \(c\)"}})]] })
    end,
  },
}
