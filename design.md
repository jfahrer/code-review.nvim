# Code Review Plugin Design

## Overview

A Neovim plugin that helps reviewers collect structured, file/line-referenced
feedback during a code review session. The primary use case is to gather
comments and copy them as context into a coding agent (e.g., an LLM chat).

## Commands

| Command                     | Description                                              |
|-----------------------------|----------------------------------------------------------|
| `:ReviewStart`              | Start or reset a review session.                         |
| `:ReviewAdd`                | Add comment at cursor (normal) or visual selection.      |
| `:ReviewOpen [v|h]`        | Open review buffer in a split (default from config).     |
| `:ReviewCopy`               | Yank rendered review into `"+` register (no window).     |
| `:ReviewClose`              | Close the review window (keeps the session).             |
| `:ReviewFinish`             | Copy review, end session, clear signs, close buffer.     |
| `:ReviewNext` / `:ReviewPrev` | Jump to next/previous reviewed position.              |

`ReviewAdd` is a single command with `range = true`. When called from visual
mode (`:'<,'>ReviewAdd`), it captures the selected range. From normal mode,
it captures the cursor position.

`ReviewOpen` accepts an optional argument: `v` (vertical, default) or `h`
(horizontal). E.g. `:ReviewOpen h`.

## Keymaps (LazyVim-compatible, configurable)

| Default       | Mode | Action                                       |
|---------------|------|----------------------------------------------|
| `<leader>rs`  | n    | `:ReviewStart`                               |
| `<leader>ra`  | n    | Add comment at cursor                        |
| `<leader>ra`  | v    | Add comment for visual selection             |
| `<leader>ro`  | n    | `:ReviewOpen` (default split)                |
| `<leader>rv`  | n    | `:ReviewOpen v`                              |
| `<leader>rh`  | n    | `:ReviewOpen h`                              |
| `<leader>ry`  | n    | `:ReviewCopy`                                |
| `<leader>rq`  | n    | `:ReviewClose`                               |
| `<leader>rf`  | n    | `:ReviewFinish`                              |
| `<leader>rn`  | n    | `:ReviewNext`                                |
| `<leader>rp`  | n    | `:ReviewPrev`                                |

## Workflow

1. User runs `:ReviewStart` (or first `:ReviewAdd` auto-starts a session).
2. User navigates code. Places cursor on a line (or visually selects a range).
3. User triggers `:ReviewAdd` — a floating scratch window opens for comment text.
   - `<C-s>` / `<CR>` confirms, `<Esc>` / `<C-c>` cancels.
   - On confirm, a `ReviewEntry` is appended and a gutter sign is placed.
4. User can inspect entries with `:ReviewOpen` — a scratch buffer renders all
   entries formatted with file:line references.
5. In the review buffer: `<CR>` jumps to the file position, `e` edits the
   comment (pre-filled popup), `d` deletes the entry (with confirmation).
6. `:ReviewNext` / `:ReviewPrev` jump between reviewed positions and scroll
   the review buffer to the matching entry if it's open.
7. `:ReviewCopy` yanks the full buffer content to clipboard, ready to paste
   into an LLM chat.
8. `:ReviewFinish` copies the review to the clipboard, ends the session, clears
   gutter signs, closes the review buffer, and deletes any persisted file.

## Data Model

```lua
---@class ReviewEntry
---@field filepath    string    Absolute path
---@field lnum_start  number    1-indexed start line
---@field lnum_end    number    1-indexed end line
---@field col_start   number?   1-indexed start column (only for charwise visual)
---@field col_end     number?   1-indexed end column (only for charwise visual)
---@field text        string    User-written comment
---@field timestamp   string    ISO-8601 timestamp
---@field extmark_id  number    Extmark ID for the sign in the source buffer
```

- `col_start` / `col_end` are populated **only** for character-wise visual
  selections (`v`, not `V` or `^V`). Line-wise and block-wise selections
  store only line numbers.
