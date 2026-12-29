-- Run from lazyvim/: nvim --headless -u NONE -l tests/terminal_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

vim.api.nvim_create_user_command("LualineRenameTab", function() end, { nargs = "*" })
vim.cmd("edit " .. vim.fn.tempname())

-- % and # reach the program untouched, not replaced by buffer names
require("config.utils.editor").term_cmd("printf '%s\\n' " .. vim.fn.shellescape("a%b#c!d"))

local function output()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end
vim.wait(2000, function()
  return output():find("a%b", 1, true) ~= nil
end)
assert(vim.bo.buftype == "terminal")
assert(output():find("a%b#c!d", 1, true), output())

-- closing an input box any other way counts as cancel
local input = require("config.utils.input")
local cancelled, answered = 0, 0
input.float_input("t", {
  on_cancel = function()
    cancelled = cancelled + 1
  end,
}, function()
  answered = answered + 1
end)
vim.api.nvim_win_close(0, true)
vim.wait(100)
assert(cancelled == 1 and answered == 0, "cancelled " .. cancelled)

print("terminal_spec: ok")
