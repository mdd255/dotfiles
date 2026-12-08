-- LazyVim defaults that are intentionally turned off.
return {
  -- colorschemes (custom theme lives in colorscheme.lua)
  { "folke/tokyonight.nvim", enabled = false },
  { "catppuccin/nvim", enabled = false },

  -- UI
  { "akinsho/bufferline.nvim", enabled = false },
  { "folke/trouble.nvim", enabled = false },
  { "folke/todo-comments.nvim", enabled = false },

  -- editing / textobjects
  { "nvim-mini/mini.ai", enabled = false },
  { "nvim-treesitter/nvim-treesitter-textobjects", enabled = false },

  -- snippets
  { "rafamadriz/friendly-snippets", enabled = false },
}
