--- A pane at a place: P(left, top, width, height).
local function P(left, top, width, height)
  return { left = left, top = top, width = width, height = height }
end

--- The splits that make a layout, as text: 'A Right 0.5 (B Bottom 0.25 C)'. panes: name -> pane, given
--- in this order.
local function splits(layout, names, panes)
  local name_of = {}
  local list = {}
  for i, name in ipairs(names) do
    list[i] = panes[name]
    name_of[panes[name]] = name
  end
  local function text(group)
    if #group == 1 then
      return name_of[group[1]]
    end
    local cut = layout.cut(group)
    return ('(%s %s %.2f %s)'):format(text(cut.before), cut.direction, cut.share, text(cut.after))
  end
  return text(list)
end

return {
  {
    'splits are found again from the places, one pixel column between panes',
    function(t)
      local layout = t.load('sessions.layout')
      t.eq(splits(layout, { 'a', 'b' }, { a = P(0, 0, 49, 40), b = P(50, 0, 50, 40) }), '(a Right 0.50 b)')
      t.eq(splits(layout, { 'a', 'b' }, { a = P(0, 0, 100, 29), b = P(0, 30, 100, 10) }), '(a Bottom 0.25 b)')
      -- one on the left, two on top of each other on the right
      local three = { a = P(0, 0, 49, 40), b = P(50, 0, 50, 19), c = P(50, 20, 50, 20) }
      t.eq(splits(layout, { 'a', 'b', 'c' }, three), '(a Right 0.50 (b Bottom 0.50 c))')
      t.eq(splits(layout, { 'c', 'b', 'a' }, three), '(a Right 0.50 (b Bottom 0.50 c))', 'in any order')
      -- a full width one below: only the horizontal line runs through none
      local below = { a = P(0, 0, 49, 29), b = P(50, 0, 50, 29), c = P(0, 30, 100, 10) }
      t.eq(splits(layout, { 'a', 'b', 'c' }, below), '((a Right 0.50 b) Bottom 0.25 c)')
      -- four in a grid
      local grid = { a = P(0, 0, 30, 20), b = P(31, 0, 69, 20), c = P(0, 21, 30, 19), d = P(31, 21, 69, 19) }
      t.eq(splits(layout, { 'a', 'b', 'c', 'd' }, grid), '((a Bottom 0.47 c) Right 0.69 (b Bottom 0.47 d))')
    end,
  },
  {
    'panes without usable places go side by side, in equal parts',
    function(t)
      local layout = t.load('sessions.layout')
      t.eq(
        splits(layout, { 'a', 'b', 'c' }, { a = {}, b = { left = 'x' }, c = P(0, 0, 1, 1) }),
        '(a Right 0.67 (b Right 0.50 c))'
      )
    end,
  },
  {
    'the corner is the top left pane, which is there before a split',
    function(t)
      local corner = t.load('sessions.layout').corner
      local a, b, c = P(0, 0, 1, 1), P(5, 0, 1, 1), P(0, 5, 1, 1)
      t.eq(corner({ c, b, a }) == a, true)
      t.eq(corner({ c, b }) == b, true)
      local unknown = {}
      t.eq(corner({ unknown }) == unknown, true)
    end,
  },
}
