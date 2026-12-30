-- A file as "project/name", the project being its repo's directory.
local text_utils = require("config.utils.text")

local M = {}

---@param path string
---@param width? integer the room there is: the name is cut to fit, the project never
---@return string? project nil outside a repo
---@return string name
function M.parts(path, width)
  local name = vim.fn.fnamemodify(path, ":t")
  local root = Snacks.git.get_root(path)
  local project = root and vim.fn.fnamemodify(root, ":t") or nil
  local strwidth = vim.api.nvim_strwidth

  if width and project and strwidth(project) + 1 + strwidth(name) > width then
    local room = width - strwidth(project) - 2
    name = room > 1 and text_utils.tail(name, room) or name
  elseif width then
    name = text_utils.tail(name, width)
  end

  return project, name
end

return M
