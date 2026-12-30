-- What the PR and run filter forms complete with, for the repo Neovim is in.
local cache = require("config.cache")
local exec = require("config.utils.exec")
local item_source = require("config.utils.item_source")
local repo_gh = require("config.features.git.repo_gh")
local reviewers = require("config.features.git.reviewers")

local TTL_MS = 5 * 60 * 1000 -- 5m

local M = {}

local function lines(name, label, args)
  return repo_gh.resource({
    name = name,
    label = label,
    ttl = TTL_MS,
    fetch = function(callback, root)
      exec.query(vim.list_extend({ "gh" }, args), { cwd = root, parse = "lines" }, callback)
    end,
  })
end

-- `gh api` fills {owner} and {repo} from the directory it runs in
local branches = lines("gh.filter_branches", "branches", {
  "api",
  "repos/{owner}/{repo}/branches",
  "--paginate",
  "--jq",
  ".[].name",
})
local labels =
  lines("gh.labels", "labels", { "label", "list", "--limit", "1000", "--json", "name", "--jq", ".[].name" })
local workflows = lines("gh.workflow_names", "workflows", {
  "workflow",
  "list",
  "--json",
  "name",
  "--jq",
  ".[].name",
})

-- the repo is the one at the time of asking, not of loading this file
local function source(resource, to_items)
  return function(callback)
    item_source.cached(resource, to_items, nil, cache.root())(callback)
  end
end

M.branches = source(branches)
M.labels = source(labels)
M.workflows = source(workflows)
M.users = source(reviewers.collaborators)
M.authors = source(reviewers.collaborators, function(logins)
  return vim.list_extend({ "@me" }, logins)
end)

return M
