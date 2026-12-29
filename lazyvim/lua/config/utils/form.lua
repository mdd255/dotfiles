local M = {}

local FORM_NS = vim.api.nvim_create_namespace("UtilsForm")

-- statuscolumn for M.form: plain gutter, but separator rows draw ── so they meet the border
function M._form_statuscol()
  local ok, sep_row = pcall(vim.api.nvim_win_get_var, vim.g.statusline_winid, "form_sep_row")

  if vim.v.virtnum < 0 or (ok and vim.v.virtnum == 0 and vim.v.lnum == sep_row) then
    return "%#FloatBorder#──%*"
  end

  return "  "
end

local function form_normalize_items(list)
  local out = {}

  for _, it in ipairs(list or {}) do
    if type(it) == "string" then
      table.insert(out, { word = it })
    elseif it.word and it.word ~= "" then
      table.insert(out, it)
    end
  end

  return out
end

-- Single float form: one line per field (+ optional multi-line body).
-- opts = {
--   title = " icon  Title ", submit_label = "create", width = 0.7 (fraction), notify_title = "...",
--   extra_height = 0 (extra rows below the fields, body-less forms),
--   fields = { {
--     key, label, icon, value, hint, required,
--     compact = true,  -- comma separated value, whitespace stripped, completes the last segment
--     items = list | function(cb, data) cb(list) end,  -- completion menu entries: "str" | { word, menu }
--   } },
--   body = { hint = "placeholder" } | nil,
--   on_submit = function(data) end,
--   on_change = function(data) end,  -- optional: after every text edit (live preview)
--   on_close = function() end,       -- optional: form buffer wiped (submit or cancel)
-- }
-- Keys: <C-n>/<C-e> next/prev field, <Tab>/<S-Tab> walk completion menu, <CR> accept / next / submit,
-- <C-CR> submit, q (normal) cancel.
function M.form(opts)
  local fields = opts.fields
  local nf = #fields
  local has_body = opts.body ~= nil
  local sep_row = nf + 1
  local body_row = nf + 2
  local min_lines = has_body and body_row or nf
  local any_items = false

  for _, f in ipairs(fields) do
    any_items = any_items or f.items ~= nil
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = has_body and "markdown" or "text"

  local init = {}

  for i, f in ipairs(fields) do
    init[i] = f.value or ""
  end

  while #init < min_lines do
    table.insert(init, "")
  end

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, init)

  local label_w = 0

  for _, f in ipairs(fields) do
    label_w = math.max(label_w, vim.fn.strdisplaywidth(f.label))
  end

  local function label_text(f)
    return string.format("%s  %s", f.icon or " ", f.label .. string.rep(" ", label_w - vim.fn.strdisplaywidth(f.label)))
  end

  local join_col = vim.fn.strdisplaywidth(label_text(fields[1])) + 1
  local text_off = 2 + (join_col - 1) + 3 -- gutter + label + " │ ": where field text starts in the window

  local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
  local width = math.floor(ui.width * (opts.width or (has_body and 0.7 or 0.5)))
  local height = has_body and math.floor(ui.height * 0.65) or (nf * 2 + (opts.extra_height or 0)) -- fields + separators + one empty line

  local footer = {
    { " <C-CR>", "DiagnosticOk" },
    { " " .. (opts.submit_label or "confirm") .. "  ", "Comment" },
  }

  if any_items then
    vim.list_extend(footer, { { "<Tab>", "DiagnosticWarn" }, { " choose ", "Comment" } })
  end

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((ui.height - height) / 2),
    col = math.floor((ui.width - width) / 2),
    style = "minimal",
    border = "rounded",
    title = { { opts.title or " Form ", "DiagnosticInfo" } },
    title_pos = "center",
    footer = footer,
    footer_pos = "center",
  })

  vim.b[buf].completion = false -- blink.cmp off: the form drives its own completion menu
  vim.w[win].form_sep_row = has_body and sep_row or -1
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].cursorline = false
  vim.wo[win].statuscolumn = "%!v:lua.require'config.utils.form'._form_statuscol()"
  vim.wo[win].winhighlight = "FloatBorder:DiagnosticInfo"

  local function render()
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end

    while vim.api.nvim_buf_line_count(buf) < min_lines do
      vim.api.nvim_buf_set_lines(buf, -1, -1, false, { "" })
    end

    vim.api.nvim_buf_clear_namespace(buf, FORM_NS, 0, -1)

    local lines = vim.api.nvim_buf_get_lines(buf, 0, nf, false)
    local w = (vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or width) - 2

    -- horizontal rule across the window; junction sits under the label/value divider
    local function rule(junction)
      return string.rep("─", join_col) .. junction .. string.rep("─", math.max(w - join_col - 1, 0))
    end

    for i, f in ipairs(fields) do
      vim.api.nvim_buf_set_extmark(buf, FORM_NS, i - 1, 0, {
        virt_text = { { label_text(f), "DiagnosticInfo" }, { " │ ", "FloatBorder" } },
        virt_text_pos = "inline",
        right_gravity = false,
      })

      if (lines[i] or "") == "" then
        local hint = f.hint or (f.items and "<Tab> to choose" or "")

        vim.api.nvim_buf_set_extmark(buf, FORM_NS, i - 1, 0, {
          virt_text = { { hint, "Comment" } },
          virt_text_pos = "eol",
        })
      end

      if i < nf then
        vim.api.nvim_buf_set_extmark(buf, FORM_NS, i - 1, 0, {
          virt_lines = { { { rule("┼"), "FloatBorder" } } },
        })
      end
    end

    if has_body then
      vim.api.nvim_buf_set_extmark(buf, FORM_NS, sep_row - 1, 0, {
        virt_text = { { rule("┴"), "FloatBorder" } },
        virt_text_pos = "overlay",
      })

      if (vim.api.nvim_buf_get_lines(buf, body_row - 1, body_row, false)[1] or "") == "" then
        vim.api.nvim_buf_set_extmark(buf, FORM_NS, body_row - 1, 0, {
          virt_text = { { opts.body.hint or "", "Comment" } },
          virt_text_pos = "eol",
        })
      end
    end
  end

  render()

  local function parse()
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local data = {}

    for i, f in ipairs(fields) do
      local v = vim.trim(lines[i] or "")

      if f.compact then
        v = v:gsub("%s+", "")
      end

      data[f.key] = v
    end

    if has_body then
      data.body = vim.trim(table.concat(vim.list_slice(lines, body_row), "\n"))
    end

    return data
  end

  -- text of all fields; TextChangedI also fires once when insert mode starts and after our own edits,
  -- so only react when the text really differs from this snapshot
  local function snapshot_text()
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end

  local snapshot = snapshot_text()

  local function notify_change()
    if opts.on_change then
      opts.on_change(parse())
    end
  end

  local menu = require("config.utils.form_menu").new(win, text_off)

  local function menu_move(step)
    if not menu.is_open() then
      return
    end

    menu.step(step)

    -- auto insert: put the selected word in place of the typed token
    local row, col = unpack(vim.api.nvim_win_get_cursor(win))
    local line = vim.api.nvim_get_current_line()
    local word = menu.items[menu.sel].word
    local new = line:sub(1, menu.start - 1) .. word .. line:sub(col + 1)

    vim.api.nvim_set_current_line(new)
    vim.api.nvim_win_set_cursor(win, { row, menu.start - 1 + #word })
    snapshot = snapshot_text()
    render()
    notify_change()
  end

  -- completion menu of the field's items, filtered by what is typed (last segment for compact fields)
  local function show_completion(all)
    if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_get_current_win() ~= win then
      return
    end

    if not vim.fn.mode():match("^i") then
      return
    end

    local row, col = unpack(vim.api.nvim_win_get_cursor(win))
    local f = fields[row]

    if not f or not f.items then
      return
    end

    local function present(list)
      if not vim.api.nvim_win_is_valid(win) or not vim.fn.mode():match("^i") then
        return
      end

      local r, c = unpack(vim.api.nvim_win_get_cursor(win))

      if r ~= row then
        return
      end

      local line = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""
      local before = line:sub(1, c)
      local start = f.compact and (before:match(".*,()") or 1) or 1
      local current = before:sub(start)
      local token = all and "" or current:lower()

      if not all and current == "" then
        menu.close() -- typed menus need at least one character; <Tab> opens the full list
        return
      end
      local chosen = {}

      if f.compact then
        for part in line:gmatch("[^,]+") do
          chosen[vim.trim(part)] = true
        end
      end

      local matches = {}

      for _, it in ipairs(form_normalize_items(list)) do
        local lw = it.word:lower()

        if lw ~= token and not chosen[it.word] and (token == "" or lw:find(token, 1, true)) then
          local ms, me
          if token ~= "" then
            ms, me = lw:find(token, 1, true)
          end

          table.insert(matches, { word = it.word, menu = it.menu, mstart = ms, mend = me })
        end
      end

      menu.show(row, line, start, matches, 1) -- first entry preselected
    end

    if type(f.items) == "function" then
      f.items(vim.schedule_wrap(present), parse())
    else
      present(f.items)
    end
  end

  local goto_row, field_cycle, submit

  goto_row = function(row)
    menu.close()

    if not vim.api.nvim_win_is_valid(win) then
      return
    end

    row = math.min(row, vim.api.nvim_buf_line_count(buf))

    local text = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""

    vim.api.nvim_win_set_cursor(win, { row, #text })
    vim.cmd("startinsert!")
  end

  field_cycle = function(step)
    menu.close()
    local row = vim.api.nvim_win_get_cursor(win)[1]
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

    goto_row(order[(idx - 1 + step) % #order + 1])
  end

  goto_row(opts.start_row or 1)

  if opts.on_change then
    vim.schedule(notify_change) -- initial state (e.g. highlight for prefilled values)
  end


  local group = vim.api.nvim_create_augroup("UtilsForm" .. buf, { clear = true })

  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    buffer = buf,
    callback = function()
      local now = snapshot_text()

      if now == snapshot then
        return
      end

      snapshot = now

      vim.schedule(function()
        render()
        show_completion()

        notify_change()
      end)
    end,
  })

  vim.api.nvim_create_autocmd("TextChanged", {
    group = group,
    buffer = buf,
    callback = function()
      vim.schedule(render)
    end,
  })

  vim.api.nvim_create_autocmd("WinResized", { group = group, callback = vim.schedule_wrap(render) })
  vim.api.nvim_create_autocmd("InsertLeave", { group = group, buffer = buf, callback = menu.close })

  -- keeps the cursor off the divider row; also drops a menu whose row the cursor left (arrows, mouse, ...)
  local last_row = opts.start_row or 1
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    buffer = buf,
    callback = function()
      local r = vim.api.nvim_win_get_cursor(win)[1]

      if has_body and r == sep_row then
        -- skip the divider row (moving down -> body, moving up -> last field)
        r = last_row <= nf and body_row or nf
        vim.api.nvim_win_set_cursor(win, { r, #(vim.api.nvim_buf_get_lines(buf, r - 1, r, false)[1] or "") })
      end

      last_row = r

      if menu.is_open() and r ~= menu.row then
        menu.close()
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = buf,
    callback = function()
      menu.close()

      if opts.on_close then
        opts.on_close()
      end

      pcall(vim.api.nvim_del_augroup_by_id, group) -- drops the global WinResized autocmd too
    end,
  })

  local function close()
    menu.close()
    vim.cmd("stopinsert")

    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  submit = function()
    local data = parse()

    for i, f in ipairs(fields) do
      if f.required and data[f.key] == "" then
        vim.notify(f.label .. " is required", vim.log.levels.WARN, { title = opts.notify_title })
        goto_row(i)
        return
      end
    end

    close()
    vim.schedule(function()
      opts.on_submit(data)
    end)
  end

  local map_opts = { buffer = buf, nowait = true, silent = true }

  -- field rows are fixed lines: never let <BS>/<Del>/dd join or remove them (would shift values between fields)
  local function guarded(key, fallback, joins_next)
    vim.keymap.set("i", key, function()
      local pos = vim.api.nvim_win_get_cursor(win)
      local row, col = pos[1], pos[2]
      local line = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""
      local locked = row <= nf or (has_body and row <= body_row)

      if locked and ((not joins_next and col == 0) or (joins_next and col >= #line)) then
        return ""
      end

      return vim.api.nvim_replace_termcodes(fallback, true, false, true)
    end, vim.tbl_extend("force", map_opts, { expr = true, replace_keycodes = false }))
  end

  guarded("<BS>", "<BS>")
  guarded("<C-h>", "<C-h>")
  guarded("<C-w>", "<C-w>")
  guarded("<C-u>", "<C-u>")
  guarded("<Del>", "<Del>", true)

  vim.keymap.set("n", "dd", function()
    local row = vim.api.nvim_win_get_cursor(win)[1]

    if row <= nf or (has_body and row <= body_row) then
      vim.api.nvim_buf_set_lines(buf, row - 1, row, false, { "" }) -- clear, keep the line
    else
      vim.cmd("normal! dd")
    end
  end, map_opts)


  vim.keymap.set({ "n", "i" }, "<C-CR>", submit, map_opts)
  vim.keymap.set("n", "q", close, map_opts)

  vim.keymap.set({ "n", "i" }, "<C-n>", function()
    field_cycle(1)
  end, map_opts)

  vim.keymap.set({ "n", "i" }, "<C-e>", function()
    field_cycle(-1)
  end, map_opts)

  vim.keymap.set({ "n", "i" }, "<S-CR>", function()
    field_cycle(-1)
  end, map_opts)

  -- <Tab>/<S-Tab>: walk the completion menu (open it first when closed)
  vim.keymap.set("i", "<Tab>", function()
    if menu.is_open() then
      menu_move(1)
    else
      show_completion(true)
    end
  end, map_opts)

  vim.keymap.set("i", "<S-Tab>", function()
    menu_move(-1)
  end, map_opts)

  vim.keymap.set("i", "<CR>", function()
    local row = vim.api.nvim_win_get_cursor(win)[1]
    local f = fields[row]

    if menu.is_open() and menu.sel > 0 then
      -- accept the highlighted entry, then continue
      local item = menu.items[menu.sel]
      local col = vim.api.nvim_win_get_cursor(win)[2]
      local line = vim.api.nvim_get_current_line()
      local new = line:sub(1, menu.start - 1) .. item.word

      menu.close()

      if f and f.compact then
        new = new .. ","
      end

      vim.api.nvim_set_current_line(new .. line:sub(col + 1))
      vim.api.nvim_win_set_cursor(win, { row, #new })
      snapshot = snapshot_text()
      render()
      notify_change()

      if f and f.compact then
        show_completion()
      elseif row < nf or has_body then
        field_cycle(1)
      end

      return
    end

    menu.close()

    if row < nf or (row == nf and has_body) then
      field_cycle(1)
    elseif row == nf then
      submit()
    elseif has_body and row == sep_row then
      field_cycle(1) -- divider row takes no input
    else
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "n", false)
    end
  end, map_opts)
end

return M
