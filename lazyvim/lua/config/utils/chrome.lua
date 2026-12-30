-- Which windows get line numbers, a gutter and a cursorline. Floats set their own.
-- A buffer or a tab page can be marked bare: no numbers, signs or status column.
local M = {}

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

local function floating(win)
  return vim.api.nvim_win_get_config(win).relative ~= ""
end

-- as `:setlocal`, so another buffer shown in the window later is not affected
local function set(win, name, value)
  vim.api.nvim_set_option_value(name, value, { win = win, scope = "local" })
end

local function strip(win)
  set(win, "number", false)
  set(win, "relativenumber", false)
  set(win, "signcolumn", "no")
  set(win, "statuscolumn", "")
end

local function bare_tab(win)
  return vim.t[vim.api.nvim_win_get_tabpage(win)].bare == true
end

--- Set the window up for what it shows.
---@param win? integer default: the current one
function M.apply(win)
  win = (win and win ~= 0) and win or vim.api.nvim_get_current_win()

  if floating(win) then
    return
  end

  -- the cursorline of a bare tab is its owner's business (diffview's)
  if bare_tab(win) then
    return strip(win)
  end

  local buf = vim.api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype

  if number_blacklist[ft] or vim.b[buf].bare then
    strip(win)
  else
    set(win, "number", true)
    set(win, "relativenumber", relativenumber_whitelist[ft] == true)
    -- window-local values persist across buffers: undo a previous buffer's override
    set(win, "statuscolumn", vim.go.statuscolumn)
    set(win, "signcolumn", vim.go.signcolumn)
  end

  set(win, "cursorline", cursorline_blacklist[ft] ~= true)
end

---@param win? integer default: the current one
function M.leave(win)
  win = (win and win ~= 0) and win or vim.api.nvim_get_current_win()

  if not floating(win) and not bare_tab(win) then
    set(win, "relativenumber", false)
    set(win, "cursorline", false)
  end
end

--- No gutter for the buffer in `win`, now and whenever it is entered.
---@param win? integer default: the current one
function M.bare(win)
  win = (win and win ~= 0) and win or vim.api.nvim_get_current_win()
  vim.b[vim.api.nvim_win_get_buf(win)].bare = true
  strip(win)
end

--- No gutter anywhere in the tab page.
---@param tab? integer default: the current one
function M.bare_tab(tab)
  tab = tab or 0
  vim.t[tab].bare = true

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    if not floating(win) then
      strip(win)
    end
  end
end

return M
