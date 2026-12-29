
local function set_noice_hls()
  vim.api.nvim_set_hl(0, "NoiceCmdlinePopupBorder", { link = "FloatBorder" })
end

local function set_transparent_bg()
  if vim.g.neovide then return end
  vim.api.nvim_set_hl(0, "Normal", { bg = "none" })
  vim.api.nvim_set_hl(0, "NormalNC", { bg = "none" })
  vim.api.nvim_set_hl(0, "NormalFloat", { bg = "none" })
  vim.api.nvim_set_hl(0, "SignColumn", { bg = "none" })
  vim.api.nvim_set_hl(0, "EndOfBuffer", { bg = "none" })
end

set_noice_hls()
set_transparent_bg()

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("NoiceHlOverrides", { clear = true }),
  callback = function()
    set_noice_hls()
    set_transparent_bg()
  end,
})

local function to_set(list)
  local set = {}
  for _, v in ipairs(list) do
    set[v] = true
  end
  return set
end

local relativenumber_whitelist = to_set({
  "typescript",
  "php",
  "javascript",
  "java",
  "lua",
  "http",
  "yaml",
  "python",
  "sh",
})

local cursorline_blacklist = to_set({
  "gitcommit",
  "snacks_dashboard",
})

local number_blacklist = to_set({
  "",
  "snacks_dashboard",
  "snacks_terminal",
  "snacks_win",
  "claudecode",
  "snacks_picker_list",
  "grug-far",
  "lazy",
  "mason",
  "DiffviewFiles",
  "text.kulala_ui",
  "json.kulala_ui",
  "noice",
  "blink-cmp-menu",
  "blink-cmp-documentation",
  "markdown.gh",
  "dbab_sidebar",
  "dbab_history",
})

local function setup_cursor_options()
  if vim.api.nvim_win_get_config(0).relative ~= "" then
    return
  end

  local ft = vim.bo.filetype
  local no_number = number_blacklist[ft] == true

  vim.opt_local.relativenumber = relativenumber_whitelist[ft] == true and not no_number
  vim.opt_local.number = not no_number

  if no_number then
    vim.opt_local.statuscolumn = ""
    vim.opt_local.signcolumn = "no"
  else
    -- window-local values persist across buffers: undo a previous blacklisted buffer's override
    vim.opt_local.statuscolumn = vim.go.statuscolumn
    vim.opt_local.signcolumn = vim.go.signcolumn
  end

  vim.opt_local.cursorline = cursorline_blacklist[ft] ~= true
end

vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "FileType" }, {
  group = vim.api.nvim_create_augroup("CursorOptionsEnter", { clear = true }),
  callback = function()
    if not vim.g.diffview_active then
      setup_cursor_options()
    end
  end,
})

vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
  group = vim.api.nvim_create_augroup("CursorOptionsLeave", { clear = true }),
  callback = function()
    if not vim.g.diffview_active then
      vim.opt_local.relativenumber = false
      vim.opt_local.cursorline = false
    end
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("TSConsoleLog", { clear = true }),
  pattern = "typescript",
  callback = function()
    local function console_log()
      local editor = require("config.utils.editor")
      local expr = "yeoconsole.log({<Esc>pa})<Esc>hh"

      return editor.create_macro({
        pre_fn = editor.move_to_start_of_word,
        expr = expr,
      })
    end

    vim.keymap.set("n", "j", console_log, { buffer = true })
  end,
})

local function is_blank_buf(buf)
  if vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].buftype ~= "" or vim.bo[buf].modified then
    return false
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  return #lines == 0 or (#lines == 1 and lines[1] == "")
end

-- sessions drop terminal buffers but keep their tab as an empty unnamed one
local function close_blank_tabs()
  local tabs = vim.api.nvim_list_tabpages()
  for i = #tabs, 1, -1 do
    if #vim.api.nvim_list_tabpages() > 1 and vim.api.nvim_tabpage_is_valid(tabs[i]) then
      local blank = true
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tabs[i])) do
        if not is_blank_buf(vim.api.nvim_win_get_buf(win)) then
          blank = false
          break
        end
      end
      if blank then
        vim.cmd("tabclose " .. vim.api.nvim_tabpage_get_number(tabs[i]))
      end
    end
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and is_blank_buf(buf) then
      pcall(vim.api.nvim_buf_delete, buf, { force = false })
    end
  end
end

-- drop buffers and LSP clients that belong outside the session's cwd
local function cleanup_stale_buffers_and_clients()
  local cwd = vim.uv.cwd()
  local cwd_prefix = cwd .. "/"

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified then
      local name = vim.api.nvim_buf_get_name(buf)

      if name ~= "" and name ~= cwd and not vim.startswith(name, cwd_prefix) then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
  end

  for _, client in ipairs(vim.lsp.get_clients()) do
    local root = client.root_dir

    if root and root ~= cwd and not vim.startswith(root, cwd_prefix) then
      client:stop(true)
    end
  end
end

local session_cleanup_pending = false

vim.api.nvim_create_autocmd("SessionLoadPost", {
  group = vim.api.nvim_create_augroup("SessionLoadPostHook", { clear = true }),
  callback = function()
    -- fires once per loaded buffer (doautoall) while the session is still being
    -- sourced, so tabs aren't final yet: wait for it to settle, then clean up once
    if session_cleanup_pending then
      return
    end
    session_cleanup_pending = true

    vim.defer_fn(function()
      session_cleanup_pending = false
      close_blank_tabs()
      cleanup_stale_buffers_and_clients()
    end, 100)

    vim.defer_fn(function()
      require("config.features.git").warm_gh_cache()
    end, 10000)
  end,
})

-- package.json helpers: attach keymaps to JS/TS/JSON buffers
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("PkgJsonLazyLoad", { clear = true }),
  pattern = { "typescript", "javascript", "typescriptreact", "javascriptreact", "json" },
  callback = function(ev)
    require("config.features.package-json").attach(ev.buf)
  end,
})

-- images: neovide has no kitty graphics, open in the system viewer instead
vim.api.nvim_create_autocmd("BufReadCmd", {
  group = vim.api.nvim_create_augroup("ImageExternalOpen", { clear = true }),
  pattern = { "*.png", "*.jpg", "*.jpeg", "*.gif", "*.webp", "*.bmp", "*.avif", "*.ico" },
  callback = function(ev)
    vim.ui.open(ev.file)
    vim.bo[ev.buf].buftype = "nofile"
    vim.api.nvim_buf_set_lines(ev.buf, 0, -1, false, { "opened externally: " .. ev.file })
    vim.bo[ev.buf].modifiable = false
  end,
})

-- background lazy + mason update, at most once a day
require("config.features.updater").schedule_daily()