- `lnum_start` == `lnum_end` for a single-line cursor entry (no column needed
  — cursor lines are always "the whole line").

## Position Jumping

The review buffer renders entries with a Neovim-standard position syntax:

```
path/to/file:12             -- single line (cursor or line-wise)
path/to/file:12-18          -- line range
path/to/file:12:5-18:3      -- character range (start_lnum:col  -  end_lnum:col)
```

Pressing `<CR>` on an entry line in the review buffer parses the position
and jumps to it using `vim.fn.cursor()` in the target file. This is the
same format Neovim uses in error messages and quickfix — `gf` also works
for the file portion.

Navigation commands `:ReviewNext` / `:ReviewPrev` iterate over all stored
entries and jump directly to each reviewed position.

## Popup (Comment Input)

- Floating window (`relative='cursor'`, border=rounded, configurable size).
- Modifiable scratch buffer.
- Title bar: `Review Comment · path/to/file:12-18`.
- Keymaps inside the popup:
  - `<C-s>` / `<CR>` (normal mode) → confirm and close.
  - `<Esc>` / `<C-c>` → cancel and discard.
- Auto-sized based on content (min 3, max 20 rows).

## Review Buffer

- Named scratch buffer (`code-review://review`), `markdown` filetype so the
  rendered review gets syntax highlighting.
- Rendered with formatted entries. Entry metadata is stored in buffer-local
  extmarks (namespace `code_review_buf`) on each entry header line, so the
  buffer itself knows which entry a line belongs to.
- Only one review window is managed; `:ReviewOpen` again focuses it.
- `:ReviewCopy` yanks the entire buffer content.

### Review Buffer Keymaps (buffer-local)

| Key   | Action                                                    |
|-------|-----------------------------------------------------------|
| `<CR>`| Jump to the file position of the entry under cursor.      |
| `e`   | Edit the entry's comment text (re-opens popup pre-filled).|
| `d`   | Delete the entry under cursor (with confirm prompt).      |

Both `e` and `d` re-render the review buffer and update signs after mutation.

### Jump + Show Entry

When navigating via `:ReviewNext` / `:ReviewPrev`, the plugin:
1. Jumps to the file position (opens the file if needed).
2. If the review buffer window is open, scrolls it to that entry's header line
   and places the cursor there — so the user can immediately `e` or `d`.

If the review buffer is not open, the navigation just jumps to the file
position. The user can open the buffer separately with `:ReviewOpen`.

### Rendering Example

```
# Code Review

## [1] lua/code-review/init.lua:12-18

The setup function should accept a user config table and
deep-extend it with defaults.

## [2] lua/code-review/ui.lua:5

Extract the floating-window creation into a shared helper.

## [3] lua/code-review/popup.lua:42:8-42:15

`bufnr` is shadowed in the inner scope.
```

The output is plain Markdown — headings carry the `file:line` reference, no
decorative rules. This is the same text `:ReviewCopy` puts on the clipboard, so
it pastes into an LLM chat as a compact, unambiguous structure (and the buffer
itself uses the `markdown` filetype, so it gets syntax highlighting for free).

## Gutter Signs (Highlighting Reviewed Lines)

Each `ReviewEntry` places an **extmark** in the source buffer using a custom
namespace (`code_review`). A sign character (default: `»` or `R`) appears in
the sign column for every line in the entry's range.

- Signs are placed on `ReviewAdd` confirmation.
- Signs are cleared on `:ReviewFinish` (or when the session is cleared).
- If the source buffer is unloaded (e.g., `:bdelete`), the signs naturally
  disappear; they are re-placed when the buffer reloads (via `BufReadPost`
  autocommand).

The sign is defined via `vim.fn.sign_define` with a `texthl` link (e.g.,
`DiagnosticHint` or a custom `CodeReviewSign` highlight group). Extmarks
are the underlying mechanism — they allow attaching the entry ID as metadata,
enabling `:ReviewNext` / `:ReviewPrev` to jump between marks by iterating
extmarks rather than entries.

## Persistence (Opt-in)

