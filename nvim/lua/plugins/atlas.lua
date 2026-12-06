-- atlas.nvim: PR/issue review in Neovim (replaces gh-review.nvim)
-- Uses diffview.nvim as the diff viewer. GitHub auth comes from the `gh` CLI
-- and honors GH_HOST for enterprise hosts. Run :checkhealth atlas to verify.
return {
  {
    "emrearmagan/atlas.nvim",
    dependencies = { "sindrets/diffview.nvim" },
    cmd = { "Atlas" },
    opts = {
      keymaps = {
        pulls = {
          review = {
            add_note = "<leader>an", -- default <leader>n is snacks notification history
          },
        },
      },
      pulls = {
        diff = {
          -- "auto" prefers CodeDiff, then DiffviewOpen, then the built-in AtlasDiff
          open_cmd = "auto",
        },
      },
    },
    keys = {
      { "<leader>gp", "<cmd>Atlas review<cr>", desc = "Review a PR (Atlas)" },
    },
  },
}
