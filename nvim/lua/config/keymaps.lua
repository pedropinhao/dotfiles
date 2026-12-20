local keymap = vim.keymap.set

-- Common file and navigation actions.
keymap("n", "<leader>w", "<cmd>w<CR>", { desc = "Save" })
keymap("n", "<leader>q", "<cmd>q<CR>", { desc = "Quit" })
keymap("n", "<leader>e", "<cmd>NvimTreeToggle<CR>", { desc = "File explorer" })

local builtin = require("telescope.builtin")

-- Telescope searches.
keymap("n", "<leader>ff", builtin.find_files, {})
keymap("n", "<leader>fg", builtin.live_grep, {})
keymap("n", "<leader>fb", builtin.buffers, {})
keymap("n", "<leader>fh", builtin.help_tags, {})

keymap("n", "<leader>D", function()
    builtin.diagnostics(require("telescope.themes").get_dropdown({ bufnr = 0 }))
end, { desc = "File diagnostics" })

keymap("n", "<leader>os", "<cmd>OverseerRun<CR>", { desc = "Run task" })

keymap("n", "<ESC>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })
