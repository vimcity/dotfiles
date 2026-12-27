return function(common)
-- Jira inbox: cache written by jira-notify (LaunchAgent) from the jira-tui
-- repo; selecting an item marks it read and opens jira-tui on that issue.
local PR_HOME = os.getenv("HOME") or ""
local function pr_age(iso)
	local y, m, d, h, mi, sec = tostring(iso):match("(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
	if not y then return "?" end
	local epoch = os.time({ year = y, month = m, day = d, hour = h, min = mi, sec = sec })
	local age = math.max(0, os.time(os.date("!*t")) - epoch)
	if age < 3600 then return math.floor(age / 60) .. "m" end
	if age < 86400 then return math.floor(age / 3600) .. "h" end
	if age < 604800 then return math.floor(age / 86400) .. "d" end
	return math.floor(age / 604800) .. "w"
end

local JIRA_NOTIFY_BIN = os.getenv("JIRA_NOTIFY_BIN") or (PR_HOME .. "/.local/bin/jira-notify")
local JIRA_NOTIFY_DIR = os.getenv("JIRA_NOTIFY_DIR") or (PR_HOME .. "/.cache/jira-notify")
local JIRA_INBOX = JIRA_NOTIFY_DIR .. "/inbox.json"
local JIRA_TUI_BIN = os.getenv("JIRA_TUI_BIN") or (PR_HOME .. "/.local/bin/jira-tui")
local JIRA_STALE_SECS = tonumber(os.getenv("JIRA_NOTIFY_STALE") or 900)
local jira_exec_path = (PR_HOME .. "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")
local JIRA_KIND_ICONS = { comment = "document", status = "clock", new = "plus" }

local function read_jira_inbox()
	local file = io.open(JIRA_INBOX, "r")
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

local function jira_latest_event(item)
	local latest
	for _, ev in ipairs(item.events or {}) do
		if not latest or (ev.at or "") > (latest.at or "") then
			latest = ev
		end
	end
	return latest
end

local function jira_unread_count(items)
	local n = 0
	for _, item in ipairs(items or {}) do
		for _, ev in ipairs(item.events or {}) do
			if not ev.read then
				n = n + 1
			end
		end
	end
	return n
end

rex.action({
	name = "launch_popup_jira_inbox",
	title = "Jira: inbox and issue jump…",
	run = function(ctx)
		local function exec_jira(args, timeout)
			local result, err = rex.exec(
				{ JIRA_NOTIFY_BIN, unpack(args) },
				{ env = { PATH = jira_exec_path }, timeout = timeout or 30 }
			)
			if not result or not result.ok then
				error(
					"jira-notify "
						.. table.concat(args, " ")
						.. " failed: "
						.. tostring((result and result.stderr) or err),
					0
				)
			end
			return result.stdout or ""
		end
		local function open_issue(key)
			pcall(exec_jira, { "mark", key })
			return common.launch(ctx, {
				shell_command = 'exec "' .. JIRA_TUI_BIN .. '" --open ' .. key,
				popup = true,
				width = 0.9,
				height = 0.85,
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
					subtitle = (r.status or "?")
						.. " · "
						.. pr_age(r.updated_at or "")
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
			if type(chosen) == "table" then
				return chosen.id
			end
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
						if not ev.read then
							has_unread = true
						end
					end
					table.insert(sorted, { item = item, latest = jira_latest_event(item), unread = has_unread })
				end
				table.sort(sorted, function(a, b)
					if a.unread ~= b.unread then
						return a.unread
					end
					return (a.latest and a.latest.at or "") > (b.latest and b.latest.at or "")
				end)
				unread = jira_unread_count(cache.items)
				for _, entry in ipairs(sorted) do
					local ev, item = entry.latest, entry.item
					local detail = ""
					if ev then
						detail = ev.kind
							.. (ev.actor and (" from " .. ev.actor) or "")
							.. (ev.detail and ev.detail ~= "" and (" · " .. ev.detail) or "")
							.. " · "
							.. pr_age(ev.at or "")
					end
					table.insert(items, {
						id = item.key,
						title = (entry.unread and "● " or "   ") .. item.key .. "  " .. (item.summary or ""),
						subtitle = detail .. " · " .. (item.status or "?") .. " · " .. (item.issue_type or ""),
						icon = (ev and JIRA_KIND_ICONS[ev.kind]) or "document",
					})
				end
			end
			table.insert(
				items,
				{ id = "mark-all", title = "Mark all read", subtitle = "jira-notify mark-all", icon = "document" }
			)
			table.insert(items, {
				id = "search",
				title = "Search issues…",
				subtitle = "local index with Jira fallback",
				icon = "globe",
			})
			table.insert(
				items,
				{ id = "refresh", title = "Refresh now", subtitle = "jira-notify fetch", icon = "clock" }
			)
			table.insert(
				items,
				{ id = "tui", title = "Open Jira TUI", subtitle = "full inbox and query views", icon = "branch" }
			)
			local selected = rex.ui.pick({
				title = unread > 0 and ("Jira · " .. unread .. " unread") or "Jira inbox",
				placeholder = not cache and "No cache yet; fetching…"
					or (stale and "Refreshing in the background" or "Enter opens · type a key or search words"),
				allow_other = true,
				items = items,
			})
			if selected == nil then
				return
			end
			if selected == "mark-all" then
				exec_jira({ "mark-all" })
			elseif selected == "refresh" then
				exec_jira({ "fetch" }, 120)
			elseif selected == "tui" then
				return common.launch(
					ctx,
					{ shell_command = 'exec "' .. JIRA_TUI_BIN .. '"', temporary = true, width = 0.85, height = 0.8 }
				)
			elseif selected == "search" then
				local text = rex.ui.input({ title = "Search Jira", placeholder = "key or title words" })
				if text then
					text = text:match("^%s*(.-)%s*$")
					if text ~= "" then
						local key = pick_search_results(text)
						if key then
							return open_issue(key)
						end
					end
				end
			elseif type(selected) == "table" then
				if selected.id and selected.id:match("^%u%u+%-%d+$") then
					return open_issue(selected.id)
				end
				return open_issue(selected.id or selected.text)
			else
				local text = selected:match("^%s*(.-)%s*$")
				if text == "" then
					return
				end
				if text:match("^%u%u+%-%d+$") then
					return open_issue(text)
				end
				local key = pick_search_results(text)
				if key then
					return open_issue(key)
				end
			end
		end
	end,
})
rex.bind("ctrl+space>shift+j", "launch_popup_jira_inbox")

end
