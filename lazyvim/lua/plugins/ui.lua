return {
  {
    "folke/noice.nvim",
    keys = {
      { "<Leader>sn", false },
      { "<Leader>sna", false },
      { "<Leader>snd", false },
      { "<Leader>snh", false },
      { "<Leader>snl", false },
      { "<Leader>snt", false },
      {
        "<c-n>",
        function()
          if not require("noice.lsp").scroll(4) then
            return "<C-n>"
          end
        end,
        silent = true,
        expr = true,
        desc = "Scroll Forward",
        mode = { "n", "i" },
      },
      {
        "<c-e>",
        function()
          if not require("noice.lsp").scroll(-4) then
            return "<C-e>"
          end
        end,
        silent = true,
        expr = true,
        desc = "Scroll Backward",
        mode = { "n", "i" },
      },
    },
    opts = {
      cmdline = {
        enabled = true,
        view = "cmdline_popup",
      },
      messages = {
        enabled = true,
      },
      popupmenu = {
        enabled = true,
      },
      views = {
        cmdline_popup = {
          position = { row = "40%", col = "50%" },
        },
        popupmenu = { scrollbar = false },
        notify = {
          replace = true,
          merge = true,
        },
        -- merging drops a message's own `id` and `timeout`, which one shown until hidden needs
        notify_keyed = {
          view = "notify",
          replace = false,
          merge = false,
        },
      },
      presets = {
        bottom_search = false,
        command_palette = true,
        long_message_to_split = true,
        lsp_doc_border = true,
      },
      routes = {
        {
          filter = {
            event = "notify",
            cond = function(message)
              return message.opts.id ~= nil
            end,
          },
          view = "notify_keyed",
        },
        {
          filter = {
            event = "notify",
            find = "quit with exit code",
          },
          opts = { skip = true },
        },
      },
    },
  },
  {
    "HiPhish/rainbow-delimiters.nvim",
    event = "BufReadPost",
    config = function()
      local rainbow = require("rainbow-delimiters")

      vim.g.rainbow_delimiters = {
        strategy = {
          [""] = rainbow.strategy["global"],
          vim = rainbow.strategy["local"],
        },
        query = {
          [""] = "rainbow-delimiters",
          lua = "rainbow-blocks",
        },
        highlight = {
          "RainbowDelimiterRed",
          "RainbowDelimiterOrange",
          "RainbowDelimiterYellow",
          "RainbowDelimiterViolet",
          "RainbowDelimiterCyan",
          "RainbowDelimiterBlue",
          "RainbowDelimiterGreen",
        },
      }
    end,
  },
}
