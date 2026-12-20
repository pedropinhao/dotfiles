-- Global editor defaults.
vim.g.mapleader = " "
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.termguicolors = true
vim.opt.cursorline = true
vim.opt.guicursor = "a:block"
vim.opt.signcolumn = "yes"

-- Match the repository's four-column, tab-based indentation style.
vim.opt.expandtab = false
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.shiftround = true
vim.opt.smartindent = true

-- Search, clipboard, and window behavior.
vim.opt.clipboard = "unnamedplus"
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.mouse = ""
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.scrolloff = 8
vim.opt.winborder = "rounded"

-- Make whitespace visible while editing.
vim.opt.list = true
vim.opt.listchars = {
    space = "·",
    tab = "→ ",
    trail = "•",
    extends = "❯",
    precedes = "❮",
    nbsp = "␣",
}
