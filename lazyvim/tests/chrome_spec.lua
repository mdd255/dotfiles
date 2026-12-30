package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local chrome = require("config.utils.chrome")

vim.o.signcolumn, vim.o.statuscolumn = "yes", "%l"

local function window(ft)
  vim.cmd("enew!")
  vim.bo.filetype = ft
  return vim.api.nvim_get_current_win()
end

local function gutter(win)
  return { vim.wo[win].number, vim.wo[win].relativenumber, vim.wo[win].signcolumn, vim.wo[win].statuscolumn }
end

local NONE = { false, false, "no", "" }

H.test("the filetype decides, and a later buffer gets its gutter back", function()
  local win = window("mason")
  chrome.apply(win)
  H.eq(NONE, gutter(win))

  window("lua")
  chrome.apply(win)
  H.eq({ true, true, "yes", "%l" }, gutter(win))
  H.eq(true, vim.wo[win].cursorline)

  chrome.leave(win)
  H.eq({ false, false }, { vim.wo[win].relativenumber, vim.wo[win].cursorline })
end)

H.test("a buffer marked bare stays bare when entered, and only that buffer", function()
  local win = window("markdown")
  chrome.bare(win)
  H.eq(NONE, gutter(win))
  chrome.apply(win)
  H.eq(NONE, gutter(win))

  window("markdown")
  chrome.apply(win)
  H.eq(true, vim.wo[win].number)
end)

H.test("a bare tab has no gutter, and other tabs are not affected", function()
  vim.cmd("tabnew")
  local tab, win = vim.api.nvim_get_current_tabpage(), window("lua")

  chrome.bare_tab(tab)
  chrome.apply(win)
  H.eq(NONE, gutter(win))

  vim.cmd("tabprevious")
  local other = window("lua")
  chrome.apply(other)
  H.eq(true, vim.wo[other].number)
end)

H.test("floats are left alone", function()
  local win = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, {
    relative = "editor",
    row = 1,
    col = 1,
    width = 5,
    height = 1,
  })
  vim.wo[win].number = true

  chrome.apply(win)
  H.eq(true, vim.wo[win].number)
end)

H.done()
