---@diagnostic disable: undefined-global
-- The Claude terminal: opening it for a directory, and its scratchpad. In it, <C-Cr> opens a
-- scratch float and <C-Cr> again pastes the text back.
local editor = require("config.utils.editor")
local keymap = require("config.utils.keymap")

local M = {}

-- what marks a terminal as Claude's: the scratchpad key, the statusline and chrome go by it
local FILETYPE = "claudecode"

--- The launcher for a directory: some projects have their own.
---@param cwd string
function M.command(cwd)
  local path = cwd:lower() .. "/"

  if path:find("/abd/", 1, true) then
    return "claude-abd"
  elseif path:find("/accelerator-app/", 1, true) then
    return "claude-app"
  end

  return "claude"
end

--- Open Claude in a new tab.
function M.open()
  editor.term_cmd({ M.command(vim.fn.getcwd()) })
  local buf = vim.api.nvim_get_current_buf()

  vim.schedule(function()
    vim.bo[buf].filetype = FILETYPE
  end)
end

---@param group integer augroup for the FileType autocmd
function M.setup(group)
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = FILETYPE,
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
