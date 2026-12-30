package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local run_view = require("config.features.git.run")

H.test("a run still going has no conclusion, branch or sha", function()
  local item = run_view.items({ { databaseId = 1, displayTitle = "build", status = "in_progress" } })[1]

  assert(item.preview.text:find("sha:      N/A", 1, true), item.preview.text)
  assert(item.preview.text:find("branch:   N/A", 1, true), item.preview.text)
  H.eq("DiagnosticInfo", run_view.row(item._run)[1][2])
end)

H.test("a failed run is coloured as one", function()
  H.eq("DiagnosticError", run_view.row({ displayTitle = "x", conclusion = "failure" })[1][2])
end)

H.done()
