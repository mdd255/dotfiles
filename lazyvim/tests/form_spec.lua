package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local forms = require("config.utils.form")

local submitted, asked

local function open(values)
  submitted, asked = nil, 0

  forms.form({
    title = " T ",
    submit_label = "ok",
    fields = {
      {
        key = "name",
        label = "Name",
        value = values.name,
        required = true,
        items = function(cb)
          asked = asked + 1
          cb({ "alpha" })
        end,
      },
      { key = "tags", label = "Tags", value = values.tags, kind = "list" },
    },
    on_submit = function(data)
      submitted = data
    end,
  })
end

local function press(lhs)
  vim.fn.maparg(lhs, "n", false, true).callback()
  H.flush()
end

H.test("submits trimmed values, list fields without stray commas", function()
  open({ name = " alpha ", tags = ",a, b,," })
  press("<C-CR>")
  H.eq({ name = "alpha", tags = "a,b" }, submitted)
end)

H.test("an empty required field blocks the submit", function()
  open({ name = "" })
  press("<C-CR>")
  H.eq(nil, submitted)
  press("q")
end)

local function edited(keys, body)
  submitted = nil

  forms.form({
    title = " T ",
    submit_label = "ok",
    fields = { { key = "a", label = "A", value = "one" }, { key = "b", label = "B", value = "two" } },
    body = body,
    on_submit = function(data)
      submitted = data
    end,
  })
  vim.cmd("stopinsert")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })

  for _, k in ipairs(keys) do
    vim.cmd("normal " .. k)
    H.flush()
  end

  press("<C-CR>")

  return submitted
end

H.test("an added or joined line does not shift the values", function()
  for _, keys in ipairs({ { "oX" }, { "OX" }, { "J" }, { "yy", "p" }, { "dj" } }) do
    H.eq({ a = "one", b = "two" }, edited(keys))
  end
end)

H.test("a line added between the last field and the divider is taken back", function()
  H.eq({ a = "one", b = "two", body = "" }, edited({ "joX" }, {}))
end)

H.test("the body takes as many lines as typed", function()
  H.eq({ a = "one", b = "two", body = "x\ny" }, edited({ "4Gix", "oy" }, {}))
end)

local function pasted(value, paste)
  submitted = nil

  forms.form({
    title = " T ",
    submit_label = "ok",
    fields = { { key = "a", label = "A", value = value }, { key = "b", label = "B", value = "two" } },
    on_submit = function(data)
      submitted = data
    end,
  })
  vim.cmd("stopinsert")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  paste()
  H.flush()

  local cursor = vim.api.nvim_win_get_cursor(0)
  press("<C-CR>")

  return submitted, cursor
end

H.test("a pasted line with its newline lands in the field", function()
  local data, cursor = pasted("one", function()
    vim.api.nvim_buf_set_text(0, 0, 3, 0, 3, { " foo", "" })
  end)

  H.eq({ a = "one foo", b = "two" }, data)
  assert(cursor[1] == 1 and cursor[2] >= 6, vim.inspect(cursor))

  H.eq({ a = "foo", b = "two" }, (pasted("", function()
    vim.fn.setreg('"', "foo\n", "l")
    vim.cmd("normal! p")
  end)))
end)

H.done()
