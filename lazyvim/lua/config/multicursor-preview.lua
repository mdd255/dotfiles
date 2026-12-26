-- multicursor.nvim applies typing to the other cursors only when Insert mode ends.
-- Until then, draw what is being typed at each of them. Nothing here edits the buffer.
local M = {}

local ns = vim.api.nvim_create_namespace("config_mc_preview")

local normal_pos -- cursor before Insert mode, to tell i, a, A and I apart
local changed ---@type string? text the main cursor's c command just removed
local session ---@type { buf: integer, win: integer, start: integer, place: string?, changed: string?, offset: integer?, wo: table }?

local function stop()
  local s = session
  if not s then
    return
  end
  session = nil
  if vim.api.nvim_buf_is_valid(s.buf) then
    vim.api.nvim_buf_clear_namespace(s.buf, ns, 0, -1)
  end
  if vim.api.nvim_win_is_valid(s.win) then
    vim.wo[s.win].conceallevel = s.wo.conceallevel
    vim.wo[s.win].concealcursor = s.wo.concealcursor
  end
end

-- What a c command will remove at a cursor in `col`: the text the main cursor lost, or,
-- when a whole word went and this cursor sits on a different one, that word.
local function removed(line, col, text)
  if line:sub(col + 1, col + #text) == text then
    return col + #text
  end
  if vim.fn.match(text, [[^\k\+$]]) == 0 then
    local word = vim.fn.matchstr(line:sub(col + 1), [[^\k\+]])
    if word ~= "" then
      return col + #word
    end
  end
end

-- other cursors, from the marks multicursor.nvim draws: { row, col, end_row?, end_col? }
local function cursors(buf)
  local mc = vim.api.nvim_get_namespaces()["multicursor-nvim"]
  if not mc then
    return {}
  end
  local selections, points = {}, {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, mc, 0, -1, { details = true })) do
    local row, col, details = mark[2], mark[3], mark[4]
    if details.hl_group == "MultiCursorVisual" then
      table.insert(selections, { row, col, details.end_row, details.end_col })
    elseif details.hl_group == "MultiCursorCursor" then
      table.insert(points, { row, col })
    end
  end
  -- a selecting cursor has both marks; its selection is what gets replaced
  return #selections > 0 and selections or points
end

-- where the main cursor entered Insert mode, relative to where it was
local function placement(row, col)
  if not normal_pos or normal_pos[1] ~= row then
    return nil -- o and O open a line: no preview
  end
  local line = vim.api.nvim_get_current_line()
  if col == normal_pos[2] then
    return "i"
  elseif normal_pos[2] < #line and col == normal_pos[2] + 1 + vim.str_utf_end(line, normal_pos[2] + 1) then
    return "a"
  elseif col == #line then
    return "A"
  elseif col == #line:match("^%s*") then
    return "I"
  end
end

local function column(place, row, col)
  local line = vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
  if place == "a" and #line > 0 then
    return col + 1 + vim.str_utf_end(line, col + 1)
  elseif place == "A" then
    return #line
  elseif place == "I" then
    return #line:match("^%s*")
  end
  return col
end

local function draw()
  local s = session
  if not s or vim.api.nvim_get_current_buf() ~= s.buf then
    return
  end
  vim.api.nvim_buf_clear_namespace(s.buf, ns, 0, -1)
  local start = vim.api.nvim_buf_get_extmark_by_id(s.buf, s.start_ns, s.start, {})
  local cursor = vim.api.nvim_win_get_cursor(0)
  local row, col = cursor[1] - 1, cursor[2]
  local typed = ""
  if row > start[1] or (row == start[1] and col > start[2]) then
    typed = table.concat(vim.api.nvim_buf_get_text(s.buf, start[1], start[2], row, col, {}), "↵")
  end

  for _, other in ipairs(cursors(s.buf)) do
    local r, c, end_row, end_col = unpack(other)
    local opts = {}
    if not end_row and s.changed then
      c = math.max(c + s.offset, 0)
      local line = vim.api.nvim_buf_get_lines(s.buf, r, r + 1, false)[1]
      c = math.min(c, #line)
      end_col = removed(line, c, s.changed)
      end_row = end_col and r
    elseif not end_row then
      if not s.place then
        return
      end
      c = column(s.place, r, c)
    end
    if end_row then
      -- the text that is about to be replaced
      opts.end_row, opts.end_col, opts.conceal = end_row, end_col, ""
    end
    -- an inline bar stands in for the Insert cursor, which a terminal draws only once
    local chunks = typed ~= "" and { { typed, "MultiCursorVisual" } } or {}
    table.insert(chunks, { "▏", "ConfigMcInsertCursor" })
    opts.virt_text, opts.virt_text_pos = chunks, "inline"
    vim.api.nvim_buf_set_extmark(s.buf, ns, r, c, opts)
  end
end

local start_ns = vim.api.nvim_create_namespace("config_mc_preview_start")

local function start()
  stop()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  if #cursors(buf) == 0 then
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  local row, col = cursor[1], cursor[2]
  vim.api.nvim_buf_clear_namespace(buf, start_ns, 0, -1)
  session = {
    buf = buf,
    win = win,
    start_ns = start_ns,
    start = vim.api.nvim_buf_set_extmark(buf, start_ns, row - 1, col, { right_gravity = false }),
    place = placement(row, col),
    changed = changed,
    offset = normal_pos and col - normal_pos[2] or 0,
    wo = { conceallevel = vim.wo[win].conceallevel, concealcursor = vim.wo[win].concealcursor },
  }
  changed = nil
  vim.wo[win].conceallevel = 2
  vim.wo[win].concealcursor = "i"
  draw()
end

function M.setup()
  vim.api.nvim_set_hl(0, "ConfigMcInsertCursor", { default = true, link = "iCursor" })
  local group = vim.api.nvim_create_augroup("config_mc_preview", { clear = true })
  local au = function(events, callback)
    vim.api.nvim_create_autocmd(events, { group = group, callback = callback })
  end
  au({ "CursorMoved", "ModeChanged" }, function()
    if vim.api.nvim_get_mode().mode == "n" then
      normal_pos, changed = vim.api.nvim_win_get_cursor(0), nil
    end
  end)
  au("TextYankPost", function()
    -- only single-line changes can be previewed
    if vim.v.event.operator == "c" and #vim.v.event.regcontents == 1 then
      changed = vim.v.event.regcontents[1]
    end
  end)
  au("InsertEnter", function()
    -- deferred: at InsertEnter the cursor has not moved to its Insert position yet
    vim.schedule(function()
      if vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then
        start()
      end
    end)
  end)
  au({ "TextChangedI", "TextChangedP", "CursorMovedI" }, draw)
  au({ "InsertLeave", "BufLeave" }, stop)
end

return M
