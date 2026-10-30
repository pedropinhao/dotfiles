local function makefile_binary(dir)
  local res = vim.system(
	{ "make", "-s", "--eval=print-%: ; @echo $($*)", "print-NAME" },
	{ cwd = dir, text = true }
  ):wait()
  if res.code ~= 0 then
	return nil
  end
  local name = vim.trim(res.stdout or "")
  if name == "" then
	return nil
  end
  local path = dir .. "/" .. name
  if vim.fn.executable(path) == 1 then
	return path
  end
  return nil
end

return {
	{
		name = "C: Compile cwf",
		builder = function ()
			local path=vim.fn.expand("%:p")
			local out=vim.fn.fnamemodify(path, ":r")
			return {
				cmd = { "sh" },
				args = { "-c", string.format("cc -Wall -Werror -Wextra -I./includes '%s' -o '%s'", path, out) },
				components = { {"open_output", direction="dock", focus=false, on_complete="always" },  "default" },
			}
		end,
		condition = { filetype = { "c" } },
	},
	{
		name = "C: Execute program",
		builder = function ()
			local path = vim.fn.expand("%:p")
			local binary = makefile_binary(vim.fn.getcwd()) or vim.fn.fnamemodify(path, ":r")
			local arguments = vim.fn.input("Arguments: ")
			return {
				cmd = { "sh" },
				args = { "-c", vim.fn.shellescape(binary) .. " " .. arguments },
				components = { { "open_output", direction="dock", focus=false, on_complete="always" }, "default" }
			}
		end,
		condition = { filetype = { "c" } },
	},
}
