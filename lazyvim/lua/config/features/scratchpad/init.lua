---@diagnostic disable: undefined-global
-- <C-Cr> in a claudecode terminal opens a scratch float; <C-Cr> again pastes it back.
local keymap = require("config.utils.keymap")

local M = {}

---@param group integer augroup for the FileType autocmd
function M.setup(group)
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "claudecode",
    callback = function(ev)
      keymap.map("<C-Cr>", function()
        Snacks.scratch()

        vim.schedule(function()
          vim.opt_local.ft = "text"
          vim.opt_local.number = false
          vim.opt_local.statuscolumn = ""

          local buf = vim.api.nvim_get_current_buf()
          vim.b[buf].completion = false -- no blink completion in the scratchpad

          local function accept_scratch()
            vim.cmd("%y+")
            vim.cmd("close")

            vim.schedule(function()
              vim.api.nvim_paste(vim.fn.getreg("+"), true, -1)
            end)
          end

          local map_opts = { buffer = buf, nowait = true }
          keymap.map("<C-Cr>", accept_scratch, vim.tbl_extend("force", map_opts, { modes = { "i", "n" } }))

          keymap.map("<Leader>q", function()
            vim.cmd("close")
          end, vim.tbl_extend("force", map_opts, { modes = "n" }))
        end)
      end, { modes = "t", buffer = ev.buf, desc = "Open scratch float from terminal" })
    end,
  })
end

return M
