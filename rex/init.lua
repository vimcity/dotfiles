rex.bind("ctrl+space>ctrl+,", "client.settings")
rex.bind("ctrl+space>,", "client.config.reload")
rex.bind("alt+e", "client.sidebar.toggle")
rex.bind("ctrl+space>q", "session.switch")
rex.bind("ctrl+space>h", "session.collapse")
rex.bind("ctrl+space>ctrl+h", "session.collapse_others")
rex.bind("ctrl+space>c", "client.tab.new")
rex.bind("alt+h", "session.previous")
rex.bind("alt+l", "session.next")
rex.bind("ctrl+space>1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+space>2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+space>3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+space>4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+space>5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+space>6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+space>7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+space>8", "client.tab.goto", { index = 8 })
rex.bind("ctrl+space>9", "client.tab.goto", { index = 9 })
rex.bind("alt+1", "client.tab.goto", { index = 1 })
rex.bind("alt+2", "client.tab.goto", { index = 2 })
rex.bind("alt+3", "client.tab.goto", { index = 3 })
rex.bind("alt+4", "client.tab.goto", { index = 4 })
rex.bind("alt+5", "client.tab.goto", { index = 5 })
rex.bind("alt+6", "client.tab.goto", { index = 6 })
rex.bind("alt+7", "client.tab.goto", { index = 7 })
rex.bind("alt+8", "client.tab.goto", { index = 8 })
rex.bind("alt+9", "client.tab.goto", { index = 9 })
rex.bind("cmd+r", "client.tab.rename")
rex.bind("ctrl+space>r", "pane.rename")
rex.bind("ctrl+space>w", "client.tab.close")
rex.bind("ctrl+space>v", "split_shell_right")
rex.bind("ctrl+space>s", "split_shell_down")
rex.bind("cmd+s", "split_shell_down")
rex.bind("ctrl+space>-", "split_shell_down")
rex.bind("ctrl+space>x", "pane.close")
rex.bind("alt+z", "pane.zoom")
rex.bind("ctrl+space>shift+h", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+space>shift+l", "client.tab.move", { direction = "forward" })
rex.bind("ctrl+space>n", "session.new")
rex.bind("ctrl+space>.", "session.rename")
rex.bind("alt+k", "client.tab.previous")
rex.bind("alt+j", "client.tab.next")
rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })

rex.action({
	name = "ignore_split_shortcut",
	title = "Disable Shift Command D Split",
	run = function() end,
})
rex.bind("shift+cmd+d", "ignore_split_shortcut")
rex.bind("ctrl+space>f", "pane.float")
local function is_vim(ctx)
	local process = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
	local foreground = process and process.foreground
	if not foreground then
		return false
	end

	local argv0 = (foreground.argv0 or ""):match("[^/]*$") or ""
	for _, name in ipairs({ foreground.name or "", argv0 }) do
		if name:match("^n?vim") then
			return true
		end
	end
	return false
end

rex.action({
	name = "smart_splits_focus",
	title = "Smart Splits: Focus Pane",
	run = function(ctx, args)
		if is_vim(ctx) then
			rex.client.queue("pane.send_key", { key = args.key })
		else
			rex.client.queue("pane.focus", { direction = args.direction })
		end
	end,
})

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("ctrl+" .. key, "smart_splits_focus", { key = "ctrl+" .. key, direction = direction })
	-- rex.bind("ctrl+space>" .. key, "pane.focus", { direction = direction })
end

rex.bind("ctrl+d", "smart_scroll", { key = "ctrl+d" })
rex.bind("ctrl+u", "smart_scroll", { key = "ctrl+u" })

rex.action({
	name = "smart_scroll",
	title = "Smart Scroll: Terminal/Nvim",
	run = function(ctx, args)
		if is_vim(ctx) then
			rex.client.queue("pane.send_key", { key = "escape" })
			rex.client.queue("pane.send_key", { key = args.key })
		else
			rex.client.queue("pane.send_key", { key = args.key })
		end
	end,
})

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

