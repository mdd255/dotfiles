-- The seam to multicursor.nvim: the only module that knows how it works. Positions are those of
-- config/features/preselect/text.lua; the plugin counts columns from 1.
local M = {}

local function plugin()
  return require("multicursor-nvim")
end

local function to_mc(pos)
  return { pos[1], pos[2] + 1 }
end

local function from_mc(pos)
  return { pos[1], pos[2] - 1 }
end

--- Whether there is more than one cursor. False without the plugin.
function M.any()
  local ok, mc = pcall(require, "multicursor-nvim")
  return ok and mc.hasCursors()
end

---@class CursorEdit
---@field from integer[] the start of the main cursor's selection
---@field to integer[] its last character
---@field lines string[] the selected text
---@field taken integer[][] where every cursor's selection starts, the main one's included
---@field add fun(from: integer[], to: integer[]) a cursor selecting that, the main one staying
---@field move fun(from: integer[], to: integer[]) the main cursor selects that, leaving one behind

--- Change the cursors, starting from Visual mode.
---@param change fun(edit: CursorEdit)
function M.edit(change)
  plugin().action(function(ctx)
    local main = ctx:mainCursor()
    local from, to = main:getVisual()

    change({
      from = from_mc(from),
      to = from_mc(to),
      lines = main:getVisualLines(),
      taken = vim.tbl_map(function(cursor)
        return from_mc((cursor:getVisual()))
      end, ctx:getCursors()),
      add = function(a, b)
        main:clone():setVisual(to_mc(a), to_mc(b))
      end,
      move = function(a, b)
        main:clone()
        main:setVisual(to_mc(a), to_mc(b))
      end,
    })
  end)
end

--- Drop every selection, leaving its cursor on the `edge` end.
---@param edge "from"|"to"
function M.collapse(edge)
  plugin().action(function(ctx)
    ctx:forEachCursor(function(cursor)
      local from, to = cursor:getVisual()
      local pos = edge == "from" and from or to
      cursor:setMode("n")
      cursor:setPos({ pos[1], pos[2] })
    end)
  end)
end

function M.clear()
  plugin().clearCursors()
end

--- Keymaps that only exist while there are several cursors.
---@param define fun(map: fun(modes: string|string[], lhs: string, rhs: function, opts?: table))
function M.layer(define)
  plugin().addKeymapLayer(define)
end

--- Where the other cursors are drawn in `buf`: { row, col, end_row?, end_col? }, all 0-based. Read
--- from the plugin's own marks, which tests/cursors_spec.lua holds it to.
---@return table[] selections, table[] points
function M.marks(buf)
  local selections, points = {}, {}
  local ns = vim.api.nvim_get_namespaces()["multicursor-nvim"]

  if not ns then
    return selections, points
  end

  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
    local row, col, details = mark[2], mark[3], mark[4]

    if details.hl_group == "MultiCursorVisual" then
      table.insert(selections, { row, col, details.end_row, details.end_col })
    elseif details.hl_group == "MultiCursorCursor" then
      table.insert(points, { row, col })
    end
  end

  return selections, points
end

return M
