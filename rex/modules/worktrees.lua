return function(common)
local terminal, checked, pane_cwd = common.terminal, common.checked, common.pane_cwd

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

end
