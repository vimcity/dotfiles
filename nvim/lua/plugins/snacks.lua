-- Fix for snacks.nvim picker and terminal errors
return {
  "folke/snacks.nvim",
  keys = {
    {
      "<leader>n",
      function()
        Snacks.notifier.show_history()
      end,
      desc = "Notification History",
    },
    {
      "<leader>gB",
      function()
        Snacks.gitbrowse()
      end,
      desc = "Git Browse",
    },
  },
  opts = function(_, opts)
    -- opts.explorer = vim.tbl_deep_extend("force", opts.explorer or {}, { enabled = false })
    opts.scroll.enabled = false
    local ascii = require("ascii")
    local header = table.concat(ascii.art.text.neovim.sharp, "\n")
    local org_header = table.concat({
      " ██████╗ ██████╗  ██████╗ ",
      "██╔═══██╗██╔══██╗██╔════╝ ",
      "██║   ██║██████╔╝██║  ███╗",
      "██║   ██║██╔══██╗██║   ██║",
      "╚██████╔╝██║  ██║╚██████╔╝",
      " ╚═════╝ ╚═╝  ╚═╝ ╚═════╝ ",
    }, "\n")

    -- Set custom header
    if vim.env.NVIM_ORG_POPUP == "1" and vim.env.NVIM_NO_DASHBOARD ~= "1" then
      opts.dashboard.preset = opts.dashboard.preset or {}
      opts.dashboard.preset.header = org_header
      opts.dashboard.preset.keys = {}
      opts.dashboard.sections = {
        { section = "header" },
      }
      return opts
    end

    opts.dashboard.preset = opts.dashboard.preset or {}
    opts.dashboard.preset.header = header

    -- Dashboard "c" key opens files from dotfiles instead of nvim config
    local dotfiles_dir = vim.fn.expand("~/dotfiles")
    if type(opts.dashboard.preset.keys) == "table" then
      local found = false
      for _, k in ipairs(opts.dashboard.preset.keys) do
        if type(k) == "table" and k.key == "c" then
          -- Snacks preset keys use { icon, key, desc, action } format
          k.action = ":lua Snacks.dashboard.pick('files', {cwd = '" .. dotfiles_dir .. "'})"
          found = true
          break
        end
      end
      if not found then
        table.insert(opts.dashboard.preset.keys, {
          icon = " ",
          key = "c",
          desc = "Config",
          action = ":lua Snacks.dashboard.pick('files', {cwd = '" .. dotfiles_dir .. "'})",
        })
      end
    end

    -- Picker configuration (primary navigation tool)
    opts.picker = vim.tbl_deep_extend("force", opts.picker or {}, {
      show_delay = 0,
      layout = {
        backdrop = false,
        layout = {
          backdrop = false,
        },
      },
      win = {
        input = {
          keys = {
            ["H"] = { "toggle_hidden", mode = { "n" } },
          },
        },
        list = {
          keys = {
            ["H"] = "toggle_hidden",
          },
        },
      },
      sources = {
        projects = {
          -- Default confirm is "load_session", which restores persistence.nvim
          -- buffers for the chosen dir (can open stale files from another session).
          -- Instead: chdir to the project, then open the file picker there.
          confirm = { "tcd", "picker_files" },
        },
        explorer = {
          win = {
            list = {
              keys = {
                ["H"] = "toggle_hidden",
              },
            },
          },
        },
        files = {
          exclude = {
            "application/**/*.js",
            "application/**/*.js.map",
          },
          win = {
            input = {
              keys = {
                ["H"] = { "toggle_hidden", mode = { "n" } },
              },
            },
          },
        },
        grep = {
          exclude = {
            "application/**/*.js",
            "application/**/*.js.map",
          },
        },
        -- Case-insensitive todo pattern: matches TODO, todo, Todo etc. with or without colon
        todo = {
          pattern = "[Tt][Oo][Dd][Oo]:?",
        },
      },
    })

    -- Image rendering
    opts.image = vim.tbl_deep_extend("force", opts.image or {}, {
      enabled = false,
    })
    opts.dashboard.enabled = vim.env.NVIM_NO_DASHBOARD ~= "1"

    return opts
  end,
}

