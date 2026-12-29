local M = {}

--- Parse `git branch -a` output into short names and the set checked out in other worktrees.
---@return string[] branches, table<string, boolean> worktrees
function M.parse(stdout, exclude_current, unique)
  local branches = {}
  local seen = {}
  local current_branch = nil
  local worktree_set = {}

  for line in stdout:gmatch("[^\r\n]+") do
    if line:match("^%*") then
      current_branch = line:gsub("^%s*%*%s*", ""):gsub("^remotes/origin/", "")
    end

    if line:match("^%+") then
      local wt = line:gsub("^%s*%+%s*", ""):gsub("^remotes/origin/", "")
      worktree_set[wt] = true
    end

    local branch = line:gsub("^%s*[%*%+]?%s*", ""):gsub("^remotes/origin/", "")

    local should_include = branch ~= ""
      and not branch:match("HEAD")
      and (not exclude_current or branch ~= current_branch)
      and (not unique or not seen[branch])

    if should_include then
      table.insert(branches, branch)

      if unique then
        seen[branch] = true
      end
    end
  end

  return branches, worktree_set
end

return M
