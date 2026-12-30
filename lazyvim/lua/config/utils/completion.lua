-- Completion of one form field: what is suggested, what is selected and what accepting does.
-- Lines and byte columns in, lines and columns out; `view` draws (utils/form_menu.lua).
local field_kind = require("config.utils.field_kind")

local M = {}

---@class CompletionView
---@field show fun(row: integer, line: string, start: integer, matches: table[], sel: integer)
---@field select fun(sel: integer)
---@field close fun()

---@param view CompletionView
function M.new(view)
  local C = {}
  local open -- the menu on screen: { row, line, col, start, matches, sel, stepped, kind }

  function C.is_open()
    return open ~= nil
  end

  --- Whether the cursor moved away from what is being completed. A changed line is typing:
  --- the next `suggest` handles that.
  function C.left(row, line, col)
    return open ~= nil and (row ~= open.row or (line == open.line and col ~= open.col))
  end

  function C.close()
    open = nil
    view.close()
  end

  --- Show what completes the text before the cursor, or close the menu if nothing does.
  --- `kind` "list": comma separated, the last segment completes. "text": any text is a valid value,
  --- so nothing is preselected while typing. `all`: the whole list was asked for.
  ---@param opts { kind?: "choice"|"list"|"text", all?: boolean }
  function C.suggest(row, line, col, items, opts)
    local before = line:sub(1, col)
    local list = opts.kind == "list"
    local start = field_kind.segment(opts.kind, before)
    local typed = before:sub(start)

    if not opts.all and typed == "" then
      C.close() -- typed menus need at least one character; <Tab> opens the full list
      return
    end

    local token = opts.all and "" or typed:lower()
    local chosen, exact = {}, false

    if list then
      for part in line:gmatch("[^,]+") do
        chosen[vim.trim(part)] = true
      end
    end

    local matches = {}

    for _, it in ipairs(field_kind.items(items)) do
      local word = it.word:lower()
      local from, to = word:find(token, 1, true)

      exact = exact or (not opts.all and it.word == typed)

      if word ~= token and not chosen[it.word] and from then
        if token == "" then
          from, to = nil, nil
        end

        table.insert(matches, { word = it.word, menu = it.menu, mstart = from, mend = to })
      end
    end

    if #matches == 0 then
      C.close()
      return
    end

    -- an entry typed in full, or free text, must survive <CR>
    local keep = not opts.all and (exact or opts.kind == "text")
    open = {
      row = row,
      line = line,
      col = col,
      start = start,
      matches = matches,
      sel = keep and 0 or 1,
      kind = opts.kind,
    }
    view.show(row, line, start, matches, open.sel)
  end

  local function put(line, col, suffix)
    local text = line:sub(1, open.start - 1) .. open.matches[open.sel].word .. suffix

    open.line, open.col = text .. line:sub(col + 1), #text

    return open.line, open.col
  end

  --- Select the next (1) or previous (-1) entry and put it in place of the typed text.
  ---@return string? line, integer? col
  function C.step(line, col, step)
    if not open then
      return
    end

    local n = #open.matches

    -- the first step forward takes the preselected entry
    if not (step > 0 and not open.stepped and open.sel == 1) then
      open.sel = open.sel == 0 and (step > 0 and 1 or n) or (open.sel - 1 + step) % n + 1
    end

    open.stepped = true
    view.select(open.sel)

    return put(line, col, "")
  end

  --- Accept the selected entry and close. Nothing selected: returns nil, the text stands.
  ---@return string? line, integer? col
  function C.accept(line, col)
    if not open or open.sel == 0 then
      return
    end

    local text, at = put(line, col, field_kind.suffix(open.kind))
    C.close()

    return text, at
  end

  return C
end

return M
