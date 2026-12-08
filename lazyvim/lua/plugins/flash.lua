return {
  "folke/flash.nvim",
  event = "VeryLazy",
  opts = {
    exclude = { "snacks_dashboard" },
    jump = { autojump = false },
    labels = "neioharstdhqwfpluyzxcvbkm;",
    modes = {
      char = {
        keys = {},
      },
    },
    label = {
      uppercase = false,
      current = true,
      before = false,
      after = true,
    },
    search = {
      multi_window = true,
    },
  },
  keys = function()
    local motions = require("config.flash")

    local keys = {
      { "w", motions.start_of_word, mode = "n", desc = "Flash to start of word" },
      { "b", motions.end_of_word, mode = "n", desc = "Flash to end of word" },
      { "l", motions.f_motion, mode = "n", desc = "Flash f-motion forward" },
    }

    local ops = { d = "delete", c = "change", y = "yank" }
    local objects = { n = { "i", "inside" }, e = { "a", "around" } }

    for op, op_name in pairs(ops) do
      for suffix, obj in pairs(objects) do
        table.insert(keys, {
          op .. suffix,
          motions.text_object(op, obj[1]),
          mode = "n",
          desc = ("Flash %s %s"):format(op_name, obj[2]),
        })
      end
    end

    return keys
  end,
}
