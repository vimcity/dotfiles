-- Review notes: position-anchored memos for AI handoff.
-- Add notes on diffview diff buffers (or any file buffer); they never touch
-- the code. :ReviewNotesCopy puts "file:line: note" lines on the clipboard
-- to paste into an agent. For PR reviews with posted comments, use atlas.nvim.

local M = { notes = {} }
local ns = vim.api.nvim_create_namespace("review_notes")

local function note_target(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local path = name:match("^diffview://(.+)$")
  if path then
    path = path:gsub("^.*/%.git/[^/]+/", "")
    if path == "" or path:match("^null") then return nil end
    return path
  end
  if name == "" then return nil end
  -- Real file buffer: make repo-relative when possible
  local root = vim.fs.root(name, ".git")
  return root and vim.fs.relpath(root, name) or vim.fn.fnamemodify(name, ":.")
end

function M.add(buf, line, text)
  local file = note_target(buf)
  if not file then return vim.notify("Not in a diff or file buffer", vim.log.levels.WARN) end
  local entry = { file = file, line = line, text = text }
  table.insert(M.notes, entry)
  local ok, id = pcall(vim.api.nvim_buf_set_extmark, buf, ns, line - 1, 0, {
    virt_text = { { " ▎" .. text, "Comment" } },
    virt_text_pos = "eol",
  })
  if ok then entry.extmark = id end
  vim.notify(("Note %d/%d: %s:%d"):format(#M.notes, #M.notes, file, line))
end

function M.copy()
  if #M.notes == 0 then return vim.notify("No review notes", vim.log.levels.INFO) end
  local lines = {}
  for _, n in ipairs(M.notes) do
    lines[#lines + 1] = ("%s:%d: %s"):format(n.file, n.line, n.text)
  end
  vim.fn.setreg("+", table.concat(lines, "\n"))
  vim.notify(("Copied %d review note(s) to clipboard"):format(#M.notes))
end

function M.clear()
  for _, n in ipairs(M.notes) do
    if n.extmark then pcall(vim.api.nvim_buf_del_extmark, 0, ns, n.extmark) end
  end
  M.notes = {}
end

return {
  {
    "sindrets/diffview.nvim",
    optional = true,
    init = function()
    vim.api.nvim_create_user_command("ReviewNote", function()
      vim.ui.input({ prompt = "Note: " }, function(text)
        if text and text ~= "" then M.add(vim.api.nvim_get_current_buf(), vim.api.nvim_win_get_cursor(0)[1], text) end
      end)
    end, { desc = "Add a review note at this line" })

    vim.api.nvim_create_user_command("ReviewNotesCopy", M.copy, { desc = "Copy review notes to clipboard" })
    vim.api.nvim_create_user_command("ReviewNotesClear", M.clear, { desc = "Clear review notes" })

    vim.keymap.set("n", "<leader>gn", "<cmd>ReviewNote<cr>", { desc = "Add review note" })
    end,
  },
}
