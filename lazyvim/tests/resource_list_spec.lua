package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local picks, hidden, said = {}, {}, {}
package.loaded["snacks"] = {
  picker = {
    pick = function(opts)
      picks[#picks + 1] = opts
    end,
  },
  notifier = {
    hide = function(id)
      hidden[#hidden + 1] = id
    end,
  },
}
vim.notify = function(msg)
  said[#said + 1] = msg
end

local cache = require("config.cache")
local pickers = require("config.utils.picker")

local function fake_picker()
  local picker = { closed = false, refreshed = 0 }

  function picker:close()
    self.closed = true
  end

  function picker:refresh()
    self.refreshed = self.refreshed + 1
  end

  return picker
end

local function list(spec)
  picks, hidden, said = {}, {}, {}

  return pickers.resource_list(vim.tbl_extend("force", {
    name = "things",
    notify = {},
    title = "T",
    layout = {},
    items = function(data)
      return data
    end,
    format = function() end,
    on_confirm = function() end,
  }, spec))
end

local function cached(name)
  local fetches = 0
  local resource = cache.resource({
    name = name,
    label = name,
    ttl = 60000,
    fetch = function(callback)
      fetches = fetches + 1
      callback({ "a" })
    end,
  })

  local open = list({ source = pickers.cached(resource), filters = { { name = "All" }, { name = "None" } } })

  return open, function()
    return fetches
  end
end

H.test("stays open with nothing in it, so the filter can be cycled", function()
  local open = cached("empty")
  open()
  H.flush()
  H.eq(true, picks[1].show_empty)
end)

H.test("cycling the filter reopens the list under the next one", function()
  local open = cached("cycle")
  open()
  H.flush()
  picks[1].actions.cycle_filter(fake_picker())
  H.flush()
  H.eq("T · None", picks[2].layout.layout.title[1][1])
end)

H.test("refresh fetches again, and a list closed meanwhile is left alone", function()
  local answer
  local open = list({
    source = {
      load = function(_, on_data)
        answer = on_data
      end,
      refresh = function() end,
    },
  })
  open()
  answer({ "a" })

  local picker = fake_picker()
  picks[1].actions.refresh(picker)
  answer({ "b" })
  H.eq(1, picker.refreshed)

  picks[1].actions.refresh(picker)
  picker:close()
  answer({ "c" })
  H.eq(1, picker.refreshed)
end)

H.test("a source that cannot refresh gets no refresh key", function()
  local open = list({
    source = {
      load = function(_, on_data)
        on_data({})
      end,
    },
  })
  open()
  H.eq(nil, picks[1].win.input.keys["<C-k>"])
end)

H.test("a custom key closes the list, then runs", function()
  local ran
  local picker = fake_picker()
  local open = list({
    source = {
      load = function(_, on_data)
        on_data({})
      end,
    },
    keys = {
      {
        "<C-t>",
        desc = "Track",
        run = function()
          ran = picker.closed
        end,
      },
    },
  })
  open()

  for _, win in ipairs({ "input", "list" }) do
    local name = picks[1].win[win].keys["<C-t>"][1]
    ran = nil
    picks[1].actions[name](picker)
    H.flush()
    H.eq(true, ran)
  end
end)

H.test("the title can be made from what was loaded", function()
  local open = list({
    source = {
      load = function(_, on_data)
        on_data({ "a", "b" })
      end,
    },
    title = function(data)
      return #data .. " things"
    end,
  })
  open()
  H.eq("2 things", picks[1].layout.layout.title)
end)

H.test("says it is loading until the answer, good or bad", function()
  for _, outcome in ipairs({ "data", "failure" }) do
    local answer, fail
    local open = list({
      loading = "Loading things...",
      source = {
        load = function(_, on_data, on_fail)
          answer, fail = on_data, on_fail
        end,
      },
    })
    open()
    H.eq({ "Loading things..." }, said)
    H.eq({}, hidden)

    if outcome == "data" then
      answer({})
    else
      fail()
    end

    H.eq(1, #hidden)
  end
end)

H.test("confirming hands on a way to reopen the list", function()
  local reopen
  local open = list({
    source = {
      load = function(_, on_data)
        on_data({})
      end,
    },
    on_confirm = function(_, again)
      reopen = again
    end,
  })
  open()
  picks[1].confirm(fake_picker(), { "a" })
  H.flush()
  reopen()
  H.eq(2, #picks)
end)

H.test("a list stays in the repo it was opened in until it is opened again", function()
  local function repo()
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir .. "/.git", "p")
    return vim.uv.fs_realpath(dir)
  end

  local a, b, start = repo(), repo(), vim.fn.getcwd()
  local asked, reopen = {}, nil
  local resource = cache.resource({
    name = "bound",
    label = "bound",
    ttl = 60000,
    repo = true,
    fetch = function(callback, root)
      asked[#asked + 1] = root
      callback({ "a" })
    end,
  })
  local open = list({
    source = pickers.cached(resource),
    filters = { { name = "All" }, { name = "None" } },
    on_confirm = function(_, again)
      reopen = again
    end,
  })

  vim.cmd.cd(a)
  open()
  H.flush()
  vim.cmd.cd(b)

  picks[1].actions.refresh(fake_picker())
  H.flush()
  picks[1].actions.cycle_filter(fake_picker())
  H.flush()
  picks[2].confirm(fake_picker(), "a")
  H.flush()
  resource.drop(a)
  reopen()
  H.flush()
  H.eq({ a, a, a }, asked)

  open()
  H.flush()
  H.eq(b, asked[#asked])
  vim.cmd.cd(start)
end)

H.done()
