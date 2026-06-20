local popup = require('code-review.popup')
local config = require('code-review.config')

local cfg = config.merge({})

-- Feed a key sequence through the typeahead buffer and run it now.
local function feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'x', false)
end

describe('popup', function()
  it('passes the typed comment to on_confirm', function()
    local got
    popup.open({ title = 'test', config = cfg, on_confirm = function(text) got = text end })
    feed('ihello world<C-s>')
    assert.equals('hello world', got)
  end)

  it('trims surrounding whitespace from the comment', function()
    local got
    popup.open({ title = 'test', config = cfg, on_confirm = function(text) got = text end })
    feed('i  spaced  <C-s>')
    assert.equals('spaced', got)
  end)

  it('treats an empty confirm as a cancel', function()
    local confirmed, cancelled = false, false
    popup.open({
      title = 'test',
      config = cfg,
      on_confirm = function() confirmed = true end,
      on_cancel = function() cancelled = true end,
    })
    feed('<C-s>') -- nothing typed
    assert.is_false(confirmed)
    assert.is_true(cancelled)
  end)

  it('discards the comment on cancel', function()
    local confirmed, cancelled = false, false
    popup.open({
      title = 'test',
      config = cfg,
      on_confirm = function() confirmed = true end,
      on_cancel = function() cancelled = true end,
    })
    feed('idiscard me<C-c>')
    assert.is_false(confirmed)
    assert.is_true(cancelled)
  end)
end)
