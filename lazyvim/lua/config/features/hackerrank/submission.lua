-- One run or submission: sends the code and waits for the verdict.
local api = require("config.features.hackerrank.api")
local result = require("config.features.hackerrank.result")

local M = {}

M.opts = { interval_ms = 2000, timeout_ms = 60000 }

local ENDPOINT = { run = "compile_tests", submit = "submissions" }
local REFUSED = "HackerRank did not accept the request"

local running = false

function M.busy()
  return running
end

---@param kind "run"|"submit"
---@param on_done fun(err?: string, lines?: string[]) called exactly once
---@param input? string  run against this instead of the sample tests
function M.send(kind, slug, lang, code, on_done, input)
  if running then
    return on_done("A run or submission is already running")
  end

  local path = ("/challenges/%s/%s"):format(slug, ENDPOINT[kind])
  local body = { code = code, language = lang }

  if kind == "run" then
    body.customtestcase = input ~= nil
    body.custominput = input
  end

  -- `finished` belongs to this job: a late answer after a timeout is dropped
  local finished = false

  local function finish(err, lines)
    if finished then
      return
    end

    finished, running = true, false
    on_done(err, lines)
  end

  running = true

  vim.defer_fn(function()
    finish("Timed out waiting for the result")
  end, M.opts.timeout_ms)

  local function poll(id)
    if finished then
      return
    end

    api.model("GET", path .. "/" .. id, nil, "No result", function(model, err)
      if not model then
        return finish(err)
      end

      local parsed = result.parse(model)

      if parsed.done then
        return finish(nil, input and result.custom_lines(model) or result.lines(parsed))
      end

      vim.defer_fn(function()
        poll(id)
      end, M.opts.interval_ms)
    end)
  end

  api.model("POST", path, body, REFUSED, function(model, err)
    if not model or not model.id then
      return finish(err or REFUSED)
    end

    poll(model.id)
  end)
end

return M
