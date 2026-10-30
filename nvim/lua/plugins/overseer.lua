return {
    "stevearc/overseer.nvim",
    ---@module 'overseer'
    ---@type overseer.SetupOpts
    opts = {
        form = {
            border = "rounded",
            min_width = 60,
            min_height = 4,
            win_opts = {
                winblend = 0,
                winhighlight = "Normal:Pmenu,FloatBorder:FloatBorder",
            },
        },
    },
    config = function(_, opts)
        local overseer = require("overseer")
        overseer.setup(opts)

        for _, lang in ipairs({ "c", "python" }) do
            local ok, templates = pcall(require, "config.overseer." .. lang)
            if not ok then
                vim.notify(
                    "overseer templates: " .. lang .. " failed to load\n" .. templates,
                    vim.log.levels.WARN
                )
            elseif type(templates) ~= "table" then
                vim.notify(
                    "overseer templates: config/overseer/" .. lang .. ".lua must return a table of templates",
                    vim.log.levels.WARN
                )
            else
                for _, template in ipairs(templates) do
                    overseer.register_template(template)
                end
            end
        end
    end,
}
