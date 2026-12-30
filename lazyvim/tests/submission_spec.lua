package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local verdict, refused, posts

H.processes(function(_, opts)
  local path = opts.stdin:match('url = "https://www%.hackerrank%.com([^"]*)"')
  local body

  if path:find("/hackers/me") then
    body = { model = { username = "me" } }
  elseif path:find("prefetch_data") then
    body = { _csrf_token = "t" }
  elseif opts.stdin:find('request = "POST"', 1, true) then
    posts = posts + 1
    body = refused and {} or { model = { id = 1 } }
  else
    body = { model = verdict }
  end

  return vim.json.encode(body) .. "\n200"
end)

local api = require("config.features.hackerrank.api")
api.session_path = vim.fn.tempname()
vim.fn.writefile({ "_hrank_session=x" }, api.session_path)

local submission = require("config.features.hackerrank.submission")
submission.opts = { interval_ms = 5, timeout_ms = 150 }

local PENDING = { status = 0 }
local PASSED = { status = 1, testcase_status = { 1 } }

local answers

local function send()
  submission.send("run", "two-sum", "python3", "print()", function(err, lines)
    answers[#answers + 1] = { err = err, lines = lines }
  end)
end

local function reset(model, refuse)
  verdict, refused, posts, answers = model, refuse, 0, {}
end

local function wait_answer()
  vim.wait(1000, function()
    return #answers > 0
  end, 5)
end

H.test("waits through pending polls for the verdict", function()
  reset(PENDING)
  send()
  vim.wait(30)
  H.eq(0, #answers)
  H.eq(true, submission.busy())

  verdict = PASSED
  wait_answer()

  H.eq(nil, answers[1].err)
  assert(#answers[1].lines > 0, "no lines")
  H.eq(false, submission.busy())
end)

H.test("gives up after the timeout, and drops what arrives later", function()
  reset(PENDING)
  send()
  wait_answer()

  H.eq("Timed out waiting for the result", answers[1].err)
  H.eq(false, submission.busy())

  verdict = PASSED
  vim.wait(50)
  H.eq(1, #answers)
end)

H.test("a refused request is an error", function()
  reset(PASSED, true)
  send()
  wait_answer()

  H.eq("HackerRank did not accept the request", answers[1].err)
  H.eq(false, submission.busy())
end)

H.test("only one runs at a time", function()
  reset(PENDING)
  send()
  send()
  H.eq("A run or submission is already running", answers[1].err)

  answers = {}
  verdict = PASSED
  wait_answer()
  H.eq(1, posts)
end)

H.done()
