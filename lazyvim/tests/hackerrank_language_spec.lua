-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_language_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local solution = require("config.features.hackerrank.solution")

-- every language the site lists has a file type
for lang in
  ([[ada bash c clojure coffeescript cpp cpp14 cpp20 csharp d dart elixir erlang fortran fsharp go groovy haskell java
  java8 java15 javascript julia kotlin lua objectivec ocaml octave pascal perl php pypy3 python3 r racket ruby rust sbcl
  scala smalltalk swift tcl typescript visualbasic mysql db2 oracle tsql]]):gmatch("%S+")
do
  assert(solution.LANGS[lang], lang)
  local id = solution.identify("/r", solution.path("/r", "t", "s", lang))
  assert(id and id.lang == lang, lang)
end

-- a bare name is only ever one of the three it was written for
assert(solution.identify("/r", "/r/sql/a/solution.sql").lang == "mysql")
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "mysql work" }, dir .. "/solution.sql")
assert(solution.open_or_create(dir .. "/solution-oracle.sql", "new") == true)
assert(vim.fn.readfile(dir .. "/solution.sql")[1] == "mysql work")

local problem = require("config.features.hackerrank.problem")
assert(problem.pick_lang("algorithms", { "python3", "rust" }, "rust") == "rust")
assert(problem.pick_lang("algorithms", { "python3" }, "typescript") == "python3")
-- else the first by name: "MS SQL Server" sorts before "Oracle"
assert(problem.pick_lang("sql", { "oracle", "tsql" }, "go") == "tsql")
assert(problem.pick_lang("algorithms", { "brandnew" }, "go") == nil)

-- the picker offers what the problem does, and switches to the choice
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local picker = require("config.utils.picker")
local notes, offered = {}, nil
hackerrank.config.root = vim.fn.tempname()
hackerrank.notify = function(message)
  notes[#notes + 1] = message
end
api.request = function(_, _, _, cb)
  cb({ model = { slug = "a", languages = { "rust", "python3", "brandnew" }, rust_template = "fn main() {}" } })
end
picker.menu_picker = function(items, on_confirm)
  offered = items
  on_confirm(vim.tbl_filter(function(item)
    return item.value == "rust"
  end, items)[1])
end

local path = solution.path(hackerrank.config.root, "algorithms", "a", "python3")
solution.open_or_create(path, "x")
vim.cmd.edit(path)
problem.switch_language()

local values = vim.tbl_map(function(item)
  return item.value
end, offered)
assert(table.concat(values, " ") == "python3 rust", table.concat(values, " "))
assert(offered[1].text:find("current", 1, true))
assert(vim.fn.expand("%:t") == "solution-rust.rs" and notes[#notes] == "Switched to Rust", notes[#notes])
