return {
  {
    "folke/persistence.nvim",
    keys = false,
  },
  {
    "chrisgrieser/nvim-recorder",
    event = "VeryLazy",
    opts = {
      slots = { "a", "b" },
      clear = true,
      logLevel = vim.log.levels.OFF,
      mapping = {
        startStopRecording = "Q",
        playMacro = "q",
        -- "_" is deliberately shared by these three actions (intentional)
        editMacro = "_",
        yankMacro = "_",
        deleteAllMacros = "_",
      },
    },
  },
}
