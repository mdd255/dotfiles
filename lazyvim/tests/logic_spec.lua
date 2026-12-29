-- Run from lazyvim/: nvim --headless -u NONE -l tests/logic_spec.lua
package.path = "lua/?.lua;" .. package.path

local branches = require("config.features.git.branches")
local docker = require("config.features.docker.utils")
local packages = require("config.features.package-json.utils")
local pr = require("config.features.git.pr")

local function same(a, b)
  assert(vim.deep_equal(a, b), vim.inspect(a) .. " ~= " .. vim.inspect(b))
end

-- branches
local out = "* main\n+ wt\n  dev\n  remotes/origin/HEAD -> origin/main\n  remotes/origin/dev\n"
local list, worktrees = branches.parse(out, true, true)
same(list, { "wt", "dev" })
same(worktrees, { wt = true })

-- docker
same(docker.format_ports("0.0.0.0:80->80/tcp, :::80->80/tcp, 443/tcp"), "80/tcp, 443/tcp")
same(docker.image_label({ Repository = "ghcr.io/o/app", Tag = "<none>", ID = "x" }), "app:latest")
same(docker.image_ref({ Repository = "<none>", ID = "x" }), "x")

-- packages
same(packages.run_cmd("yarn", "test", ""), { "yarn", "test" })
same(packages.run_cmd("npm", "test", "-w")[3], "npm run 'test' -- -w")
same(packages.mutate_cmd("yarn", "uninstall", { "a" }), { "yarn", "remove", "a" })
same(packages.run_label("test", "-w"), "test -- -w")

-- a passed label must win over the shell line (operator precedence regression)
same(packages.describe({ "sh", "-c", "yarn x" }, "x -- a"), "x -- a")
same(packages.describe({ "sh", "-c", "yarn x" }), "yarn x")
same(packages.describe({ "npm", "run", "x" }), "npm run x")

local items = { { name = "b" }, { name = "a" }, { name = "c" } }
packages.sort_scripts(items, { "c" })
same({ items[1].name, items[2].name, items[3].name }, { "c", "a", "b" })

local history = { "a", "b" }
packages.push_history(history, "b", 2)
same(history, { "b", "a" })
packages.push_history(history, "c", 2)
same(history, { "c", "b" })

-- pull requests: only each reviewer's latest verdict counts
local reviews = {
  { author = { login = "a" }, state = "APPROVED" },
  { author = { login = "b" }, state = "APPROVED" },
  { author = { login = "b" }, state = "CHANGES_REQUESTED" },
  { author = { login = "a" }, state = "COMMENTED" },
}
same(pr.count_approvals({ reviews = reviews }), 1)

local item = pr.items({
  {
    number = 7,
    title = "Title",
    author = { login = "a" },
    headRefName = "h",
    baseRefName = "main",
    reviewDecision = "APPROVED",
    reviews = reviews,
    labels = { { name = "bug" } },
    body = "",
    additions = 1,
    deletions = 2,
    changedFiles = 3,
  },
})[1]
assert(item._pr.number == 7)
assert(item.preview.text:find("APPROVED (1)", 1, true))
assert(item.preview.text:find("**Labels:** bug", 1, true))
assert(item.preview.text:find("_No description_", 1, true))

-- review threads
local threads = vim.json.encode({
  data = { repository = { pullRequest = { reviewThreads = { nodes = {
    { isResolved = false, isOutdated = false },
    { isResolved = true, isOutdated = false },
    { isResolved = false, isOutdated = true },
  } } } } },
})
same(pr.unresolved_threads(threads), 1)
same(pr.unresolved_threads("not json"), 0)

print("logic_spec: ok")