Persistence is **disabled by default**; the session lives only in memory. When
`persist.enabled = true`, the review is mirrored to a JSON file in the cwd
(`persist.file`, default `.code-review`).

- **Auto-save** — every mutation (`ReviewAdd`, edit, delete) rewrites the file
  with the full set of entries. Runtime-only fields (`extmark_id`) are stripped
  before writing.
- **Restore prompt** — the first review action of a session (`ReviewAdd` or
  `ReviewOpen`) checks for an existing file *when no review has happened in the
  current session yet*. If one exists, the user is asked whether to restore it:
  - **Yes** → entries are loaded, signs and the review buffer are refreshed.
  - **No** → the stale file is deleted and the session starts clean.
- The prompt fires at most once per session; it is re-armed by `ReviewStart`
  and `ReviewFinish` so a later, fresh review can re-prompt.
- **Finish** deletes the persisted file: a finished review is done, and its
  text has just been copied to the clipboard (see below), so the on-disk copy
  is no longer needed. A crash/restart *mid*-review still restores, since the
  file is only removed on an explicit `ReviewFinish`.
- Persistence is intentionally a plain serialization of `ReviewEntry` records;
  jumping to entries whose files have since changed behaves the same as for
  in-memory entries (line numbers are not re-anchored).

`persist.lua` is pure I/O — it does not touch session state, signs, or the
review buffer. `init.lua` wires the save/restore calls into the lifecycle.

## Module Structure

```
lua/code-review/
  init.lua      ─ entry point, setup(), commands, keymaps
  config.lua    ─ defaults and user-config deep-merge
  session.lua   ─ lifecycle (start, add, edit, delete, clear, next/prev)
  popup.lua     ─ floating-window comment-input UI
  buffer.lua    ─ review buffer rendering, open, copy
  signs.lua     ─ extmark/sign placement and clearing
  persist.lua   ─ optional on-disk persistence (save/load/delete JSON)
```

## API (Lua)

| Function                              | Description                          |
|---------------------------------------|--------------------------------------|
| `require('code-review').setup(opts?)` | Configure and register everything.   |
| `require('code-review').start()`      | Start or reset a session.            |
| `require('code-review').add()`        | Add entry (auto-detects cursor/visual). |
| `require('code-review').open(split?)` | Open review buffer (`"v"` or `"h"`). |
| `require('code-review').copy()`       | Yank review content to clipboard.    |
| `require('code-review').finish()`     | End session, clear signs.            |
| `require('code-review').next()`       | Jump to next entry (+ scroll review buf). |
| `require('code-review').prev()`       | Jump to previous entry (+ scroll review buf). |
| `require('code-review').edit_entry()` | Edit the entry under cursor in review buffer. |
| `require('code-review').delete_entry()`| Delete the entry under cursor in review buffer. |

`add()` is designed for keymaps:

```lua
-- In normal mode: cursor
vim.keymap.set('n', '<leader>ra', function()
  require('code-review').add()
end, { desc = 'Review: add comment (cursor)' })

-- In visual mode: selection
vim.keymap.set('v', '<leader>ra', function()
  require('code-review').add()
end, { desc = 'Review: add comment (visual)' })
```

For the `:ReviewAdd` command, a `range = true` definition detects visual
ranges automatically:

```lua
vim.api.nvim_create_user_command('ReviewAdd', function(opts)
  if opts.range > 0 and vim.fn.visualmode() ~= '' then
    require('code-review').add()  -- will detect visual marks
  else
    require('code-review').add()  -- will use cursor
  end
end, { range = true })
```

Since `add()` internally checks `vim.fn.visualmode()` / `vim.fn.mode()` at
call time, the command handler just delegates.

## Configuration Defaults

