-- In-memory store for the current review session. Pure state: no UI, no signs.

---@class ReviewEntry
---@field filepath   string
---@field lnum_start number
---@field lnum_end   number
---@field col_start  number|nil
---@field col_end    number|nil
---@field text       string
---@field timestamp  string
---@field extmark_id number|nil

local M = {}

M.active = false
---@type ReviewEntry[]
M.entries = {}
M.current = 0 -- index used by next()/prev() navigation

--- Start or reset a session, discarding any existing entries.
function M.start()
  M.active = true
  M.entries = {}
  M.current = 0
end

function M.is_active()
  return M.active
end

--- Replace the session with a set of restored entries (e.g. loaded from disk).
---@param entries ReviewEntry[]
function M.restore(entries)
  M.active = true
  M.entries = entries
  M.current = 0
end

--- Append an entry and return its index.
---@param entry ReviewEntry
---@return number index
function M.add(entry)
  table.insert(M.entries, entry)
  return #M.entries
end

---@param index number
---@return ReviewEntry|nil
function M.get(index)
  return M.entries[index]
end

---@return ReviewEntry[]
function M.all()
  return M.entries
end

function M.count()
  return #M.entries
end

--- Replace the comment text of an entry.
---@param index number
---@param text string
function M.update(index, text)
  local entry = M.entries[index]
  if entry then
    entry.text = text
  end
end

--- Remove an entry, returning it.
---@param index number
---@return ReviewEntry|nil
function M.remove(index)
  local removed = table.remove(M.entries, index)
  if M.current > M.count() then
    M.current = M.count()
  end
  return removed
end

--- Clear the session entirely.
function M.clear()
  M.active = false
  M.entries = {}
  M.current = 0
end

--- Advance the navigation cursor and return the next entry's index (nil if empty).
---@return number|nil
function M.next_index()
  local n = M.count()
  if n == 0 then
    return nil
  end
  M.current = M.current % n + 1
  return M.current
end

--- Step the navigation cursor back and return the previous entry's index.
---@return number|nil
function M.prev_index()
  local n = M.count()
  if n == 0 then
    return nil
  end
  if M.current <= 1 then
    M.current = n
  else
    M.current = M.current - 1
  end
  return M.current
end

return M
