local color = require("config.color")

local hi = {
  black = color.black,
  cyan = color.cyan,
  yellow = color.yellow,
  orange = color.orange,
  white = color.white,
  purple = color.purple,
  blue = color.blue,
  red = color.red,
  light_red = color.light_red,
  green = color.green,
  gray = color.gray,
  dark_gray = color.dark_gray,
  cursorline = color.dark_gray,
  comment = color.gray,
  light_blue = color.light_blue,
}

return {
  {
    "olimorris/onedarkpro.nvim",
    config = function()
      require("onedarkpro").setup({
        colors = {
          dark_gray = color.dark_gray,
          light_blue = color.light_blue,
          gray = color.gray,
          blue = color.blue,
          cyan = color.cyan,
          black = color.black,
          orange = color.orange,
          white = color.white,
          purple = color.purple,
          yellow = color.yellow,
          red = color.red,
          light_red = color.light_red,
          green = color.green,
          float_bg = color.black,
          bg_statusline = color.black,
          bg = color.black,
          comment = color.gray,
          git_add = color.green,
          git_change = color.orange,
          git_delete = color.red,
          git_hunk_add = color.green,
          git_hunk_delete = color.red,
          git_hunk_change = color.orange,
          diff_delete = color.red,
          diff_add = color.green,
          diff_change = color.orange,
          diff_text = color.cyan,
          highlight = color.orange,
          git_hunk_add_inline = color.green,
          git_hunk_delete_inline = color.red,
          git_hunk_change_inline = color.orange,
          virtual_text_hint = color.cyan,
          virtual_text_error = color.red,
          virtual_text_warning = color.yellow,
          virtual_text_information = color.blue,
          cursorline = color.dark_gray,
          selection = color.dark_gray,
          color_column = color.dark_gray,
          fold = color.dark_gray,
          fg_gutter_inactive = color.white,
          fg = color.white,
          line_number = color.gray,
          inlay_hint = color.dark_gray,
          indentline = color.dark_gray,
          fg_gutter = color.gray,
        },
        highlights = {
          -- Treesitter
          ["@punctuation.delimiter"] = { fg = hi.yellow },
          ["@punctuation.special"] = { fg = hi.blue },
          -- rainbow-delimiters overrides bracket highlights per nesting level
          RainbowDelimiterRed = { fg = hi.red },
          RainbowDelimiterYellow = { fg = hi.yellow },
          RainbowDelimiterBlue = { fg = hi.blue },
          RainbowDelimiterOrange = { fg = hi.orange },
          RainbowDelimiterGreen = { fg = hi.green },
          RainbowDelimiterViolet = { fg = hi.purple },
          RainbowDelimiterCyan = { fg = hi.cyan },
          ["@operator"] = { fg = hi.yellow },
          ["@lsp.type.function.typescript"] = { fg = hi.purple },
          ["@type.property.typescript"] = { fg = hi.light_blue },
          ["@lsp.type.class"] = { fg = hi.blue },
          ["@boolean"] = { fg = hi.purple },
          ["@variable.member"] = { fg = hi.orange },

          -- Vim
          Type = { fg = hi.blue },
          DiagnosticUnderlineError = { underline = true },
          DiagnosticUnderlineInfo = { underline = true },
          DiagnosticUnderlineWarn = { underline = true },
          DiagnosticUnderlineHint = { underline = true },
          SpellBad = { underline = true },
          SpellCap = { underline = true },
          SpellRare = { underline = true },
          SpellLocal = { underline = true },
          Visual = { bg = color.dark_blue }, -- also w/b/l selections and multicursors
          CursorLineNr = { fg = hi.blue, bg = hi.black },
          CursorColumn = { bg = hi.dark_gray },
          IblWhitespace = { fg = hi.dark_gray },
          WinSeparator = { fg = hi.blue },

          -- LSP
          LspInlayHint = { fg = hi.comment },

          -- gitsigns & diffview
          GitSignsCurrentLineBlame = { bg = hi.black, fg = hi.comment },
          GitSignsAdd = { fg = hi.green },
          GitSignsChange = { fg = hi.orange },
          GitSignsDelete = { fg = hi.red },
          DiffAdd = { bg = "#0d4a1f" },
          DiffChange = { bg = "#2d2200" },
          DiffDelete = { bg = "#4d0e0e" },
          DiffText = { bg = "#1b6e32", bold = true },
          DiffviewDiffAdd = { bg = "#0d4a1f" },
          DiffviewDiffChange = { bg = "#2d2200" },
          DiffviewDiffDelete = { bg = "#4d0e0e" },
          DiffviewDiffText = { bg = "#1b6e32", bold = true },

          -- flash.nvim
          FlashLabel = { fg = hi.blue, bg = hi.black },
          FlashMatch = { fg = hi.gray, bg = hi.black },
          FlashCurrent = { fg = hi.gray, bg = hi.black },
          FlashLabelFirst = { fg = hi.red, bg = hi.black },
          FlashBackdrop = { fg = hi.gray, bg = hi.black },

          -- snacks
          SnacksIndent = { fg = hi.dark_gray },
          SnacksIndent1 = { fg = "#305777" },
          SnacksIndent2 = { fg = "#155d62" },
          SnacksIndent3 = { fg = "#44653c" },
          SnacksIndent4 = { fg = "#72603d" },
          SnacksIndent5 = { fg = "#684d33" },
          SnacksIndent6 = { fg = "#694575" },
          SnacksIndentScope = { fg = "#437aa7" },
          SnacksPickerPrompt = { bg = hi.black, fg = hi.white },
          SnacksPickerListCursorLine = { bg = hi.dark_gray },
          SnacksPickerList = { fg = hi.gray },
          SnacksDashboardHeader = { fg = hi.blue },

          -- grugfar
          GrugFarResultsMatch = { bg = hi.gray, fg = hi.blue },
          GrugFarResultsPath = { fg = hi.red, underline = true, italic = true },

          -- scroll marks
          ScrollIndicator = { fg = hi.white },

          -- cursor (mode-based colors via guicursor)
          nCursor = { bg = color.red },
          -- the other cursors of multicursor.nvim, coloured like the real one
          MultiCursorCursor = { bg = color.red, fg = color.black },
          ConfigMcInsertCursor = { fg = color.green },
          iCursor = { bg = color.green },
          cCursor = { bg = color.orange },
          tCursor = { bg = color.green },

          -- dbab
          DbabString = { fg = color.green },
          DbabDateTime = { fg = color.blue },
          DbabBoolean = { fg = color.purple },
          DbabFK = { fg = color.orange },
          DbabHistoryRowEven = { bg = color.black },
          DbabHeader = { bg = color.gray },
        },
        options = {
          cursorline = false,
          transparency = true,
          terminal_colors = true,
          lualine_transparency = true,
          highlight_inactive_windows = false,
        },
      })
    end,
  },
  {
    "LazyVim/LazyVim",
    keys = false,
    opts = {
      colorscheme = "onedark_dark",
    },
  },
}
