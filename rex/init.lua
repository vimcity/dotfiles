rex.bind("ctrl+space>ctrl+,", "client.settings")
rex.bind("ctrl+space>,", "client.config.reload")
rex.bind("alt+e", "client.sidebar.toggle")
rex.bind("ctrl+space>q", "session.switch")
rex.bind("ctrl+space>h", "session.collapse")
rex.bind("ctrl+space>ctrl+h", "session.collapse_others")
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
rex.bind("alt+z", "pane.zoom")
rex.bind("ctrl+space>shift+h", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+space>shift+l", "client.tab.move", { direction = "forward" })
rex.bind("ctrl+space>n", "session.new")
rex.bind("ctrl+space>.", "session.rename")
rex.bind("alt+k", "client.tab.previous")
rex.bind("alt+j", "client.tab.next")
rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })

-- Shift-Cmd-D is Rex's built-in down split. Take the key away rather than
-- swallowing it with a no-op action; the binding then lives in the dotfiles
-- instead of in each machine's app settings.
rex.unbind("shift+cmd+d")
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

-- No leading escape: buffers commonly bind <Esc> to close (e.g. blame.nvim's
-- commit view), which would quit the pane before the scroll ever lands.
rex.action({
	name = "smart_scroll",
	title = "Smart Scroll: Terminal/Nvim",
	run = function(ctx, args)
		rex.client.queue("pane.send_key", { key = args.key })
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

-- Locate the window and layer that hold a block. A block lives in a tiled layer
-- or in its own floating layer, which decides how cmd+w should close it.
local function find_layer(view, block_id)
	for _, window in ipairs(view and view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == block_id then
					return window, layer
				end
			end
		end
	end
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

-- Split shortcuts bypass the macOS /usr/bin/login wrapper: it is slow on this
-- machine (~0.5s) because of the inherited high ulimit -n. Launching zsh -il
-- directly keeps login + interactive startup files without the wrapper.
rex.action({
	name = "split_shell",
	title = "Split shell (no macOS login wrapper)",
	run = function(ctx, args)
		local direction = args.direction
		if direction == "auto" then
			local size = rex.block.call(terminal, "size", { block_id = ctx.block_id })
			if not size or not size.columns or not size.rows then
				return rex.client.queue("pane.split.auto")
			end
			-- Prefer proportions suited to reading text, not square panes.
			local width = size.columns / 80
			local height = size.rows / 24
			direction = width >= height and "horizontal" or "vertical"
		end
		return checked(rex.session.new_split({
			session_id = ctx.session_id,
			anchor_id = ctx.block_id,
			direction = direction,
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
-- Native tab creation selects the new tab in the app.
rex.bind("ctrl+space>c", "client.tab.new")

rex.bind("cmd+d", "split_shell", { direction = "horizontal" })
rex.bind("cmd+enter", "split_shell", { direction = "auto" })
rex.bind("ctrl+space>v", "split_shell", { direction = "horizontal" })
rex.bind("cmd+s", "split_shell", { direction = "vertical" })
rex.bind("ctrl+space>s", "split_shell", { direction = "vertical" })
rex.bind("ctrl+space>-", "split_shell", { direction = "vertical" })

-- cmd+w: close the focused pane; close the whole tab only when it is the
-- last tiled pane. NOTE: if the Rex app's own shortcut settings record
-- "Close Tab" = ⌘W, clear it there — app-recorded shortcuts override config.
rex.action({
	name = "smart_close",
	title = "Close pane, popup, or tab if it's the last pane",
	run = function(ctx)
		local view = rex.session.view({ session_id = ctx.session_id })
		local window, layer = find_layer(view, ctx.block_id)
		if not layer then
			return
		end

		local blocks = layer.blocks or {}
		if layer.kind ~= "tiled" then
			-- Floating popup: close it without touching the tab behind it.
			if #blocks > 1 then
				rex.call("block.close", { session_id = ctx.session_id, block_id = ctx.block_id })
			else
				rex.session.close_layer({
					session_id = ctx.session_id,
					layer_id = layer.layer_id,
				})
			end
			return
		end

		-- Count only this window's tiled panes; other tabs are irrelevant.
		local panes = 0
		for _, tiled in ipairs(window.layers or {}) do
			if tiled.kind == "tiled" then
				panes = panes + #(tiled.blocks or {})
			end
		end

		if panes > 1 then
			rex.call("block.close", { session_id = ctx.session_id, block_id = ctx.block_id })
		else
			rex.session.close_window({
				session_id = ctx.session_id,
				window_id = window.window_id,
				undoable_for_secs = 10,
			})
		end
	end,
})
rex.bind("cmd+w", "smart_close")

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
rex.bind("ctrl+space>ctrl+f", "zoxide_picker_floating")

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
	return window
end

local PR_HOME = os.getenv("HOME") or ""
local PR_CACHE = os.getenv("PR_NOTIFY_CACHE") or (PR_HOME .. "/.cache/pr-notify/inbox.json")
local PR_NOTIFY_BIN = os.getenv("PR_NOTIFY_BIN") or (PR_HOME .. "/dotfiles/bin/pr-notify")
local PR_STALE_SECS = tonumber(os.getenv("PR_NOTIFY_STALE") or 900)
local PR_SCOPE_LABELS = { authored = "mine", review = "review", participating = "commented" }
local pr_exec_path = (PR_HOME .. "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")

local function read_pr_cache()
	local file = io.open(PR_CACHE, "r")
	if not file then return nil end
	local text = file:read("*a")
	file:close()
	local ok, data = pcall(rex.json.decode, text)
	if not ok or type(data) ~= "table" or type(data.items) ~= "table" then return nil end
	return data
end

local function refresh_pr_cache()
	return pcall(function()
		rex.exec.start({ PR_NOTIFY_BIN, "fetch" }, { env = { PATH = pr_exec_path }, detach = true })
	end)
end

local function pr_age(iso)
	local y, m, d, h, mi, s = tostring(iso):match("(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
	if not y then return "?" end
	local epoch = os.time({ year = y, month = m, day = d, hour = h, min = mi, sec = s })
	local age = os.time(os.date("!*t")) - epoch
	if age < 0 then age = 0 end
	if age < 3600 then return math.floor(age / 60) .. "m" end
	if age < 86400 then return math.floor(age / 3600) .. "h" end
	if age < 604800 then return math.floor(age / 86400) .. "d" end
	return math.floor(age / 604800) .. "w"
end

local function pr_tuicr()
	local installed = PR_HOME .. "/.local/bin/tuicr"
	local file = io.open(installed, "r")
	if file then file:close() return installed end
	local root = os.getenv("PRDESK_ROOT")
		or ((os.getenv("PROJECTS_DIR") or (PR_HOME .. "/Projects")) .. "/tuicr-desk")
	return root .. "/target/release/tuicr"
end

rex.action({
	name = "launch_popup_prs",
	title = "PRs: inbox and review…",
	run = function(ctx)
		local query
		local function prompt(fn, options)
			local value, why, detail = fn(options)
			if value == nil and why ~= "cancelled" then
				error("PR picker: " .. tostring(detail or why), 0)
			end
			return value
		end
		while true do
			local cache = read_pr_cache()
			local items = {}
			local stale = true
			if cache then
				local age = os.time() - (cache.epoch or 0)
				stale = age > PR_STALE_SECS
				for _, pr in ipairs(cache.items) do
					local tags = {}
					for _, scope in ipairs(pr.scopes or {}) do
						table.insert(tags, PR_SCOPE_LABELS[scope] or scope)
					end
					local state = pr.is_draft and "draft" or (pr.review_decision or "open")
					table.insert(items, {
						id = pr.url,
						title = pr.repo .. " #" .. pr.number .. "  " .. pr.title,
						subtitle = table.concat(tags, "/") .. " · " .. pr_age(pr.updated_at) .. " · " .. state
							.. " · " .. (pr.author ~= "" and pr.author or "ghost"),
						icon = "branch",
					})
				end
			end
			if not cache or stale then refresh_pr_cache() end
			table.insert(items, { id = "refresh", title = "Refresh now", subtitle = "pr-notify fetch", icon = "clock" })
			table.insert(items, { id = "inbox", title = "Open full inbox in prdesk", subtitle = "scopes, filters and background refresh", icon = "document" })
			table.insert(items, { id = "search", title = "Search GitHub…", subtitle = "narrow with repo:, author:, label: or words", icon = "globe" })
			local selected = prompt(rex.ui.pick, {
				title = query and ("PRs · " .. query) or "My PRs · mine / review / commented",
				placeholder = not cache and "No cache yet; fetching…" or (stale and "Refreshing in the background" or "Enter reviews · / filters in prdesk"),
				allow_other = true,
				items = items,
			})
			if selected == nil then return end
			if selected == "refresh" then
				local result, err = rex.exec({ PR_NOTIFY_BIN, "fetch" }, { env = { PATH = pr_exec_path }, timeout = 30 })
				if not result then error("PR refresh failed: " .. tostring(err), 0) end
			elseif selected == "inbox" then
				return launch(ctx, { shell_command = "exec prdesk", temporary = true, width = 0.9, height = 0.85 })
			elseif selected == "search" then
				selected = prompt(rex.ui.input, { title = "Search GitHub PRs", value = query or "" })
				if selected == nil then return end
				query = selected:match("^%s*(.-)%s*$")
			elseif type(selected) == "table" then
				query = selected.text:match("^%s*(.-)%s*$")
			else
				return launch(ctx, {
					command = { pr_tuicr(), "--no-update-check", "--theme", "catppuccin-frappe", "pr", selected },
					popup = true,
					width = 0.95,
					height = 0.9,
				})
			end
			if query == "" then query = nil end
		end
	end,
})
rex.bind("ctrl+space>shift+m", "launch_popup_prs")

-- Jira inbox: cache written by jira-notify (LaunchAgent) from the jira-tui
-- repo; selecting an item marks it read and opens jira-tui on that issue.
local JIRA_NOTIFY_BIN = os.getenv("JIRA_NOTIFY_BIN") or (PR_HOME .. "/.local/bin/jira-notify")
local JIRA_NOTIFY_DIR = os.getenv("JIRA_NOTIFY_DIR") or (PR_HOME .. "/.cache/jira-notify")
local JIRA_INBOX = JIRA_NOTIFY_DIR .. "/inbox.json"
local JIRA_TUI_BIN = os.getenv("JIRA_TUI_BIN") or (PR_HOME .. "/.local/bin/jira-tui")
local JIRA_STALE_SECS = tonumber(os.getenv("JIRA_NOTIFY_STALE") or 900)
local jira_exec_path = (PR_HOME .. "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")
local JIRA_KIND_ICONS = { comment = "document", status = "clock", new = "plus" }

local function read_jira_inbox()
	local file = io.open(JIRA_INBOX, "r")
	if not file then return nil end
	local text = file:read("*a")
	file:close()
	local ok, data = pcall(rex.json.decode, text)
	if not ok or type(data) ~= "table" or type(data.items) ~= "table" then return nil end
	return data
end

local function jira_latest_event(item)
	local latest
	for _, ev in ipairs(item.events or {}) do
		if not latest or (ev.at or "") > (latest.at or "") then latest = ev end
	end
	return latest
end

local function jira_unread_count(items)
	local n = 0
	for _, item in ipairs(items or {}) do
		for _, ev in ipairs(item.events or {}) do
			if not ev.read then n = n + 1 end
		end
	end
	return n
end

rex.action({
	name = "launch_popup_jira_inbox",
	title = "Jira: inbox and issue jump…",
	run = function(ctx)
		local function exec_jira(args, timeout)
			local result, err = rex.exec({ JIRA_NOTIFY_BIN, unpack(args) },
				{ env = { PATH = jira_exec_path }, timeout = timeout or 30 })
			if not result or not result.ok then
				error("jira-notify " .. table.concat(args, " ") .. " failed: "
					.. tostring((result and result.stderr) or err), 0)
			end
			return result.stdout or ""
		end
		local function open_issue(key)
			pcall(exec_jira, { "mark", key })
			return launch(ctx, {
				shell_command = 'exec "' .. JIRA_TUI_BIN .. '" --open ' .. key,
				popup = true, width = 0.9, height = 0.85,
			})
		end
		local function pick_search_results(text)
			local out = exec_jira({ "search", text, "--json" })
			local ok, data = pcall(rex.json.decode, out)
			local results = (ok and type(data) == "table" and data.results) or {}
			local pick_items = {}
			for _, r in ipairs(results) do
				table.insert(pick_items, {
					id = r.key,
					title = r.key .. "  " .. (r.summary or ""),
					subtitle = (r.status or "?") .. " · " .. pr_age(r.updated_at or "")
						.. (r.assignee and r.assignee ~= "" and (" · @" .. r.assignee) or ""),
					icon = "document",
				})
			end
			if #pick_items == 0 then
				rex.log("warn", "jira search found nothing for: " .. text)
				return nil
			end
			local chosen = rex.ui.pick({
				title = "Jira search · " .. text,
				placeholder = "Open issue",
				items = pick_items,
			})
			if type(chosen) == "table" then return chosen.id end
			return nil
		end
		while true do
			local cache = read_jira_inbox()
			local items = {}
			local stale, unread = true, 0
			local sorted = {}
			if cache then
				stale = (os.time() - (cache.epoch or 0)) > JIRA_STALE_SECS
				for _, item in ipairs(cache.items or {}) do
					local has_unread = false
					for _, ev in ipairs(item.events or {}) do
						if not ev.read then has_unread = true end
					end
					table.insert(sorted, { item = item, latest = jira_latest_event(item), unread = has_unread })
				end
				table.sort(sorted, function(a, b)
					if a.unread ~= b.unread then return a.unread end
					return (a.latest and a.latest.at or "") > (b.latest and b.latest.at or "")
				end)
				unread = jira_unread_count(cache.items)
				for _, entry in ipairs(sorted) do
					local ev, item = entry.latest, entry.item
					local detail = ""
					if ev then
						detail = ev.kind .. (ev.actor and (" from " .. ev.actor) or "")
						.. (ev.detail and ev.detail ~= "" and (" · " .. ev.detail) or "")
						.. " · " .. pr_age(ev.at or "")
					end
					table.insert(items, {
						id = item.key,
						title = (entry.unread and "● " or "   ") .. item.key .. "  " .. (item.summary or ""),
						subtitle = detail .. " · " .. (item.status or "?") .. " · " .. (item.issue_type or ""),
						icon = (ev and JIRA_KIND_ICONS[ev.kind]) or "document",
					})
				end
			end
			table.insert(items, { id = "mark-all", title = "Mark all read", subtitle = "jira-notify mark-all", icon = "document" })
			table.insert(items, { id = "search", title = "Search issues…", subtitle = "local index with Jira fallback", icon = "globe" })
			table.insert(items, { id = "refresh", title = "Refresh now", subtitle = "jira-notify fetch", icon = "clock" })
			table.insert(items, { id = "tui", title = "Open Jira TUI", subtitle = "full inbox and query views", icon = "branch" })
			local selected = rex.ui.pick({
				title = unread > 0 and ("Jira · " .. unread .. " unread") or "Jira inbox",
				placeholder = not cache and "No cache yet; fetching…"
					or (stale and "Refreshing in the background" or "Enter opens · type a key or search words"),
				allow_other = true,
				items = items,
			})
			if selected == nil then return end
			if selected == "mark-all" then
				exec_jira({ "mark-all" })
			elseif selected == "refresh" then
				exec_jira({ "fetch" }, 120)
			elseif selected == "tui" then
				return launch(ctx, { shell_command = 'exec "' .. JIRA_TUI_BIN .. '"', temporary = true, width = 0.85, height = 0.8 })
			elseif selected == "search" then
				local text = rex.ui.input({ title = "Search Jira", placeholder = "key or title words" })
				if text then
					text = text:match("^%s*(.-)%s*$")
					if text ~= "" then
						local key = pick_search_results(text)
						if key then return open_issue(key) end
					end
				end
			elseif type(selected) == "table" then
				if selected.id and selected.id:match("^%u%u+%-%d+$") then
					return open_issue(selected.id)
				end
				return open_issue(selected.id or selected.text)
			else
				local text = selected:match("^%s*(.-)%s*$")
				if text == "" then return end
				if text:match("^%u%u+%-%d+$") then
					return open_issue(text)
				end
				local key = pick_search_results(text)
				if key then return open_issue(key) end
			end
		end
	end,
})
rex.bind("ctrl+space>shift+j", "launch_popup_jira_inbox")

local launchers = {
	{
		name = "launch_popup_shell",
		interactive_shell = true,
		key = "ctrl+space>ctrl+p",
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
		shell_command = "exec nvim",
		popup = true,
		width = 1,
		height = 1,
	},
	{
		name = "launch_slk",
		key = "ctrl+space>shift+s",
		title = "start slk",
		shell_command = "exec ~/.local/bin/slk",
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
		name = "launch_lazygit",
		key = "cmd+g",
		title = "open lazyzgit",
		shell_command = "exec lazygit",
		temporary = true,
		width = 1.0,
		height = 1.0,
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
		name = "launch_docs",
		key = "ctrl+space>ctrl+c",
		title = "open docs",
		shell_command = "exec fluence pick",
		temporary = true,
		width = 0.75,
		height = 0.75,
	},
	{
		name = "launch_music",
		key = "ctrl+space>ctrl+m",
		title = "checkout whats playing",
		shell_command = "$HOME/.cargo/bin/navidrome-tui attach",
		popup = true,
		width = 0.65,
		height = 0.6,
	},

	{
		name = "launch_dict",
		key = "ctrl+space>d",
		title = "checkout dict glossary",
		shell_command = "/opt/homebrew/bin/nvim ~/Documents/org/hex-personal-vocabulary.txt",
		popup = true,
		width = 0.65,
		height = 0.6,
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
		key = "cmd+j",
		title = "open Jira TUI",
		shell_command = 'cd "${JIRA_TUI_ROOT:-$HOME/Projects/jira-tui/bin}" && exec "${JIRA_TUI_BIN:-$HOME/.local/bin/jira-tui}"',
		temporary = true,
		width = 0.8,
		height = 0.8,
	},
	{
		name = "launch_btop",
		key = "ctrl+space>ctrl+b",
		title = "open btop",
		shell_command = 'exec "${BTOP_BIN:-/opt/homebrew/bin/btop}"',
		temporary = true,
		width = 1.0,
		height = 1.0,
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

-- rex-fingers: letter hints over paths, URLs, and hashes
local fingers_dir = os.getenv("HOME") .. "/.config/rex/plugins/rex-fingers"
local fingers = dofile(fingers_dir .. "/lua/rex-fingers/init.lua")
fingers.setup{
	binary = fingers_dir .. "/bin/rex-fingers",
}
