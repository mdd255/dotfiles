---@diagnostic disable: undefined-global
local keymap = require("config.utils.keymap")
local map = keymap.map

local function smart_resize(grow)
  local step = 3
  local cur = vim.fn.winnr()
  local has_h = vim.fn.winnr("h") ~= cur
  local has_l = vim.fn.winnr("l") ~= cur

  if has_h or has_l then
    vim.cmd((grow and "vertical resize +" or "vertical resize -") .. step)
  else
    vim.cmd((grow and "resize +" or "resize -") .. step)
  end
end

-- Core navigation and editing keymaps
map({
  -- Jump
  { "H", "<C-o>", { desc = "Jump backward" } },
  { "I", "<C-i>", { desc = "Jump forward" } },

  -- Tab nav
  { "N", "<cmd>tabprevious<cr>", { desc = "Previous tab" } },
  { "E", "<cmd>tabnext<cr>", { desc = "Next tab" } },

  -- Scroll
  { "m", "<C-d>", { desc = "Scroll down half page" } },
  { "M", "<C-u>", { desc = "Scroll up half page" } },

  -- Window nav
  { "<Leader>h", "<C-w>h", { desc = "To left win" } },
  { "<Leader>n", "<C-w>j", { desc = "To lower win" } },
  { "<Leader>e", "<C-w>k", { desc = "To upper win" } },
  { "<Leader>i", "<C-w>l", { desc = "To right win" } },

  -- Window resize (smart: vertical resize for vsplit, horizontal for split)
  {
    "<C-h>",
    function()
      smart_resize(false)
    end,
    { desc = "Shrink window" },
  },

  {
    "<C-i>",
    function()
      smart_resize(true)
    end,
    { desc = "Expand window" },
  },

  -- Split
  { "sn", "<cmd>split<cr>", { desc = "Split horizontally" } },
  { "se", "<cmd>vsplit<cr>", { desc = "Split vertically" } },

  -- Search nav
  { "<C-n>", "n", { modes = { "n", "x" }, desc = "Next search match" } },
  { "<C-e>", "N", { modes = { "n", "x" }, desc = "Previous search match" } },

  -- Misc
  { "V", "v$", { desc = "Visual to end of line" } },
  { "go", "%", { modes = { "n", "v" }, desc = "Goto matching pair" } },
  { "U", "<C-r>", { desc = "Redo" } },
  {
    "<Leader>q",
    function()
      -- a problem is several windows, which close together
      if not require("config.features.hackerrank.problem").close() then
        vim.cmd.quit()
      end
    end,
    { desc = "Close current window" },
  },
  { "ss", "<cmd>w<Cr>", { desc = "Save" } },
  { "<Leader>v", "V", { desc = "Visual line mode", silent = false } },
  { "0", "^" },
  { "<C-Esc>", "<C-\\><C-n>", { modes = { "t" }, desc = "Exit terminal mode" } },
  { "<Leader><Tab>", "<cmd>tabnew<Cr>", { desc = "Create new tab" } },
  { "<Leader>l", "<cmd>Lazy<Cr>", { desc = "Plugins manager" } },
  { "st", "<cmd>Inspect<Cr>", { desc = "Show current TS highlight" } },
  { "<Esc>", "<cmd>nohlsearch<Cr>", { desc = "Clear hlsearch", modes = { "n" } } },
  { "<S-BS>", "<C-w>", { modes = { "i" }, desc = "Delete word backward" } },

  -- vim edit register control
  { "p", "P", { modes = { "x" }, desc = "Paste without overwrite default register" } },

  -- fold overwrite (Normal only: Visual z adds cursors, see config/features/preselect)
  { "zz", "za", { modes = { "n" }, desc = "Toggle current fold" } },
  { "zn", "zj", { modes = { "n" }, desc = "Goto next fold" } },
  { "ze", "zk", { modes = { "n" }, desc = "Goto prev fold" } },
  { "za", "zr", { modes = { "n" }, desc = "Open all folds" } },
  { "zo", "zm", { modes = { "n" }, desc = "Close all folds" } },

  -- expand select
  -- built-in (nvim 0.12) treesitter node selection: `an` parent node, `in` child node
  { "<Tab>", "van", { modes = { "n" }, remap = true, desc = "Expand selection" } },
  { "<Tab>", "an", { modes = { "x" }, remap = true, desc = "Expand selection" } },
  { "<S-Tab>", "in", { modes = { "x" }, remap = true, desc = "Shrink selection" } },
})

vim.cmd("nnoremap T :LualineRenameTab ")
vim.cmd("nnoremap <Cr> :")

vim.cmd("nnoremap sh :!")

-- si: substitute form, see config/features/substitute
map({
  {
    "si",
    function()
      require("config.features.substitute").open(vim.fn.mode():match("[vV\22]") ~= nil)
    end,
    { modes = { "n", "x" }, desc = "Substitute form", selection = true },
  },
})
