-- Which branch a command acts on, and how gh data is read.
local exec = require("config.utils.exec")

local M = {}

local notify_opts = { title = " Git" }
M.notify_opts = notify_opts

--- Asked of git every time: a checkout in a terminal would leave a cached name wrong.
---@param callback fun(branch: string) "" on a detached HEAD or outside a repo
---@param root? string
function M.branch(callback, root)
  exec.query({ "git", "branch", "--show-current" }, { cwd = root }, function(name)
    callback(name or "")
  end)
end

---@param args string[] what follows `gh`
---@param root? string
---@param callback fun(data: table?, err?: string)
function M.gh_json(args, root, callback)
  exec.query(vim.list_extend({ "gh" }, args), { cwd = root, parse = "json" }, callback)
end

return M
