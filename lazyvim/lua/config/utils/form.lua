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

-- Single float form: one line per field (+ optional multi-line body).
-- opts = {
--   title = " icon  Title ", submit_label = "create", notify_title = "...",
--   fields = { {
--     key, label, icon, value, hint, required,
--     items = list | function(cb, data) cb(list) end,  -- completion menu entries: "str" | { word, menu }
--       a function is asked once per form, and again only when a `depends` field changes
--     depends = { "key" },  -- fields whose values `items` reads from `data`
--     kind = "choice",      -- what the value is (default "choice"):
--       "choice": one of the items, the first match is preselected
--       "list":   comma separated items, trimmed, each submitted once; completes the last segment
--     strict,               -- a "list" whose every entry must be one of the items, as a "choice" is
--       "text":   any text, kept as typed; an item replaces it only once chosen with <Tab>
--   } },
--   body = { hint = "placeholder" } | nil,
--   on_submit = function(data) end,
--   on_change = function(data) end,  -- optional: after every text edit (live preview)
--   on_close = function() end,       -- optional: form buffer wiped (submit or cancel)
--   on_cancel = function() end,      -- optional: closed without submitting
-- }
-- Keys: <C-n>/<C-e> next/prev field, <Tab>/<S-Tab> walk completion menu, <CR> accept / next / submit,
-- <C-CR> submit, q or <Esc> (normal; not with a body, to keep what was written) cancel.
function M.form(opts)
  if opts.on_cancel then
    local given, submitted = opts, false

    opts = vim.tbl_extend("force", given, {
      on_submit = function(data)
        submitted = true
        given.on_submit(data)
      end,
      on_close = function()
        if given.on_close then
          given.on_close()
        end

        -- scheduled: a submit hands on its data only after the current key press
        vim.schedule(function()
          if not submitted then
            given.on_cancel()
          end
        end)
      end,
    })
  end

  local fields = opts.fields
  local nf = #fields
  local has_body = opts.body ~= nil
  local form_model = require("config.utils.form_model")
  local rows = form_model.rows(fields)
  local sep_row, body_row = rows.separator, rows.body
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
  local width = math.floor(ui.width * (has_body and 0.7 or 0.5))
  local height = has_body and math.floor(ui.height * 0.65) or (nf * 2) -- fields + separators + one empty line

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
  vim.wo[win].winhighlight = "FloatBorder:DiagnosticInfo,NonText:DiagnosticInfo"

  -- a wrapped value goes on in the value column, behind the divider
  local continuation = string.rep(" ", join_col) .. "│ "

  -- as tall as the fields are once wrapped; a body has its own height and scrolls
  local function fit()
    local wanted = math.min(vim.api.nvim_win_text_height(win, {}).all + 1, math.max(ui.height - 4, 1))

    if wanted == vim.api.nvim_win_get_height(win) then
      return
    end

    vim.api.nvim_win_set_config(win, {
      relative = "editor",
      height = wanted,
      row = math.max(math.floor((ui.height - wanted) / 2), 0),
      col = math.floor((ui.width - width) / 2),
    })

    -- typing past the old height has scrolled the first field away
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = 1 })
    end)
  end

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

    if not vim.api.nvim_win_is_valid(win) then
      return
    end

    -- `showbreak` is for the whole window, so it gives way to a body line that wraps
    local body = has_body and vim.api.nvim_buf_get_lines(buf, body_row - 1, -1, false) or {}
    local wraps = vim.iter(body):any(function(line)
      return vim.fn.strdisplaywidth(line) > w
    end)

    vim.wo[win][0].showbreak = wraps and "NONE" or continuation

    if not has_body then
      fit()
    end
  end

  render()

  local model

  -- what the model (utils/form_model.lua) reads and writes
  local view = {
    menu = require("config.utils.form_menu").new(win, text_off),
    redraw = render,
    lines = function()
      return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    end,
    cursor = function()
      return unpack(vim.api.nvim_win_get_cursor(win))
    end,
    set_cursor = function(row, col)
      vim.api.nvim_win_set_cursor(win, { row, col })
    end,
    set_line = function(row, text, col)
      vim.api.nvim_buf_set_lines(buf, row - 1, row, false, { text })
      vim.api.nvim_win_set_cursor(win, { row, col })
    end,
    set_lines = function(lines)
      if vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      end
    end,
    goto_row = function(row)
      if not vim.api.nvim_win_is_valid(win) then
        return
      end

      local text = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""

      vim.api.nvim_win_set_cursor(win, { row, #text })
      vim.cmd("startinsert!")
    end,
    is_focused = function()
      return vim.api.nvim_win_is_valid(win) and vim.api.nvim_get_current_win() == win
    end,
    is_inserting = function()
      return vim.fn.mode():match("^i") ~= nil
    end,
    close = function()
      vim.cmd("stopinsert")

      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end,
  }

  model = form_model.new(opts, view)

  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function(_, _, _, first, last_old, last_new)
      model.edited(first, last_old, last_new)
    end,
  })

  model.goto_row(opts.start_row or 1)

  if opts.on_change then
    vim.schedule(model.notify_change) -- initial state (e.g. highlight for prefilled values)
  end

  local group = vim.api.nvim_create_augroup("UtilsForm" .. buf, { clear = true })

  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    buffer = buf,
    callback = model.typed,
  })

  vim.api.nvim_create_autocmd("TextChanged", {
    group = group,
    buffer = buf,
    callback = function()
      vim.schedule(render)
    end,
  })

  vim.api.nvim_create_autocmd("WinResized", { group = group, callback = vim.schedule_wrap(render) })
  vim.api.nvim_create_autocmd("InsertLeave", { group = group, buffer = buf, callback = model.leave })

  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    buffer = buf,
    callback = model.moved,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = buf,
    callback = function()
      model.leave()

      if opts.on_close then
        opts.on_close()
      end

      pcall(vim.api.nvim_del_augroup_by_id, group) -- drops the global WinResized autocmd too
    end,
  })

  local map_opts = { buffer = buf, nowait = true, silent = true }

  local function map(modes, lhs, fn)
    vim.keymap.set(modes, lhs, fn, map_opts)
  end

  -- never let <BS>/<Del>/dd join or remove field rows
  local function guarded(key, forward, whole)
    vim.keymap.set("i", key, function()
      if model.locked(forward) then
        return ""
      end

      local erase = whole and model.erase()

      if erase then
        -- the text is locked while an expr mapping runs
        vim.schedule(erase)
        return ""
      end

      return vim.api.nvim_replace_termcodes(key, true, false, true)
    end, vim.tbl_extend("force", map_opts, { expr = true, replace_keycodes = false }))
  end

  guarded("<BS>", false, true)
  guarded("<C-h>", false, true)
  guarded("<C-w>")
  guarded("<C-u>")
  guarded("<Del>", true)

  map("n", "dd", function()
    if not model.delete_row() then
      vim.cmd("normal! dd")
    end
  end)

  map({ "n", "i" }, "<C-CR>", model.submit)
  local function cancel()
    model.leave()
    view.close()
  end

  map("n", "q", cancel)

  -- a second <Esc> out of habit must not throw a written body away
  if not has_body then
    map("n", "<Esc>", cancel)
  end

  local function cycle(step)
    return function()
      model.cycle(step)
    end
  end

  map({ "n", "i" }, "<C-n>", cycle(1))
  map({ "n", "i" }, "<C-e>", cycle(-1))
  map({ "n", "i" }, "<S-CR>", cycle(-1))

  map("i", "<Tab>", function()
    model.tab(1)
  end)
  map("i", "<S-Tab>", function()
    model.tab(-1)
  end)

  map("i", "<CR>", function()
    if not model.enter() then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "n", false)
    end
  end)
end

return M
