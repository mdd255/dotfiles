-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_query_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local q = require("config.features.hackerrank.query")

assert(q.build("algorithms", {}, 0, 50) == "/tracks/algorithms/challenges?offset=0&limit=50")
assert(
  q.build("sql", { difficulty = { "easy" }, skills = { "SQL (Basic)" } }, 50, 50)
    == "/tracks/sql/challenges?offset=50&limit=50&filters%5Bskills%5D%5B%5D=SQL%20%28Basic%29&filters%5Bdifficulty%5D%5B%5D=easy"
)
