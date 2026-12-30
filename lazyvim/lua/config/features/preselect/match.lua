-- Visual mode actions on a selection: add a cursor at other matches, and wrap.
local keymap = require("config.utils.keymap")
local positions = require("config.features.preselect.text")

local M = {}

-- every occurrence of `needle`; whole words only when the selection is one
local function occurrences(needle, whole)
  local pattern = [[\C\V]] .. vim.fn.escape(needle, [[\]])

  if whole then
    pattern = [[\<]] .. pattern .. [[\>]]
  end

  local found = {}

  for row = 1, vim.api.nvim_buf_line_count(0) do
    vim.list_extend(found, positions.matches(row, pattern))
  end

  return found
end

-- multicursor.nvim counts columns from 1
local function to_mc(pos)
  return { pos[1], pos[2] + 1 }
end

local function from_mc(pos)
  return { pos[1], pos[2] - 1 }
end

local busy, queued = false, 0

-- add `count` cursors, or one at every match when `count` is nil
local function match_cursors(count)
  require("multicursor-nvim").action(function(ctx)
    local main = ctx:mainCursor()
    local from, to = main:getVisual()
    local lines = main:getVisualLines()

    if #lines ~= 1 or lines[1] == "" then
      return
    end

    local needle, line = lines[1], positions.line_at(from[1])

    local whole = vim.fn.match(needle, [[^\k\+$]]) == 0
      and vim.fn.match(line:sub(1, from[2] - 1), [[\k$]]) < 0
      and vim.fn.match(line:sub(to[2] + 1), [[^\k]]) < 0

    local taken = {}

    for _, cursor in ipairs(ctx:getCursors()) do
      local start = from_mc(cursor:getVisual())
      taken[start[1] .. ":" .. start[2]] = true
    end

    -- free matches after the main cursor first, then wrap to the top
    local later, earlier = {}, {}

    for _, match in ipairs(occurrences(needle, whole)) do
      if not taken[match.from[1] .. ":" .. match.from[2]] then
        table.insert(positions.before(from_mc(from), match.from) and later or earlier, match)
      end
    end

    vim.list_extend(later, earlier)

    for i = 1, count and math.min(count, #later) or #later do
      local match_from, match_to = to_mc(later[i].from), to_mc(later[i].to)

      if not count then
        main:clone():setVisual(match_from, match_to)
      else
        -- the main cursor moves on, so the view follows the newest match
        main:clone()
        main:setVisual(match_from, match_to)
      end
    end
  end)
end

local function add_cursors(all)
  local key = all and "Z" or "z"

  return function()
    -- only a selection inside one line has matches to add; otherwise zf, zz and friends stay
    if vim.fn.mode() ~= "v" or vim.fn.line("v") ~= vim.fn.line(".") then
      return keymap.feed(keymap.typed_count() .. key)
    end

    -- multicursor.nvim cannot replay cursors that a macro added: stop the macro instead
    if vim.fn.reg_executing() ~= "" then
      while vim.fn.getchar(0) ~= 0 do
      end

      keymap.feed("<Esc>")
      return vim.notify("Macros cannot add cursors", vim.log.levels.WARN, { title = "Selection" })
    end

    local count = not all and vim.v.count1 or nil

    -- a key typed during the action below runs inside it, where another one cannot start
    if busy then
      queued = queued + (count or 0)
      return
    end

    busy = true
    local ok, err = pcall(match_cursors, count)
    busy = false

    local more = queued
    queued = 0

    if not ok then
      error(err, 0)
    end

    if more > 0 then
      vim.schedule(function()
        if vim.fn.mode() == "v" then
          match_cursors(more)
        end
      end)
    end
  end
end

local PAIRS =
  { ["("] = "()", [")"] = "()", ["["] = "[]", ["]"] = "[]", ["{"] = "{}", ["}"] = "{}", ["<"] = "<>", [">"] = "<>" }

-- returns keys rather than editing, so multicursor can replay them per cursor
local function wrap()
  local char = positions.read_char()

  if not char then
    return ""
  end

  local pair = PAIRS[char] or (char .. char)
  local open, close = pair:sub(1, #pair / 2), pair:sub(#pair / 2 + 1)
  return "<Esc>`>a" .. close .. "<Esc>`<i" .. open .. "<Esc>"
end

-- drop every selection, leaving its cursor on the `edge` end ("from" or "to"), then type there
local function insert_around(edge, key)
  local count = keymap.typed_count()

  require("multicursor-nvim").action(function(ctx)
    ctx:forEachCursor(function(cursor)
      local from, to = cursor:getVisual()
      local pos = edge == "from" and from or to
      cursor:setMode("n")
      cursor:setPos({ pos[1], pos[2] })
    end)
  end)

  -- typed for the main cursor, so multicursor.nvim replays the insert on the others
  keymap.feed(count .. key)
end

function M.setup()
  keymap.map({
    { "z", add_cursors(false), { nowait = true, desc = "Add cursor at next match" } },
    { "Z", add_cursors(true), { nowait = true, desc = "Add cursors at all matches" } },
    { "S", wrap, { expr = true, desc = "Wrap selection" } },
  }, nil, { modes = "x", silent = false })

  for _, lhs in ipairs({ "z", "Z", "S" }) do
    require("config.features.preselect").accept(lhs)
  end

  local mc = require("multicursor-nvim")

  mc.addKeymapLayer(function(layer)
    -- k and a as on a single selection, at the price of `a(`/`i(` text objects in Visual mode
    -- while cursors exist. nowait, or `a` would wait for `an`.
    layer("x", "k", function()
      insert_around("from", "i")
    end, { nowait = true })

    layer("x", "a", function()
      insert_around("to", "a")
    end, { nowait = true })

    layer({ "n", "x" }, "<Esc>", function()
      if vim.fn.mode() ~= "n" then
        keymap.feed("<Esc>")
      end

      mc.clearCursors()
    end)
  end)
end

return M
