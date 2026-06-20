-- Review buffer: position formatting/parsing (pure) + buffer rendering & windows.

local session = require('code-review.session')

local M = {}

local BUF_NAME = 'code-review://review'
M.ns = vim.api.nvim_create_namespace('code_review_buf')

-- Pure helpers -------------------------------------------------------------

--- Render an entry's "file:line" reference in Neovim-standard syntax.
---@param entry ReviewEntry
---@param relative boolean|nil  show path relative to cwd
---@return string
function M.format_position(entry, relative)
  local path = entry.filepath
  if relative then
    path = vim.fn.fnamemodify(path, ':.')
  end
  if entry.col_start and entry.col_end then
    return string.format(
      '%s:%d:%d-%d:%d',
      path,
      entry.lnum_start,
      entry.col_start,
      entry.lnum_end,
      entry.col_end
    )
  elseif entry.lnum_start == entry.lnum_end then
    return string.format('%s:%d', path, entry.lnum_start)
  else
    return string.format('%s:%d-%d', path, entry.lnum_start, entry.lnum_end)
  end
end

--- Parse a position string back into a jump target (the start position).
---@param str string
---@return {filepath:string, lnum:number, col:number|nil}|nil
function M.parse_position(str)
  -- charwise: file:l:c-l:c
  local file, l, c = str:match('^(.+):(%d+):(%d+)%-%d+:%d+$')
  if file then
    return { filepath = file, lnum = tonumber(l), col = tonumber(c) }
  end
  -- line range: file:l-l
  file, l = str:match('^(.+):(%d+)%-%d+$')
  if file then
    return { filepath = file, lnum = tonumber(l) }
  end
  -- single line: file:l
  file, l = str:match('^(.+):(%d+)$')
  if file then
    return { filepath = file, lnum = tonumber(l) }
  end
  return nil
end

--- Build the review buffer text and the entry->header-line index.
---@param entries ReviewEntry[]
---@param config table
---@return string[] lines
---@return {index:number, line:number}[] headers  0-indexed header line per entry
function M.render(entries, config)
  local cfg = config.buffer
  local lines = {}
  local headers = {}

  for _, h in ipairs(vim.split(cfg.header, '\n', { plain = true })) do
    table.insert(lines, h)
  end

  for i, entry in ipairs(entries) do
    -- Markdown heading per entry: salient location, no decorative rules.
    table.insert(lines, string.format('## [%d] %s', i, M.format_position(entry, cfg.relative_paths)))
    table.insert(headers, { index = i, line = #lines - 1 })
    if cfg.show_timestamp and entry.timestamp then
      table.insert(lines, '_' .. entry.timestamp .. '_')
    end
    table.insert(lines, '')
    for _, tline in ipairs(vim.split(entry.text or '', '\n', { plain = true })) do
      table.insert(lines, tline)
    end
    table.insert(lines, '')
  end

  if cfg.footer and cfg.footer ~= '' then
    for _, f in ipairs(vim.split(cfg.footer, '\n', { plain = true })) do
      table.insert(lines, f)
    end
  end

  return lines, headers
end

-- Buffer / window management ----------------------------------------------

local function get_or_create_buf()
  local bufnr = vim.fn.bufnr(BUF_NAME)
  if bufnr ~= -1 and vim.api.nvim_buf_is_valid(bufnr) then
    return bufnr
  end
  bufnr = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(bufnr, BUF_NAME)
  vim.bo[bufnr].buftype = 'nofile'
  vim.bo[bufnr].bufhidden = 'hide'
  vim.bo[bufnr].swapfile = false
  vim.bo[bufnr].filetype = 'markdown'
  M.set_keymaps(bufnr)
  return bufnr
end

--- Buffer-local keymaps (CR jump, e edit, d delete) are wired by init.
M._keymap_handlers = {}

function M.set_keymaps(bufnr)
  local function map(lhs, fn)
    vim.keymap.set('n', lhs, function()
      if M._keymap_handlers[fn] then
        M._keymap_handlers[fn]()
      end
    end, { buffer = bufnr, nowait = true, silent = true })
  end
  map('<CR>', 'jump')
  map('e', 'edit')
  map('d', 'delete')
end

--- Find the window currently showing the review buffer, if any.
---@return number|nil winid
function M.find_window()
  local bufnr = vim.fn.bufnr(BUF_NAME)
  if bufnr == -1 then
    return nil
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(win) == bufnr then
      return win
    end
  end
  return nil
end

--- Re-render the review buffer from the current session (if the buffer exists).
function M.refresh(config)
  local bufnr = vim.fn.bufnr(BUF_NAME)
  if bufnr == -1 or not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local lines, headers = M.render(session.all(), config)
  vim.bo[bufnr].modifiable = true
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].modifiable = false
  -- Keep the buffer disposable so quitting never prompts to save it.
  vim.bo[bufnr].buftype = 'nofile'
  vim.bo[bufnr].modified = false

  -- Tag each header line with its entry index so we can map line -> entry.
  vim.api.nvim_buf_clear_namespace(bufnr, M.ns, 0, -1)
  for _, h in ipairs(headers) do
    vim.api.nvim_buf_set_extmark(bufnr, M.ns, h.line, 0, {})
  end
  M._headers = headers
end

local function apply_window_options(win)
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].breakindent = true
end

--- Move the cursor to the first entry's header, if any.
local function cursor_to_first_entry(win)
  local headers = M._headers or {}
  if headers[1] then
    vim.api.nvim_win_set_cursor(win, { headers[1].line + 1, 0 })
  end
end

--- Open (or focus) the review buffer in a split.
---@param split string|nil  'v' | 'h' (defaults to config.buffer.default_split)
function M.open(config, split)
  local existing = M.find_window()
  if existing then
    vim.api.nvim_set_current_win(existing)
    M.refresh(config)
    return
  end

  local cmd
  if split == 'v' then
    cmd = 'vsplit'
  elseif split == 'h' then
    cmd = 'split'
  else
    cmd = config.buffer.default_split
  end

  local bufnr = get_or_create_buf()
  vim.cmd(cmd)
  vim.api.nvim_win_set_buf(0, bufnr)
  apply_window_options(0)
  M.refresh(config)
  cursor_to_first_entry(0)
end

--- Which entry index does a given (1-indexed) buffer line belong to?
---@param lnum number 1-indexed
---@return number|nil
function M.entry_at_line(lnum)
  local headers = M._headers or {}
  local found = nil
  for _, h in ipairs(headers) do
    if h.line <= lnum - 1 then
      found = h.index
    else
      break
    end
  end
  return found
end

--- Move the review window cursor to a given entry's header line.
---@param index number
function M.focus_entry(index)
  local win = M.find_window()
  if not win then
    return
  end
  for _, h in ipairs(M._headers or {}) do
    if h.index == index then
      vim.api.nvim_win_set_cursor(win, { h.line + 1, 0 })
      return
    end
  end
end

--- Yank the rendered review into the clipboard register (no window needed).
function M.copy(config)
  local lines = M.render(session.all(), config)
  local content = table.concat(lines, '\n')
  local reg = (vim.fn.has('clipboard') == 1) and '+' or '"'
  vim.fn.setreg(reg, content)
  if reg ~= '"' then
    vim.fn.setreg('"', content)
  end
  return content
end

function M.close()
  local win = M.find_window()
  if win then
    vim.api.nvim_win_close(win, true)
  end
end

return M
