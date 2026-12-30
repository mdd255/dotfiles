-- Helix-style "select, then act". w/b/l/L highlight text while Neovim stays in
-- Normal mode; c/y/d/p and the keys that opt in with `accept` act on it, any other command drops it.
local keymap = require("config.utils.keymap")
local positions = require("config.features.preselect.text")
local cursors = require("config.features.preselect.cursors")
local search = require("config.features.preselect.search")
local map, feed, typed_count, before = keymap.map, keymap.feed, keymap.typed_count, positions.before

local M = {}

local ns = vim.api.nvim_create_namespace("config_select")

---@type { buf: integer, from: integer[], to: integer[], cursor: integer[], tick: integer, saved: table, find: table?, keys: string }?
local selection

function M.clear()
  local sel = selection

  if not sel then
    return
  end

  selection = nil

  if not vim.api.nvim_buf_is_valid(sel.buf) then
    return
  end

  vim.api.nvim_buf_clear_namespace(sel.buf, ns, 0, -1)

  vim.api.nvim_buf_call(sel.buf, function()
    for lhs, previous in pairs(sel.saved) do
      pcall(vim.keymap.del, "n", lhs, { buffer = sel.buf })

      if previous then
        vim.fn.mapset("n", false, previous)
      end
    end
  end)
end

--- Selected text, or nil when nothing is selected.
function M.text()
  if not selection then
    return nil
  end

  local from, to = selection.from, selection.to
  return table.concat(vim.api.nvim_buf_get_text(0, from[1] - 1, from[2], to[1] - 1, positions.end_col(to), {}), "\n")
end

-- turn the highlight into a real Visual selection
local function to_visual()
  local sel = selection
  M.clear()
  vim.api.nvim_win_set_cursor(0, sel.from)
  vim.cmd("normal! v")
  vim.api.nvim_win_set_cursor(0, sel.to)
end

local function operate(keys, remap)
  return function()
    local prefix = '"' .. vim.v.register .. typed_count()
    to_visual()
    feed(prefix .. keys, remap and "m" or "n")
  end
end

local function insert_at(edge, key)
  return function()
    local pos, count = selection[edge], typed_count()
    M.clear()
    vim.api.nvim_win_set_cursor(0, pos)
    feed(count .. key)
  end
end

-- keys that only mean something while text is selected
local actions = {
  c = operate("c"),
  d = operate("d"),
  y = operate("y"),
  p = operate("P"), -- P keeps the register
  -- grow this selection to the surrounding node, instead of starting over at the cursor
  ["<Tab>"] = function()
    local count = typed_count()
    to_visual()
    feed(count .. "an", "m")
  end,
  ["<Esc>"] = function()
    M.clear()
    vim.cmd("nohlsearch")
  end,
}

--- The keys that type at an end of a selection, on one cursor or on many.
M.INSERT = {
  k = { edge = "from", key = "i" },
  a = { edge = "to", key = "a" },
}

for lhs, to in pairs(M.INSERT) do
  actions[lhs] = insert_at(to.edge, to.key)
end

--- Let the Visual mapping of `lhs` work on a selection too. Call it where the key is mapped: a key
--- that has not opted in drops the selection, as any other command does.
---@param lhs string
function M.accept(lhs)
  actions[lhs] = operate(lhs, true)
end

local repeat_find, undo_find

local reading = false -- an l/L target is being typed, which is not a key to judge

-- what may be typed while text is selected, besides a count and a register
-- declared once: `setup` maps these and the watcher lets them through
local MOTIONS = {
  w = { step = 1, desc = "Select next word" },
  b = { step = -1, desc = "Select previous word" },
  l = { step = 1, find = true, desc = "Select up to char" },
  L = { step = -1, find = true, desc = "Select back up to char" },
}

-- "done" when `typed` is a whole selection key, "partial" when it could become one
local function judge(typed, saved)
  local rest = typed:gsub("^[1-9]%d*", "")

  if rest:sub(1, 1) == '"' then
    if #rest < 3 then
      return "partial"
    end

    rest = rest:sub(3):gsub("^[1-9]%d*", "")
  end

  if rest == "" then
    return "partial"
  end

  if saved[rest] ~= nil or MOTIONS[rest] then
    return "done"
  end

  for _, lhs in ipairs(vim.list_extend(vim.tbl_keys(saved), vim.tbl_keys(MOTIONS))) do
    if vim.startswith(lhs, rest) then
      return "partial"
    end
  end
end

-- Every key passes here before its mapping runs, so one that is not for the selection drops it
-- even when more keys are already waiting, or when it does nothing (`k` on the first line).
local function watch(key, typed)
  if not selection or reading then
    return
  end

  -- a macro has no typed keys, and reports its Lua mappings by an internal key
  if typed == "" then
    -- 0x80 starts that internal key. Test it before calling into Vimscript, which during a
    -- macro loses the Lua mapping that is about to run.
    if key:byte(1) == 0x80 or vim.fn.reg_executing() == "" then
      return
    end

    typed = key
  end

  local keys = selection.keys .. vim.fn.keytrans(typed)
  local verdict = judge(keys, selection.saved)

  if not verdict then
    M.clear()
  else
    selection.keys = verdict == "done" and "" or keys
  end
