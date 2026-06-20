local config = require('code-review.config')

describe('config', function()
  it('returns defaults when no opts given', function()
    local c = config.merge()
    assert.equals('<leader>rs', c.keymaps.start)
    assert.is_true(c.auto_start)
    assert.equals('»', c.signs.text)
  end)

  it('deep-merges user opts over defaults', function()
    local c = config.merge({ signs = { text = 'R' }, auto_start = false })
    assert.equals('R', c.signs.text)
    -- untouched sibling keys survive the merge
    assert.equals('DiagnosticHint', c.signs.texthl)
    assert.is_true(c.signs.enabled)
    assert.is_false(c.auto_start)
  end)

  it('does not mutate the shared defaults table', function()
    config.merge({ popup = { width = 1 } })
    assert.equals(60, config.defaults.popup.width)
  end)
end)
