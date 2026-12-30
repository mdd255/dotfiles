-- Takes the solution from a buffer, hands it to submission.lua and shows the verdict below.
local chrome = require("config.utils.chrome")
local hackerrank = require("config.features.hackerrank")
local result = require("config.features.hackerrank.result")
local solution = require("config.features.hackerrank.solution")
local submission = require("config.features.hackerrank.submission")

local M = {}

local output

local function show(lines, verdict)
  if not (output and vim.api.nvim_buf_is_valid(output)) then
    output = vim.api.nvim_create_buf(false, true)
    vim.bo[output].bufhidden = "hide"
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = output })
  end

  vim.bo[output].modifiable = true
  vim.api.nvim_buf_set_lines(output, 0, -1, false, lines)
  vim.bo[output].modifiable = false

  -- a progress or failure note has nothing to colour
  if verdict then
    result.highlight(output)
  end

  if vim.fn.bufwinid(output) == -1 then
    local win = vim.api.nvim_open_win(output, false, { split = "below", win = -1, height = 15 })

    -- a wrapped table stops being one
    vim.wo[win][0].wrap = false
    chrome.bare(win)
  end
end

---@param kind "run"|"submit"
function M.send(kind, buf)
  buf = buf or vim.api.nvim_get_current_buf()

  local problem = solution.of(buf)

  if not problem then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  -- asked before the buffer is saved
  if submission.busy() then
    return hackerrank.notify("A run or submission is already running", vim.log.levels.WARN)
  end

  local request, why = solution.read(buf)

  if not request then
    return hackerrank.report(why)
  end

  show({ (kind == "run" and "Running " or "Submitting ") .. request.slug .. "..." })

  submission.send(kind, request.slug, request.lang, request.code, function(err, lines)
    if err then
      hackerrank.report(err)
      show({ request.slug .. ": no result" })
    else
      show(lines, true)
    end
  end)
end

return M
