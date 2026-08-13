local M = {}

local defaults = {
	width = 0.8,
	height = 0.8,
	border = "rounded",
	title_pos = "center",
	focus = true,
	wrap = false,
	close_keys = { "q", "<Esc>" },
}

local state = {
	config = vim.deepcopy(defaults),
	winid = nil,
}

local function trim(value)
	return (value or ""):match("^%s*(.-)%s*$")
end

local function is_open(winid)
	return winid and vim.api.nvim_win_is_valid(winid)
end

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, { title = "FloatingFile.nvim" })
end

local function resolve_path(path)
	path = trim(path)

	if path == "" then
		path = vim.fn.expand("%:p")
	end

	if path == "" then
		return nil, "No file path provided"
	end

	path = vim.fn.fnamemodify(vim.fn.expand(path), ":p")

	if vim.fn.filereadable(path) ~= 1 then
		return nil, "File is not readable: " .. path
	end

	return path
end

local function dimension(value, max)
	if type(value) ~= "number" then
		return max
	end

	if value > 0 and value < 1 then
		return math.max(1, math.floor(max * value))
	end

	return math.max(1, math.min(max, math.floor(value)))
end

local function window_config(path, config)
	local editor_width = vim.o.columns
	local editor_height = vim.o.lines - vim.o.cmdheight
	local width = dimension(config.width, editor_width)
	local height = dimension(config.height, math.max(1, editor_height - 1))

	return {
		relative = "editor",
		width = width,
		height = height,
		row = math.max(0, math.floor((editor_height - height) / 2) - 1),
		col = math.max(0, math.floor((editor_width - width) / 2)),
		style = "minimal",
		border = config.border,
		title = " " .. vim.fn.fnamemodify(path, ":~:.") .. " ",
		title_pos = config.title_pos,
	}
end

local function set_filetype(bufnr, path)
	local filetype = vim.filetype.match({ filename = path })
	if filetype then
		vim.bo[bufnr].filetype = filetype
	end
end

function M.close()
	if is_open(state.winid) then
		vim.api.nvim_win_close(state.winid, true)
	end
	state.winid = nil
end

function M.open(path, opts)
	local resolved_path, err = resolve_path(path)
	if not resolved_path then
		notify(err, vim.log.levels.ERROR)
		return nil
	end

	M.close()

	local ok, lines = pcall(vim.fn.readfile, resolved_path)
	if not ok then
		notify("Could not read file: " .. resolved_path, vim.log.levels.ERROR)
		return nil
	end

	local config = vim.tbl_deep_extend("force", state.config, opts or {})
	local bufnr = vim.api.nvim_create_buf(false, true)

	vim.bo[bufnr].buftype = "nofile"
	vim.bo[bufnr].bufhidden = "wipe"
	vim.bo[bufnr].swapfile = false
	vim.bo[bufnr].modifiable = true
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
	vim.bo[bufnr].modified = false
	vim.bo[bufnr].modifiable = false
	set_filetype(bufnr, resolved_path)

	state.winid = vim.api.nvim_open_win(bufnr, config.focus, window_config(resolved_path, config))
	vim.wo[state.winid].cursorline = true
	vim.wo[state.winid].number = false
	vim.wo[state.winid].relativenumber = false
	vim.wo[state.winid].signcolumn = "no"
	vim.wo[state.winid].wrap = config.wrap

	for _, lhs in ipairs(config.close_keys) do
		vim.keymap.set(
			"n",
			lhs,
			M.close,
			{ buffer = bufnr, nowait = true, silent = true, desc = "Close floating file" }
		)
	end

	return bufnr, state.winid
end

function M.prompt()
	vim.ui.input({
		prompt = "Floating file: ",
		default = vim.fn.expand("%:p"),
		completion = "file",
	}, function(path)
		if path and trim(path) ~= "" then
			M.open(path)
		end
	end)
end

function M.setup(opts)
	state.config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})

	pcall(vim.api.nvim_del_user_command, "FloatingFile")
	vim.api.nvim_create_user_command("FloatingFile", function(command)
		if trim(command.args) == "" then
			M.prompt()
		else
			M.open(command.args)
		end
	end, {
		nargs = "?",
		complete = "file",
		desc = "Open a file in a floating window",
	})

	pcall(vim.api.nvim_del_user_command, "FloatingFileClose")
	vim.api.nvim_create_user_command("FloatingFileClose", M.close, {
		desc = "Close the floating file window",
	})
end

return M
