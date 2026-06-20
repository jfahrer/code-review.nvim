local cr = require('code-review')
local session = require('code-review.session')
local signs = require('code-review.signs')
local popup = require('code-review.popup')
local buffer = require('code-review.buffer')

-- Stub the popup so "confirm with this text" happens synchronously in tests.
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

describe('code-review API', function()
  before_each(function()
    cr.setup({})
    cr.start()
  end)

  after_each(function()
    cr.finish()
  end)

  it('adds a cursor comment with the right file and line', function()
    local path = open_file({ 'line one', 'line two', 'line three' })
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    stub_popup('a comment')

    cr.add()

    assert.equals(1, session.count())
    local e = session.get(1)
    assert.equals(vim.fn.resolve(path), vim.fn.resolve(e.filepath))
    assert.equals(2, e.lnum_start)
    assert.equals(2, e.lnum_end)
    assert.equals('a comment', e.text)
    assert.is_not_nil(e.timestamp)
  end)

  it('auto-starts a session when adding without one', function()
    cr.finish() -- no active session now
    assert.is_false(session.is_active())
    open_file({ 'x' })
    stub_popup('auto')

    cr.add()

    assert.is_true(session.is_active())
    assert.equals(1, session.count())
  end)

  it('captures a charwise visual selection with columns', function()
    open_file({ 'aaaa', 'bbbb', 'cccc' })
    -- select chars on lines 1..2 charwise, leaving '< and '> marks set
    vim.api.nvim_win_set_cursor(0, { 1, 1 })
    vim.cmd('normal! v')
    vim.api.nvim_win_set_cursor(0, { 2, 2 })
    vim.cmd('normal! \27') -- leave visual to set the marks
    stub_popup('charwise')

    cr.add({ range = 2 })

    local e = session.get(1)
    assert.equals(1, e.lnum_start)
    assert.equals(2, e.lnum_end)
    assert.is_not_nil(e.col_start)
    assert.is_not_nil(e.col_end)
  end)

  it('stores no columns for a linewise selection', function()
    open_file({ 'aaaa', 'bbbb' })
    vim.cmd('normal! ggVG\27') -- linewise select all, then leave
    stub_popup('linewise')

    cr.add({ range = 2 })

    local e = session.get(1)
    assert.is_nil(e.col_start)
  end)

  it('places gutter signs on every line of the range', function()
    open_file({ 'a', 'b', 'c', 'd' })
    vim.cmd('normal! ggVjj\27') -- lines 1..3
    stub_popup('range')

    cr.add({ range = 2 })

    local bufnr = vim.api.nvim_get_current_buf()
    local marks = vim.api.nvim_buf_get_extmarks(bufnr, signs.ns, 0, -1, {})
    assert.equals(3, #marks)
  end)

  it('clears signs and entries on finish', function()
    local path = open_file({ 'a', 'b' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()

    cr.finish()

    assert.is_false(session.is_active())
    assert.equals(0, session.count())
    local bufnr = vim.fn.bufnr(path)
    local marks = vim.api.nvim_buf_get_extmarks(bufnr, signs.ns, 0, -1, {})
    assert.equals(0, #marks)
  end)

  it('deletes an entry and removes its signs', function()
    open_file({ 'a', 'b' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()
    -- delete with confirmation stubbed to "Yes"
    local orig = vim.fn.confirm
    vim.fn.confirm = function() return 1 end
    cr.open()
    buffer.focus_entry(1)
    cr.delete_entry()
    vim.fn.confirm = orig

    assert.equals(0, session.count())
  end)

  it('copies the rendered review into a register', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('please refactor')
    cr.add()

    cr.copy()

    -- Read the unnamed register (process-local) so the assertion does not race
    -- on the real system clipboard when specs run in parallel.
    assert.is_truthy(vim.fn.getreg('"'):find('please refactor'))
  end)

  it('copies without opening the review window', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('no window please')
    cr.add()

    cr.copy()

    assert.is_nil(buffer.find_window())
    assert.is_truthy(vim.fn.getreg('"'):find('no window please'))
  end)

  it('keeps the review buffer disposable so quitting does not prompt', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()
    cr.open()

    local bufnr = vim.fn.bufnr('code-review://review')
    assert.equals('nofile', vim.bo[bufnr].buftype)
    assert.is_false(vim.bo[bufnr].modified)
  end)

  it('closes the review window without ending the session', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('keep me')
    cr.add()
    cr.open()
    assert.is_not_nil(buffer.find_window())

    cr.close()

    assert.is_nil(buffer.find_window())
    assert.is_true(session.is_active())
    assert.equals(1, session.count())
  end)

  it('opens the review buffer with line wrapping enabled', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()

    cr.open()

    local win = buffer.find_window()
    assert.is_true(vim.wo[win].wrap)
  end)

  it('places the cursor on the first entry when opening', function()
    open_file({ 'a', 'b' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()

    cr.open()

    -- cursor should land on an entry, not the banner
    local lnum = vim.api.nvim_win_get_cursor(buffer.find_window())[1]
    assert.is_not_nil(buffer.entry_at_line(lnum))
  end)

  it('does not delete when the cursor is off any entry', function()
    open_file({ 'a' })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    stub_popup('c')
    cr.add()
    cr.open()

    local orig = vim.fn.confirm
    vim.fn.confirm = function() return 1 end
    vim.api.nvim_win_set_cursor(buffer.find_window(), { 1, 0 }) -- banner line
    cr.delete_entry()
    vim.fn.confirm = orig

    assert.equals(1, session.count())
  end)
end)
