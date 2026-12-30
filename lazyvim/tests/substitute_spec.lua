package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local form
package.loaded["config.utils.form"] = {
  form = function(spec)
    form = spec
  end,
}

local substitute = require("config.features.substitute")

H.test("the word under the cursor is found as text, punctuation included", function()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x = [.*]" })
  vim.api.nvim_win_set_cursor(0, { 1, 4 })
  local word = vim.fn.expand("<cword>")

  substitute.open(false)

  H.eq(word, vim.fn.matchstr("x = [.*]", form.fields[1].value))
end)

H.done()
