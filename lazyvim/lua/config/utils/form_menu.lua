-- Completion menu of utils/form.lua: a float whose first entry sits on the line below the cursor.
local M = {}

local MENU_NS = vim.api.nvim_create_namespace("UtilsFormMenu")

---@param win integer form window
---@param text_off integer window column where field text starts
function M.new(win, text_off)
  local menu = { buf = nil, win = nil, items = {}, sel = 0, start = 1 }

  function menu.is_open()
    return menu.win ~= nil and vim.api.nvim_win_is_valid(menu.win)
  end

  function menu.close()
    if menu.is_open() then
      vim.api.nvim_win_close(menu.win, true)
    end

    menu.win = nil
    menu.items = {}
    menu.sel = 0
  end

  local function menu_hl(name, fallback)
    return vim.fn.hlexists(name) == 1 and name or fallback
  end

  local MENU_ICON = "󰉿" -- blink "Text" kind icon

  -- same layout as blink: " <icon>  label desc ", matched chars highlighted, long entries cut to one line
  local function menu_fit(text, max)
    if max <= 0 then
      return ""
    end

    if vim.fn.strdisplaywidth(text) <= max then
      return text
    end

    return vim.fn.strcharpart(text, 0, math.max(max - 1, 0)) .. "…"
  end

  local function menu_draw()
    local lines, parts = {}, {}
    local prefix = " " .. MENU_ICON .. "  "
    local avail = menu.width - vim.fn.strdisplaywidth(prefix) - 1

    vim.api.nvim_buf_clear_namespace(menu.buf, MENU_NS, 0, -1)

    for i, it in ipairs(menu.items) do
      local word = menu_fit(it.word, avail)
      local desc = ""

      if it.menu and it.menu ~= "" then
        local room = avail - vim.fn.strdisplaywidth(word) - 1

        if room >= 2 then
          desc = menu_fit(it.menu, room)
        end
      end

      parts[i] = { word = word, desc = desc }
      lines[i] = prefix .. word .. (desc ~= "" and (" " .. desc) or "") .. " "
    end

    vim.api.nvim_buf_set_lines(menu.buf, 0, -1, false, lines)

    local kind_hl = menu_hl("BlinkCmpKindText", menu_hl("BlinkCmpKind", "PmenuKind"))
    local label_hl = menu_hl("BlinkCmpLabel", "Pmenu")
    local match_hl = menu_hl("BlinkCmpLabelMatch", "Special")
    local desc_hl = menu_hl("BlinkCmpLabelDescription", "PmenuExtra")

    for i, it in ipairs(menu.items) do
      local p = parts[i]

      vim.api.nvim_buf_set_extmark(menu.buf, MENU_NS, i - 1, 1, { end_col = 1 + #MENU_ICON, hl_group = kind_hl })

      vim.api.nvim_buf_set_extmark(
        menu.buf,
        MENU_NS,
        i - 1,
        #prefix,
        { end_col = #prefix + #p.word, hl_group = label_hl }
      )

      if it.mstart and it.mstart <= #p.word then
        vim.api.nvim_buf_set_extmark(menu.buf, MENU_NS, i - 1, #prefix + it.mstart - 1, {
          end_col = #prefix + math.min(it.mend, #p.word),
          hl_group = match_hl,
          priority = 200,
        })
      end

      if p.desc ~= "" then
        vim.api.nvim_buf_set_extmark(
          menu.buf,
          MENU_NS,
          i - 1,
          #prefix + #p.word + 1,
          { end_col = #lines[i] - 1, hl_group = desc_hl }
        )
      end
    end

    -- selected row: explicit line highlight (cursorline is not drawn in non-current windows)
    vim.wo[menu.win].cursorline = false

    if menu.sel > 0 then
      vim.api.nvim_buf_set_extmark(
        menu.buf,
        MENU_NS,
        menu.sel - 1,
        0,
        { line_hl_group = "UtilsFormMenuSel", priority = 100 }
      )
    end

    vim.api.nvim_win_set_cursor(menu.win, { math.max(menu.sel, 1), 0 })
  end

  function menu.show(row, line, start, matches, sel)
    if #matches == 0 then
      menu.close()
      return
    end

    menu.items = matches
    menu.start = start
    menu.row = row
    menu.sel = sel or 1 -- first entry preselected
    menu.engaged = false -- first <Tab> selects entry 1 instead of moving to 2

    local w = 15 -- blink min_width

    for _, it in ipairs(matches) do
      local ww = 1 + vim.fn.strdisplaywidth(MENU_ICON) + 2 + vim.fn.strdisplaywidth(it.word) + 1

      if it.menu and it.menu ~= "" then
        ww = ww + 1 + vim.fn.strdisplaywidth(it.menu)
      end

      w = math.max(w, ww)
    end

    w = math.min(w, 80, vim.o.columns - 4)
    menu.width = w

    local h = math.min(#matches, 10)
    local wp = vim.fn.win_screenpos(win)
    local sp = vim.fn.screenpos(win, row, 1)
    local cursor_row = sp.row > 0 and sp.row or (wp[1] + (row - 1) * 2) -- 1-based screen row of cursor line
    local label_off = 1 + vim.fn.strdisplaywidth(MENU_ICON) + 2
    local text_col = (wp[2] - 1) + text_off + vim.fn.strdisplaywidth(line:sub(1, start - 1))
    local col0 = text_col - label_off - 1 -- align label with the typed text (1 for the border)
    local row0 = cursor_row -- 0-based row == the line below the cursor (top border sits there)

    if row0 + h + 2 > vim.o.lines - 1 then
      row0 = math.max(cursor_row - 1 - h - 2, 0)
    end

    col0 = math.max(math.min(col0, vim.o.columns - w - 2), 0)

    if not (menu.buf and vim.api.nvim_buf_is_valid(menu.buf)) then
      menu.buf = vim.api.nvim_create_buf(false, true)
      vim.bo[menu.buf].bufhidden = "wipe"
    end

    local cfg = { relative = "editor", row = row0, col = col0, width = w, height = h }

    if menu.is_open() then
      vim.api.nvim_win_set_config(menu.win, cfg)
    else
      menu.win = vim.api.nvim_open_win(
        menu.buf,
        false,
        vim.tbl_extend(
          "force",
          cfg,
          { style = "minimal", border = "rounded", focusable = false, zindex = 200, noautocmd = true }
        )
      )

      local m = menu_hl("BlinkCmpMenu", "Pmenu")
      local ok, colors = pcall(require, "config.color")
      local pmenu = vim.api.nvim_get_hl(0, { name = m, link = false })

      -- blue rounded border, gray selected row
      vim.api.nvim_set_hl(0, "UtilsFormMenuBorder", { fg = ok and colors.blue or nil, bg = pmenu.bg })
      vim.api.nvim_set_hl(0, "UtilsFormMenuSel", { bg = ok and colors.dark_gray or nil })

      vim.wo[menu.win].wrap = false
      vim.wo[menu.win].winhighlight = string.format(
        "Normal:%s,NormalFloat:%s,EndOfBuffer:%s,FloatBorder:UtilsFormMenuBorder,CursorLine:UtilsFormMenuSel,Search:None",
        m,
        m,
        m
      )
    end

    menu_draw()
  end

  -- select the next (1) or previous (-1) entry
  function menu.step(step)
    local n = #menu.items

    if menu.engaged or step < 0 then
      menu.sel = menu.sel + step
    end

    menu.engaged = true

    if menu.sel < 1 then
      menu.sel = n -- prev from the top wraps to the bottom
    elseif menu.sel > n then
      menu.sel = 1 -- next from the bottom wraps to the top
    end

    menu_draw()
  end

  return menu
end

return M
