-- One substitution: what to highlight while it is typed, and the :s command that does it. Both
-- come from the same values, so that what lights up is what gets replaced.
local M = {}

-- "\c" or "\C" as :s would take it: its own flag, the last one given, before the options
local function case_of(find, flags)
  local flag = flags:match(".*([iI])")

  if flag then
    return flag == "i" and "\\c" or "\\C"
  end

  if not vim.o.ignorecase then
    return ""
  end

  local has_upper = find:gsub("\\.", ""):find("%u") ~= nil

  return (vim.o.smartcase and has_upper) and "\\C" or "\\c"
end

-- escape the "/" delimiter, but keep already escaped pairs (\/, \\) as typed
local function escape(s)
  local out, i = {}, 1

  while i <= #s do
    local c = s:sub(i, i)

    if c == "\\" then
      table.insert(out, s:sub(i, i + 1))
      i = i + 2
    else
      table.insert(out, c == "/" and "\\/" or c)
      i = i + 1
    end
  end

  return table.concat(out)
end

---@param values { find: string, replace: string, flags: string }
---@param first? integer first line of the range; the whole buffer without it
---@param last? integer
---@return { pattern: string, command: string }
function M.new(values, first, last)
  local case = case_of(values.find, values.flags)
  local pattern = case .. values.find
  local range = "%"

  if first then
    pattern = string.format("%s\\%%>%dl\\%%<%dl\\%%(%s\\)", case, first - 1, last + 1, values.find)
    range = first .. "," .. last
  end

  return {
    pattern = pattern,
    command = string.format("%ss/%s/%s/%s", range, escape(values.find), escape(values.replace), values.flags),
  }
end

return M
