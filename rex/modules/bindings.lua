rex.bind("ctrl+space>shift+t", "client.theme.change")

rex.set("open.handlers.text/csv", "com.superlogical.viewer.file")
rex.set("open.handlers.text/tab-separated-values", "com.superlogical.viewer.file")
rex.set("open.handlers.application/json", "com.superlogical.viewer.file")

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
rex.bind("cmd+r", "pane.rename")
rex.bind("ctrl+space>r", "client.tab.rename")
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
			assert(rex.session.focus_direction({ direction = args.direction, wrap = true }))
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
		local modes = rex.block.call("com.superlogical.terminal", "modes", { block_id = ctx.block_id })
		if modes and modes.screen == "alternate" then
			rex.client.queue("pane.send_key", { key = args.key })
		else
			rex.client.queue("client.scroll.pages", { count = args.key == "ctrl+u" and -0.5 or 0.5 })
		end
	end,
})
