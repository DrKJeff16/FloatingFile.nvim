if vim.g.loaded_floating_file == 1 then
	return
end

vim.g.loaded_floating_file = 1

require("floating_file").setup()
