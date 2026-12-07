-- Interactive git blame: full-file blame buffer, commit diffs, stage hunks
return {
  "FabijanZulj/blame.nvim",
  cmd = "BlameToggle",
  opts = {},
  keys = {
    { "<leader>gb", "<cmd>BlameToggle<cr>", desc = "Git Blame (file)" },
  },
}
