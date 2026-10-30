return {
    {
        name = "python: run file",
        builder = function()
            return {
                cmd = { "python3" },
                args = { vim.fn.expand("%:p") },
                components = { { "on_output_quickfix", open = true }, "default" },
            }
        end,
        condition = { filetype = { "python" } },
    },
    {
        name = "python: flake8",
        builder = function()
            return {
                cmd = { "flake8" },
                args = { vim.fn.expand("%:p") },
                components = { { "on_output_quickfix", open = true }, "default" },
            }
        end,
        condition = { filetype = { "python" } },
    },
}
