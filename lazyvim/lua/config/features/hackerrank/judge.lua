-- Sends the solution to be run or submitted, waits for the verdict and shows it below.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local result = require("config.features.hackerrank.result")
local solution = require("config.features.hackerrank.solution")

local M = {}

M.opts = { interval_ms = 2000, timeout_ms = 60000 }

local ENDPOINT = { run = "compile_tests", submit = "submissions" }

local running = false
local output

local function show(lines)
  if not (output and vim.api.nvim_buf_is_valid(output)) then
    output = vim.api.nvim_create_buf(false, true)
    vim.bo[output].bufhidden = "hide"
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = output })
  end

  vim.bo[output].modifiable = true
  vim.api.nvim_buf_set_lines(output, 0, -1, false, lines)
  vim.bo[output].modifiable = false

  if vim.fn.bufwinid(output) == -1 then
    local win = vim.api.nvim_open_win(output, false, { split = "below", win = -1, height = 15 })

    -- a wrapped table stops being one
    vim.wo[win][0].wrap = false
    vim.wo[win][0].number = false
    vim.wo[win][0].relativenumber = false
  end
end

---@param kind "run"|"submit"
function M.send(kind, buf)
  buf = buf or vim.api.nvim_get_current_buf()

  local context = require("config.features.hackerrank.problem").context(buf)

  if not context then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  if running then
    return hackerrank.notify("A run or submission is already running", vim.log.levels.WARN)
  end

  local saved, save_err = pcall(vim.api.nvim_buf_call, buf, function()
    vim.cmd("silent update")
  end)

  if not saved then
    return hackerrank.report("Could not save: " .. tostring(save_err))
  end

  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  local code, marker_err = solution.extract(text, context.lang)

  if not code then
    return hackerrank.report(marker_err)
  end

  local path = ("/challenges/%s/%s"):format(context.slug, ENDPOINT[kind])
  local body = { code = code, language = context.lang }

  if kind == "run" then
    body.customtestcase = false
  end

  -- `finished` belongs to this job: a late answer after a timeout is dropped
  local finished = false
  local function finish(err, lines)
    if finished then
      return
    end

    finished, running = true, false

    if err then
      hackerrank.report(err)
      show({ context.slug .. ": no result" })
    else
      show(lines)
    end
  end

  running = true
  show({ (kind == "run" and "Running " or "Submitting ") .. context.slug .. "..." })
  vim.defer_fn(function()
    finish("Timed out waiting for the result")
  end, M.opts.timeout_ms)

  local function poll(id)
    if finished then
      return
    end

    api.request("GET", path .. "/" .. id, nil, function(data, err)
      if not data or not data.model then
        return finish(err or "No result")
      end

      local parsed = result.parse(data.model)

      if parsed.done then
        return finish(nil, result.lines(parsed))
      end

      vim.defer_fn(function()
        poll(id)
      end, M.opts.interval_ms)
    end)
  end

  api.request("POST", path, body, function(data, err)
    if not data or not data.model or not data.model.id then
      return finish(err or "HackerRank did not accept the request")
    end

    poll(data.model.id)
  end)
end

return M
