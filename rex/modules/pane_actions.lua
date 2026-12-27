return function(common)
local terminal, checked, pane_cwd = common.terminal, common.checked, common.pane_cwd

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

rex.action({
	name = "review_last_prompt",
	title = "Review last agent prompt",
	run = function(ctx)
		local block = ctx.block_id and ctx.block_id:gsub("^block:", "")
		if not block then
			error("Focus the Pi pane first.", 0)
		end
		local path = '"$HOME/.cache/pi/review-last/$1.patch"'
		local patch = rex.exec({ "/bin/sh", "-c", "test -s " .. path, "sh", block })
		if not patch or not patch.ok then
			error("No completed patch for this pane. Run a prompt that changes files in Pi first.", 0)
		end
		return checked(rex.session.new_split({
			session_id = ctx.session_id,
			anchor_id = ctx.block_id,
			direction = "vertical",
			side = "after",
			focus = true,
			layout = rex.layout.block({
				flavor = terminal .. ".shell",
				options = {
					shell = "none",
					login = false,
					command = { "/bin/zsh", "-lc", "exec tuicr --no-update-check --stdin < " .. path, "zsh", block },
					cwd = pane_cwd(ctx),
				},
			}),
		}))
	end,
})
rex.bind("ctrl+space>shift+r", "review_last_prompt")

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
		local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
		if #trimmed > 0 then
			table.insert(lines, trimmed)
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


end
