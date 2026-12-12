-- Highlight color literals (#rgb, #rrggbb, rgb(), hsl(), tailwind classes) inline
return {
  {
    "catgoose/nvim-colorizer.lua",
    event = "BufReadPre",
    opts = {
      filetypes = { "*" },
      user_default_options = {
        names = false,
        rgb_fn = true,
        hsl_fn = true,
        css = true,
        tailwind = false,
        mode = "background",
        virtualtext = "■",
      },
    },
  },
}
