return function(common)
local PR_HOME = os.getenv("HOME") or ""
local PR_CACHE = os.getenv("PR_NOTIFY_CACHE") or (PR_HOME .. "/.cache/pr-notify/inbox.json")
local PR_NOTIFY_BIN = os.getenv("PR_NOTIFY_BIN") or (PR_HOME .. "/dotfiles/bin/pr-notify")
local PR_STALE_SECS = tonumber(os.getenv("PR_NOTIFY_STALE") or 900)
local PR_SCOPE_LABELS = { authored = "mine", review = "review", participating = "commented" }
local pr_exec_path = (PR_HOME .. "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")

local function read_pr_cache()
	local file = io.open(PR_CACHE, "r")
	if not file then
		return nil
	end
	local text = file:read("*a")
	file:close()
	local ok, data = pcall(rex.json.decode, text)
	if not ok or type(data) ~= "table" or type(data.items) ~= "table" then
		return nil
	end
	return data
end

local function refresh_pr_cache()
	return pcall(function()
		rex.exec.start({ PR_NOTIFY_BIN, "fetch" }, { env = { PATH = pr_exec_path }, detach = true })
	end)
end

local function pr_age(iso)
	local y, m, d, h, mi, s = tostring(iso):match("(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
	if not y then
		return "?"
	end
	local epoch = os.time({ year = y, month = m, day = d, hour = h, min = mi, sec = s })
	local age = os.time(os.date("!*t")) - epoch
	if age < 0 then
		age = 0
	end
	if age < 3600 then
		return math.floor(age / 60) .. "m"
	end
	if age < 86400 then
		return math.floor(age / 3600) .. "h"
	end
	if age < 604800 then
		return math.floor(age / 86400) .. "d"
	end
	return math.floor(age / 604800) .. "w"
end

local function pr_tuicr()
	local installed = PR_HOME .. "/.local/bin/tuicr"
	local file = io.open(installed, "r")
	if file then
		file:close()
		return installed
	end
	local root = os.getenv("PRDESK_ROOT") or ((os.getenv("PROJECTS_DIR") or (PR_HOME .. "/Projects")) .. "/tuicr-desk")
	return root .. "/target/release/tuicr"
end

local function pr_prompt(fn, options)
	local value, why, detail = fn(options)
	if value == nil and why ~= "cancelled" then
		error("PRs: " .. tostring(detail or why), 0)
	end
	return value
end

-- local function prdesk_command(subcommand)
-- 	local root = os.getenv("PRDESK_ROOT")
-- 		or ((os.getenv("PROJECTS_DIR") or os.getenv("HOME") .. "/Projects") .. "/tuicr")
-- 	return { root .. "/target/release/tuicr", "--no-update-check", "--theme", "catppuccin-frappe", subcommand }
-- end
--
-- local function pr_git(argv, cwd)
-- 	local result, err = rex.exec(argv, { cwd = cwd, timeout = 10 })
-- 	if not result or not result.ok then
-- 		error("PRs: " .. tostring(err or (result and result.stderr) or "Git did not run"), 0)
-- 	end
-- 	return result.stdout
-- end
--
-- local function pr_remote_scope(ctx)
-- 	local cwd = pane_cwd(ctx)
-- 	if not cwd then
-- 		error("PRs: the current pane has no reported directory", 0)
-- 	end
-- 	local items = {}
-- 	for name in pr_git({ "git", "remote" }, cwd):gmatch("[^\r\n]+") do
-- 		table.insert(items, { id = name, title = name, icon = "branch" })
-- 	end
-- 	if #items == 0 then
-- 		error("PRs: no Git remotes in the current repository", 0)
-- 	end
-- 	local remote = pr_prompt(rex.ui.pick, { title = "Open PRs from which remote?", items = items })
-- 	if not remote then
-- 		return
-- 	end
-- 	local url = pr_git({ "git", "remote", "get-url", "--", remote }, cwd):match("^%s*(.-)%s*$")
-- 	local scheme, authority, path = url:match("^([%w+.-]+)://([^/]+)/(.+)$")
-- 	if scheme and scheme ~= "https" and scheme ~= "http" and scheme ~= "ssh" and scheme ~= "git" then
-- 		error("PRs: select an HTTPS or SSH GitHub/GHE remote", 0)
-- 	end
-- 	if not scheme then
-- 		authority, path = url:match("^([^/]+):(.+)$")
-- 	end
-- 	local host = authority and authority:gsub("^.*@", "")
-- 	if scheme == "ssh" or scheme == "git" then
-- 		host = host and host:gsub(":%d+$", "")
-- 	end
-- 	local repo = path and path:gsub("/$", ""):gsub("%.git$", "")
-- 	if not host or host:find("[^%w.:%-]") or not repo or not repo:match("^[%w_.%-]+/[%w_.%-]+$") then
-- 		error("PRs: remote must identify a GitHub/GHE host and owner/repository", 0)
-- 	end
-- 	return host, repo
-- end

-- rex.action({
-- 	name = "launch_review_prs",
-- 	title = "Prdesk: Choose PR scope…",
-- 	run = function(ctx)
-- 		local scope = pr_prompt(rex.ui.pick, {
-- 			title = "Prdesk",
-- 			items = {
-- 				{
-- 					id = "inbox",
-- 					title = "My inbox",
-- 					subtitle = "Across repositories: authored, review-requested, commented",
-- 					icon = "person",
-- 				},
-- 				{
-- 					id = "remote",
-- 					title = "Current repository → choose remote…",
-- 					subtitle = "All open PRs in origin, upstream or another named remote",
-- 					icon = "branch",
-- 				},
-- 			},
-- 		})
-- 		if not scope then
-- 			return
-- 		end
-- 		local command = prdesk_command("inbox")
-- 		if scope == "remote" then
-- 			local host, repo = pr_remote_scope(ctx)
-- 			if not host then
-- 				return
-- 			end
-- 			table.insert(command, "--host")
-- 			table.insert(command, host)
-- 			table.insert(command, "--query")
-- 			table.insert(command, "repo:" .. repo .. " is:open")
-- 		elseif scope ~= "inbox" then
-- 			error("PRs: unknown scope", 0)
-- 		end
-- 		return common.launch(ctx, { command = command, popup = true, width = 0.95, height = 0.9 })
-- 	end,
-- })

rex.action({
	name = "launch_popup_prs",
	title = "PRs: inbox and review…",
	run = function(ctx)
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
						subtitle = table.concat(tags, "/")
							.. " · "
							.. pr_age(pr.updated_at)
							.. " · "
							.. state
							.. " · "
							.. (pr.author ~= "" and pr.author or "ghost"),
						icon = "branch",
					})
				end
			end
			if not cache or stale then
				refresh_pr_cache()
			end
			table.insert(items, { id = "refresh", title = "Refresh now", subtitle = "pr-notify fetch", icon = "clock" })
			table.insert(items, {
				id = "inbox",
				title = "Open full inbox in prdesk",
				subtitle = "scopes, filters and background refresh",
				icon = "document",
			})
			local selected = pr_prompt(rex.ui.pick, {
				title = "My PRs · mine / review / commented",
				placeholder = not cache and "No cache yet; fetching…"
					or (stale and "Refreshing in the background" or "Enter reviews · / filters in prdesk"),
				items = items,
			})
			if selected == nil then
				return
			end
			if selected == "refresh" then
				local result, err = rex.exec(
					{ PR_NOTIFY_BIN, "fetch" },
					{ env = { PATH = pr_exec_path }, timeout = 30 }
				)
				if not result or not result.ok then
					error(
						"PR refresh failed: " .. tostring(err or (result and result.stderr) or "pr-notify did not run"),
						0
					)
				end
			elseif selected == "inbox" then
				return common.launch(ctx, { shell_command = "exec prdesk", temporary = true, width = 0.9, height = 0.85 })
			else
				return common.launch(ctx, {
					command = { pr_tuicr(), "--no-update-check", "--theme", "catppuccin-frappe", "pr", selected },
					popup = true,
					width = 0.95,
					height = 0.9,
				})
			end
		end
	end,
})
rex.bind("ctrl+space>shift+m", "launch_popup_prs")

end
