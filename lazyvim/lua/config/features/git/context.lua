-- Which branch a command acts on.
local exec = require("config.utils.exec")

local M = {}

local notify_opts = { title = " Git" }
M.notify_opts = notify_opts

--- Asked of git every time: a checkout in a terminal would leave a cached name wrong.
---@param callback fun(branch: string) "" on a detached HEAD or outside a repo
---@param root string
function M.branch(callback, root)
  assert(root, "branch: no repo given")
  exec.query({ "git", "branch", "--show-current" }, { cwd = root }, function(name)
    callback(name or "")
  end)
end

return M
