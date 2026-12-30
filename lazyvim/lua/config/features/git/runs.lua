-- The cached workflow run list, one per repo and filter.
local context = require("config.features.git.context")
local repo_gh = require("config.features.git.repo_gh")

local RUNS_TTL_MS = 5 * 60 * 1000 -- 5m

local function fetch_runs(callback, root, filter)
  local args = {
    "run",
    "list",
    "--limit",
    "30",
    "--json",
    "databaseId,displayTitle,headBranch,status,conclusion,workflowName,event,createdAt,updatedAt,number,headSha,startedAt,url",
  }

  if filter.status then
    vim.list_extend(args, { "--status", filter.status })
  end

  context.gh_json(args, root, callback)
end

return repo_gh.resource({
  name = "gh.runs",
  label = "runs",
  ttl = RUNS_TTL_MS,
  key = function(filter)
    return filter.status or "recent"
  end,
  fetch = fetch_runs,
})
