-- Takes the solution from a buffer, hands it to submission.lua, or to local_run.lua for typed input,
-- and shows the verdict below.
local chrome = require("config.utils.chrome")
local hackerrank = require("config.features.hackerrank")
local local_run = require("config.features.hackerrank.local_run")
local result = require("config.features.hackerrank.result")
local solution = require("config.features.hackerrank.solution")
local submission = require("config.features.hackerrank.submission")

local M = {}

local output
-- one input buffer per problem, so what was typed is still there the next time
local inputs = {}

local HINT = "Paste the input here, then press <CR> in normal mode to run"
local NS = vim.api.nvim_create_namespace("hackerrank_input")

-- drawn over an empty buffer only, and never part of what is sent
local function placeholder(buf)
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)

  if vim.api.nvim_buf_line_count(buf) == 1 and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "" then
    vim.api.nvim_buf_set_extmark(buf, NS, 0, 0, { virt_text = { { HINT, "Comment" } }, virt_text_pos = "overlay" })
  end
end

local function close_output()
  if output and vim.api.nvim_buf_is_valid(output) then
    for _, shown in ipairs(vim.fn.win_findbuf(output)) do
      pcall(vim.api.nvim_win_close, shown, false)
    end
  end
end

local function show(lines, verdict)
  if not (output and vim.api.nvim_buf_is_valid(output)) then
    output = vim.api.nvim_create_buf(false, true)
    vim.bo[output].bufhidden = "hide"
    vim.b[output].hackerrank_pane = true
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
    -- beside the custom input when that is open, else the bottom of the screen
    local config = { split = "below", win = -1, height = 8 }

    for _, entry in pairs(inputs) do
      local beside = vim.api.nvim_buf_is_valid(entry.buf) and vim.fn.bufwinid(entry.buf) or -1

      if beside ~= -1 then
        config = { split = "right", win = beside }
      end
    end

    local win = vim.api.nvim_open_win(output, false, config)

    -- a wrapped table stops being one
    vim.wo[win][0].wrap = false
    chrome.bare(win)
  end
end

--- The solution of a buffer, saved and ready to go, or nil when it cannot go now.
local function take(buf)
  if not solution.of(buf) then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  -- asked before the buffer is saved
  if submission.busy() or local_run.busy() then
    return hackerrank.notify("A run or submission is already running", vim.log.levels.WARN)
  end

  local request, why = solution.read(buf)

  if not request then
    return hackerrank.report(why)
  end

  return request
end

local function answered(slug)
  return function(err, lines)
    if err then
      hackerrank.report(err)
      show({ slug .. ": no result" })
    else
      show(lines, true)
    end
  end
end

---@param kind "run"|"submit"
function M.send(kind, buf)
  local request = take(buf or vim.api.nvim_get_current_buf())

  if not request then
    return
  end

  show({ (kind == "run" and "Running " or "Submitting ") .. request.slug .. "..." })

  submission.send(kind, request.slug, request.lang, request.code, answered(request.slug))
end

--- Runs the solution of a buffer against `input` on this machine.
function M.try(buf, input)
  local request = take(buf)

  if not request then
    return
  end

  show({ "Running " .. request.slug .. " locally..." })

  local_run.run(request.lang, vim.api.nvim_buf_get_name(buf), input, answered(request.slug))
end

--- Opens a buffer to type input in; <CR> there runs the solution against it, locally.
function M.custom()
  local source = vim.api.nvim_get_current_buf()
  local problem = solution.of(source)

  if not problem then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  local entry = inputs[problem.slug]

  if not (entry and vim.api.nvim_buf_is_valid(entry.buf)) then
    local buf = vim.api.nvim_create_buf(false, true)
    entry = { buf = buf }
    inputs[problem.slug] = entry

    vim.bo[buf].bufhidden = "hide"
    vim.b[buf].hackerrank_pane = true
    -- the results belong to this input, so they leave with it
    vim.api.nvim_create_autocmd("BufWinLeave", {
      buffer = buf,
      callback = function()
        -- windows cannot be closed while one is closing
        vim.schedule(close_output)
      end,
    })
    vim.api.nvim_buf_set_name(buf, ("hackerrank://%d/input (Enter runs)"):format(buf))
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf })
    placeholder(buf)
    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
      buffer = buf,
      callback = function()
        placeholder(buf)
      end,
    })
    vim.keymap.set("n", "<cr>", function()
      if not vim.api.nvim_buf_is_valid(entry.source) then
        return hackerrank.notify("The solution buffer is closed", vim.log.levels.WARN)
      end

      M.try(entry.source, table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
    end, { buffer = buf, desc = "HackerRank run with this input" })
  end

  -- the language may have been switched since the buffer was made
  entry.source = source

  local win = vim.fn.bufwinid(entry.buf)

  if win ~= -1 then
    return vim.api.nvim_set_current_win(win)
  end

  -- the results give up their place, then come back beside the input on the next run
  close_output()

  win = vim.api.nvim_open_win(entry.buf, true, { split = "below", win = -1, height = 8 })
  -- the results opening beside it share this height, which must stay put
  vim.wo[win][0].winfixheight = true
  chrome.bare(win)
end

return M