end

-- `find` is set for l/L selections: { char, direction, origin = where it started, trail = earlier cursors }
local function highlight(from, to, cursor, find)
  M.clear()

  -- one highlight cannot serve several cursors: select for real, which each of them replays
  if cursors.any() then
    vim.api.nvim_win_set_cursor(0, vim.deep_equal(cursor, from) and to or from)
    vim.cmd("normal! v")
    vim.api.nvim_win_set_cursor(0, cursor)
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_extmark(buf, ns, from[1] - 1, from[2], {
    end_row = to[1] - 1,
    end_col = positions.end_col(to),
    hl_group = "Visual",
  })

  local keys = actions

  if find then
    keys = vim.tbl_extend("force", { ["."] = repeat_find, [","] = undo_find }, actions)
  end

  local saved = {}

  for lhs, action in pairs(keys) do
    local previous = vim.fn.maparg(lhs, "n", false, true)
    saved[lhs] = previous.buffer == 1 and previous or false
    vim.keymap.set("n", lhs, action, { buffer = buf, nowait = true, desc = "Selection " .. lhs })
  end

  vim.api.nvim_win_set_cursor(0, cursor)
  selection = {
    buf = buf,
    from = from,
    to = to,
    cursor = cursor,
    saved = saved,
    find = find,
    keys = "",
    tick = vim.api.nvim_buf_get_changedtick(buf),
  }
end

local function word_motion(direction, key)
  return function()
    if vim.bo.buftype ~= "" then
      return feed(typed_count() .. key)
    end

    -- a count spans that many words in one selection, starting with the selected one
    local pos, selected = vim.api.nvim_win_get_cursor(0), selection ~= nil

    if selected and vim.v.count > 0 then
      -- one past the end, so b still counts a one-character last word
      pos = direction == 1 and selection.from or { selection.to[1], selection.to[2] + 1 }
      selected = false
    end

    local first, last

    for _ = 1, vim.v.count1 do
      local found = search.word(0, pos, direction, first ~= nil or selected)

      if not found then
        break
      end

      first, last = first or found, found
      pos = direction == 1 and found.to or found.from
    end

    if first then
      if direction == -1 then
        first, last = last, first
      end

      highlight(first.from, last.to, pos)
    end
  end
end

-- like t and T, the selection takes the character under the cursor going forward, not going back
local function select_find(target, find)
  if find.direction == 1 then
    highlight(find.origin, target, target, find)
  else
    highlight(target, search.previous_char(0, find.origin), target, find)
  end
end

-- l/L: Vim's t/T, selecting what the cursor passes over
local function find_motion(direction, key)
  return function()
    if vim.bo.buftype ~= "" then
      return feed(typed_count() .. key)
    end

    reading = true
    local ok, char = pcall(positions.read_char)
    reading = false

    if not ok then
      return
    end

    if not char then
      return
    end

    local cursor = vim.api.nvim_win_get_cursor(0)
    -- the same find again skips the match the cursor already stopped at
    local last = selection and selection.find
    local again = last ~= nil and last.char == char and last.direction == direction
    local target = search.target(0, cursor, char, direction, vim.v.count1, again)

    -- going back, a match right before the cursor leaves nothing to select
    if target and (direction == 1 or before(target, cursor)) then
      select_find(target, { char = char, direction = direction, origin = cursor, trail = {} })
    end
  end
end

-- extend to the next match
function repeat_find()
  local find = selection.find
  local target = search.target(0, selection.cursor, find.char, find.direction, vim.v.count1, true)

  if target then
    table.insert(find.trail, selection.cursor)
    select_find(target, find)
  end
end

-- shrink by one repeat per count; past the first find, return to where it started
function undo_find()
  local find = selection.find
  local previous

  for _ = 1, vim.v.count1 do
    previous = table.remove(find.trail)

    if not previous then
      break
    end
  end

  if previous then
    select_find(previous, find)
  else
    M.clear()
    vim.api.nvim_win_set_cursor(0, find.origin)
  end
end

function M.setup()
  local maps = {}

  for key, motion in pairs(MOTIONS) do
    local build = motion.find and find_motion or word_motion
    table.insert(maps, { key, build(motion.step, key), { desc = motion.desc } })
  end

  map(maps, nil, { modes = "n", silent = false })

  local group = vim.api.nvim_create_augroup("config_select", { clear = true })

  vim.on_key(watch, ns)

  vim.api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "ModeChanged", "BufLeave", "InsertEnter" }, {
    group = group,
    callback = function(event)
      if not selection then
        return
      end

      if event.event == "CursorMoved" or event.event == "TextChanged" then
        local moved = not vim.deep_equal(vim.api.nvim_win_get_cursor(0), selection.cursor)

        if not moved and vim.api.nvim_buf_get_changedtick(0) == selection.tick then
          return
        end
      elseif event.event == "ModeChanged" then
        -- only leaving Normal mode for Visual/Insert drops it; getcharstr and : do not
        if not event.match:match("^n:[vVi\22]") then
          return
        end
      end

      M.clear()
    end,
  })
end

return M
