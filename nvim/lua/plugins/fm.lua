-- Bridge to Apple's on-device Foundation Models CLI (fm).
-- :Fm [prompt]     send selection/range/buffer to `fm respond`; result opens in a scratch buffer
-- :FmCopy [prompt] same, but the result lands on the system clipboard instead
return {
  {
    "fm-bridge",
    dir = vim.fn.stdpath("config"),
    lazy = false,
    config = function()
      local fm = vim.fn.exepath("fm")
      if fm == "" then
        vim.notify("fm CLI not found; fm commands not created", vim.log.levels.WARN)
        return
      end

      local DEFAULT_PROMPT = "Summarize the following text concisely:"

      local function range_text(opts)
        if opts.range == 0 then
          return table.concat(vim.api.nvim_get_lines(0, 0, -1, false), "\n")
        end
        return table.concat(vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false), "\n")
      end

      local function respond(text, prompt, on_done)
        local chunks = {}
        local job_id = vim.fn.jobstart({ fm, "respond", "--no-stream" }, {
          stdout_buffered = true,
          stdin_mode = "pipe",
          on_stdout = function(_, data)
            if data then
              vim.list_extend(chunks, data)
            end
          end,
          on_exit = function(_, code)
            vim.schedule(function()
              if code ~= 0 then
                vim.notify("fm respond failed (exit " .. code .. ")", vim.log.levels.ERROR)
                return
              end
              on_done(table.concat(chunks, "\n"):gsub("%s+$", ""))
            end)
          end,
        })
        if job_id <= 0 then
          vim.notify("could not start fm", vim.log.levels.ERROR)
          return
        end
        vim.fn.chansend(job_id, prompt .. "\n\n" .. text)
        vim.fn.chanclose(job_id, "stdin")
      end

      local function open_result(text)
        vim.cmd("belowright 15new")
        vim.bo.buftype = "nofile"
        vim.bo.bufhidden = "wipe"
        vim.bo.swapfile = false
        vim.bo.filetype = "markdown"
        vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(text, "\n", { plain = true }))
        vim.bo.modifiable = false
        vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, desc = "Close fm result" })
      end

      vim.api.nvim_create_user_command(
        "Fm",
        function(opts)
          local prompt = opts.args ~= "" and opts.args or DEFAULT_PROMPT
          respond(range_text(opts), prompt, open_result)
        end,
        { desc = "Send text to Apple Foundation Models (fm respond)", range = "%", nargs = "?" }
      )

      vim.api.nvim_create_user_command(
        "FmCopy",
        function(opts)
          local prompt = opts.args ~= "" and opts.args or DEFAULT_PROMPT
          respond(range_text(opts), prompt, function(text)
            vim.fn.setreg("+", text)
            vim.notify("fm result copied to clipboard (" .. #text .. " chars)", vim.log.levels.INFO)
          end)
        end,
        { desc = "Send text to fm and copy the result to the clipboard", range = "%", nargs = "?" }
      )
    end,
  },
}