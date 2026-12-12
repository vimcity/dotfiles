local M = {}

function M.setup()
  -- Rex sets REX_BLOCK in every pane; REX_SESSION was removed in preview.23.
  if not (vim.env.REX_BLOCK and vim.env.REX_BLOCK ~= "") then
    return
  end

  for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
    vim.keymap.set("n", "<C-" .. key .. ">", function()
      require("smart-splits")["move_cursor_" .. direction]()
    end, { silent = true, desc = "Navigate " .. direction .. " (Rex)" })
  end
end

return M
