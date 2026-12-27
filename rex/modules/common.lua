local terminal = "com.superlogical.terminal"

local function checked(result, err)
	if not result then
		error(err, 0)
	end
	return result
end

local function pane_cwd(ctx)
	local reported = rex.block.call(terminal, "pwd", { block_id = ctx.block_id })
	local cwd = reported and reported.pwd
	if not cwd or cwd == "" then
		local process = rex.block.call(terminal, "process", { block_id = ctx.block_id })
		cwd = process and ((process.foreground and process.foreground.cwd) or (process.child and process.child.cwd))
	end
	if cwd and cwd:match("^file://") then
		cwd = cwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(hex)
			return string.char(tonumber(hex, 16))
		end)
	end
	return cwd
end

local function launch(ctx, item)
	local cwd = pane_cwd(ctx)
	local home = os.getenv("HOME")
	local options = {
		shell = "none",
		login = false,
		command = item.command or {
			"/bin/zsh",
			item.interactive_shell and "-lc" or "-c",
			item.shell_command,
		},
		cwd = cwd,
	}
	if not item.interactive_shell then
		options.path_prepend = {
			home .. "/.local/bin",
			home .. "/dotfiles/bin",
			"/opt/homebrew/bin",
			"/opt/homebrew/sbin",
			"/usr/local/bin",
		}
	end
	if item.org_environment then
		options.command = {
			"/bin/zsh",
			"-c",
			'export ORG_PATH="${ORG_PATH:-$HOME/Documents/org}"; ' .. item.shell_command,
		}
	end
	local layout = rex.layout.block({ flavor = terminal .. ".shell", options = options })
	if item.popup or item.temporary then
		local width, height = item.width or 0.75, item.height or 0.75
		return checked(rex.session.new_layer({
			session_id = ctx.session_id,
			bounds = { (1 - width) / 2, (1 - height) / 2, width, height },
			layout = layout,
			focus = true,
		}))
	end
	local window = checked(rex.session.new_window({
		session_id = ctx.session_id,
		window_label = item.title,
		layout = layout,
		focus = true,
	}))
	return window
end

return { terminal = terminal, checked = checked, pane_cwd = pane_cwd, launch = launch }