-- Bypass slow macOS login descriptor cleanup; zsh still loads login profiles.
for _, item in ipairs({
	{ name = "split_shell_right", title = "Split shell right", direction = "horizontal" },
	{ name = "split_shell_down", title = "Split shell down", direction = "vertical" },
}) do
	local split = item
	rex.action({
		name = split.name,
		title = split.title,
		run = function(ctx)
			return checked(rex.session.new_split({
				session_id = ctx.session_id,
				anchor_id = ctx.block_id,
				direction = split.direction,
				side = "after",
				focus = true,
				layout = rex.layout.block({
					flavor = terminal .. ".shell",
					options = {
						shell = "none",
						login = false,
						command = { "/bin/zsh", "-il" },
						cwd = pane_cwd(ctx),
					},
				}),
			}))
		end,
	})
end
rex.action({
	name = "split_nvim",
	title = "Split pane and open nvim",
	run = function(ctx)
		return checked(rex.session.new_split({
			session_id = ctx.session_id,
			anchor_id = ctx.block_id,
			direction = "horizontal",
			side = "after",
			focus = true,
			layout = rex.layout.block({
				flavor = terminal .. ".shell",
				options = {
					shell = "none",
					login = false,
					command = { "/bin/zsh", "-lc", "exec nvim" },
					cwd = pane_cwd(ctx),
				},
			}),
		}))
	end,
})
rex.bind("ctrl+space>shift+n", "split_nvim")
rex.bind("cmd+d", "split_shell_right")

-- Shared zoxide picker logic: returns selected directory or nil.
local function pick_zoxide(ctx)
	local result = rex.exec({ "/opt/homebrew/bin/zoxide", "query", "-l" })
	if not result or not result.ok then
		rex.log("warn", "zoxide_picker: zoxide query failed")
		return nil
	end

	local lines = {}
	for line in (result.stdout or ""):gmatch("[^\r\n]+") do
		line = line:gsub("^%s+", ""):gsub("%s+$", "")
		if #line > 0 then
			table.insert(lines, line)
		end
	end

	if #lines == 0 then
		return nil
	end

	local selected = rex.ui.pick({
		title = "zoxide",
		placeholder = "Filter",
		items = lines,
	})

	return selected -- nil if cancelled
end

-- Zoxide: open in a floating pane.
rex.action({
	name = "zoxide_picker_floating",
	title = "Zoxide: Pick Directory → Floating Pane",
	run = function(ctx)
		local selected = pick_zoxide(ctx)
		if not selected then
			return nil
		end

		local layout = rex.layout.block({
			flavor = terminal .. ".shell",
			options = {
				shell = "none",
				login = false,
				command = { "/bin/zsh", "-il" },
				cwd = selected,
			},
		})

		return checked(rex.session.new_layer({
			session_id = ctx.session_id,
			bounds = { 0.125, 0.1, 0.75, 0.8 },
			layout = layout,
			focus = true,
		}))
	end,
})
rex.bind("ctrl+f", "zoxide_picker_floating")

local function git_worktrees(cwd)
	local result, err = rex.exec({ "git", "-C", cwd, "worktree", "list", "--porcelain" })
	if not result or not result.ok then
		return nil, err
	end

	local worktrees = {}
	local current
	local function add_worktree()
		if current then
			table.insert(worktrees, current)
		end
	end

	for line in (result.stdout or ""):gmatch("[^\r\n]+") do
		local path = line:match("^worktree (.+)$")
		if path then
			add_worktree()
			current = { path = path }
		else
			current.branch = line:match("^branch (.+)$") or current.branch
			current.head = line:match("^HEAD (.+)$") or current.head
		end
	end
	add_worktree()
	return worktrees
end

local function open_worktree_tab(ctx, path, name)
	return checked(rex.session.new_window({
		session_id = ctx.session_id,
		window_label = "Worktree: " .. name,
		layout = rex.layout.block({
			flavor = terminal .. ".shell",
			options = {
				shell = "none",
				login = false,
				command = { "/bin/zsh", "-il" },
				cwd = path,
			},
		}),
		focus = true,
	}))
