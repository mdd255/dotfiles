-- The state of one form (utils/form.lua): field values, the focused row, completion and what the
-- keys do. It reads and writes through `view`, which draws.
local completion = require("config.utils.completion")
local item_source = require("config.utils.item_source")
local field_kind = require("config.utils.field_kind")

local M = {}

---@class FormView
---@field lines fun(): string[] one per field, then the divider row and the body
---@field cursor fun(): integer, integer row (1 based) and byte column
---@field set_cursor fun(row: integer, col: integer)
---@field set_line fun(row: integer, text: string, col: integer) and leave the cursor there
---@field set_lines fun(lines: string[]) replace everything
---@field goto_row fun(row: integer) type at its end
---@field is_focused fun(): boolean
---@field is_inserting fun(): boolean
---@field redraw fun()
---@field close fun()
---@field menu CompletionView

--- Where the rows after the fields are: the divider, then the body from its first line on.
---@param fields table[]
---@return { separator: integer, body: integer }
function M.rows(fields)
  return { separator = #fields + 1, body = #fields + 2 }
end

---@param opts table as for form.form
---@param view FormView
function M.new(opts, view)
  local F = {}
  local fields = opts.fields
  local nf = #fields
  local has_body = opts.body ~= nil
  local rows = M.rows(fields)
  local sep_row, body_row = rows.separator, rows.body
  local last_row = opts.start_row or 1
  local menu = completion.new(view.menu)
  local ask_items = item_source.new()

  -- text of all fields; TextChangedI also fires once when insert mode starts and after our own edits,
  -- so only react when the text really differs from this snapshot
  local function snapshot_text()
    return table.concat(view.lines(), "\n")
  end

  local snapshot = snapshot_text()

  -- the last lines in which every field had its own row
  local good, broken = view.lines(), false

  local function line_at(row)
    return view.lines()[row] or ""
  end

  function F.data()
    local lines = view.lines()
    local data = {}

    for i, f in ipairs(fields) do
      data[f.key] = field_kind.clean(f.kind, lines[i] or "")
    end

    if has_body then
      data.body = vim.trim(table.concat(vim.list_slice(lines, body_row), "\n"))
    end

    return data
  end

  function F.notify_change()
    if opts.on_change then
      opts.on_change(F.data())
    end
  end

  local function text_changed()
    local now = snapshot_text()

    if now == snapshot then
      return false
    end

    snapshot = now

    return true
  end

  local function put(row, text, col)
    view.set_line(row, text, col)
    snapshot = snapshot_text()
    view.redraw()
    F.notify_change()
  end

  --- Show what completes the focused field: by what is typed, or the whole list with `all`.
  function F.complete(all)
    if not view.is_focused() then
      return
    end

    local row = view.cursor()
    local f = fields[row]

    if not f or not f.items then
      return
    end

    -- only a function source needs the form's values
    ask_items(f, type(f.items) == "function" and F.data() or {}, function(items)
      -- the answer may be late: the cursor has to be where it was asked from
      if not view.is_focused() or not view.is_inserting() then
        return
      end

      local r, c = view.cursor()

      if r ~= row then
        return
      end

      menu.suggest(row, line_at(row), c, items, { kind = f.kind, all = all })
    end, "complete")
  end

  -- A pasted line brings its newline along: when the rows one field became hold only one text,
  -- that text is the field's. Returns the field's row and the text.
  local function pasted(now, first, last_old, last_new)
    local row = last_old > first and first + 1 or first

    if #now <= #good or last_old - first > 1 or row < 1 or row > nf then
      return
    end

    local found

    for i = row, last_new do
      if now[i] ~= "" then
        if found then
          return
        end

        found = now[i]
      end
    end

    return row, found
  end

  --- Every change to the lines, as nvim_buf_attach reports it (rows from 0, ends excluded). A field
  --- is the row it is on, so a line added or removed above the body shifts values: take it back.
  function F.edited(first, last_old, last_new)
    if broken then
      return
    end

    local fixed = has_body and body_row - 1 or nf

    if first >= fixed or last_old == last_new then
      -- kept a tick later: one command can rewrite a row first and only then remove its neighbour
      vim.schedule(function()
        if not broken then
          good = view.lines()
        end
      end)

      return
    end

    broken = true

    local row, text = pasted(view.lines(), first, last_old, last_new)
    local taken = text ~= nil and text ~= good[row]
    row = row or math.min(first + 1, nf)

    -- the text is locked while the change is being reported
    vim.schedule(function()
      if taken then
        good[row] = text
      else
        vim.notify("A field takes one line", vim.log.levels.WARN, { title = opts.notify_title })
      end

      view.set_lines(good)
      broken = false
      view.set_cursor(row, #(good[row] or ""))
      snapshot = snapshot_text()
      view.redraw()
      F.notify_change()
    end)
  end

  --- The text may have changed by typing: redraw, suggest and report it, once per change.
  function F.typed()
    if not text_changed() then
      return
    end

    vim.schedule(function()
      view.redraw()
      F.complete()
      F.notify_change()
    end)
  end

  function F.leave()
    menu.close()
  end

  function F.goto_row(row)
    menu.close()
    view.goto_row(math.min(row, #view.lines()))
  end

  function F.cycle(step)
    menu.close()
    local row = view.cursor()
    local order = {}

    for i = 1, nf do
      table.insert(order, i)
    end

    if has_body then
      table.insert(order, body_row)
    end

    local idx = 1

    for i, r in ipairs(order) do
      if row >= r then
        idx = i
      end
    end

    F.goto_row(order[(idx - 1 + step) % #order + 1])
  end

  --- Keeps the cursor off the divider row and drops a menu it moved away from (arrows, mouse, ...).
  function F.moved()
    local r, c = view.cursor()

    if has_body and r == sep_row then
      -- moving down -> body, moving up -> last field
      r = last_row <= nf and body_row or nf
      view.set_cursor(r, #line_at(r))
    end

    last_row = r

    if menu.is_open() and menu.left(r, line_at(r), c) then
      menu.close()
    end
  end

  --- Field rows are fixed lines: would deleting here join or remove one, and so shift the values?
  ---@param forward boolean deleting what follows the cursor, not what precedes it
  function F.locked(forward)
    local row, col = view.cursor()

    if row > nf and not (has_body and row <= body_row) then
      return false
    end

    if forward then
      return col >= #line_at(row)
    end

    return col == 0
  end

  --- Backspace at the end of an enum value takes all of it. The edit to make, or nil where one
  --- character should go as usual; the caller applies it once the text may change again.
  ---@return fun()?
  function F.erase()
    local row, col = view.cursor()
    local f = fields[row]

    if not f or not f.items or f.kind == "text" then
      return
    end

    local line = line_at(row)
    local before, after = line:sub(1, col), line:sub(col + 1)

    if after ~= "" and not (f.kind == "list" and after:match("^,")) then
      return
    end

    -- a list's separator goes with the value before it
    local value = f.kind == "list" and before:gsub(",%s*$", "") or before
    local start = field_kind.segment(f.kind, value)
    local items

    ask_items(f, type(f.items) == "function" and F.data() or {}, function(list)
      items = list
    end, "erase")

    if not items or not field_kind.named(items, vim.trim(value:sub(start))) then
      return
    end

    local head = value:sub(1, start - 1)

    -- nor is one left doubled, or at the front
    if after:match("^,") and (head == "" or head:match(",%s*$")) then
      after = after:gsub("^,%s*", "")
    end

    return function()
      menu.close()
      put(row, head .. after, start - 1)
    end
  end

  -- the divider and every row above it must stay
  local function fixed_row()
    local row = view.cursor()

    return row <= nf or (has_body and row <= body_row)
  end

  --- Delete the cursor's row, which for a fixed one is to clear it. False where the row is free to go.
  function F.delete_row()
    if not fixed_row() then
      return false
    end

    local row = view.cursor()
    view.set_line(row, "", 0)

    return true
  end

  -- the selected menu entry goes in place of the typed text
  local function menu_move(step)
    local row, col = view.cursor()
    local text, at = menu.step(line_at(row), col, step)

    if text then
      put(row, text, at)
    end
  end

  --- <Tab> (1) and <S-Tab> (-1) walk the menu; <Tab> opens it first when closed.
  function F.tab(step)
    if step > 0 and not menu.is_open() then
      F.complete(true)
    else
      menu_move(step)
    end
  end

  --- A choice is one of its items: put each in `data` as the item is written. False while items
  --- are still loading (the submit is then repeated) or when one is not an item.
  local function choices_hold(data)
    for i, f in ipairs(fields) do
      if (field_kind.strict(f.kind) or f.strict) and f.items and data[f.key] ~= "" then
        local items, failed, later

        ask_items(f, data, function(list, load_failed)
          if not later then
            items, failed = list, load_failed
          elseif view.is_focused() then
            F.submit()
          end
        end, "submit")

        if not items then
          later = true
          return false
        end

        -- items that could not be loaded leave nothing to check against
        if not failed then
          local words = f.kind == "list" and vim.split(data[f.key], ",") or { data[f.key] }

          for n, typed in ipairs(words) do
            words[n] = field_kind.named(items, typed)

            if not words[n] then
              local msg = f.label .. ": no such choice: " .. typed
              vim.notify(msg, vim.log.levels.WARN, { title = opts.notify_title })
              F.goto_row(i)
              return false
            end
          end

          data[f.key] = table.concat(words, ",")
        end
      end
    end

    return true
  end

  function F.submit()
    local data = F.data()

    for i, f in ipairs(fields) do
      if f.required and data[f.key] == "" then
        vim.notify(f.label .. " is required", vim.log.levels.WARN, { title = opts.notify_title })
        F.goto_row(i)
        return
      end
    end

    if not choices_hold(data) then
      return
    end

    for _, f in ipairs(fields) do
      if f.kind == "list" then
        data[f.key] = field_kind.unique(data[f.key])
      end
    end

    menu.close()
    -- queued before the close, so that whoever watches the close already finds it submitted
    vim.schedule(function()
      opts.on_submit(data)
    end)
    view.close()
  end

  --- <CR>: accept, else go on, else submit. False where it should start a new line.
  function F.enter()
    local row, col = view.cursor()
    local f = fields[row]
    local text, at = menu.accept(line_at(row), col)

    if text then
      put(row, text, at)

      -- a list stays for its next entry
      if not (f and field_kind.suffix(f.kind) ~= "") and (row < nf or has_body) then
        F.cycle(1)
      end

      return true
    end

    menu.close()

    if row < nf or (has_body and (row == nf or row == sep_row)) then
      F.cycle(1)
    elseif row == nf then
      F.submit()
    else
      return false
    end

    return true
  end

  return F
end

return M
