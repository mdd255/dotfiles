-- Where a selection can go: the next word, the next character, every other match. Each works on
-- the buffer it is given, so that `\k` means what it means there.
local positions = require("config.features.preselect.text")
local before, line_at = positions.before, positions.line_at

local M = {}

local WORD = [==[\k\+\|[^[:keyword:][:space:]]\+]==]

local function in_buffer(buf, search)
  return vim.api.nvim_buf_call(buf, search)
end

-- walk `list` forwards (direction 1) or backwards (-1)
local function each(list, direction)
  local i = direction == 1 and 0 or #list + 1
  return function()
    i = i + direction
    return list[i]
  end
end

-- rows from `row` to the end of the buffer that `direction` points at
local function rows(row, direction)
  local stop = direction == 1 and vim.api.nvim_buf_line_count(0) or 1
  row = row - direction

  return function()
    if row ~= stop then
      row = row + direction
      return row
    end
  end
end

-- whether `a` comes before `b`, looking in `direction`
local function precedes(a, b, direction)
  if direction == 1 then
    return before(a, b)
  end

  return before(b, a)
end

--- Next word after (direction 1) or before (-1) `pos`.
---@param selected boolean whether the word under `pos` is selected already
---@return { from: integer[], to: integer[] }?
function M.word(buf, pos, direction, selected)
  -- the end of a word nearest to where we come from, and the far one
  local near, far = "from", "to"

  if direction == -1 then
    near, far = far, near
  end

  return in_buffer(buf, function()
    for row in rows(pos[1], direction) do
      for word in each(positions.matches(row, WORD), direction) do
        -- unselected, the word under the cursor counts unless the cursor ends it
        local under = precedes(pos, word[far], direction) or (direction == 1 and vim.deep_equal(pos, word.from))

        if precedes(pos, word[near], direction) or (not selected and under) then
          return word
        end
      end
    end
  end)
end

-- the places that stop just short of each `char` on `row`, approaching it in `direction`; for a
-- match at the edge of its line that is on the neighbouring line
local function targets_on(row, char, direction)
  local line = line_at(row)
  local targets, start = {}, 1

  while true do
    local at = line:find(char, start, true)

    if not at then
      return targets
    end

    start = at + #char

    if direction == 1 then
      if at > 1 then
        table.insert(targets, { row, positions.last_char(line, at - 1) })
      elseif row > 1 then
        local previous = line_at(row - 1)
        table.insert(targets, { row - 1, positions.last_char(previous, #previous) })
      end
    elseif start <= #line then
      table.insert(targets, { row, start - 1 })
    elseif row < vim.api.nvim_buf_line_count(0) then
      table.insert(targets, { row + 1, 0 })
    end
  end
end

--- The `count`th place short of `char` from `cursor` on; `beyond` leaves out the cursor's own.
function M.target(buf, cursor, char, direction, count, beyond)
  return in_buffer(buf, function()
    for row in rows(cursor[1], direction) do
      for target in each(targets_on(row, char, direction), direction) do
        if precedes(cursor, target, direction) or (not beyond and vim.deep_equal(cursor, target)) then
          count = count - 1

          if count == 0 then
            return target
          end
        end
      end
    end
  end)
end

--- The character before `pos`, on the line above when `pos` starts its line.
function M.previous_char(buf, pos)
  return in_buffer(buf, function()
    local row, stop = pos[1], pos[2]

    if stop == 0 then
      row = row - 1
      stop = #line_at(row)
    end

    return { row, positions.last_char(line_at(row), stop) }
  end)
end

--- The other matches of the text selected from `from` to `to`, whole words only when the selection
--- is one: those after it first, then from the top.
---@param taken integer[][] where a match must not start
---@return { from: integer[], to: integer[] }[]
function M.others(buf, needle, from, to, taken)
  return in_buffer(buf, function()
    local line = line_at(from[1])
    local whole = vim.fn.match(needle, [[^\k\+$]]) == 0
      and vim.fn.match(line:sub(1, from[2]), [[\k$]]) < 0
      and vim.fn.match(line:sub(to[2] + 2), [[^\k]]) < 0

    local pattern = [[\C\V]] .. vim.fn.escape(needle, [[\]])

    if whole then
      pattern = [[\<]] .. pattern .. [[\>]]
    end

    local skip = {}

    for _, pos in ipairs(taken) do
      skip[pos[1] .. ":" .. pos[2]] = true
    end

    local later, earlier = {}, {}

    for row = 1, vim.api.nvim_buf_line_count(0) do
      for _, match in ipairs(positions.matches(row, pattern)) do
        if not skip[match.from[1] .. ":" .. match.from[2]] then
          table.insert(before(from, match.from) and later or earlier, match)
        end
      end
    end

    return vim.list_extend(later, earlier)
  end)
end

return M
