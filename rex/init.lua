local config_dir = os.getenv("HOME") .. "/.config/rex"
local function load_module(name)
	return dofile(config_dir .. "/modules/" .. name .. ".lua")
end

load_module("bindings")
local common = dofile(config_dir .. "/modules/common.lua")
load_module("pane_actions")(common)
load_module("worktrees")(common)
load_module("pr_inbox")(common)
load_module("launchers")(common)
load_module("fingers")

if os.getenv("REX_ENABLE_WORK_CONFIG") == "1" then
	dofile(config_dir .. "/work.lua")(common)
end
