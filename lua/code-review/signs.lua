-- Gutter signs for reviewed lines, implemented with extmarks.

local session = require('code-review.session')

local M = {}

M.ns = vim.api.nvim_create_namespace('code_review')

--- Find a loaded buffer for the given absolute path, if any.
---@param filepath string
---@return number|nil bufnr
local function bufnr_for(filepath)
  local bufnr = vim.fn.bufnr(filepath)
  if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
    return bufnr
  end
  return nil
end

--- Place a gutter sign on every line in the entry's range.
--- Stores the first extmark id back on the entry.
---@param entry ReviewEntry
---@param config table
function M.place(entry, config)
  if not config.signs.enabled then
    return
  end
  local bufnr = bufnr_for(entry.filepath)
  if not bufnr then
    return
  end
  local opts = {
    sign_text = config.signs.text,
    sign_hl_group = config.signs.texthl,
  }
  local line_count = vim.api.nvim_buf_line_count(bufnr)
  local first_id
  for lnum = entry.lnum_start, entry.lnum_end do
    if lnum <= line_count then
      local id = vim.api.nvim_buf_set_extmark(bufnr, M.ns, lnum - 1, 0, opts)
      first_id = first_id or id
    end
  end
  entry.extmark_id = first_id
end

--- Remove all review signs from every loaded buffer.
function M.clear()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_clear_namespace(bufnr, M.ns, 0, -1)
    end
  end
end

--- Re-place signs for all entries (e.g. after a buffer reload or a mutation).
---@param config table
function M.refresh(config)
  M.clear()
  for _, entry in ipairs(session.all()) do
    M.place(entry, config)
  end
end

return M