end

rex.action({
	name = "open_git_worktree",
	title = "Git: Worktrees…",
	run = function(ctx)
		local cwd = pane_cwd(ctx)
		if not cwd then
			return nil
		end

		local worktrees, err = git_worktrees(cwd)
		if not worktrees then
			rex.log("warn", "git worktree list failed: " .. tostring(err))
			return nil
		end

		local items = {
			{
				id = "create-current",
				title = "Create from current checkout…",
				subtitle = "Base on this branch or commit",
				icon = "plus",
			},
			{
				id = "create-default",
				title = "Create from default branch…",
				subtitle = "Base on the repo default branch",
				icon = "plus",
			},
		}
		local by_id = {}
		for index, worktree in ipairs(worktrees) do
			local id = "worktree-" .. index
			local name = worktree.branch and worktree.branch:gsub("^refs/heads/", "")
				or "detached " .. (worktree.head or "unknown"):sub(1, 10)
			table.insert(items, { id = id, title = name, subtitle = worktree.path, icon = "branch" })
			by_id[id] = worktree
		end

		local selected = rex.ui.pick({
			title = "Git Worktrees",
			placeholder = "Open a worktree or create one",
			items = items,
		})
		if not selected then
			return nil
		end

		if selected == "create-current" or selected == "create-default" then
			local branch, why = rex.ui.input({
				title = "New worktree branch",
				placeholder = "feature/…",
				confirm = "Create and open",
			})
			if not branch or branch == "" then
				return nil
			end

			local base = selected == "create-current" and "@" or "^"
			local created, create_err = rex.exec({
				"/opt/homebrew/bin/wt",
				"-C",
				cwd,
				"switch",
				"--create",
				branch,
				"--base",
				base,
				"--no-cd",
				"--format",
				"json",
			})
			if not created or not created.ok then
				rex.log("warn", "Worktrunk could not create worktree: " .. tostring(create_err or why))
				return nil
			end

			local updated, list_err = git_worktrees(cwd)
			if not updated then
				rex.log("warn", "Could not find the new worktree: " .. tostring(list_err))
				return nil
			end
			for _, worktree in ipairs(updated) do
				if worktree.branch == "refs/heads/" .. branch then
					return open_worktree_tab(ctx, worktree.path, branch)
				end
			end
			rex.log("warn", "Worktrunk created the branch but its worktree was not listed: " .. branch)
			return nil
		end

		local selected_worktree = by_id[selected]
		if selected_worktree then
			local name = selected_worktree.branch and selected_worktree.branch:gsub("^refs/heads/", "")
				or "detached " .. (selected_worktree.head or "unknown"):sub(1, 10)
			return open_worktree_tab(ctx, selected_worktree.path, name)
		end
	end,
})
rex.bind("ctrl+space>g", "open_git_worktree")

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
	rex.client.queue("session.select", {
		session_id = ctx.session_id,
		window_id = window.window_id,
	})
	rex.client.queue("client.tab.goto", { index = -1 })
	return window
end

