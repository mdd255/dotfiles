-- Switching sessions: terminals go before one is loaded, and afterwards what it left behind is tidied.
local M = {}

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
    -- a terminal is named term://.., never a path under the directory, and may be running
    if vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified and vim.bo[buf].buftype ~= "terminal" then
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

--- Run `load`, which loads another session, once the terminals are gone: theirs is not its business.
---@param load fun()
function M.switch(load)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buftype == "terminal" then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end

  load()
end

local pending = false

--- To call on SessionLoadPost, which fires once per loaded buffer (doautoall) while the session is
--- still being sourced: tabs are not final yet, so wait for it to settle, then tidy once.
---@param settled fun() for what can wait until well after the load
function M.loaded(settled)
  if pending then
    return
  end

  pending = true

  vim.defer_fn(function()
    pending = false
    M.tidy()
  end, 100)

  vim.defer_fn(settled, 10000)
end

--- Close tabs and buffers the session left blank, then what belongs outside its directory.
function M.tidy()
  close_blank_tabs()
  cleanup_stale_buffers_and_clients()
end

return M
