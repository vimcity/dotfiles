-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

if vim.env.NVIM_ORG_POPUP == "1" or vim.env.NVIM_SERVE == "1" then
  -- Preload orgmode so agenda popups don't pay the lazy-load cost.
  vim.schedule(function()
    local ok = pcall(require, "lazy")
    if ok then
      local plugins = { "orgmode" }
      if vim.env.NVIM_SERVE == "1" then
        table.insert(plugins, "smart-splits.nvim")
      end
      require("lazy").load({ plugins = plugins })
    end
  end)
end

if vim.env.NVIM_ORG_POPUP == "1" and vim.env.NVIM_SERVE ~= "1" then
  -- Only in throwaway popup instances: quitting must not kill a shared
  -- resident server (NVIM_SERVE=1).
  vim.api.nvim_create_autocmd("BufEnter", {
    callback = function(args)
      if vim.b[args.buf].org_capture then
        return
      end
      vim.keymap.set("n", "q", "<cmd>qa!<cr>", { buffer = args.buf, silent = true })
    end,
  })
end

if vim.env.NVIM_SERVE == "1" then
  -- Resident-server hygiene: popups attach/detach their UI to this server,
  -- so buffers and windows from a closed popup would leak into the next one.
  -- Once no UI has been attached for a few seconds, reset to one empty
  -- scratch buffer. Org files are auto-saved on change, so nothing is lost.
  local serve_timer = vim.uv.new_timer()
  serve_timer:start(5000, 5000, vim.schedule_wrap(function()
    if #vim.api.nvim_list_uis() > 0 then
      return
    end
    local wins = vim.api.nvim_list_wins()
    for i = 2, #wins do
      pcall(vim.api.nvim_win_close, wins[i], true)
    end
    vim.cmd("enew")
    local current = vim.api.nvim_get_current_buf()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if b ~= current and vim.api.nvim_buf_is_valid(b) and vim.fn.buflisted(b) == 1 then
        pcall(vim.api.nvim_buf_delete, b, { force = true })
      end
    end
  end))
end

-- Enable word wrapping for prose-oriented filetypes
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "org", "markdown", "md", "text", "txt", "rmd", "quarto", "latex", "tex", "plaintex" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.linebreak = true
    vim.opt_local.breakindent = true
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "md" },
  callback = function()
    vim.opt_local.spell = false
  end,
})

-- Auto-save for files in ORG_PATH only
vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
  callback = function()
    local org_path = os.getenv("ORG_PATH")
    if not org_path then
      return
    end

    local filepath = vim.fn.expand("%:p")
    if filepath:find(vim.fn.expand(org_path), 1, true) == 1 then
      if vim.bo.modified and not vim.bo.readonly and filepath ~= "" and vim.bo.buftype == "" then
        vim.api.nvim_command("silent! write")
      end
    end
  end,
})

-- Disable autoformat for TypeScript, JavaScript, and Java (handled by LSP/IDE)
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "typescript", "javascript", "typescriptreact", "javascriptreact", "java" },
  callback = function() vim.b.autoformat = false end,
})

-- Ghostty config filetype detection
vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = "*/ghostty/config",
  callback = function()
    vim.bo.filetype = "conf"
    vim.opt_local.commentstring = "# %s"
  end,
})
