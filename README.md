# code-review.nvim

A Neovim plugin for collecting structured, file/line-referenced review comments
and copying them as context into a coding agent (e.g. an LLM chat).

## Install (lazy.nvim)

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

`require('code-review').setup(opts)` registers commands, keymaps and autocmds.

## Commands

| Command | Description |
|---|---|
| `:ReviewStart` | Start or reset a review session. |
| `:ReviewAdd` | Add a comment at the cursor (normal) or visual selection. |
| `:ReviewOpen [v\|h]` | Open the review buffer in a split. |
| `:ReviewCopy` | Yank the rendered review into the clipboard (no window needed). |
| `:ReviewClose` | Close the review window (keeps the session). |
| `:ReviewFinish` | End the session, clear signs, close the buffer. |
| `:ReviewNext` / `:ReviewPrev` | Jump between reviewed positions. |

## Workflow

1. `:ReviewStart` (or just `:ReviewAdd`, which auto-starts a session).
2. Put the cursor on a line — or visually select a range — and `:ReviewAdd`.
   A floating window opens for the comment. `<C-s>`/`<CR>` confirms,
   `<Esc>`/`<C-c>` cancels.
3. `:ReviewOpen` renders all entries with `file:line` references. Inside that
   buffer: `<CR>` jumps to the position, `e` edits a comment, `d` deletes one.
4. `:ReviewCopy` puts the whole review on the clipboard for pasting into a chat.
5. `:ReviewFinish` ends the session and clears the gutter signs.

See [design.md](design.md) for the full design and configuration defaults.

## Development

```sh
make test
```
