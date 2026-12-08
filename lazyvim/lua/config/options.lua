require("config.remote_clipboard").setup()
vim.g.maplocalleader = "t"
vim.opt.timeoutlen = 350
vim.opt.winborder = "rounded"
vim.opt.numberwidth = 1
vim.opt.swapfile = false
vim.opt.history = 10000
vim.opt.undolevels = 1000

-- Backup and undo configuration
local data_dir = vim.fn.stdpath("data")
local backup_dir, undo_dir = data_dir .. "/backup", data_dir .. "/undo"

for _, dir in ipairs({ backup_dir, undo_dir }) do
  if vim.fn.isdirectory(dir) == 0 then
    vim.fn.mkdir(dir, "p")
  end
end

vim.opt.backup = true
vim.opt.backupdir = backup_dir
vim.opt.undodir = undo_dir
vim.opt.undofile = true

vim.opt.mouse = ""
vim.opt.wrap = false
vim.g.diffview_active = false
vim.opt.spell = false
vim.opt.signcolumn = "yes"
vim.opt.statuscolumn = "%=%{v:relnum==0?v:lnum:v:relnum}%s"

vim.opt.fillchars = {
  diff = " ",
  fold = " ",
}

vim.opt.guicursor = "n-v:block-nCursor,i-ci-ve:ver25-iCursor,c:ver25-cCursor,t:block-tCursor,r-cr-o:hor20-nCursor"
