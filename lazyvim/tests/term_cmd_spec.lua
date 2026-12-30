package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local editor = require("config.utils.editor")

vim.api.nvim_create_user_command("LualineRenameTab", function() end, { nargs = "*" })

H.test("reports the job's exit, also when the command fails", function()
  local exited = 0

  editor.term_cmd({ "false" }, {
    on_exit = function()
      exited = exited + 1
    end,
  })
  vim.wait(2000, function()
    return exited > 0
  end)

  H.eq(1, exited)
end)

H.test("runs in the given directory", function()
  local dir = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h"))
  local out = dir .. "/pwd.txt"
  local done = false

  editor.term_cmd({ "sh", "-c", "pwd > " .. out }, {
    cwd = dir,
    on_exit = function()
      done = true
    end,
  })
  vim.wait(2000, function()
    return done
  end)

  H.eq({ dir }, vim.fn.readfile(out))
end)

H.done()
