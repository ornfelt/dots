return {
  {
    'escaped text matches itself',
    function(t)
      local text = t.load('core.text')
      local odd = 'a-b.c(d)[e]%f+$^?*å'
      t.eq(odd:match('^' .. text.escape_pattern(odd) .. '$'), odd)
      t.eq(text.escape_regex('a.b(c)|d\\e å-1'), 'a\\.b\\(c\\)\\|d\\\\e å-1')
    end,
  },
  {
    'the first line, trimmed',
    function(t)
      local text = t.load('core.text')
      t.eq(text.first_line('  fatal: x \r\nmore'), 'fatal: x')
      t.eq(text.first_line('\nsecond'), '')
      t.eq(text.first_line(''), '')
    end,
  },
  {
    'shortened by columns, never inside a character',
    function(t)
      local text = t.load('core.text')
      t.eq(text.shorten('short', 5), 'short')
      t.eq(text.shorten('räksmörgås', 4), 'räks…')
      t.eq(text.shorten('r\xe4ksm', 10), 'r?ksm') -- not UTF-8: git on Windows may print that
    end,
  },
  {
    'a path in a URL',
    function(t)
      local text = t.load('core.text')
      t.eq(text.url_path('c#/my dir/å.txt'), 'c%23/my%20dir/%C3%A5.txt')
      t.eq(text.url_path('fix/a-b_c.d~e'), 'fix/a-b_c.d~e')
    end,
  },
}
