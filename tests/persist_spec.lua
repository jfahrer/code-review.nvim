local persist = require('code-review.persist')
local cr = require('code-review')
local session = require('code-review.session')
local popup = require('code-review.popup')

-- Build a config pointing the persistence file at a throwaway temp path.
local function with_file()
  local file = vim.fn.tempname() .. '.code-review'
  return { persist = { enabled = true, file = file } }, file
end

local function entry(lnum, text)
  return {
    filepath = '/tmp/a.lua',
    lnum_start = lnum,
    lnum_end = lnum,
    text = text or 'c',
    timestamp = '2026-06-19T00:00:00Z',
    extmark_id = 42, -- runtime-only, must not be persisted
  }
end

describe('persist module', function()
  it('round-trips entries through disk', function()
    local config = with_file()
    assert.is_false(persist.exists(config))

    assert.is_true((persist.save(config, { entry(1, 'first'), entry(2, 'second') })))
    assert.is_true(persist.exists(config))

    local loaded = persist.load(config)
    assert.equals(2, #loaded)
    assert.equals('first', loaded[1].text)
    assert.equals(2, loaded[2].lnum_start)
  end)

  it('does not persist runtime-only fields', function()
    local config = with_file()
    persist.save(config, { entry(1) })
    local loaded = persist.load(config)
    assert.is_nil(loaded[1].extmark_id)
  end)

  it('load returns nil when no file exists', function()
    local config = with_file()
    assert.is_nil(persist.load(config))
  end)

  it('deletes the file', function()
    local config = with_file()
    persist.save(config, { entry(1) })
    persist.delete(config)
    assert.is_false(persist.exists(config))
  end)
end)

-- Stub the comment popup so confirming happens synchronously.
local function stub_popup(text)
  popup.open = function(opts)
    opts.on_confirm(text)
  end
end

local function open_file(lines)
  local path = vim.fn.tempname() .. '.lua'
  vim.fn.writefile(lines, path)
  vim.cmd('edit ' .. path)
  return path
end

describe('persistence integration', function()
  local confirm_orig = vim.fn.confirm

  after_each(function()
    vim.fn.confirm = confirm_orig
    cr.finish()
  end)

  it('auto-saves the review when a comment is added', function()
    local opts, file = with_file()
    cr.setup(opts)
    cr.start()
    open_file({ 'a' })
    stub_popup('persist me')

    cr.add()

    local loaded = persist.load(opts)
    assert.equals(1, #loaded)
    assert.equals('persist me', loaded[1].text)
    assert.equals(file, opts.persist.file)
  end)

  it('auto-saves when an entry is removed', function()
    local opts = with_file()
    cr.setup(opts)
    cr.start()
    open_file({ 'a', 'b' })
    stub_popup('one')
    cr.add()
    vim.fn.confirm = function() return 1 end -- confirm the delete
    cr.open()
    require('code-review.buffer').focus_entry(1)
    cr.delete_entry()

    local loaded = persist.load(opts)
    assert.equals(0, #loaded)
  end)

  it('deletes the persisted file on finish', function()
    local opts = with_file()
    cr.setup(opts)
    cr.start()
    open_file({ 'a' })
    stub_popup('done with this')
    cr.add()
    assert.is_true(persist.exists(opts))

    cr.finish()

    assert.is_false(persist.exists(opts))
  end)

  it('copies the review to the clipboard on finish', function()
    local opts = with_file()
    cr.setup(opts)
    cr.start()
    open_file({ 'a' })
    stub_popup('ship it')
    cr.add()

    cr.finish()

    -- Read the unnamed register (process-local) to avoid racing on the real
    -- system clipboard when specs run in parallel.
    assert.is_truthy(vim.fn.getreg('"'):find('ship it'))
  end)

  it('restores a persisted review when the user accepts', function()
    local opts = with_file()
    persist.save(opts, { { filepath = '/tmp/a.lua', lnum_start = 3, lnum_end = 3, text = 'saved' } })
    cr.setup(opts)
    cr.start()
    vim.fn.confirm = function() return 1 end -- "Yes, restore"

    cr.open() -- first review action triggers the restore prompt

    assert.equals(1, session.count())
    assert.equals('saved', session.get(1).text)
  end)

  it('discards and deletes the file when the user declines', function()
    local opts = with_file()
    persist.save(opts, { { filepath = '/tmp/a.lua', lnum_start = 3, lnum_end = 3, text = 'saved' } })
    cr.setup(opts)
    cr.start()
    vim.fn.confirm = function() return 2 end -- "No"

    cr.open()

    assert.equals(0, session.count())
    assert.is_false(persist.exists(opts))
  end)

  it('prompts to restore only once per session', function()
    local opts = with_file()
    persist.save(opts, { { filepath = '/tmp/a.lua', lnum_start = 9, lnum_end = 9, text = 'saved' } })
    cr.setup(opts)
    cr.start()
    open_file({ 'a' })
    stub_popup('fresh comment')
    local prompts = 0
    vim.fn.confirm = function()
      prompts = prompts + 1
      return 2 -- decline: discard the saved review
    end

    cr.add() -- first action prompts (declined), then adds a fresh comment
    cr.add() -- second action must not prompt again

    assert.equals(1, prompts)
    assert.equals('fresh comment', session.get(1).text)
  end)

  it('does nothing when persistence is disabled', function()
    cr.setup({}) -- persist.enabled defaults to false
    cr.start()
    open_file({ 'a' })
    stub_popup('c')
    cr.add()

    -- default file path must not have been written
    assert.is_false(persist.exists(require('code-review.config').defaults))
  end)
end)
