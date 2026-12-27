-- rex-fingers: letter hints over paths, URLs, and hashes
local fingers_dir = os.getenv("HOME") .. "/.config/rex/plugins/rex-fingers"
local fingers = dofile(fingers_dir .. "/lua/rex-fingers/init.lua")
fingers.setup({
	binary = fingers_dir .. "/bin/rex-fingers",
	-- Default ":open:" binds ctrl+<hint letter>, which shadows the
	-- ctrl+h/j/k/l pane focus and ctrl+d/u scroll bindings above.
	ctrl_action = "",
})
