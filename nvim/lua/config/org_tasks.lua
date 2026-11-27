local M = {}

local function cli()
  return vim.fn.exepath("org-task") ~= "" and "org-task"
    or vim.fn.expand("~/dotfiles/bin/org-task")
end

local function saved_buffer()
  if vim.bo.filetype ~= "org" then
    vim.notify("Select an Org task first", vim.log.levels.WARN)
    return false
  end
  if vim.bo.modified then
    vim.notify("Save your Org annotations before delegating/resuming", vim.log.levels.WARN)
    return false
  end
  return true
end

local function current_task()
  local headline = require("orgmode.api").current():get_headline_on_line(vim.api.nvim_win_get_cursor(0)[1])
  while headline and headline.todo_type ~= "TODO" and headline.todo_type ~= "DONE" do
    headline = headline.parent
  end
  return headline
end

local function execute(args, show)
  local buffer = vim.api.nvim_get_current_buf()
  vim.system(vim.list_extend({ cli() }, args), { text = true }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        vim.notify(result.stderr ~= "" and result.stderr or result.stdout, vim.log.levels.ERROR)
        return
      end
      if vim.api.nvim_buf_is_valid(buffer) then
        vim.api.nvim_buf_call(buffer, function()
          vim.cmd.checktime()
        end)
      end
      if show then
        vim.cmd("botright new")
        vim.bo.buftype = "nofile"
        vim.bo.bufhidden = "wipe"
        vim.bo.swapfile = false
        vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(result.stdout, "\n"))
        vim.bo.filetype = "json"
        vim.bo.modifiable = false
      else
        vim.notify("Task request recorded; inspect its Rex tab or :OrgTaskStatus", vim.log.levels.INFO)
      end
    end)
  end)
end

function M.delegate(options)
  if not saved_buffer() then return end
  local headline = current_task()
  if not headline then
    vim.notify("Select a TODO heading or its body", vim.log.levels.WARN)
    return
  end
  local args = {
    "delegate", vim.api.nvim_buf_get_name(0), "--line", tostring(headline.position.start_line),
    "--harness", options.fargs[1] or "pi",
  }
  if options.fargs[2] then vim.list_extend(args, { "--workspace", vim.fn.expand(options.fargs[2]) }) end
  execute(args, false)
end

function M.resume()
  if not saved_buffer() then return end
  local headline = current_task()
  local id = headline and headline.properties.id
  if not id then
    vim.notify("Delegate the task first; no task ID found", vim.log.levels.WARN)
    return
  end
  execute({ "resume", id }, false)
end

function M.status()
  local headline = vim.bo.filetype == "org" and current_task() or nil
  local id = headline and headline.properties.id
  execute(id and { "status", id } or { "status" }, true)
end

function M.setup()
  vim.api.nvim_create_user_command("OrgTaskDelegate", M.delegate, {
    nargs = "*", desc = "Delegate current task: [pi|codex|claude] [workspace]",
  })
  vim.api.nvim_create_user_command("OrgTaskResume", M.resume, {
    desc = "Explicitly resume current task with saved notes",
  })
  vim.api.nvim_create_user_command("OrgTaskStatus", M.status, {
    desc = "Inspect task/session/workspace and Rex references",
  })
  vim.api.nvim_create_user_command("OrgTaskOrganize", function()
    if saved_buffer() then execute({ "organize", vim.api.nvim_buf_get_name(0) }, false) end
  end, { desc = "Organize this brain dump without authorizing implementation" })
  vim.keymap.set("n", "<leader>otd", "<cmd>OrgTaskDelegate<cr>", { desc = "Delegate Org task" })
  vim.keymap.set("n", "<leader>otr", M.resume, { desc = "Resume Org task with notes" })
  vim.keymap.set("n", "<leader>ots", M.status, { desc = "Inspect Org task" })
  vim.keymap.set("n", "<leader>otg", "<cmd>OrgTaskOrganize<cr>", { desc = "Organize Org brain dump" })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = vim.api.nvim_create_augroup("org_task_dispatch", { clear = true }),
    pattern = "*.org",
    callback = function()
      -- Acceptance/dependency changes can admit work that was already explicitly delegated.
      vim.system({ cli(), "dispatch" }, { text = true }, function(result)
        if result.code ~= 0 then
          vim.schedule(function() vim.notify(result.stderr, vim.log.levels.ERROR) end)
        end
      end)
    end,
  })
end

return M
