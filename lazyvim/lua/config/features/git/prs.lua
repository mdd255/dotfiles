-- The cached PR list, one per repo and filter.
local context = require("config.features.git.context")
local repo_gh = require("config.features.git.repo_gh")

local PR_TTL_MS = 5 * 60 * 1000 -- 5m

local function fetch_prs(callback, root, filter)
  local args = {
    "pr",
    "list",
    "--limit",
    "50",
    "--json",
    "number,title,author,headRefName,baseRefName,isDraft,createdAt,updatedAt,reviewDecision,labels,url,body,additions,deletions,changedFiles,mergeable,mergeStateStatus,reviews,reviewRequests,comments",
  }

  if filter.search and filter.search ~= "" then
    vim.list_extend(args, { "--search", filter.search })
  end

  if filter.state then
    vim.list_extend(args, { "--state", filter.state })
  end

  context.gh_json(args, root, callback)
end

return repo_gh.resource({
  name = "gh.prs",
  label = "PRs",
  ttl = PR_TTL_MS,
  key = function(filter)
    return filter.search
  end,
  fetch = fetch_prs,
})
