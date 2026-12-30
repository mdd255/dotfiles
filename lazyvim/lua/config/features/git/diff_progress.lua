-- Which file of the open diff view is shown, out of how many, and the tab that view is in.
local M = {}

local tab, counter

--- A view opened in the current tab.
function M.opened()
  tab = vim.api.nvim_get_current_tabpage()
end

--- A view was laid out: it has a tab already, unless that was not heard of.
function M.laid_out()
  tab = tab or vim.api.nvim_get_current_tabpage()
end

function M.closed()
  tab, counter = nil, nil
end

--- Count again. `view` is diffview's current one.
function M.update(view)
  local file_dict = view and view.panel and view.panel.files

  if not file_dict then
    return
  end

  local files = {}
  vim.list_extend(files, file_dict.working or {})
  vim.list_extend(files, file_dict.staged or {})
  vim.list_extend(files, file_dict.conflicting or {})

  local total = #files

  if total == 0 then
    return
  end

  local index = 1
  local cur = view.panel.cur_file or view.cur_file

  if cur then
    for i, f in ipairs(files) do
      local path_match = f.path and cur.path and f.path == cur.path
      local abs_match = f.absolute_path and cur.absolute_path and f.absolute_path == cur.absolute_path

      if f == cur or path_match or abs_match then
        index = i
        break
      end
    end
  end

  counter = "[" .. index .. "/" .. total .. "]"
  vim.cmd("redrawtabline")
end

---@param tabnr integer
---@return string? text what tab `tabnr` should say after its name
function M.text(tabnr)
  if counter and tab and vim.api.nvim_tabpage_is_valid(tab) and vim.api.nvim_tabpage_get_number(tab) == tabnr then
    return counter
  end
end

return M
