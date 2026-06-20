local M = {}

M.defaults = {
  keymaps = {
    start = '<leader>rs',
    add = '<leader>ra', -- used for both n and v modes
    open = '<leader>ro',
    open_v = '<leader>rv',
    open_h = '<leader>rh',
    copy = '<leader>ry',
    close = '<leader>rq',
    finish = '<leader>rf',
    next = '<leader>rn',
    prev = '<leader>rp',
  },
  popup = {
    width = 60,
    min_height = 3,
    max_height = 20,
    border = 'rounded',
  },
  buffer = {
    default_split = 'vsplit', -- 'split' | 'vsplit'
    header = '# Code Review\n',
    footer = '',
    show_timestamp = false,
    relative_paths = true,
  },
  signs = {
    enabled = true,
    text = '»',
    texthl = 'DiagnosticHint',
  },
  persist = {
    enabled = false,          -- opt-in: save/restore the review across sessions
    file = '.code-review',    -- path (relative to cwd) of the persistence file
  },
  auto_start = true,
  notify = true,
}

--- Merge user options over the defaults (deep, non-destructive).
---@param opts table|nil
---@return table
function M.merge(opts)
  return vim.tbl_deep_extend('force', vim.deepcopy(M.defaults), opts or {})
end

return M
