return {
	'nvim-treesitter/nvim-treesitter',
	branch = 'main',
	lazy = false,
	build = ':TSUpdate',
	config = function()
		require('nvim-treesitter').install({ 'rust', 'toml', 'c', 'python' })
		vim.api.nvim_create_autocmd('FileType', {
			pattern = { 'rust', 'toml', 'c', 'python' },
			callback = function() vim.treesitter.start() end,
		})
	end,
}
