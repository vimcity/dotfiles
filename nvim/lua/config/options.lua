-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

vim.g.loaded_python3_provider = 0

-- Force the OSC 52 clipboard provider inside Rex, including Rex remote
-- sessions, which carry no SSH_CONNECTION. Auto-detection would otherwise
-- pick a clipboard tool on the remote host (pbcopy/xclip) and the yank
-- would land on the wrong machine's clipboard.
if vim.env.TERM_PROGRAM == "rex" then
  vim.g.clipboard = "osc52"
end

-- Register Herdr app pane navigation before LazyVim's VeryLazy keymap load.
require("config.pane_navigation").setup()

-- Tab and indentation settings
vim.opt.tabstop = 4 -- Number of spaces that a <Tab> in the file counts for
vim.opt.shiftwidth = 4 -- Number of spaces to use for each step of (auto)indent
vim.opt.expandtab = true -- Use spaces instead of tabs
vim.opt.softtabstop = 4 -- Number of spaces that a <Tab> counts for while performing editing operations
vim.opt.smartindent = true -- Do smart autoindenting when starting a new line
vim.opt.autoindent = true -- Copy indent from current line when starting a new line

vim.g.autoformat = true

-- Route + and * yanks through OSC 52 so they land on the clipboard of the
-- machine running the Rex client, not the Rex server host:
-- - headless server hosts have no clipboard provider at all
-- - inside a Rex terminal (REX_BLOCK), the server catches OSC 52 writes and
--   forwards them to the client, which sets its local clipboard
-- Paste stays local: Rex doesn't answer OSC 52 clipboard queries yet, so the
-- built-in osc52.paste would hang ~10s; the no-op fallback errors instead.
if vim.fn.has("clipboard") == 0 or vim.env.REX_BLOCK then
  local osc52 = require("vim.ui.clipboard.osc52")
  vim.g.clipboard = {
    name = "OSC 52",
    copy = {
      ["+"] = osc52.copy("+"),
      ["*"] = osc52.copy("*"),
    },
    -- Rex doesn't answer OSC 52 clipboard queries yet, so don't try to paste
    -- through it; nvim falls back to its internal registers for paste.
    paste = {
      ["+"] = function() return { {}, "v" } end,
      ["*"] = function() return { {}, "v" } end,
    },
  }
end

-- Class/symbol breadcrumbs in the statusline (trouble.nvim); prefer full file path instead.
vim.g.trouble_lualine = false

-- Terminal title so Rex pane/tab headers name the open file instead of just "NeoVim".
-- Rex's program detection still supplies the icon; this only changes the label.
vim.opt.title = true

vim.api.nvim_create_autocmd({ "DirChanged", "BufFilePost", "BufEnter", "VimResume" }, {
  desc = "Name the terminal title after the open file",
  callback = function()
    -- Plugins name scratch buffers after a URI scheme (mini.icons uses
    -- "miniicons://2/..."); fall back to the directory for anything not a real file.
    local path = vim.fn.expand("%:p")
    if vim.bo.buftype ~= "" or path:find("://", 1, true) then
      path = vim.fn.getcwd()
    end
    vim.o.titlestring = vim.fn.fnamemodify(path, ":~")
  end,
})
