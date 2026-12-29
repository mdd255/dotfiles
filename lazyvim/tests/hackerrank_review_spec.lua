-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_review_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local failures = {}
local function check(name, fn)
  local ok, err = pcall(fn)
  if not ok then
    failures[#failures + 1] = name .. ": " .. tostring(err)
  end
end

local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local list = require("config.features.hackerrank.list")

local notes, urls, opts, me = {}, {}, nil, { model = { username = "u" } }
vim.notify = function(message)
  notes[#notes + 1] = message
end
package.loaded["snacks"] = {
  notifier = { hide = function() end },
  picker = {
    pick = function(o)
      opts = o
    end,
  },
}
package.loaded["config.utils.layout"] = {
  custom_layout = function(o)
    return o
  end,
}
api.has_session = function()
  return true
end
api.request = function(_, path, _, cb)
  urls[#urls + 1] = path
  cb(path == "/hackers/me" and me or { models = {}, total = 0 })
end
list.load_state = function()
  return { track = "algorithms", filters = { status = { "solved" } } }
end

check("an empty result keeps the picker and its filter keys", function()
  list.open()
  assert(opts.show_empty == true)
end)

check("a live session keeps the status filter", function()
  urls = {}
  list.open()
  assert(urls[#urls]:find("status", 1, true))
end)

check("an expired session says so and drops the status filter", function()
  urls, notes, me = {}, {}, { model = nil }
  list.open()
  assert(not urls[#urls]:find("status", 1, true), urls[#urls])
  assert(vim.tbl_contains(notes, api.MESSAGES.expired))
  assert(not opts.layout.title:find("solved", 1, true))
end)

check("a problem without the default language falls back", function()
  local pick = require("config.features.hackerrank.problem").pick_lang
  assert(pick("algorithms", { "go", "typescript" }, "typescript") == "typescript")
  assert(pick("algorithms", { "go", "python3" }, "typescript") == "go")
  assert(pick("algorithms", { "typescript" }, "go") == "typescript")
  assert(pick("algorithms", { "python3" }, "typescript") == "python3")
  assert(pick("sql", { "mysql" }, "go") == "mysql")
end)

check("a sample never takes the next section's block", function()
  local statement = require("config.features.hackerrank.statement")
  local html = "<div class='challenge_sample_input_body'><style type=\"text/css\">.a {w: 1}</style><svg><g/></svg><p>1<br>2</p><p><img src=\"http://x/t.png\" alt=\"t\"></p></div>"
    .. "<div class='challenge_sample_output_body'><pre><code>No\n</code></pre></div>"
  local text = table.concat(statement.render({ name = "T", body_html = html }), "\n")
  assert(text:find("## Sample Input\n\n```\n1\n2\n```\n\n![t](http://x/t.png)", 1, true), text)
  assert(text:find("## Sample Output\n\n```\nNo\n```", 1, true), text)
end)

check("a configured ~ root is expanded", function()
  hackerrank.setup({ root = "~/code/hr/" })
  assert(hackerrank.config.root == vim.env.HOME .. "/code/hr", hackerrank.config.root)
end)

check("a quoted whole header is understood", function()
  assert(api.clean_cookie("'Cookie: _hrank_session=abc'") == "_hrank_session=abc")
  assert(api.clean_cookie("COOKIE: _hrank_session=abc") == "_hrank_session=abc")
end)

assert(#failures == 0, "\n" .. table.concat(failures, "\n"))
