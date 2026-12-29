-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_list_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local list = require("config.features.hackerrank.list")

local it = list.items({
  { slug = "a", name = "A", difficulty_name = "Easy", max_score = 10, track = { slug = "warmup" }, solved = false },
  { slug = "b", name = "B", solved = true },
}, "algorithms")
assert(it[1].slug == "a" and it[1].difficulty == "Easy" and it[1].score == 10)
assert(it[1].subdomain == "warmup" and it[1].track == "algorithms" and it[1].solved == false)
assert(it[2].solved == true and it[2].text:find("B", 1, true))

local p = vim.fn.tempname() .. "/state.json"
assert(list.load_state(p).track == "algorithms")
list.save_state(p, { track = "sql", filters = { difficulty = { "easy" } } })
assert(list.load_state(p).filters.difficulty[1] == "easy")
vim.fn.writefile({ "not json" }, p)
assert(list.load_state(p).track == "algorithms")

-- a solution file says which problem it is, also in a later session
local solution = require("config.features.hackerrank.solution")
local id = solution.identify("/r", "/r/sql/a-b/solution.sql")
assert(id.track == "sql" and id.slug == "a-b" and id.lang == "mysql")
assert(solution.identify("/r", "/elsewhere/sql/a-b/solution.sql") == nil)
assert(solution.identify("/r", "/r/sql/a-b/notes.md") == nil)
