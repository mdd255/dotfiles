-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_statement_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local s = require("config.features.hackerrank.statement")

local function md(model)
  return table.concat(s.render(model), "\n")
end

local function fixture(name)
  local file = "tests/fixtures/hackerrank/statement_" .. name .. ".json"
  return vim.json.decode(table.concat(vim.fn.readfile(file), "\n"), { luanil = { object = true } })
end

-- math is shown as plain text
assert(md({ name = "T", problem_statement = "Return $a \\le b \\lt 10^5$." }) == "# T\n\nReturn a ≤ b < 10^5.")
-- a dollar inside code is left alone
assert(md({ name = "T", problem_statement = "```\necho $a $b\n```" }) == "# T\n\n```\necho $a $b\n```")
-- html left in the markdown
assert(md({ name = "T", problem_statement = 'a<br>\n<img src="http://x/y.jpg" alt="Y">' }) == "# T\n\na\n\n![Y](http://x/y.jpg)")
-- empty sections are dropped, blank ones included
assert(md({ name = "T", problem_statement = "p", constraints = "  ", input_format = "i" }) == "# T\n\np\n\n## Input Format\n\ni")

local warmup = md(fixture("warmup"))
assert(warmup:find("# Solve Me First", 1, true))
assert(warmup:find("## Constraints\n\n1 ≤ a, b ≤ 1000", 1, true))
assert(warmup:find("## Sample Input\n\n```\na = 2\nb = 3\n```", 1, true))
assert(warmup:find("## Sample Output\n\n```\n5\n```", 1, true))
assert(not warmup:find("<div", 1, true) and not warmup:find("$", 1, true))

local sql = md(fixture("sql"))
assert(sql:find("![CITY.jpg](https://s3.amazonaws.com", 1, true))
assert(not sql:find("Sample", 1, true))
