return {
	"aspeddro/gitui.nvim",
	config = function ()
		require("gitui").setup()
	end,

	keys = {
		{ "<leader>gg", "<cmd>Gitui<cr>", desc="Open GitUI" },
	},
}
