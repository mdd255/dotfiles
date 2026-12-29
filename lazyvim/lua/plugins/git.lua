---@diagnostic disable: undefined-global
local git = require("config.features.git")

return {
  {
    "sindrets/diffview.nvim",
    lazy = false,
    keys = {
      { "gdi", "<cmd>DiffviewOpen<Cr>", desc = "Diffview open" },
      { "glo", "<cmd>DiffviewFileHistory<Cr>", desc = "Git log" },
      {
        "gpf",
        function()
          git.git_push(true)
        end,
        desc = "Git push force",
      },
      {
        "gpp",
        function()
          git.git_fetch()
        end,
        desc = "Git fetch prune",
      },
    },
    config = function()
      require("config.features.git.diffview").setup()
    end,
  },
  {
    "lewis6991/gitsigns.nvim",
    lazy = false,
    opts = {
      current_line_blame = true,
      current_line_blame_formatter = "    <author> - <author_time:%R> - <summary>",
      signs = {
        add = { text = "│" },
        change = { text = "│" },
        delete = { text = "│" },
        topdelete = { text = "│" },
        changedelete = { text = "│" },
        untracked = { text = "┆" },
      },
      on_attach = function(bufnr)
        local gitsigns = require("gitsigns")

        local function nmap(lhs, rhs, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set("n", lhs, rhs, opts)
        end

        nmap("gn", function()
          gitsigns.nav_hunk("next")
        end, { desc = "Go to next hunk" })

        nmap("ge", function()
          gitsigns.nav_hunk("prev")
        end, { desc = "Go to prev hunk" })

        nmap("gq", gitsigns.reset_hunk, { desc = "Reset hunk" })
        nmap("gQ", gitsigns.reset_buffer, { desc = "Reset buffer" })

        nmap("gi", gitsigns.preview_hunk, { desc = "Preview hunk" })
        nmap("gI", gitsigns.preview_hunk_inline, { desc = "Preview hunk inline" })
      end,
    },
  },
}
