-- Optional on-disk persistence for a review session (JSON file in the cwd).
-- Pure I/O + (de)serialization: no UI, no signs, no session state.

local M = {}

-- Runtime-only entry fields that must not be written to disk.
local TRANSIENT = { extmark_id = true }

--- Absolute path of the persistence file (resolved against the cwd).
---@param config table
---@return string
function M.path(config)
  return vim.fn.fnamemodify(config.persist.file, ':p')
end

--- Is there a persisted review on disk?
---@param config table
---@return boolean
function M.exists(config)
  return vim.fn.filereadable(M.path(config)) == 1
end

--- Strip an entry down to its serializable fields.
---@param entry ReviewEntry
---@return table
local function clean(entry)
  local out = {}
  for k, v in pairs(entry) do
    if not TRANSIENT[k] then
      out[k] = v
    end
  end
  return out
end

--- Write the entries to disk as JSON. Returns true on success.
---@param config table
---@param entries ReviewEntry[]
---@return boolean ok
---@return string|nil err
function M.save(config, entries)
  local data = {}
  for _, entry in ipairs(entries) do
    table.insert(data, clean(entry))
  end
  local ok, encoded = pcall(vim.json.encode, data)
  if not ok then
    return false, encoded
  end
  local lines = vim.split(encoded, '\n', { plain = true })
  local werr = vim.fn.writefile(lines, M.path(config))
  if werr ~= 0 then
    return false, 'could not write ' .. M.path(config)
  end
  return true
end

--- Read and decode the persisted entries. Returns nil on a missing/invalid file.
---@param config table
---@return ReviewEntry[]|nil
function M.load(config)
  if not M.exists(config) then
    return nil
  end
  local content = table.concat(vim.fn.readfile(M.path(config)), '\n')
  if content == '' then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, content)
  if not ok or type(decoded) ~= 'table' then
    return nil
  end
  return decoded
end

--- Remove the persisted review from disk (no-op if it does not exist).
---@param config table
function M.delete(config)
  if M.exists(config) then
    os.remove(M.path(config))
  end
end

return M
