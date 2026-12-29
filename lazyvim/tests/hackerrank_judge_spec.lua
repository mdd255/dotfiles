-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_judge_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local result = require("config.features.hackerrank.result")

local function parsed(name)
  local file = table.concat(vim.fn.readfile("tests/fixtures/hackerrank/" .. name .. ".json"), "\n")
  return result.parse(vim.json.decode(file).model)
end

local function text(name)
  return table.concat(result.lines(parsed(name)), "\n")
end

local ok = parsed("run_ts_ok")
assert(ok.done and ok.status == "Passed" and #ok.cases == 2 and ok.cases[1].ok and ok.cases[2].ok)

local wrong = parsed("run_go_wrong")
assert(wrong.status == "Wrong Answer" and wrong.cases[1].ok == false)
-- cases are a table; a value of several lines carries on in the rows below
assert(text("run_go_wrong") == table.concat({
  "Wrong Answer",
  "",
  " status | test case | input | got    | expected |",
  "--------+-----------+-------+--------+----------|",
  " ✘      | #1        | 2     | 6      | 5        |",
  "        |           | 3     |        |          |",
  "--------+-----------+-------+--------+----------|",
  " ✘      | #2        | 100   | 100000 | 1100     |",
  "        |           | 1000  |        |          |",
}, "\n"), text("run_go_wrong"))
-- passed cases are rows too, and one-line cases need no rules between them
local short = result.lines(result.parse({
  status = 1,
  testcase_status = { 1, 0 },
  testcase_message = { "Success", "Runtime Error" },
  stdin = { "2017", "1800" },
  stdout = { "13.09.2017\n", "" },
  expected_output = { "13.09.2017", "12.09.1800" },
  stderr = { "", "boom" },
}))
assert(table.concat(short, "\n") == table.concat({
  "Runtime Error",
  "",
  " status | test case | input | got        | expected   |",
  "--------+-----------+-------+------------+------------|",
  " ✔      | #1        | 2017  | 13.09.2017 | 13.09.2017 |",
  " ✘      | #2        | 1800  |            | 12.09.1800 |",
  "",
  "#2 Runtime Error:",
  "  boom",
}, "\n"), table.concat(short, "\n"))
-- a submission sends back no input or output
assert(table.concat(result.lines(parsed("submit_ok")), "\n") == table.concat({
  "Accepted",
  "",
  " status | test case | result  |",
  "--------+-----------+---------|",
  " ✔      | #1        | Success |",
  " ✔      | #2        | Success |",
}, "\n"), table.concat(result.lines(parsed("submit_ok")), "\n"))

local broken = parsed("run_go_compile_error")
assert(broken.done and broken.status == "Compilation error" and broken.compile_error:find("undefined: nope", 1, true))
assert(text("run_go_compile_error"):find("undefined: nope", 1, true))

assert(parsed("submit_ok").done and parsed("submit_ok").status == "Accepted" and parsed("submit_ok").compile_error == nil)
assert(parsed("run_mysql").cases[1].expected:find("Scottsdale", 1, true))
assert(parsed("run_mysql_wrong").cases[1].actual == "")
assert(result.parse({}).done == false)
assert(result.parse({ status = 0 }).done == false)
assert(result.parse({ status = "Processing" }).done == false)

-- one job at a time, and a result that never comes is given up on
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local judge = require("config.features.hackerrank.judge")

local posts, notes = 0, {}
api.request = function(method, _, _, cb)
  if method == "POST" then
    posts = posts + 1
    cb({ model = { id = 1 } })
  else
    cb({ model = { status = 0 } })
  end
end
vim.notify = function(message)
  notes[#notes + 1] = message
end

local function noted(pattern)
  return #vim.tbl_filter(function(note)
    return note:find(pattern) ~= nil
  end, notes)
end

hackerrank.config.root = vim.fn.tempname()
local path = hackerrank.config.root .. "/algorithms/a/solution.go"
vim.fn.mkdir(vim.fs.dirname(path), "p")
vim.cmd.edit(path)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "// hr:begin", "x", "// hr:end" })
local buf = vim.api.nvim_get_current_buf()

judge.opts = { interval_ms = 10, timeout_ms = 60 }
judge.send("run", buf)
judge.send("run", buf)
assert(posts == 1 and noted("already running") == 1)
assert(vim.uv.fs_stat(path), "the buffer is saved")
vim.wait(500, function()
  return noted("Timed out") == 1
end)
assert(noted("Timed out") == 1)

-- free again, and a broken marker posts nothing
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x" })
judge.send("run", buf)
assert(posts == 1 and noted("marker") == 1)
