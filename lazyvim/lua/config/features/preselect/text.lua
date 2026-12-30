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
  local line = M.line_at(row)

  -- one pass: asking for the nth match rescans the line each time, which stalls on a long one
  return vim.tbl_map(function(match)
    return { from = { row, match.byteidx }, to = { row, M.last_char(line, match.byteidx + #match.text) } }
  end, vim.fn.matchstrlist({ line }, pattern))
end

return M
