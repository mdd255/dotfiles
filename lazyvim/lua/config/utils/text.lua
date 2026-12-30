-- Text measured by the columns it takes on screen, not by its bytes.
local M = {}

--- `str` in at most `width` columns: when longer, its end after an ellipsis.
---@param str string
---@param width integer
function M.tail(str, width)
  if width <= 0 then
    return ""
  end

  if vim.api.nvim_strwidth(str) <= width then
    return str
  end

  local skip = 1

  while vim.api.nvim_strwidth(vim.fn.strcharpart(str, skip)) > width - 1 do
    skip = skip + 1
  end

  return "…" .. vim.fn.strcharpart(str, skip)
end

--- `str` in at most `width` columns: when longer, its start before an ellipsis.
---@param str string
---@param width integer
function M.head(str, width)
  if width <= 0 then
    return ""
  end

  if vim.api.nvim_strwidth(str) <= width then
    return str
  end

  local keep = vim.fn.strchars(str) - 1

  while vim.api.nvim_strwidth(vim.fn.strcharpart(str, 0, keep)) > width - 1 do
    keep = keep - 1
  end

  return vim.fn.strcharpart(str, 0, keep) .. "…"
end

--- `str` in exactly `width` columns: cut as `head` does, then padded with spaces.
---@param str string
---@param width integer
function M.fit(str, width)
  local cut = M.head(str, width)

  return cut .. string.rep(" ", width - vim.api.nvim_strwidth(cut))
end

return M
