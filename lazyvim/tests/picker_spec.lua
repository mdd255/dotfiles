-- Run from lazyvim/: nvim --headless -u NONE -l tests/picker_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local opened, notes = nil, {}
package.loaded["snacks"] = {
  picker = {
    pick = function(opts)
      opened = opts
    end,
  },
}
package.loaded["config.utils.layout"] = {
  custom_layout = function(opts)
    return opts
  end,
}
vim.notify = function(msg)
  table.insert(notes, msg)
end

local cache = require("config.cache")
local cached_picker = require("config.utils.picker").cached_picker

local function flush()
  vim.wait(20)
end

local results, asked, chosen = {}, {}, nil
local resource = cache.resource({
  name = "things",
  ttl = 1000,
  key = function(f)
    return f.name
  end,
  fetch = function(callback, _, filter)
    table.insert(asked, filter.name)
    callback(table.remove(results, 1))
  end,
})

local open = cached_picker({
  name = "things",
  notify = {},
  resource = resource,
  filters = { { name = "a" }, { name = "b" } },
  title = "Things",
  layout = {},
  multi = true,
  items = function(data)
    return data
  end,
  format = function() end,
  on_confirm = function(choice)
    chosen = choice
  end,
})

local refreshed = 0
local picker = {
  close = function() end,
  refresh = function()
    refreshed = refreshed + 1
  end,
  selected = function()
    return {}
  end,
  current = function()
    return "current"
  end,
}

-- failure: warns and opens nothing
results = {}
open()
flush()
assert(opened == nil)
assert(notes[1] == "Loading things..." and notes[2]:match("^No data"))

cache.now = function()
  return 10 ^ 9
end
results = { { 1 } }
open()
flush()
assert(opened.finder()[1] == 1)
assert(opened.layout.title[1][1] == "Things · a")

-- refresh refetches and repopulates
results = { { 2 } }
opened.actions.refresh(picker)
flush()
assert(opened.finder()[1] == 2 and refreshed == 1)

-- multi confirm falls back to the current item
opened.confirm(picker)
flush()
assert(chosen[1] == "current")

-- the filter is remembered across reopens
results = { { 3 } }
opened.actions.cycle_filter(picker)
flush()
assert(opened.layout.title[1][1] == "Things · b")
open()
flush()
assert(opened.layout.title[1][1] == "Things · b" and asked[#asked] == "b")

-- menu_picker with multi: owns the keys, the fallback and close-then-continue
local menu_picker = require("config.utils.picker").menu_picker
local got, closed, marked, selected, current = nil, 0, 0, {}, "cursor"
local list = {
  close = function()
    closed = closed + 1
  end,
  selected = function()
    return selected
  end,
  current = function()
    return current
  end,
  list = {
    select = function()
      marked = marked + 1
    end,
  },
  input = { win = { buf = vim.api.nvim_create_buf(false, true) } },
}

menu_picker({ "x", "y" }, function(choice)
  got = choice
end, { multi = true, layout = { title = "T", width = 0.3 } })
assert(vim.deep_equal(opened.multi, { "confirm" }), vim.inspect(opened.multi))
assert(opened.win.input.keys["<Tab>"][1] == "select_and_clear")
assert(vim.deep_equal(opened.layout, { title = "T", width = 0.3 }), "layout passed through: " .. vim.inspect(opened.layout))

vim.api.nvim_buf_set_lines(list.input.win.buf, 0, -1, false, { "typed" })
opened.actions.select_and_clear(list)
assert(marked == 1 and vim.api.nvim_buf_get_lines(list.input.win.buf, 0, -1, false)[1] == "")

selected = { "x", "y" }
opened.confirm(list)
assert(got == nil, "continues only after the picker closed")
flush()
assert(closed == 1 and vim.deep_equal(got, { "x", "y" }))

got, selected = nil, {}
opened.confirm(list)
flush()
assert(vim.deep_equal(got, { "cursor" }))

got, current = nil, nil
opened.confirm(list)
flush()
assert(got == nil, "nothing to hand on")

print("picker_spec: ok")
