package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local editor = require("config.utils.editor")

H.test("the start of a word is past its underscores", function()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "const my_var = 1" })
  vim.api.nvim_win_set_cursor(0, { 1, 10 })
  editor.move_to_start_of_word()

  H.eq({ 1, 6 }, vim.api.nvim_win_get_cursor(0))
end)

H.done()
