package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local log, ok = {}, true

local exec = require("config.utils.exec")
exec.exec_async = function(_, opts)
  if ok then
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

H.done()
