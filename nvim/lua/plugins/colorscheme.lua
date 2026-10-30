return {
    "projekt0n/github-nvim-theme",

    name = "github-theme",
    lazy = false,
    priority = 1000,

    config = function()
        require("github-theme").setup({
            options = {
                transparent = true,
                terminal_colors = true,
                dim_inactive = true,
                styles = {
                    comments = "italic",
                    keywords = "bold",
                },
            },
        })
        vim.cmd("colorscheme github_dark_dimmed")

        vim.api.nvim_set_hl(0, "Whitespace", { link = "Comment" })
        vim.api.nvim_set_hl(0, "NonText", { link = "Comment" })
    end,
}
