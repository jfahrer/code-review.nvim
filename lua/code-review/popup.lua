-- Floating-window comment input.

local M = {}

--- Open a comment-input popup near the cursor.
---@param opts {title:string, initial:string|nil, config:table, on_confirm:fun(text:string), on_cancel:fun()|nil}
function M.open(opts)
  local cfg = opts.config.popup
  local initial = opts.initial or ''
  local init_lines = vim.split(initial, '\n', { plain = true })

  local bufnr = vim.api.nvim_create_buf(false, true)
  vim.bo[bufnr].bufhidden = 'wipe'
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, init_lines)

  local height = math.max(cfg.min_height, math.min(cfg.max_height, #init_lines))
  local winid = vim.api.nvim_open_win(bufnr, true, {
    relative = 'cursor',
    row = 1,
    col = 0,
    width = cfg.width,
    height = height,
    border = cfg.border,
    title = ' ' .. opts.title .. ' ',
    style = 'minimal',
  })

  vim.wo[winid].wrap = true
  vim.wo[winid].linebreak = true

  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    vim.cmd('stopinsert')
    if vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_win_close(winid, true)
    end
  end

  local function confirm()
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local text = vim.trim(table.concat(lines, '\n'))
    close()
    if text ~= '' then
      opts.on_confirm(text)
    elseif opts.on_cancel then
      opts.on_cancel()
    end
  end

  local function cancel()
    close()
    if opts.on_cancel then
      opts.on_cancel()
    end
  end

  local map = function(mode, lhs, fn)
    vim.keymap.set(mode, lhs, fn, { buffer = bufnr, nowait = true, silent = true })
  end
  map({ 'n', 'i' }, '<C-s>', confirm)
  map('n', '<CR>', confirm)
  map({ 'n', 'i' }, '<C-c>', cancel)
  map('n', '<Esc>', cancel)

  vim.cmd('startinsert')
  if initial ~= '' then
    vim.cmd('stopinsert')
  end
end

return M
