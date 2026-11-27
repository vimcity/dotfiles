local project = vim.fn.getcwd()
local orgmode_path = vim.env.ORGMODE_PATH or vim.fn.expand("~/.local/share/nvim/lazy/orgmode")
local fixture = assert(vim.env.ORG_PATH, "Set ORG_PATH to an empty temporary directory")
assert(vim.fn.glob(fixture .. "/*") == "", "Use an empty fixture directory, never your real Org vault")
vim.opt.runtimepath:prepend(project .. "/nvim")
vim.opt.runtimepath:append(orgmode_path)
vim.cmd("filetype plugin on")

local function check()
  assert(loadfile(project .. "/nvim/lua/config/org_tasks.lua"))
  assert(loadfile(project .. "/nvim/lua/config/org_actions.lua"))
  dofile(project .. "/nvim/lua/plugins/orgmode.lua")[1].config()
  local config = require("orgmode.config")
  assert(config:get_todo_keywords():find("WAIT").shortcut == "w")
  assert(config:get_todo_keywords():find("REVIEW").shortcut == "r")
  assert(not config.org_capture_templates.t.template:find("SCHEDULED", 1, true))
  assert(vim.tbl_contains(config.org_agenda_files, fixture .. "/plans/**/*.org"))
  assert(vim.fn.exists(":OrgTaskDelegate") == 2)
  assert(vim.fn.exists(":OrgTaskResume") == 2)

  local Search = require("orgmode.files.elements.search")
  local blocks = config.org_agenda_custom_commands.m.types
  assert(Search:new(blocks[1].match):check({ props = { todo = "WAIT" }, tags = {}, todo = "WAIT" }))
  assert(not Search:new(blocks[1].match):check({ props = { todo = "PROGRESS" }, tags = {}, todo = "PROGRESS" }))
  assert(Search:new(blocks[2].match):check({ props = { todo = "REVIEW" }, tags = {}, todo = "REVIEW" }))

  local path = fixture .. "/fixture.org"
  vim.fn.writefile({ "#+TODO: TODO(t) WAIT(w) REVIEW(r) | DONE(d)", "* REVIEW Example", "** Details", "human annotation" }, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.bo.filetype = "org"
  local org = require("orgmode")
  org.files:ensure_loaded()
  local headline = require("orgmode.api").current():get_headline_on_line(2)
  assert(headline.todo_value == "REVIEW")
  assert(headline.todo_type == "TODO")

  vim.bo.modified = true
  local notified = false
  local notify = vim.notify
  vim.notify = function(message) notified = message:find("Save your Org", 1, true) ~= nil end
  require("config.org_tasks").resume()
  vim.notify = notify
  assert(notified, "Unsaved annotations must block explicit resume")
  vim.bo.modified = false
  vim.fn.delete(path)
end

local ok, err = pcall(check)
if not ok then
  io.stderr:write(tostring(err) .. "\n")
  vim.cmd("cquit 1")
end
print("Org task editor fixture passed")
vim.cmd("qa!")
