-- nvim --headless -u NONE -l tests/flash_spec.lua   (from lazyvim/)
package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

-- a child Neovim, because typed keys only reach insert mode through its own input loop
local nvim = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "-u", "NONE" }, { rpc = true })

local function child(code, ...)
  return vim.rpcrequest(nvim, "nvim_exec_lua", code, { ... })
end

child(
  [[
  package.path = ... .. package.path

  -- flash itself is stood in for: the first jump takes the label, the second lands on `Target`
  package.loaded.flash = {
    jump = function(opts)
      if opts.search.max_length == 0 then
        opts.action(Target, {})
      else
        opts.action({}, { hide = function() end, results = {} })
      end
    end,
  }
]],
  package.path .. ";"
)

local function buffer(lines, cursor)
  vim.rpcrequest(nvim, "nvim_input", "<Esc>")
  child(
    [[
    local lines, cursor = ...
    vim.cmd("silent! only")
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, cursor)
  ]],
    lines,
    cursor or { 1, 0 }
  )
end

local function type_keys(keys)
  vim.rpcrequest(nvim, "nvim_input", keys)
end

local function lines(buf)
  return child("return vim.api.nvim_buf_get_lines(..., 0, -1, false)", buf or 0)
end

local function cursor()
  return child("return vim.api.nvim_win_get_cursor(0)")
end

local function act(op, pos, win)
  child(
    [[
    local op, pos, win = ...
    Target = { pos = pos, win = win or vim.api.nvim_get_current_win() }
    require("config.features.flash").text_object(op, "i")()
  ]],
    op,
    pos,
    win
  )
end

H.test("change types inside the brackets", function()
  buffer({ "x = f(foo)" })
  act("c", { 1, 5 })
  type_keys("NEW<Esc>")
  H.eq({ "x = f(NEW)" }, lines())
end)

H.test("change in another window types there", function()
  buffer({ "a(old)" })
  local other = child("return { vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf() }")
  child([[vim.cmd("new")]])
  act("c", { 1, 1 }, other[1])
  type_keys("NEW<Esc>")
  H.eq({ "a(NEW)" }, lines(other[2]))
end)

H.test("delete above the cursor keeps the cursor on its text", function()
  buffer({ "f({", "  a,", "  b,", "})", "last" }, { 5, 2 })
  act("d", { 1, 2 })
  H.eq("last", child("return vim.api.nvim_get_current_line()"))
  H.eq(2, cursor()[2])
end)

H.test("delete earlier on the cursor line keeps the cursor on its text", function()
  buffer({ "f(long) tail" }, { 1, 8 })
  act("d", { 1, 1 })
  H.eq({ "f() tail" }, lines())
  H.eq({ 1, 4 }, cursor())
end)

vim.fn.jobstop(nvim)
H.done()
