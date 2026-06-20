local buffer = require('code-review.buffer')
local config = require('code-review.config')

describe('format_position', function()
  it('renders a single cursor line', function()
    local e = { filepath = '/a/b.lua', lnum_start = 12, lnum_end = 12 }
    assert.equals('/a/b.lua:12', buffer.format_position(e))
  end)

  it('renders a line range', function()
    local e = { filepath = '/a/b.lua', lnum_start = 12, lnum_end = 18 }
    assert.equals('/a/b.lua:12-18', buffer.format_position(e))
  end)

  it('renders a character range', function()
    local e = { filepath = '/a/b.lua', lnum_start = 12, lnum_end = 18, col_start = 5, col_end = 3 }
    assert.equals('/a/b.lua:12:5-18:3', buffer.format_position(e))
  end)
end)

describe('parse_position', function()
  it('parses a single line', function()
    local p = buffer.parse_position('path/to/file:12')
    assert.same({ filepath = 'path/to/file', lnum = 12 }, p)
  end)

  it('parses a line range to its start', function()
    local p = buffer.parse_position('path/to/file:12-18')
    assert.equals('path/to/file', p.filepath)
    assert.equals(12, p.lnum)
  end)

  it('parses a character range to its start position', function()
    local p = buffer.parse_position('path/to/file:12:5-18:3')
    assert.equals('path/to/file', p.filepath)
    assert.equals(12, p.lnum)
    assert.equals(5, p.col)
  end)

  it('round-trips with format_position', function()
    local e = { filepath = '/a/b.lua', lnum_start = 7, lnum_end = 9, col_start = 2, col_end = 4 }
    local p = buffer.parse_position(buffer.format_position(e))
    assert.equals(e.filepath, p.filepath)
    assert.equals(e.lnum_start, p.lnum)
    assert.equals(e.col_start, p.col)
  end)

  it('returns nil for unparseable input', function()
    assert.is_nil(buffer.parse_position('just some prose'))
  end)
end)

describe('render', function()
  local cfg = config.merge({ buffer = { relative_paths = false } })

  it('produces numbered headers and comment text', function()
    local entries = {
      { filepath = '/a/x.lua', lnum_start = 12, lnum_end = 18, text = 'first comment' },
      { filepath = '/a/y.lua', lnum_start = 5, lnum_end = 5, text = 'second' },
    }
    local lines, headers = buffer.render(entries, cfg)
    local text = table.concat(lines, '\n')

    assert.is_truthy(text:find('%[1%] /a/x.lua:12%-18'))
    assert.is_truthy(text:find('first comment'))
    assert.is_truthy(text:find('%[2%] /a/y.lua:5'))
    assert.is_truthy(text:find('second'))
    assert.equals(2, #headers)
  end)

  it('maps each header to its entry index', function()
    local entries = {
      { filepath = '/a/x.lua', lnum_start = 1, lnum_end = 1, text = 'one' },
      { filepath = '/a/y.lua', lnum_start = 2, lnum_end = 2, text = 'two' },
    }
    local lines, headers = buffer.render(entries, cfg)
    -- the recorded header line should actually be the "[n]" line
    for _, h in ipairs(headers) do
      assert.is_truthy(lines[h.line + 1]:find('%[' .. h.index .. '%]'))
    end
  end)

  it('renders entries as markdown headings with no separator rules', function()
    local entries = { { filepath = '/a/x.lua', lnum_start = 1, lnum_end = 1, text = 'c' } }
    local lines = buffer.render(entries, cfg)
    local text = table.concat(lines, '\n')

    assert.is_truthy(text:find('^# Code Review'))
    assert.is_truthy(text:find('\n## %[1%] /a/x.lua:1\n'))
    assert.is_nil(text:find('%-%-%-%-%-')) -- no decorative dash rule
  end)

  it('omits timestamps unless configured', function()
    local with_ts = config.merge({ buffer = { show_timestamp = true, relative_paths = false } })
    local entries = { { filepath = '/a.lua', lnum_start = 1, lnum_end = 1, text = 'c', timestamp = '2026-01-01T00:00:00Z' } }
    local shown = table.concat(buffer.render(entries, with_ts), '\n')
    local hidden = table.concat(buffer.render(entries, cfg), '\n')
    assert.is_truthy(shown:find('2026%-01%-01'))
    assert.is_nil(hidden:find('2026%-01%-01'))
  end)
end)
