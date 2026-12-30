package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local log, ok = {}, true

local exec = require("config.utils.exec")
exec.exec_async = function(cmd, opts)
  if ok == "first" then
    ok = false
    opts.on_success()
  elseif ok then
    opts.on_success()
  else
    opts.on_failure()
  end
end

local function note(text)
  return function()
    log[#log + 1] = text
  end
end

local changes = require("config.utils.change").new({}, { list = { { drop = note("drop") } } })

local function run(succeeds, words)
  log, ok = {}, succeeds
  changes.run(
    "list",
    { "x" },
    vim.tbl_extend("force", { after = note("after"), on_failure = note("failed") }, words or {})
  )
  return log
end

H.test("a change drops what is stale, then does what follows", function()
  H.eq({ "drop", "after" }, run(true))
  H.eq({ "drop", "reopen", "after" }, run(true, { reopen = note("reopen") }))
end)

H.test("a failed change drops nothing", function()
  H.eq({ "failed" }, run(false, { reopen = note("reopen") }))
end)

H.test("a change that may have got partway drops even when it fails", function()
  H.eq({ "drop", "failed" }, run(false, { stale_on_failure = true }))
end)

H.test("an unknown kind is refused before anything runs", function()
  log = {}
  H.eq(false, (pcall(changes.run, "nope", { "x" }, {})))
  H.eq({}, log)
end)

local function run_each(succeeds, words)
  log, ok = {}, succeeds
  changes.each(
    "list",
    { "a", "b" },
    vim.tbl_extend("force", {
      command = function(item)
        return { item }
      end,
      success = function(item)
        return item
      end,
      failed = function(item)
        return item
      end,
      reopen = note("reopen"),
      after = note("after"),
      on_failure = note("failed"),
    }, words or {})
  )
  return log
end

H.test("a change per item drops and follows up once for the batch", function()
  H.eq({ "drop", "reopen", "after" }, run_each(true))
  H.eq({ "drop", "reopen", "after" }, run_each("first"))
  H.eq({ "failed" }, run_each(false))
end)

H.test("`done` is refused rather than silently overwritten", function()
  H.eq(false, (pcall(run, true, { done = note("done") })))
  H.eq(false, (pcall(run_each, true, { done = note("done") })))
  H.eq({}, log)
end)

H.done()
