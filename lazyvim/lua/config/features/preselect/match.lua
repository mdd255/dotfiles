-- Visual mode actions on a selection: add a cursor at other matches, and wrap.
local keymap = require("config.utils.keymap")
local positions = require("config.features.preselect.text")
local cursors = require("config.features.preselect.cursors")
local search = require("config.features.preselect.search")

local M = {}

local busy, queued = false, 0

-- add `count` cursors, or one at every match when `count` is nil
local function match_cursors(count)
  cursors.edit(function(edit)
    if #edit.lines ~= 1 or edit.lines[1] == "" then
      return
    end

    local matches = search.others(0, edit.lines[1], edit.from, edit.to, edit.taken)

    for i = 1, count and math.min(count, #matches) or #matches do
      -- with a count the main cursor moves on, so the view follows the newest match
      local place = count and edit.move or edit.add
      place(matches[i].from, matches[i].to)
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

  cursors.collapse(edge)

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

  cursors.layer(function(layer)
    -- k and a as on a single selection, at the price of `a(`/`i(` text objects in Visual mode
    -- while cursors exist. nowait, or `a` would wait for `an`.
    for lhs, to in pairs(require("config.features.preselect").INSERT) do
      layer("x", lhs, function()
        insert_around(to.edge, to.key)
      end, { nowait = true })
    end

    layer({ "n", "x" }, "<Esc>", function()
      if vim.fn.mode() ~= "n" then
        keymap.feed("<Esc>")
      end

      cursors.clear()
    end)
  end)
end

return M
