-- atlas.nvim: PR/issue review in Neovim (replaces gh-review.nvim)
-- Uses AtlasDiff for PR reviews; Diffview is still available for local diffs.
-- GitHub auth comes from the `gh` CLI. Run :checkhealth atlas to verify.
return {
  {
    "emrearmagan/atlas.nvim",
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
          open_cmd = "AtlasDiff",
          layout = "inline",
          lsp = { enabled = true },
        },
      },
    },
    config = function(_, opts)
      local cwd = require("atlas.core.git").default_cwd()
      local remote = vim.system({ "git", "-C", cwd, "remote", "get-url", "origin" }, { text = true }):wait(1500)
      local url = remote.code == 0 and require("atlas.providers.url").parse(vim.trim(remote.stdout or ""))
      -- Atlas supports one GitHub host per session; keep GH_HOST for work repos.
      opts.providers = { github = { hostname = url and url.host == "github.com" and "github.com" or nil } }
      require("atlas").setup(opts)
    end,
    keys = {
      { "<leader>gp", "<cmd>Atlas review<cr>", desc = "Review a PR (Atlas)" },
    },
  },
}
