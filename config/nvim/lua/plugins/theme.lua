return {
  { "nvim-mini/mini.base16", lazy = false, priority = 1000 },
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = function()
        local m = require("config.matyou")
        m.apply()
        m.watch()
      end,
    },
  },
}
