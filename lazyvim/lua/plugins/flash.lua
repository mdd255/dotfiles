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
  -- The word jumps are on W/F because w/b/l select, see config/features/preselect. While text is
  -- selected, c/d/y act on it at once instead of starting a picker. Returning a table also
  -- keeps LazyVim's own flash keys out.
  keys = function()
    local motions = require("config.features.flash")

    local keys = {
      { "W", motions.start_of_word, mode = "n", desc = "Flash to start of word" },
      { "F", motions.end_of_word, mode = "n", desc = "Flash to end of word" },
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
