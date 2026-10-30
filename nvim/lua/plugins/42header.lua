return {
    "42Paris/42header",
    config = function ()
        vim.g.user42 = "psilva-p"
        vim.g.mail42 = "psilva-p@student.42lisboa.com"
        vim.keymap.set("n", "<F1>", "<cmd>Stdheader<CR>")
    end,
}
