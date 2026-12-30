local layout = require("config.utils.layout")

local M = {}

M.HL = {
  ok = "DiagnosticOk",
  err = "DiagnosticError",
  warn = "DiagnosticWarn",
  info = "DiagnosticInfo",
  muted = "Comment",
  ident = "Function",
  text = "Text",
}

---Single-line prompt float. Cancel calls `opts.on_cancel` (if given), never `callback`.
function M.float_input(prompt, opts, callback)
  local buf = vim.api.nvim_create_buf(false, true)
  local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
  local width = math.min(opts.width or 50, math.floor(ui.width * 0.9))
  local row = math.floor((ui.height - 3) / 2.5)
  local col = math.floor((ui.width - width) / 2)

  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].buftype = "prompt"
  local prompt_str = " "
  vim.fn.prompt_setprompt(buf, prompt_str)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = 1,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = prompt,
    title_pos = "center",
  })

  local border_hl = opts.border_hl or "FloatBorder"
  vim.wo[win].winhighlight = "FloatBorder:" .. border_hl .. ",NormalFloat:SnacksInput"

  if opts.secret then
    local ns = vim.api.nvim_create_namespace("float_input_mask")
    vim.wo[win].conceallevel = 2
    vim.wo[win].concealcursor = "nicv"

    vim.api.nvim_create_autocmd({ "TextChangedI", "TextChanged" }, {
      buffer = buf,
      callback = function()
        vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
        local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
        local plen = #prompt_str

        for i = plen + 1, #line do
          vim.api.nvim_buf_set_extmark(buf, ns, 0, i - 1, { end_col = i, conceal = "*" })
        end
      end,
    })
  end

  if opts.default and opts.default ~= "" then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { prompt_str .. opts.default })
  end

  local done = false

  local function finish(value)
    if done then
      return
    end

    done = true

    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true) -- fails while WinClosed is already closing it
    end

    vim.schedule(function()
      if value then
        callback(value)
      elseif opts.on_cancel then
        opts.on_cancel()
      end
    end)
  end

  vim.fn.prompt_setcallback(buf, function(text)
    finish(text)
  end)

  vim.fn.prompt_setinterrupt(buf, function()
    finish(nil)
  end)

  vim.keymap.set({ "n", "i" }, "<Esc>", function()
    finish(nil)
  end, { buffer = buf, silent = true })

  -- closed some other way (`:q`, `<C-w>c`): cancel, so nobody waits for an answer forever
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      finish(nil)
    end,
  })

  vim.schedule(function()
    vim.cmd("startinsert!")
  end)
end

function M.custom_input(prompt, opts, callback)
  opts = opts or {}
  local size = layout.flex_picker_size({ width = opts.width_frac or 0.5 })
  local merged = vim.tbl_extend("force", opts, { width = size.width })
  merged.width_frac = nil
  M.float_input(prompt, merged, callback)
end

function M.confirm_dangerous(prompt, on_confirm)
  local function cancelled()
    vim.notify("Action cancelled", vim.log.levels.INFO, { title = "Confirm" })
  end

  M.float_input(prompt .. " Y confirm ", { on_cancel = cancelled }, function(input)
    if input:lower() == "y" then
      on_confirm()
    else
      cancelled()
    end
  end)
end

---Multi-line editor float. Cancel calls `on_cancel` (if given), never `callback`.
---@param title string
---@param default_lines string[]?
---@param callback fun(text: string)
---@param on_cancel? fun()
function M.editor_input(title, default_lines, callback, on_cancel)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "markdown"

  if default_lines and #default_lines > 0 then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, default_lines)
  end

  local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
  local width = math.floor(ui.width * 0.8)
  local height = math.floor(ui.height * 0.7)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((ui.height - height) / 2),
    col = math.floor((ui.width - width) / 2),
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "center",
  })

  vim.cmd("startinsert")

  local done = false

  local function finish(submit)
    if done then
      return
    end

    done = true

    local body

    if submit then
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      body = table.concat(lines, "\n")
    end

    -- or the window underneath is left in insert mode
    vim.cmd("stopinsert")

    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true) -- fails while WinClosed is already closing it
    end

    if body then
      callback(body)
    elseif on_cancel then
      vim.schedule(on_cancel)
    end
  end

  local map_opts = { buffer = buf, nowait = true, silent = true }

  vim.keymap.set({ "n", "i" }, "<C-CR>", function()
    finish(true)
  end, map_opts)

  vim.keymap.set("n", "q", function()
    finish(false)
  end, map_opts)

  -- closed some other way (`:q`, `<C-w>c`): cancel, so nobody waits for an answer forever
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      finish(false)
    end,
  })
end

return M
