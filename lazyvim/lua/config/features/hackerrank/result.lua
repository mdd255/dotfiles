-- A test run or submission as the judge reports it. A run has a numeric status, a submission a name.
local M = {}

local PENDING = { Processing = true, Queued = true }

---@return { done: boolean, status: string, compile_error?: string, cases: table[] }
function M.parse(model)
  local status = model.status
  local submission = type(status) == "string"
  local done = status == 1 or (submission and not PENDING[status])
  local out = { done = done, status = submission and status or "Pending", cases = {} }

  if not done then
    return out
  end

  local statuses = model.testcase_status or {}
  local compiler = submission and model.compile_message or model.compilemessage

  -- a compiler may warn and still run the tests
  if type(compiler) == "string" and compiler ~= "" and (#statuses == 0 or model.result == 1) then
    out.compile_error = compiler
  end

  local failure

  for i, passed in ipairs(statuses) do
    local case = {
      ok = passed == 1,
      message = (model.testcase_message or {})[i],
      input = (model.stdin or {})[i],
      expected = (model.expected_output or {})[i],
      actual = (model.stdout or {})[i],
      error = (model.stderr or {})[i],
      -- what the code logged, which the judge keeps apart from its answer
      log = (model.stdout_debug or {})[i],
    }

    failure = failure or (not case.ok and (case.message or "Failed")) or nil
    out.cases[i] = case
  end

  if not submission then
    out.status = out.compile_error and "Compilation error" or failure or (#statuses > 0 and "Passed" or "Failed")
  end

  return out
end

local function block(lines, title, text)
  if type(text) ~= "string" or text == "" then
    return
  end

  lines[#lines + 1] = title .. ":"

  for line in (text:gsub("\r", ""):gsub("%s+$", "") .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = "  " .. line
  end
end

local function cell(value)
  local text = tostring(value or ""):gsub("\r", ""):gsub("\t", "  "):gsub("%s+$", "")
  return vim.split(text, "\n", { plain = true })
end

--- `rows` are lists of cells, each a value or a list of lines.
function M.grid(headers, rows)
  local widths, tall = {}, false

  for column, header in ipairs(headers) do
    widths[column] = vim.fn.strdisplaywidth(header)

    for _, row in ipairs(rows) do
      row[column] = type(row[column]) == "table" and row[column] or cell(row[column])
      tall = tall or #row[column] > 1

      for _, line in ipairs(row[column]) do
        widths[column] = math.max(widths[column], vim.fn.strdisplaywidth(line))
      end
    end
  end

  local function line(cells)
    local out = {}

    for column, width in ipairs(widths) do
      local text = cells[column] or ""
      out[column] = " " .. text .. string.rep(" ", width - vim.fn.strdisplaywidth(text)) .. " "
    end

    return "│" .. table.concat(out, "│") .. "│"
  end

  local function rule(left, cross, right)
    local out = vim.tbl_map(function(width)
      return string.rep("─", width + 2)
    end, widths)

    return left .. table.concat(out, cross) .. right
  end

  local lines = { rule("┌", "┬", "┐"), line(headers), rule("├", "┼", "┤") }

  for index, row in ipairs(rows) do
    -- without rules, cases of several lines run into each other
    if tall and index > 1 then
      lines[#lines + 1] = rule("├", "┼", "┤")
    end

    local height = 1

    for _, value in ipairs(row) do
      height = math.max(height, #value)
    end

    for i = 1, height do
      lines[#lines + 1] = line(vim.tbl_map(function(value)
        return value[i] or ""
      end, row))
    end
  end

  lines[#lines + 1] = rule("└", "┴", "┘")

  return lines
end

---@return string[]
function M.lines(parsed)
  local lines = { parsed.status }

  if parsed.compile_error then
    lines[#lines + 1] = ""
    block(lines, "Compiler", parsed.compile_error)
  end

  if #parsed.cases == 0 then
    return lines
  end

  -- a submission says only whether each case passed
  local detailed = vim.iter(parsed.cases):any(function(case)
    return case.input ~= nil or case.expected ~= nil
  end)
  local headers = detailed and { "status", "test case", "input", "got", "expected" }
    or { "status", "test case", "result" }
  local rows = {}

  for i, case in ipairs(parsed.cases) do
    local row = { cell(case.ok and "✔" or "✘"), cell("#" .. i) }

    if detailed then
      vim.list_extend(row, { cell(case.input), cell(case.actual), cell(case.expected) })
    else
      row[#row + 1] = cell(case.message)
    end

    rows[i] = row
  end

  lines[#lines + 1] = ""
  vim.list_extend(lines, M.grid(headers, rows))

  for i, case in ipairs(parsed.cases) do
    if (case.log or "") ~= "" then
      lines[#lines + 1] = ""
      block(lines, ("#%d Log"):format(i), case.log)
    end
  end

  -- what a cell has no room for: why a case failed, beyond a wrong answer
  for i, case in ipairs(parsed.cases) do
    local message = case.message ~= "Wrong Answer" and case.message or nil

    if not case.ok and ((case.error or "") ~= "" or (detailed and message)) then
      lines[#lines + 1] = ""

      if (case.error or "") ~= "" then
        block(lines, ("#%d %s"):format(i, message or "Error"), case.error)
      else
        lines[#lines + 1] = ("#%d %s"):format(i, message)
      end
    end
  end

  return lines
end

--- What a finished run against custom input printed. There is nothing to pass or fail.
---@return string[]
function M.custom_lines(model)
  local function first(value)
    if type(value) == "table" then
      return value[1]
    end

    return value
  end

  local parsed = M.parse(model)
  local lines = { parsed.compile_error and "Compilation error" or "Finished" }
  local message = first(model.testcase_message)

  if parsed.compile_error then
    lines[#lines + 1] = ""
    block(lines, "Compiler", parsed.compile_error)
    return lines
  end

  -- why it stopped, when it did not simply run to the end
  if type(message) == "string" and message ~= "" and message ~= "Success" and message ~= "Wrong Answer" then
    lines[1] = message
  end

  lines[#lines + 1] = ""
  block(lines, "Log", first(model.stdout_debug))
  block(lines, "Output", first(model.stdout))
  block(lines, "Error", first(model.stderr))

  return lines
end

local NS = vim.api.nvim_create_namespace("hackerrank_result")
local GOOD = { Accepted = true, Passed = true, Finished = true }
local BORDERS = { "┌", "┬", "┐", "├", "┼", "┤", "└", "┴", "┘", "─", "│" }

local function mark(buf, row, from, to, group, priority)
  vim.api.nvim_buf_set_extmark(buf, NS, row - 1, from - 1, { end_col = to, hl_group = group, priority = priority })
end

local function framed(line)
  return vim.iter({ "│", "├", "┌", "└" }):any(function(start)
    return vim.startswith(line, start)
  end)
end

--- Dims the borders of every table in a buffer and titles its headers.
function M.frame(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)

  for row, line in ipairs(lines) do
    if framed(line) then
      for _, border in ipairs(BORDERS) do
        local from, to = line:find(border, 1, true)

        while from do
          mark(buf, row, from, to, "Comment")
          from, to = line:find(border, to + 1, true)
        end
      end

      -- the header sits under the top border
      if row > 1 and vim.startswith(lines[row - 1], "┌") then
        for from, to in line:gmatch("()[%a][%a ]*%a()") do
          mark(buf, row, from, to - 1, "Title")
        end
      end
    end
  end
end

--- Colours a buffer holding what `M.lines` returned.
function M.highlight(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

  M.frame(buf)
  mark(buf, 1, 1, #lines[1], GOOD[lines[1]] and "DiagnosticOk" or "DiagnosticError")

  -- the verdict of the case being drawn, which may take several lines
  local verdict

  for row, line in ipairs(lines) do
    if framed(line) then
      -- only the status column: a case may print these marks itself
      for icon, group in pairs({ ["✔"] = "DiagnosticOk", ["✘"] = "DiagnosticError" }) do
        if vim.startswith(line, "│ " .. icon) then
          local from = #"│ " + 1
          mark(buf, row, from, from + #icon - 1, group)
          verdict = group
        end
      end

      if not vim.startswith(line, "│") then
        verdict = nil
      elseif verdict then
        -- everything right of the status column, under the borders' own colour
        mark(buf, row, line:find("│", #"│" + 1, true), #line, verdict, 100)
      end
    elseif line:match("^#%d+ ") or line == "Compiler:" or line == "Log:" then
      mark(buf, row, 1, #line, "DiagnosticWarn")
    end
  end
end

return M
