-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_solution_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local s = require("config.features.hackerrank.solution")

assert(s.path("/r", "sql", "a-b", "mysql") == "/r/sql/a-b/solution-mysql.sql")

local m = { go_template_head = "package main\n\n", go_template = "func f() {}\n", go_template_tail = "func main() {}" }
local text = s.compose(m, "go")
assert(text == "package main\n// hr:begin\nfunc f() {}\n// hr:end\nfunc main() {}\n")
-- the judge takes the whole program, without the marker lines
assert(s.extract(text, "go") == "package main\nfunc f() {}\nfunc main() {}\n")
-- a formatter may re-indent a marker
assert(s.extract("  // hr:begin\nx\n\t// hr:end\n", "go") == "x\n")
assert(s.compose({}, "typescript") == "// hr:begin\n\n// hr:end\n")
assert(s.extract("-- hr:begin\nSELECT 1;\n-- hr:end\n", "mysql") == "SELECT 1;\n")

for _, bad in ipairs({ "x", "// hr:begin\nx", text .. "// hr:end\n", "// hr:end\n// hr:begin\n" }) do
  local code, err = s.extract(bad, "go")
  assert(code == nil and err:match("marker"))
end

local p = vim.fn.tempname() .. "/a/solution.go"
assert(s.open_or_create(p, "one") == true)
assert(s.open_or_create(p, "two") == false)
assert(vim.fn.readfile(p)[1] == "one")
