return {
  "jake-stewart/multicursor.nvim",
  event = "VeryLazy",
  config = function()
    require("multicursor-nvim").setup()
    require("config.features.preselect").setup()
    require("config.features.preselect.match").setup()
    require("config.features.preselect.preview").setup()
  end,
}
