return {
  "jake-stewart/multicursor.nvim",
  event = "VeryLazy",
  config = function()
    require("multicursor-nvim").setup()
    require("config.select").setup()
    require("config.multicursor-match").setup()
    require("config.multicursor-preview").setup()
  end,
}
