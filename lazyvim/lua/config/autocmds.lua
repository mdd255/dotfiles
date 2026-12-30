local function set_noice_hls()
  vim.api.nvim_set_hl(0, "NoiceCmdlinePopupBorder", { link = "FloatBorder" })
end

local function set_transparent_bg()
  if vim.g.neovide then
    return
  end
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

local chrome = require("config.utils.chrome")

vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "FileType" }, {
  group = vim.api.nvim_create_augroup("CursorOptionsEnter", { clear = true }),
  callback = function()
    chrome.apply()
  end,
})

vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
  group = vim.api.nvim_create_augroup("CursorOptionsLeave", { clear = true }),
  callback = function()
    chrome.leave()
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
      require("config.features.session").tidy()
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
