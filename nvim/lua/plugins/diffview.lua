-- Diffview for better git diff viewing
--
-- Builtin :DiffviewOpen <rev> already diffs the working tree against <rev>
-- (e.g. :DiffviewOpen HEAD = uncommitted, :DiffviewOpen origin/main = vs branch).
-- DiffviewMain is just a shortcut for the common origin/main comparison.
return {
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewMain", "DiffviewClose", "DiffviewToggleFiles", "DiffviewFocusFiles", "DiffviewFileHistory" },
    opts = {
      enhanced_diff_hl = true,
      use_icons = true,
    },
    config = function(_, opts)
      require("diffview").setup(opts)

      vim.api.nvim_create_user_command("DiffviewMain", function()
        vim.cmd("DiffviewOpen origin/main")
      end, { desc = "Diff origin/main vs the local working tree" })
    end,
    keys = {
      { "<leader>gd", "<cmd>DiffviewOpen<cr>", desc = "Open Diffview" },
      { "<leader>gD", "<cmd>DiffviewMain<cr>", desc = "Diff vs origin/main" },
      { "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", desc = "File History" },
      { "<leader>gH", "<cmd>DiffviewFileHistory<cr>", desc = "Repo History" },
      { "<leader>gc", "<cmd>DiffviewClose<cr>", desc = "Close Diffview" },
    },
  },
}
