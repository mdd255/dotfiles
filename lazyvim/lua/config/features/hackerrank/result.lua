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
  if type(text) ~= "string" or (text == "" and title ~= "Got") then
    return
  end

  lines[#lines + 1] = title .. ":"

  for line in (text:gsub("\r", ""):gsub("%s+$", "") .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = "  " .. line
  end
end

---@return string[]
function M.lines(parsed)
  local lines = { parsed.status }

  if parsed.compile_error then
    lines[#lines + 1] = ""
    block(lines, "Compiler", parsed.compile_error)
  end

  for i, case in ipairs(parsed.cases) do
    lines[#lines + 1] = ""
    lines[#lines + 1] = ("%s Test %d  %s"):format(case.ok and "✔" or "✘", i, case.message or "")

    if not case.ok then
      block(lines, "Input", case.input)

      if case.expected then
        block(lines, "Expected", case.expected)
        block(lines, "Got", case.actual)
      end

      block(lines, "Error", case.error)
    end
  end

  return lines
end

return M
