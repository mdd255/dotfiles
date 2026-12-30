package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local form_model = require("config.utils.form_model")

local warned = {}
vim.notify = function(msg)
  warned[#warned + 1] = msg
end

-- the window the model works on, without one
local function fake_view(lines)
  local view = { rows = lines, row = 1, col = #lines[1], closed = false, inserting = true, focused = true }
  local menu = {}

  view.menu = {
    show = function(_, _, _, matches, sel)
      menu.words = vim.tbl_map(function(m)
        return m.word
      end, matches)
      menu.sel = sel
    end,
    select = function(sel)
      menu.sel = sel
    end,
    close = function()
      menu.words = nil
    end,
  }
  view.words = function()
    return menu.words
  end
  view.lines = function()
    return vim.deepcopy(view.rows)
  end
  view.cursor = function()
    return view.row, view.col
  end
  view.set_cursor = function(row, col)
    view.row, view.col = row, col
  end
  view.set_line = function(row, text, col)
    view.rows[row], view.row, view.col = text, row, col
  end
  view.goto_row = function(row)
    view.row, view.col = row, #view.rows[row]
  end
  view.is_focused = function()
    return view.focused
  end
  view.is_inserting = function()
    return view.inserting
  end
  view.redraw = function() end
  view.close = function()
    view.closed = true
  end

  --- What typing does: the text changes, the cursor ends up behind it.
  view.type = function(text)
    view.rows[view.row], view.col = text, #text
  end

  return view
end

local function form(fields, over, lines)
  warned = {}
  local opts = vim.tbl_extend("force", { fields = fields }, over or {})

  if not lines then
    lines = vim.tbl_map(function(f)
      return f.value or ""
    end, fields)

    if opts.body then
      vim.list_extend(lines, { "", "" })
    end
  end

  local view = fake_view(lines)

  return form_model.new(opts, view), view
end

local function typed(model, view, text)
  view.type(text)
  model.typed()
  H.flush()
end

H.test("data is trimmed, lists lose stray commas, the body keeps its lines", function()
  local model = form(
    { { key = "name" }, { key = "tags", kind = "list" } },
    { body = {} },
    { " x ", ",a, b,,", "", "one", "two", "" }
  )

  H.eq({ name = "x", tags = "a,b", body = "one\ntwo" }, model.data())
end)

H.test("a text value is kept as typed, and only spaces fill a required one", function()
  local submitted
  local model = form(
    { { key = "find", label = "Find", kind = "text", required = true }, { key = "with", kind = "text" } },
    {
      on_submit = function(d)
        submitted = d
      end,
    },
    { "  ", ", " }
  )

  model.submit()
  H.flush()

  H.eq({ find = "  ", with = ", " }, submitted)
end)

H.test("an empty required field blocks the submit and gets the cursor", function()
  local submitted
  local model, view = form({ { key = "a", value = "1" }, { key = "b", label = "B", required = true } }, {
    on_submit = function(d)
      submitted = d
    end,
  })

  model.submit()
  H.flush()

  H.eq({ 2, false }, { view.row, view.closed })
  H.eq({ "B is required" }, warned)
  H.eq(nil, submitted)

  view.type("2")
  model.submit()
  H.flush()
  H.eq({ a = "1", b = "2" }, submitted)
  H.eq(true, view.closed)
end)

H.test("next and previous field wrap, and pass over the divider", function()
  local model, view = form({ { key = "a" }, { key = "b" } }, { body = {} })
  local seen = {}

  for _ = 1, 3 do
    model.cycle(1)
    seen[#seen + 1] = view.row
  end

  model.cycle(-1)
  seen[#seen + 1] = view.row

  H.eq({ 2, 4, 1, 4 }, seen)
end)

H.test("a cursor that lands on the divider moves on in the same direction", function()
  local model, view = form({ { key = "a" }, { key = "b" } }, { body = {} })

  view.row = 2
  model.moved()
  view.row = 3
  model.moved()
  H.eq(4, view.row)

  view.row = 3
  model.moved()
  H.eq(2, view.row)
end)

H.test("field rows cannot be joined or removed", function()
  local model, view = form({ { key = "a", value = "xy" } }, { body = {} }, { "xy", "", "body", "more" })

  view.col = 0
  H.eq({ true, false }, { model.locked(false), model.locked(true) })
  view.col = 2
  H.eq({ false, true }, { model.locked(false), model.locked(true) })
  view.row, view.col = 4, 0
  H.eq(false, model.locked(false))
end)

H.test("typing suggests, and accepting goes on to the next field", function()
  local model, view = form({ { key = "a", items = { "alpha", "beta" } }, { key = "b" } })

  typed(model, view, "al")
  H.eq({ "alpha" }, view.words())

  H.eq(true, model.enter())
  H.eq({ "alpha", 2 }, { view.rows[1], view.row })
  H.eq(nil, view.words())
end)

H.test("accepting a list entry stays for the next one", function()
  local model, view = form({ { key = "tags", kind = "list", items = { "alpha", "beta" } } })

  typed(model, view, "al")
  model.enter()

  H.eq({ "alpha,", 1, false }, { view.rows[1], view.row, view.closed })
end)

H.test("tab opens the whole list, then walks it", function()
  local model, view = form({ { key = "a", items = { "alpha", "beta" } } })

  model.tab(1)
  H.flush()
  H.eq({ "alpha", "beta" }, view.words())
  model.tab(1)
  H.eq("alpha", view.rows[1])
  model.tab(1)
  H.eq("beta", view.rows[1])
  model.tab(-1)
  H.eq("alpha", view.rows[1])
end)

H.test("enter submits from the last field, and adds a line in the body", function()
  local model, view = form({ { key = "a" } })

  H.eq(true, model.enter())
  H.eq(true, view.closed)

  local with_body, body_view = form({ { key = "a" } }, { body = {} })
  body_view.row = 3
  H.eq(false, with_body.enter())
end)

local function slow_items(depends)
  local pending = {}

  return {
    key = "branch",
    depends = depends,
    items = function(cb, data)
      pending[#pending + 1] = { cb = cb, data = data }
    end,
  },
    pending
end

H.test("items that arrive after the cursor moved on are not shown", function()
  local field, pending = slow_items()
  local model, view = form({ field, { key = "b" } })

  typed(model, view, "ma")
  model.cycle(1)
  pending[1].cb({ "main" })
  H.flush()

  H.eq(nil, view.words())
end)

H.test("a source is asked once, and answers what is typed by then", function()
  local field, pending = slow_items()
  local model, view = form({ field })

  typed(model, view, "m")
  typed(model, view, "ma")
  pending[1].cb({ "main", "mob" })
  H.flush()

  H.eq(1, #pending)
  H.eq({ "main" }, view.words())
end)

H.test("a changed dependency asks again and the stale answer is dropped", function()
  local field, pending = slow_items({ "target" })
  local model, view = form({ { key = "target", value = "x" }, field })

  view.row, view.col = 2, 0
  model.complete(true)
  view.rows[1] = "y"
  model.complete(true)
  pending[2].cb({ "new" })
  pending[1].cb({ "old" })
  H.flush()

  H.eq("y", pending[2].data.target)
  H.eq({ "new" }, view.words())
end)

H.test("no answer is no menu", function()
  local field, pending = slow_items()
  local model, view = form({ field })

  typed(model, view, "m")
  pending[1].cb(nil)
  H.flush()

  H.eq(nil, view.words())
end)

H.test("typing reports the change once, and not for text already seen", function()
  local seen = {}
  local model, view = form({ { key = "a" } }, {
    on_change = function(d)
      seen[#seen + 1] = d.a
    end,
  })

  typed(model, view, "x")
  typed(model, view, "x")

  H.eq({ "x" }, seen)
end)

H.test("deleting a field row only clears it; a body line is left to the window", function()
  local model, view = form({ { key = "a", value = "xy" } }, { body = {} }, { "xy", "", "body", "more" })

  H.eq(true, model.delete_row())
  H.eq({ "", "", "body", "more" }, view.rows)

  view.row = 4
  H.eq(false, model.delete_row())
  H.eq("more", view.rows[4])
end)

local function submit(fields)
  local got
  local model, view = form(fields, {
    on_submit = function(data)
      got = data
    end,
  })

  model.submit()
  vim.wait(50)

  return got, view
end

H.test("a choice that is not one of its items keeps the form open", function()
  local got, view = submit({ { key = "base", label = "Base", value = "mai", items = { "main", "dev" } } })

  H.eq(nil, got)
  H.eq(false, view.closed)
  H.eq("Base: no such choice: mai", warned[#warned])
end)

H.test("a choice is submitted as its item is written", function()
  H.eq({ s = "solved" }, (submit({ { key = "s", value = "Solved", items = { "solved" } } })))
end)

H.test("a choice waits for items that are still loading", function()
  local function items(cb)
    cb({ { word = "main" } })
  end

  H.eq(nil, (submit({ { key = "b", label = "B", value = "x", items = items } })))
  H.eq({ b = "main" }, (submit({ { key = "b", value = "main", items = items } })))
end)

H.test("text, lists, empty choices and unknown item sets are not checked", function()
  local got = submit({
    { key = "t", value = "x", kind = "text", items = { "a" } },
    { key = "l", value = "x", kind = "list", items = { "a" } },
    { key = "e", value = "", items = { "a" } },
    { key = "n", value = "x" },
    {
      key = "f",
      value = "x",
      items = function(cb)
        cb(nil)
      end,
    },
  })

  H.eq({ t = "x", l = "x", e = "", n = "x", f = "x" }, got)
end)

H.test("a choice with no items to choose from is refused", function()
  local got = submit({
    {
      key = "base",
      label = "Base",
      value = "x",
      items = function(cb)
        cb({})
      end,
    },
  })

  H.eq(nil, got)
  H.eq("Base: no such choice: x", warned[#warned])
end)

H.test("completing while the submit waits for items does not drop the submit", function()
  local answer, got
  local model, view = form({
    {
      key = "b",
      value = "main",
      items = function(cb)
        answer = cb
      end,
    },
  }, {
    on_submit = function(data)
      got = data
    end,
  })

  model.submit()
  model.complete(true)
  answer({ "main" })
  vim.wait(50)

  H.eq({ b = "main" }, got)
  H.eq(true, view.closed)
end)

H.done()