```lua
{
  keymaps = {
    start  = '<leader>rs',
    add    = '<leader>ra',     -- used for both n and v modes
    open   = '<leader>ro',
    open_v = '<leader>rv',
    open_h = '<leader>rh',
    copy   = '<leader>ry',
    close  = '<leader>rq',
    finish = '<leader>rf',
    next   = '<leader>rn',
    prev   = '<leader>rp',
  },
  popup = {
    width       = 60,
    min_height  = 3,
    max_height  = 20,
    border      = 'rounded',
  },
  buffer = {
    default_split = 'vsplit',   -- 'split' | 'vsplit'
    header        = '# Code Review\n',
    footer        = '',
    show_timestamp = false,
    relative_paths = true,
  },
  signs = {
    enabled     = true,
    text        = '»',          -- sign column character
    texthl      = 'DiagnosticHint',  -- highlight group
  },
  persist = {
    enabled     = false,        -- opt-in: save/restore the review across sessions
    file        = '.code-review',  -- path (relative to cwd) of the JSON file
  },
  auto_start = true,
  notify     = true,
}
```

## Dependencies

- **plenary.nvim** (optional, already in LazyVim) — `plenary.path` for
  relative path handling. Falls back to built-in string manipulation.
- No other dependencies. Uses only Neovim built-in APIs.

## Edge Cases & Considerations

1. **No active session** — `add()` with `auto_start=true` creates one
   automatically and notifies the user.
2. **Visual mode types** —
   - `v` (charwise): stores `col_start`/`col_end` in addition to lines.
   - `V` (linewise): stores only line range.
   - `^V` (blockwise): coerced to line range (start line → end line).
3. **Column capture for `:ReviewAdd` command** — When a visual range is
   passed to the command, we must use `vim.fn.getpos("'<")` and
   `vim.fn.getpos("'>")` which preserve the actual column positions.
   `opts.line1`/`opts.line2` from the command handler give correct line
   numbers but not columns.
4. **Sign persistence** — Signs are ephemeral. If a buffer is unloaded and
   reloaded, signs are re-applied via a `BufReadPost` autocommand that
   iterates session entries and re-places signs. Alternatively, keep it
   simple: signs live only while the buffer is loaded.
5. **File deleted / buffer wiped** — The file path is stored as a string.
   It lingers in the entry. Jumping to a non-existent file shows an error.
6. **Multiple review buffers** — Only one review buffer window is managed.
   Opening `:ReviewOpen` again focuses the existing window.
7. **Copy fallback** — Falls back to `"*` register on Linux if `"+` is
   unavailable.
8. **Unnamed buffers** — Use `[No Name]` or `bufnr` as the file path.
9. **Timestamp** — Generated with `os.date('!%Y-%m-%dT%H:%M:%SZ')`.

## Lazy.nvim Plugin Spec

```lua
{
  'jfahrer/code-review.nvim',
  opts = {},
  cmd = { 'ReviewStart', 'ReviewAdd', 'ReviewOpen', 'ReviewCopy', 'ReviewClose',
          'ReviewFinish', 'ReviewNext', 'ReviewPrev' },
  keys = {
    { '<leader>rs', '<cmd>ReviewStart<cr>',   desc = 'Review: Start' },
    { '<leader>ra', function() require('code-review').add() end, desc = 'Review: Add', mode = { 'n', 'v' } },
    { '<leader>ro', '<cmd>ReviewOpen<cr>',    desc = 'Review: Open' },
    { '<leader>rv', '<cmd>ReviewOpen v<cr>',  desc = 'Review: Open (vertical)' },
    { '<leader>rh', '<cmd>ReviewOpen h<cr>',  desc = 'Review: Open (horizontal)' },
    { '<leader>ry', '<cmd>ReviewCopy<cr>',    desc = 'Review: Copy' },
    { '<leader>rq', '<cmd>ReviewClose<cr>',   desc = 'Review: Close window' },
    { '<leader>rf', '<cmd>ReviewFinish<cr>',  desc = 'Review: Finish' },
    { '<leader>rn', '<cmd>ReviewNext<cr>',    desc = 'Review: Next' },
    { '<leader>rp', '<cmd>ReviewPrev<cr>',    desc = 'Review: Previous' },
  },
}
```
