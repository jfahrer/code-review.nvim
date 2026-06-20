-- Minimal init for headless test runs.
local root = vim.fn.fnamemodify('.', ':p')
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:prepend(root .. '.tests/plenary')
vim.cmd('runtime plugin/plenary.vim')
