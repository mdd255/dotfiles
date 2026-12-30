package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local ran
package.loaded["config.utils.editor"] = {
  term_cmd = function(argv)
    ran = argv
    vim.cmd("enew")
  end,
}

local claude = require("config.features.claude")

H.test("the command is picked by the directory, the folder itself included", function()
  H.eq("claude", claude.command("/home/x/code/app"))
  H.eq("claude-abd", claude.command("/home/x/Projects/ABD"))
  H.eq("claude-abd", claude.command("/home/x/Projects/abd/api"))
  H.eq("claude-app", claude.command("/home/x/accelerator-app"))
  H.eq("claude", claude.command("/home/x/abdomen"))
end)

H.test("opening marks the terminal, which gives it the scratchpad key", function()
  claude.setup(vim.api.nvim_create_augroup("t", {}))
  claude.open()
  local buf = vim.api.nvim_get_current_buf()
  H.flush()

  H.eq({ claude.command(vim.fn.getcwd()) }, ran)
  H.eq("claudecode", vim.bo[buf].filetype)
  H.eq("Open scratch float from terminal", vim.fn.maparg("<C-CR>", "t", false, true).desc)
end)

H.done()
