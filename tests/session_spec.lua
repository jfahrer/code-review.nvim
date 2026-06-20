local session = require('code-review.session')

local function entry(lnum)
  return { filepath = '/tmp/a.lua', lnum_start = lnum, lnum_end = lnum, text = 'c' }
end

describe('session', function()
  before_each(function()
    session.start()
  end)

  it('starts active and empty', function()
    assert.is_true(session.is_active())
    assert.equals(0, session.count())
  end)

  it('adds entries and returns their index', function()
    assert.equals(1, session.add(entry(1)))
    assert.equals(2, session.add(entry(2)))
    assert.equals(2, session.count())
    assert.equals(2, session.get(2).lnum_start)
  end)

  it('updates an entry comment', function()
    session.add(entry(1))
    session.update(1, 'new text')
    assert.equals('new text', session.get(1).text)
  end)

  it('removes an entry', function()
    session.add(entry(1))
    session.add(entry(2))
    session.remove(1)
    assert.equals(1, session.count())
    assert.equals(2, session.get(1).lnum_start)
  end)

  it('start resets existing entries', function()
    session.add(entry(1))
    session.start()
    assert.equals(0, session.count())
  end)

  it('clear deactivates the session', function()
    session.add(entry(1))
    session.clear()
    assert.is_false(session.is_active())
    assert.equals(0, session.count())
  end)

  describe('navigation', function()
    it('returns nil when there are no entries', function()
      assert.is_nil(session.next_index())
      assert.is_nil(session.prev_index())
    end)

    it('cycles forward and wraps around', function()
      session.add(entry(1))
      session.add(entry(2))
      assert.equals(1, session.next_index())
      assert.equals(2, session.next_index())
      assert.equals(1, session.next_index()) -- wraps
    end)

    it('cycles backward and wraps around', function()
      session.add(entry(1))
      session.add(entry(2))
      assert.equals(2, session.prev_index()) -- wraps to last
      assert.equals(1, session.prev_index())
    end)
  end)
end)
