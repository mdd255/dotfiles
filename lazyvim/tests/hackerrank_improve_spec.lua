-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_improve_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local failures = {}
local function check(name, fn)
  local ok, err = pcall(fn)
  if not ok then
    failures[#failures + 1] = name .. ": " .. tostring(err)
  end
end

local api = require("config.features.hackerrank.api")
local list = require("config.features.hackerrank.list")
local solution = require("config.features.hackerrank.solution")
local statement = require("config.features.hackerrank.statement")

check("unsolved is the default filter", function()
  local state = list.load_state(vim.fn.tempname())
  assert(vim.deep_equal(state.filters, { status = { "unsolved" } }), vim.inspect(state.filters))
  local path = vim.fn.tempname()
  list.save_state(path, { track = "sql", filters = {} })
  assert(vim.tbl_isempty(list.load_state(path).filters), "choosing all is remembered")
end)

check("problems sort by difficulty, then name", function()
  local items = list.sort(list.items({
    { slug = "1", name = "beta", difficulty_name = "Hard" },
    { slug = "2", name = "zeta", difficulty_name = "Easy" },
    { slug = "3", name = "Gamma", difficulty_name = "Medium" },
    { slug = "4", name = "Alpha", difficulty_name = "Easy" },
  }, "algorithms"))
  local slugs = vim.tbl_map(function(item)
    return item.slug
  end, items)
  assert(table.concat(slugs) == "4231", table.concat(slugs))
end)

check("the form's text becomes filters", function()
  local filters = list.from_form({ status = "unsolved", difficulty = "easy,Medium", subdomains = "" }, { skills = { "x" } })
  assert(vim.deep_equal(filters, { status = { "unsolved" }, difficulty = { "easy", "medium" }, skills = { "x" } }))
  local bad, err = list.from_form({ status = "done", difficulty = "", subdomains = "" }, {})
  assert(bad == nil and err:find("done", 1, true))
end)

check("loads every page under a notification that stays until the picker shows", function()
  local events, opts = {}, nil
  package.loaded["snacks"] = {
    picker = {
      pick = function(o)
        opts = o
        events[#events + 1] = "picker"
      end,
    },
    notifier = {
      hide = function(id)
        events[#events + 1] = "hide " .. id
      end,
    },
  }
  package.loaded["config.utils.layout"] = {
    custom_layout = function(o)
      return o
    end,
  }
  vim.notify = function(message, _, o)
    events[#events + 1] = ("notify %s %s"):format(o.id or "-", tostring(o.timeout))
  end
  api.has_session = function()
    return false
  end
  api.request = function(_, path, _, cb)
    local offset = tonumber(path:match("offset=(%d+)"))
    events[#events + 1] = "get " .. offset
    cb({
      total = 2,
      models = { { slug = "s" .. offset, name = offset == 0 and "b" or "a", difficulty_name = "Easy" } },
    })
  end

  list.open()

  assert(
    table.concat(events, ", ") == "notify hackerrank_loading false, get 0, get 1, hide hackerrank_loading, picker",
    table.concat(events, ", ")
  )
  assert(opts.finder()[1].name == "a")
  assert(opts.win.input.keys["<C-f>"][1] == "filters")
end)

check("the file name carries the language", function()
  assert(solution.path("/r", "algorithms", "a", "typescript") == "/r/algorithms/a/solution-typescript.ts")
  local id = solution.identify("/r", "/r/sql/a/solution-mysql.sql")
  assert(id and id.lang == "mysql" and id.slug == "a")
  assert(solution.identify("/r", "/r/algorithms/a/solution-go.ts") == nil)
end)

check("a solution under the old name is moved, not replaced", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "my work" }, dir .. "/solution.go")
  assert(solution.open_or_create(dir .. "/solution-go.go", "template") == false)
  assert(vim.fn.readfile(dir .. "/solution-go.go")[1] == "my work")
  assert(not vim.uv.fs_stat(dir .. "/solution.go"))
end)

check("math without dollar signs is still math", function()
  local function md(text)
    return statement.render({ name = "T", constraints = text })[5]
  end
  assert(md("- 1700 \\le y \\le 2700") == "- 1700 ≤ y ≤ 2700", md("- 1700 \\le y \\le 2700"))
  assert(md("`a \\le b` but c \\ge d") == "`a \\le b` but c ≥ d", md("`a \\le b` but c \\ge d"))
  assert(md("$x \\in \\text{set}$, 10<sup>5</sup>") == "x ∈ set, 10^5", md("$x \\in \\text{set}$, 10<sup>5</sup>"))
end)

assert(#failures == 0, "\n" .. table.concat(failures, "\n"))

-- the site caps a page, so the rest are asked for together and put back in order
do
  local waiting, shown = {}, nil
  package.loaded["snacks"].picker.pick = function(o)
    shown = o.finder()
  end
  api.request = function(_, path, _, cb)
    local offset = tonumber(path:match("offset=(%d+)"))
    waiting[#waiting + 1] = function()
      cb({ total = 3, models = { { slug = tostring(offset), name = "same", difficulty_name = "Easy" } } })
    end
  end
  list.open()
  table.remove(waiting, 1)()
  assert(#waiting == 2, "both remaining pages are in flight at once, not " .. #waiting)
  waiting[2]()
  assert(shown == nil)
  waiting[1]()
  assert(#shown == 3)
end
