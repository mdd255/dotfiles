package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local preselect = require("config.features.preselect")

preselect.setup()

-- typed keys, as from the keyboard: mappings apply and the watcher sees them
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "mtx", false)
end

local function buffer(lines, cursor)
  press("<Esc>")
  preselect.clear()
  vim.cmd("enew!")
  vim.bo.buftype = ""
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, cursor or { 1, 0 })
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

H.test("w selects the word under the cursor, then the next one", function()
  buffer({ "one two three" })
  press("w")
  H.eq("one", preselect.text())
  press("w")
  H.eq("two", preselect.text())
end)

H.test("a count spans that many words", function()
  buffer({ "one two three" })
  press("2w")
  H.eq("one two", preselect.text())
end)

H.test("b selects backwards", function()
  buffer({ "one two three" }, { 1, 8 })
  press("b")
  H.eq("two", preselect.text())
  press("b")
  H.eq("one", preselect.text())
end)

H.test("w goes on to the next line", function()
  buffer({ "one", "", "two" })
  press("w")
  press("w")
  H.eq("two", preselect.text())
end)

H.test("l selects up to a character, . extends and , shrinks", function()
  buffer({ "ab-cd-ef-gh" })
  press("l-")
  H.eq("ab", preselect.text())
  press(".")
  H.eq("ab-cd", preselect.text())
  press(".")
  H.eq("ab-cd-ef", preselect.text())
  press(",")
  H.eq("ab-cd", preselect.text())
end)

H.test("L selects back up to a character, leaving out the one under the cursor", function()
  buffer({ "ab-cd-ef" }, { 1, 7 })
  press("L-")
  H.eq("e", preselect.text())
end)

H.test("d acts on the selection", function()
  buffer({ "one two" })
  press("w")
  press("d")
  H.eq({ " two" }, lines())
  H.eq(nil, preselect.text())
end)

H.test("a key that is not for the selection drops it, and gives the keys back", function()
  buffer({ "one two", "x" })
  press("w")
  press("j")
  H.eq(nil, preselect.text())
  H.eq("", vim.fn.maparg("d", "n"))
end)

H.test("a count or a register before an action keeps the selection", function()
  buffer({ "one two" })
  press("w")
  press('"ay')
  H.eq("one", vim.fn.getreg("a"))
end)

H.test("a Visual mapping that opts in gets the selection", function()
  preselect.accept("gpb")
  local mode
  vim.keymap.set({ "n", "x" }, "gpb", function()
    mode = vim.fn.mode()
  end)
  buffer({ "one two" })
  press("w")
  press("gpb")
  H.eq("v", mode)
end)

H.done()
