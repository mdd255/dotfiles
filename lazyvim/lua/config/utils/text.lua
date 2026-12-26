-- Buffer positions for the selection modules: { row, col }, row 1-based and col a
-- 0-based byte offset, as nvim_win_get_cursor returns them.
local M = {}

-- a typed printable character or Tab, or nil for Esc and other control keys
function M.read_char()
  local char = vim.fn.getcharstr()

  if #char == 0 or (char:byte() < 32 and char ~= "\t") then
    return nil
  end

  return char
end

function M.before(a, b)
  return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
end

function M.line_at(row)
  return vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
end

-- column of the character that ends at byte offset `stop` (exclusive); 0 on an empty line
function M.last_char(line, stop)
  if stop == 0 then
    return 0
  end

  return stop - 1 + vim.str_utf_start(line, stop)
end

-- byte offset just past the character at `pos`
function M.end_col(pos)
  local line = M.line_at(pos[1])

  if line == "" then
    return 0
  end

  return pos[2] + 1 + vim.str_utf_end(line, pos[2] + 1)
end

-- every match of the Vim `pattern` on `row`, as { from, to } with `to` on the last character
function M.matches(row, pattern)
  local line, found, stop = M.line_at(row), {}, 0

  -- asking for the nth match keeps \< anchored to the whole line
  for nth = 1, math.huge do
    local match = vim.fn.matchstrpos(line, pattern, 0, nth)

    if match[2] < 0 then
      break
    end

    -- the nth match may start inside the one before it
    if match[2] >= stop then
      table.insert(found, { from = { row, match[2] }, to = { row, M.last_char(line, match[3]) } })
      stop = match[3]
    end
  end

  return found
end

return M
