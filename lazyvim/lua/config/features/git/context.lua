-- Which branch and which gh account a command acts on, and how gh data is read.
local exec = require("config.utils.exec")

local M = {}

local notify_opts = { title = " Git" }

--- Asked of git every time: a checkout in a terminal would leave a cached name wrong.
---@param callback fun(branch: string) "" on a detached HEAD or outside a repo
---@param root? string
function M.branch(callback, root)
  exec.run({ "git", "branch", "--show-current" }, { cwd = root }, function(result)
    callback(result.code == 0 and vim.trim(result.stdout or "") or "")
  end)
end

--- Wrap a gh entry point, so it runs under the account that matches the repo's git user.
function M.as_account(action)
  return function()
    -- required here: account.lua requires modules that require this one
    require("config.features.git.account").ensure_gh_account(action)
  end
end

---@param args string[] what follows `gh`
---@param what string names the data in error messages
---@param root? string
---@param callback fun(data: table?)
function M.gh_json(args, what, root, callback)
  local cmd = vim.list_extend({ "gh" }, args)

  exec.system_async(cmd, notify_opts, "Failed to get " .. what, function(out)
    return exec.safe_json_decode(out, "Failed to parse " .. what, notify_opts)
  end, { cwd = root })(callback)
end

return M
