-- The cached PR list, one per repo and filter.
local cache = require("config.cache")
local context = require("config.features.git.context")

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

  context.gh_json(args, "PR list", root, callback)
end

return cache.resource({
  name = "gh.prs",
  ttl = PR_TTL_MS,
  repo = true,
  account = true,
  key = function(filter)
    return filter.search
  end,
  fetch = fetch_prs,
})
