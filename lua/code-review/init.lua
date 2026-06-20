local config = require('code-review.config')
local session = require('code-review.session')
local buffer = require('code-review.buffer')
local signs = require('code-review.signs')
local popup = require('code-review.popup')
local persist = require('code-review.persist')

local M = {}

M.config = config.defaults

-- Whether we've already considered restoring a persisted review this session.
-- Reset whenever a session begins or ends, so a fresh review re-prompts.
local restore_checked = false

local function notify(msg, level)
  if M.config.notify then
    vim.notify(msg, level or vim.log.levels.INFO, { title = 'Code Review' })
  end
end

--- Persist the current session to disk when persistence is enabled.
local function save()
  if not M.config.persist.enabled then
    return
  end
  local ok, err = persist.save(M.config, session.all())
  if not ok then
    notify('Could not save review: ' .. (err or 'unknown error'), vim.log.levels.ERROR)
  end
end

--- On the first review action of a session, offer to restore a persisted review.
--- Declining deletes the stale file so the new review starts clean.
local function maybe_restore()
  if not M.config.persist.enabled or restore_checked then
    return
  end
  restore_checked = true
  -- A review already underway this session takes precedence over the saved one.
  if session.count() > 0 or not persist.exists(M.config) then
    return
  end
  local choice = vim.fn.confirm(
    'Restore previous review from ' .. M.config.persist.file .. '?',
    '&Yes\n&No',
    1
  )
  if choice == 1 then
    local entries = persist.load(M.config)
    if entries then
      session.restore(entries)
      signs.refresh(M.config)
      buffer.refresh(M.config)
      notify('Restored review (' .. #entries .. ' comment(s))')
    else
      notify('Could not read persisted review', vim.log.levels.ERROR)
    end
  else
    persist.delete(M.config)
    notify('Discarded previous review')
  end
end

--- Ensure a session exists; auto-start (and notify) when configured.
---@return boolean active
local function ensure_session()
  if session.is_active() then
    return true
  end
  if M.config.auto_start then
    session.start()
    notify('Review session started')
    return true
  end
  notify('No active review session. Run :ReviewStart first.', vim.log.levels.WARN)
  return false
end

--- Build the position part of an entry from the current cursor.
local function pos_from_cursor()
  local lnum = vim.fn.line('.')
  return {
    filepath = M.current_filepath(),
    lnum_start = lnum,
    lnum_end = lnum,
  }
end

--- Build the position part of an entry from the last visual selection marks.
---@param vmode string  visual mode that produced the selection ('v', 'V', or blockwise)
local function pos_from_marks(vmode)
  local sp = vim.fn.getpos("'<")
  local ep = vim.fn.getpos("'>")
  local entry = {
    filepath = M.current_filepath(),
    lnum_start = sp[2],
    lnum_end = ep[2],
  }
  if vmode == 'v' then -- charwise only
    entry.col_start = sp[3]
    entry.col_end = ep[3]
  end
  return entry
end

--- Absolute path of the current buffer (or a stable placeholder).
function M.current_filepath()
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    return '[No Name]'
  end
  return vim.fn.fnamemodify(name, ':p')
end

-- Public API ---------------------------------------------------------------

function M.start()
  session.start()
  restore_checked = false
  signs.clear()
  buffer.refresh(M.config)
  notify('Review session started')
end

--- Add an entry for the cursor position or the active/last visual selection.
---@param opts {range:number|nil}|nil
function M.add(opts)
  opts = opts or {}
  maybe_restore()
  if not ensure_session() then
    return
  end

  local entry
  if opts.range and opts.range > 0 then
    entry = pos_from_marks(vim.fn.visualmode())
  else
    local mode = vim.fn.mode()
    if mode == 'v' or mode == 'V' or mode == '\22' then
      vim.cmd('normal! \27') -- leave visual mode so '< '> marks are set
      entry = pos_from_marks(mode)
    else
      entry = pos_from_cursor()
    end
  end

  popup.open({
    title = 'Review Comment · ' .. buffer.format_position(entry, M.config.buffer.relative_paths),
    config = M.config,
    on_confirm = function(text)
      entry.text = text
      entry.timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
      session.add(entry)
      signs.place(entry, M.config)
      buffer.refresh(M.config)
      save()
      notify('Comment added')
    end,
  })
end

---@param split string|nil 'v' | 'h'
function M.open(split)
  maybe_restore()
  buffer.open(M.config, split)
end

function M.copy()
  buffer.copy(M.config)
  notify('Review copied to clipboard')
end

--- Close the review window without ending the session.
function M.close()
  buffer.close()
end

function M.finish()
  if session.count() > 0 then
    buffer.copy(M.config)
    notify('Review copied to clipboard')
  end
  if M.config.persist.enabled then
    persist.delete(M.config)
  end
  signs.clear()
  buffer.close()
  session.clear()
  restore_checked = false
  notify('Review session finished')
end

--- Jump to a stored entry, opening the file if needed.
---@param entry ReviewEntry
local function jump_to(entry)
  if entry.filepath == '[No Name]' then
    notify('Entry has no file to jump to', vim.log.levels.WARN)
    return
  end
  if vim.fn.filereadable(entry.filepath) == 0 then
    notify('File not found: ' .. entry.filepath, vim.log.levels.ERROR)
    return
  end
  vim.cmd('edit ' .. vim.fn.fnameescape(entry.filepath))
  local col = entry.col_start and (entry.col_start - 1) or 0
  pcall(vim.api.nvim_win_set_cursor, 0, { entry.lnum_start, col })
end

local function navigate(index)
  if not index then
    notify('No review entries', vim.log.levels.WARN)
    return
  end
  local entry = session.get(index)
  local review_win = buffer.find_window()
  jump_to(entry)
  buffer.focus_entry(index) -- only scrolls if review window is open
  if review_win then
    -- keep the file window focused after navigation
    local file_win = vim.api.nvim_get_current_win()
    if file_win == review_win then
      return
    end
  end
end

function M.next()
  navigate(session.next_index())
end

function M.prev()
  navigate(session.prev_index())
end

--- Edit the comment of the entry under the cursor in the review buffer.
function M.edit_entry()
  local lnum = vim.fn.line('.')
  local index = buffer.entry_at_line(lnum)
  if not index then
    notify('Place the cursor on an entry to edit it', vim.log.levels.WARN)
    return
  end
  local entry = session.get(index)
  popup.open({
    title = 'Edit Comment · ' .. buffer.format_position(entry, M.config.buffer.relative_paths),
    initial = entry.text,
    config = M.config,
    on_confirm = function(text)
      session.update(index, text)
      signs.refresh(M.config)
      buffer.refresh(M.config)
      buffer.focus_entry(index)
      save()
      notify('Comment updated')
    end,
  })
end

--- Delete the entry under the cursor in the review buffer (with confirmation).
function M.delete_entry()
  local lnum = vim.fn.line('.')
  local index = buffer.entry_at_line(lnum)
  if not index then
    notify('Place the cursor on an entry to delete it', vim.log.levels.WARN)
    return
  end
  local choice = vim.fn.confirm('Delete this review entry?', '&Yes\n&No', 2)
  if choice ~= 1 then
    return
  end
  session.remove(index)
  signs.refresh(M.config)
  buffer.refresh(M.config)
  save()
  notify('Comment deleted')
end

-- Setup --------------------------------------------------------------------

local function register_commands()
  local cmd = vim.api.nvim_create_user_command
  cmd('ReviewStart', function()
    M.start()
  end, {})
  cmd('ReviewAdd', function(o)
    M.add({ range = o.range })
  end, { range = true })
  cmd('ReviewOpen', function(o)
    M.open(o.args ~= '' and o.args or nil)
  end, { nargs = '?', complete = function() return { 'v', 'h' } end })
  cmd('ReviewCopy', function()
    M.copy()
  end, {})
  cmd('ReviewClose', function()
    M.close()
  end, {})
  cmd('ReviewFinish', function()
    M.finish()
  end, {})
  cmd('ReviewNext', function()
    M.next()
  end, {})
  cmd('ReviewPrev', function()
    M.prev()
  end, {})
end

local function register_keymaps()
  local k = M.config.keymaps
  local function map(mode, lhs, rhs, desc)
    if lhs and lhs ~= '' then
      vim.keymap.set(mode, lhs, rhs, { desc = desc, silent = true })
    end
  end
  map('n', k.start, M.start, 'Review: Start')
  map({ 'n', 'v' }, k.add, function() M.add() end, 'Review: Add')
  map('n', k.open, function() M.open() end, 'Review: Open')
  map('n', k.open_v, function() M.open('v') end, 'Review: Open (vertical)')
  map('n', k.open_h, function() M.open('h') end, 'Review: Open (horizontal)')
  map('n', k.copy, M.copy, 'Review: Copy')
  map('n', k.close, M.close, 'Review: Close window')
  map('n', k.finish, M.finish, 'Review: Finish')
  map('n', k.next, M.next, 'Review: Next')
  map('n', k.prev, M.prev, 'Review: Previous')
end

local function register_autocmds()
  local group = vim.api.nvim_create_augroup('CodeReview', { clear = true })
  -- Re-place signs when a reviewed file is (re)loaded.
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = group,
    callback = function()
      if session.is_active() then
        signs.refresh(M.config)
      end
    end,
  })
end

---@param opts table|nil
function M.setup(opts)
  M.config = config.merge(opts)
  restore_checked = false

  -- Wire the review-buffer local keymaps to the API.
  buffer._keymap_handlers = {
    jump = function()
      local index = buffer.entry_at_line(vim.fn.line('.'))
      if index then
        jump_to(session.get(index))
      end
    end,
    edit = M.edit_entry,
    delete = M.delete_entry,
  }

  register_commands()
  register_keymaps()
  register_autocmds()
end

return M