local launchers = {
	{
		name = "launch_popup_shell",
		interactive_shell = true,
		key = "ctrl+p",
		title = "open floating popup",
		shell_command = 'exec "${SHELL:-/bin/zsh}" -l',
		popup = true,
		width = 0.75,
		height = 0.75,
	},
	{
		name = "launch_projects_editor",
		key = "ctrl+space>ctrl+n",
		title = "open Neovim in a Projects tab",
		shell_command = 'cd "${PROJECTS_DIR:-$HOME/Projects}" && exec nvim',
		popup = true,
		width = 1,
		height = 1,
	},
	{
		name = "launch_splunk",
		key = "ctrl+space>shift+s",
		title = "start lazy splunk tui",
		shell_command = "exec ~/.local/bin/lzk",
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_review_prs",
		key = "ctrl+space>shift+g",
		title = "review PRs",
		shell_command = "exec $HOME/.local/bin/gh-pr-dash",
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_popup_prs",
		key = "ctrl+space>shift+m",
		title = "review PRs in a floating popup",
		shell_command = 'cd "${PROJECTS_DIR:-$HOME/Projects}" && exec "$HOME/dotfiles/bin/ghprs" mine',
		popup = true,
		width = 0.72,
		height = 0.65,
	},
	{
		name = "launch_lazygit",
		key = "ctrl+space>ctrl+g",
		title = "open lazyzgit",
		shell_command = "exec lazygit",
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_org_task",
		key = "cmd+shift+o",
		title = "org todo",
		shell_command = "exec $HOME/dotfiles/bin/quick-org-task.sh",
		popup = true,
		width = 0.55,
		height = 0.5,
	},
	{
		name = "launch_confluence",
		key = "ctrl+space>shift+c",
		title = "open confluence docs",
		shell_command = "exec fluence pick",
		temporary = true,
		width = 0.75,
		height = 0.75,
	},
	{
		name = "launch_directory_picker",
		interactive_shell = true,
		key = "ctrl+space>ctrl+f",
		title = "pick a directory with g",
		shell_command = 'cd "${PROJECTS_DIR:-$HOME/Projects}" && "${SHELL:-/bin/zsh}" -lic \'g; exec "${SHELL:-/bin/zsh}" -l\'',
		temporary = true,
		width = 0.75,
		height = 0.75,
	},
	{
		name = "launch_stash",
		key = "ctrl+space>ctrl+s",
		title = "checkout stash",
		shell_command = "/opt/homebrew/bin/nvim ~/Documents/org/stash.md",
		popup = true,
		width = 0.65,
		height = 0.6,
	},
	{
		name = "launch_agenda",
		key = "cmd+o",
		title = "org agenda",
		shell_command = "exec $HOME/dotfiles/bin/agenda-today.sh",
		org_environment = true,
		popup = true,
		width = 0.75,
		height = 0.75,
	},
	{
		name = "launch_org_plans",
		key = "ctrl+space>ctrl+o",
		title = "org plans",
		shell_command = "exec $HOME/dotfiles/bin/org-plans.sh",
		popup = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_posting",
		key = "ctrl+space>p",
		title = "open Posting",
		shell_command = 'exec posting --env "$HOME/.local/share/posting/default/posting.env"',
		temporary = true,
		width = 0.8,
		height = 0.8,
	},
	{
		name = "launch_jira",
		key = "ctrl+space>ctrl+j",
		title = "open Jira TUI",
		shell_command = 'cd "${JIRA_TUI_ROOT:-$HOME/Projects/jira-tui/bin}" && exec "${JIRA_TUI_BIN:-$HOME/.local/bin/jira-tui}"',
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_btop",
		key = "ctrl+space>ctrl+b",
		title = "open btop",
		shell_command = 'exec "${BTOP_BIN:-/opt/homebrew/bin/btop}"',
		temporary = true,
		width = 0.8,
		height = 0.8,
	},
	{
		name = "launch_yazi",
		key = "ctrl+space>ctrl+y",
		title = "open yazi",
		shell_command = 'exec "${YAZI_BIN:-yazi}"',
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_lazydocker",
		key = "ctrl+space>ctrl+d",
		title = "open lazydocker",
		shell_command = "exec /opt/homebrew/bin/lazydocker",
		temporary = true,
		width = 0.85,
		height = 0.8,
	},
	{
		name = "launch_lmstat",
		key = "ctrl+space>ctrl+l",
		title = "open lmstat",
		shell_command = "exec $HOME/.local/bin/lmstat",
		temporary = true,
		width = 0.75,
		height = 0.75,
	},
}

for _, item in ipairs(launchers) do
	local launcher = item
	rex.action({
		name = launcher.name,
		title = launcher.title,
		run = function(ctx)
			return launch(ctx, launcher)
		end,
	})
	rex.bind(launcher.key, launcher.name)
end

-- ============================================================================
-- Rex-resume actions: restore agent sessions after restart/reboot.
-- ============================================================================

local rex_resume_bin = os.getenv("HOME") .. "/dotfiles/bin/rex-resume"

