package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local statement = require("config.features.hackerrank.statement")

local function body(text)
  return statement.render({ name = "p", problem_statement = text })[3]
end

H.test("math loses its dollars", function()
  H.eq("1 ≤ n and x", body([[$1 \le n$ and $x$]]))
  H.eq("a  n  b", body("a $ n $ b"))
end)

H.test("amounts of money keep theirs", function()
  H.eq("costs $5 and $10, n is n", body("costs $5 and $10, n is $n$"))
end)

H.test("blank lines are collapsed in prose, not in a fenced block", function()
  local text = "a\n\n\n\nb\n```\nx\n\n\n\ny\n```"
  local lines = statement.render({ name = "p", problem_statement = text })

  H.eq({ "a", "", "b", "```", "x", "", "", "", "y", "```" }, vim.list_slice(lines, 3, 12))
end)

H.test("a fence on one line does not open a block", function()
  H.eq(
    { "```x```", "n ≤ 5" },
    vim.list_slice(statement.render({ name = "p", problem_statement = "```x```\n$n \\le 5$" }), 3, 4)
  )
end)

H.done()
