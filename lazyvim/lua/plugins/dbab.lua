local function DB()
  vim.cmd("Dbab")
  vim.cmd("LualineRenameTab DB")
end

return {
  -- mdd255/dbab.nvim is the intended fork (blink-cmp's "zerochae/dbab.nvim" dep resolves to it by name)
  "mdd255/dbab.nvim",
  lazy = true,
  keys = {
    { "<Leader>d", DB, { desc = "Open DB" } },
  },
  config = function()
    require("dbab").setup({
      connections = {
        { name = "redis.local", url = "redis://localhost:6379" },
        { name = "bor.local", url = "postgres://postgres:postgres@localhost:5432/bor-api" },
        { name = "bor.staging", url = "$BOR_PSQL_STAGING" },
        { name = "bor.prod", url = "$BOR_PSQL_PROD" },
        { name = "iri.local", url = "postgres://postgres:postgres@localhost:5432/roofing_local" },
        { name = "iri.staging", url = "$IRI_PSQL_STAGING" },
      },
      layout = "classic",
      sidebar = {
        width = 0.25,
        use_brand_icon = true,
        show_system_schemas = false,
      },
      history = {
        show = false,
        width = 0.25,
      },
      editor = {
        height = 0.25,
      },
      redis = {
        command = "rdcli",
      },
      result = {
        show_line_numbers = false,
        style = "vertical",
        header_align = "full",
        height = 1,
      },
      keymaps = {
        execute = "<Cr>",
        close = "<Leader>q",
        sidebar = {
          new_query = "N",
        },
        editor = {
          next_tab = "tn",
          prev_tab = "te",
          close_tab = "tq",
        },
        result = {
          scroll_down = "m",
          scroll_up = "M",
        },
      },
    })
  end,
}
