-- Run from lazyvim/: nvim --headless -u NONE -l tests/form_spec.lua
-- Drives utils/form.lua with real keys in a child nvim.
local child = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "-u", "NONE" }, { rpc = true })

local function lua(code, ...)
  return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
end

local function keys(input)
  vim.rpcrequest(child, "nvim_input", input)
  vim.wait(60)
  lua("return 1")
end

local function eq(got, want, label)
  assert(vim.deep_equal(got, want), ("%s: got %s, want %s"):format(label, vim.inspect(got), vim.inspect(want)))
end

lua(
  [[
  vim.o.columns, vim.o.lines = 120, 40
  vim.opt.rtp:prepend(...)
  package.path = ... .. "/lua/?.lua;" .. ... .. "/lua/?/init.lua;" .. package.path
]],
  vim.fn.getcwd()
)

local function open(body)
  lua(
    [[
    _G.result, _G.closed = nil, 0
    require("config.utils.form").form({
      fields = {
        { key = "one", label = "One", items = { "alpha", { word = "beta", menu = "second" }, "gamma" } },
        { key = "many", label = "Many", compact = true, items = function(cb) cb({ "ann", "bob" }) end },
        { key = "need", label = "Need", required = true },
      },
      body = ... and { hint = "body" } or nil,
      on_submit = function(d) _G.result = d end,
      on_close = function() _G.closed = _G.closed + 1 end,
    })
  ]],
    body or false
  )
  vim.wait(60)
end

-- every float except the form: the completion menu, as text plus highlight marks
local function menu()
  return lua([[
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local cfg = vim.api.nvim_win_get_config(w)
      if cfg.relative ~= "" and cfg.focusable == false then
        local buf = vim.api.nvim_win_get_buf(w)
        local marks = {}
        for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
          table.insert(marks, { m[2], m[3], m[4].end_col or -1, m[4].hl_group or m[4].line_hl_group })
        end
        table.sort(marks, function(a, b) return vim.inspect(a) < vim.inspect(b) end)
        return { lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false), marks = marks,
          at = { cfg.row, cfg.col, cfg.width, cfg.height } }
      end
    end
    return false
  ]])
end

local function line()
  return lua("return vim.api.nvim_get_current_line()")
end

local function row()
  return lua("return vim.api.nvim_win_get_cursor(0)[1]")
end

local seen = {}
local function record(label)
  table.insert(seen, { label, menu(), line(), row() })
end

open()
eq(menu(), false, "no menu before typing")

keys("<Tab>")
eq(#menu().lines, 3, "tab opens the full list")
record("full")
keys("<Tab>")
eq(line(), "alpha", "first tab inserts the first entry")
keys("<Tab>")
eq(line(), "beta", "next entry")
record("second")
keys("<S-Tab>")
keys("<S-Tab>")
eq(line(), "gamma", "previous wraps to the bottom")
keys("<C-u>")
keys("et")
eq(#menu().lines, 1, "typed filter")
record("filtered")
keys("<CR>")
eq(row(), 2, "accept moves to the next field")
eq(menu(), false, "accept closes the menu")

keys("a")
keys("<CR>")
eq(line(), "ann,", "compact accept appends a comma")
keys("<Tab>")
record("compact rest")
eq(#menu().lines, 1, "chosen entries are dropped")
keys("<CR>")
eq(line(), "ann,bob,", "compact second entry")

keys("<C-n>")
eq(row(), 3, "next field")
keys("<CR>")
eq(lua("return _G.result"), vim.NIL, "required field blocks submit")
eq(row(), 3, "stays on the required field")
keys("<BS>")
eq(row(), 3, "backspace never joins fields")
keys("v<C-CR>")
eq(lua("return _G.result"), { one = "beta", many = "ann,bob,", need = "v" }, "submit")
eq(lua("return _G.closed"), 1, "on_close once")

-- the menu goes away with the cursor's row, with Insert mode and with the form
open(true)
keys("<Tab>")
keys("<Down>")
eq(menu(), false, "leaving the row closes the menu")
keys("<C-e><Tab>")
keys("<Esc>")
eq(menu(), false, "leaving insert closes the menu")
keys("a<Tab>")
keys("<C-CR>")
eq(menu(), false, "submit closes the menu")

vim.fn.jobstop(child)

-- FORM_DUMP=path writes what the menu looked like, to compare two versions of the code
local dump = os.getenv("FORM_DUMP")
if dump then
  vim.fn.writefile(vim.split(vim.inspect(seen), "\n"), dump)
end
print("form_spec: ok")