-- Check if a process name looks like an interactive shell.
local function is_shell(name)
	if not name then
		return false
	end
	return name:match("^zsh$")
		or name:match("^bash$")
		or name:match("^fish$")
		or name:match("^sh$")
		or name:match("^-zsh$")
		or name:match("^-bash$")
end

-- Check if a block's foreground process is a shell (not an agent).
local function is_shell_block(session_id, block_id)
	local process = rex.block.call("com.superlogical.terminal", "process", {
		session_id = session_id,
		block_id = block_id,
	})
	if not process then
		return false
	end
	local fg = process.foreground
	if not fg then
		return false
	end
	return is_shell(fg.name)
end

-- Restore all panes from rex-resume records.
-- Skips panes whose foreground isn't a shell (already running an agent).
rex.action({
	name = "rex_resume_restore",
	title = "Rex Resume: Restore All Agent Sessions",
	run = function(ctx)
		local result, err = rex.exec({ rex_resume_bin, "list" })
		if not result or not result.ok then
			rex.log("warn", "rex-resume list failed: " .. tostring(err))
			return nil
		end

		local stdout = result.stdout or ""
		if stdout == "" then
			return { message = "No records found" }
		end

		-- Get current session view to find blocks.
		local view, view_err = rex.session.view({ session_id = ctx.session_id })
		if not view then
			rex.log("warn", "rex.session.view failed: " .. tostring(view_err))
			return nil
		end

		local restored = 0
		-- Iterate over all blocks in the session.
		for _, window in ipairs(view.windows or {}) do
			for _, block in ipairs(window.blocks or {}) do
				local bid = block.block_id
				if not bid then
					goto continue
				end

				-- Skip if foreground is not a shell (agent already running).
				if not is_shell_block(ctx.session_id, bid) then
					goto continue
				end

				-- Try to resume this pane.
				local res, err2 = rex.exec({ rex_resume_bin, "resume", bid })
				if not res or not res.ok then
					goto continue
				end

				local cmd_line = res.stdout or ""
				if cmd_line == "" then
					goto continue
				end

				-- Type the resume command into the pane using write.
				local ok, werr = rex.call("block.method", {
					session_id = ctx.session_id,
					block_id = bid,
					method = "write",
					args = { data = cmd_line .. "\n" },
				})
				if not ok then
					rex.log("warn", "write failed for block " .. bid .. ": " .. tostring(werr))
				else
					restored = restored + 1
				end

				::continue::
			end
		end

		return { message = "Restored " .. restored .. " pane(s)" }
	end,
})
rex.bind("ctrl+space>shift+r", "rex_resume_restore")

-- Resume agent session in the current pane.
rex.action({
	name = "rex_resume_this_pane",
	title = "Rex Resume: Resume in This Pane",
	run = function(ctx)
		local result, err = rex.exec({ rex_resume_bin, "resume", ctx.block_id })
		if not result or not result.ok then
			rex.log("warn", "rex-resume resume failed: " .. tostring(err))
			return nil
		end

		local cmd_line = result.stdout or ""
		if cmd_line == "" then
			return { message = "No record found for this pane" }
		end

		-- Type the resume command into the current pane.
		local ok, werr = rex.call("block.method", {
			session_id = ctx.session_id,
			block_id = ctx.block_id,
			method = "write",
			args = { data = cmd_line .. "\n" },
		})
		if not ok then
			rex.log("warn", "write failed: " .. tostring(werr))
		end

		return { message = "Typed resume command for this pane" }
	end,
})
rex.bind("ctrl+space>shift+s", "rex_resume_this_pane")

-- List all rex-resume records.
rex.action({
	name = "rex_resume_list",
	title = "Rex Resume: List Records",
	run = function(ctx)
		local result, err = rex.exec({ rex_resume_bin, "list" })
		if not result or not result.ok then
			return { message = "No records found" }
		end

		local stdout = result.stdout or ""
		if stdout == "" then
			return { message = "No records found" }
		end

		return { message = stdout }
	end,
})
rex.bind("ctrl+space>shift+l", "rex_resume_list")
