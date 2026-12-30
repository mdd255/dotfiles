package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local substitution = require("config.features.substitute.substitution")

local LINES = { "Foo foo FOO", "a/b a\\/b", "foo Foo", "nothing" }

--- The buffer with every highlighted match replaced, and the buffer :s leaves.
local function both(values, first, last)
  local made = substitution.new(values, first, last)
  local buf = vim.api.nvim_create_buf(false, true)

  vim.api.nvim_set_current_buf(buf)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, LINES)

  -- search() honours everything matchadd() does, line ranges included
  local shown = vim.deepcopy(LINES)
  local matches = {}

  vim.fn.cursor(1, 1)
  local flags = "cW"

  while true do
    local from = vim.fn.searchpos(made.pattern, flags)

    if from[1] == 0 then
      break
    end

    local to = vim.fn.searchpos(made.pattern, "ceW")

    matches[#matches + 1] = { line = from[1], from = from[2], to = to[2] }
    flags = "W"
  end

  for i = #matches, 1, -1 do
    local m = matches[i]
    local line = shown[m.line]

    shown[m.line] = line:sub(1, m.from - 1) .. "_" .. line:sub(m.to + 1)
  end

  vim.cmd(made.command)

  return shown, vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function agree(find, flags, first, last)
  local shown, replaced = both({ find = find, replace = "_", flags = flags }, first, last)

  H.eq(shown, replaced)
  assert(not vim.deep_equal(replaced, LINES), "nothing matched " .. find)
end

for _, case in ipairs({
  { false, false },
  { true, false },
  { true, true },
}) do
  local name = ("ignorecase=%s smartcase=%s"):format(case[1], case[2])

  H.test("highlights what is replaced, " .. name, function()
    vim.o.ignorecase, vim.o.smartcase = case[1], case[2]

    for _, find in ipairs({ "foo", "Foo" }) do
      for _, flags in ipairs({ "g", "gi", "gI" }) do
        agree(find, flags)
      end
    end
  end)
end

H.test("keeps to the selected lines", function()
  agree("foo", "g", 3, 4)
end)

H.test("a slash is text, typed bare or escaped", function()
  agree("a/b", "g")
  agree("a\\/b", "g")
end)

H.test("the replacement may hold a slash", function()
  local _, replaced = both({ find = "nothing", replace = "x/y", flags = "g" })
  H.eq("x/y", replaced[4])
end)

H.done()
